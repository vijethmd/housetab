import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/widgets.dart';

import 'models.dart';

/// A problem worth showing to the person using the app, in plain words.
class AppError implements Exception {
  const AppError(this.message);
  final String message;
  @override
  String toString() => message;
}

enum SessionStatus { loading, signedOut, ready }

/// Who is signed in and which house they live in, plus everything they can do.
class AppState extends ChangeNotifier {
  AppState({required FirebaseAuth auth, required FirebaseFirestore db, required this.defaultCurrency})
    : _auth = auth,
      _db = db {
    _authSub = _auth.authStateChanges().listen(_onUser);
  }

  final FirebaseAuth _auth;
  final FirebaseFirestore _db;

  /// Used for new accounts; taken from the phone's region.
  final String defaultCurrency;

  StreamSubscription<User?>? _authSub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _profileSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _houseSub;

  Timer? _retry;

  bool _authLoaded = false;
  bool _houseLoaded = false;
  String? _signUpName;

  Profile? _profile;
  House? _house;

  Profile? get profile => _profile;
  House? get house => _house;
  String get uid => _auth.currentUser!.uid;
  bool get isOwner => _house?.ownerId == _auth.currentUser?.uid;

  /// Everyone in a house sees the same currency.
  String get currency => _house?.currency ?? _profile?.currency ?? defaultCurrency;

  SessionStatus get status {
    if (!_authLoaded) return SessionStatus.loading;
    if (_auth.currentUser == null) return SessionStatus.signedOut;
    return _profile != null && _houseLoaded ? SessionStatus.ready : SessionStatus.loading;
  }

  CollectionReference<Map<String, dynamic>> get _users => _db.collection('users');
  CollectionReference<Map<String, dynamic>> get _houses => _db.collection('houses');
  CollectionReference<Map<String, dynamic>> get _invites => _db.collection('invites');

  // --- Session ---------------------------------------------------------------

  void _onUser(User? user) {
    _stopListening();
    _profile = null;
    _house = null;
    _houseLoaded = false;
    _authLoaded = true;
    if (user != null) _listen(user);
    notifyListeners();
  }

  void _listen(User user) {
    _profileSub = _users
        .doc(user.uid)
        .snapshots()
        .listen((doc) => _onProfile(user, doc), onError: (_) => _listenAgainSoon(user));
    _houseSub = _houses
        .where('memberIds', arrayContains: user.uid)
        .limit(1)
        .snapshots(includeMetadataChanges: true)
        .listen(_onHouse, onError: (_) => _listenAgainSoon(user));
  }

  void _stopListening() {
    _retry?.cancel();
    _profileSub?.cancel();
    _houseSub?.cancel();
  }

  /// A failed listener stops for good, so without this one bad moment at
  /// sign-in would leave the app on its loading screen.
  void _listenAgainSoon(User user) {
    _stopListening();
    _retry = Timer(const Duration(seconds: 3), () {
      if (_auth.currentUser?.uid == user.uid) _listen(user);
    });
  }

  void _onProfile(User user, DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    if (data == null) {
      // First sign-in: the profile doesn't exist yet, so create it.
      if (!doc.metadata.isFromCache) {
        final name = _signUpName ?? user.email?.split('@').first ?? 'Me';
        unawaited(
          _users.doc(user.uid).set({
            'name': name.length > 40 ? name.substring(0, 40) : name,
            'currency': defaultCurrency,
            'createdAt': FieldValue.serverTimestamp(),
          }),
        );
      }
      return;
    }
    _profile = Profile(
      uid: user.uid,
      email: user.email ?? '',
      name: data['name'] as String,
      currency: data['currency'] as String,
    );
    _useHouseCurrency();
    notifyListeners();
  }

  void _onHouse(QuerySnapshot<Map<String, dynamic>> snapshot) {
    final doc = snapshot.docs.firstOrNull;
    // A house created a moment ago can't be read until the server has it.
    if (doc != null && doc.metadata.hasPendingWrites && doc.id != _house?.id) return;
    _house = doc == null ? null : House.fromDoc(doc);
    _houseLoaded = true;
    _useHouseCurrency();
    notifyListeners();
  }

  /// Makes the house's currency this person's own too. Otherwise what they
  /// spent in rupees would turn into dollars the day they leave.
  void _useHouseCurrency() {
    final (house, profile) = (_house, _profile);
    if (house == null || profile == null || house.currency == profile.currency) return;
    unawaited(_users.doc(profile.uid).update({'currency': house.currency}));
  }

  Future<void> signUp({required String name, required String email, required String password}) {
    _signUpName = name;
    return _friendly(() => _auth.createUserWithEmailAndPassword(email: email, password: password));
  }

  Future<void> signIn({required String email, required String password}) {
    _signUpName = null;
    return _friendly(() => _auth.signInWithEmailAndPassword(email: email, password: password));
  }

  Future<void> sendPasswordReset(String email) => _friendly(() => _auth.sendPasswordResetEmail(email: email));

  Future<void> signOut() => _auth.signOut();

  Future<void> updateName(String name) {
    final batch = _db.batch()..update(_users.doc(uid), {'name': name});
    if (_house case final house?) batch.update(_houses.doc(house.id), {'names.$uid': name});
    return _friendly(batch.commit);
  }

  Future<void> updateCurrency(String currency) => _friendly(
    () => _house == null
        ? _users.doc(uid).update({'currency': currency})
        : _houses.doc(_house!.id).update({'currency': currency}),
  );

  // --- House -----------------------------------------------------------------

  Future<void> createHouse(String name) => _friendly(() async {
    final ref = _houses.doc();
    final code = await _unusedCode();
    final batch = _db.batch()
      ..set(ref, {
        'name': name,
        'currency': currency,
        'ownerId': uid,
        'inviteCode': code,
        'memberIds': [uid],
        'people': [uid],
        'names': {uid: _profile!.name},
        'joinCodes': {uid: code},
        'createdAt': FieldValue.serverTimestamp(),
      })
      ..set(_invites.doc(code), {'houseId': ref.id});
    await batch.commit();
  });

  Future<void> joinHouse(String code) => _friendly(() async {
    final invite = await _invites.doc(code).get(const GetOptions(source: Source.server));
    if (!invite.exists) {
      throw const AppError('No house uses that code. Check it with the person who invited you.');
    }
    await _houses.doc(invite.data()!['houseId'] as String).update({
      'memberIds': FieldValue.arrayUnion([uid]),
      'people': FieldValue.arrayUnion([uid]),
      'names.$uid': _profile!.name,
      'joinCodes.$uid': code,
    });
  });

  Future<void> renameHouse(String name) => _friendly(() => _houses.doc(_house!.id).update({'name': name}));

  Future<void> leaveHouse() => _friendly(() async {
    // Read it fresh: whoever takes over as owner must still live there.
    final doc = await _houses.doc(_house!.id).get(const GetOptions(source: Source.server));
    final house = House.fromDoc(doc);
    final others = house.memberIds.where((id) => id != uid);
    final batch = _db.batch()
      ..update(doc.reference, {
        'memberIds': FieldValue.arrayRemove([uid]),
        if (house.ownerId == uid && others.isNotEmpty) 'ownerId': others.first,
      });
    if (others.isEmpty) batch.delete(_invites.doc(house.inviteCode));
    await batch.commit();
  });

  /// Also changes the invite code, so the old one can't be used to come back.
  Future<void> removeMember(String memberId) => _friendly(() async {
    final house = _house!;
    final code = await _unusedCode();
    final batch = _db.batch()
      ..update(_houses.doc(house.id), {
        'memberIds': FieldValue.arrayRemove([memberId]),
        'inviteCode': code,
      })
      ..delete(_invites.doc(house.inviteCode))
      ..set(_invites.doc(code), {'houseId': house.id});
    await batch.commit();
  });

  /// Asking the server also fails fast when there is no connection.
  Future<String> _unusedCode() async {
    while (true) {
      final code = newInviteCode();
      final taken = await _invites.doc(code).get(const GetOptions(source: Source.server));
      if (!taken.exists) return code;
    }
  }

  // --- Expenses --------------------------------------------------------------

  /// Expenses from [start] up to but not including [end], live.
  Stream<List<Expense>> watchExpenses({
    required bool forHouse,
    required DateTime start,
    required DateTime end,
  }) {
    final home = forHouse ? _houses.doc(_house!.id) : _users.doc(uid);
    return home
        .collection('expenses')
        .where('day', isGreaterThanOrEqualTo: dayKey(start))
        .where('day', isLessThan: dayKey(end))
        .snapshots()
        .map((snapshot) => snapshot.docs.map(Expense.fromDoc).toList());
  }

  String newExpenseId() => _users.doc().id;

  /// True when an expense belongs to a house this person has since left. Its
  /// house copy is that house's history now, so only their own copy changes.
  bool isFromPastHouse(Expense e) => e.houseId != null && e.houseId != _house?.id;

  /// Saves to the person's own list and, when [Expense.houseId] is their house,
  /// to the house as well. Shows up at once; syncs later when offline.
  Future<void> saveExpense(Expense expense, {Expense? replacing}) {
    final data = {
      'userId': uid,
      'houseId': expense.houseId,
      'amount': expense.amount,
      'title': expense.title,
      'category': expense.category.name,
      'day': dayKey(expense.day),
      'createdAt': expense.createdAt == null
          ? FieldValue.serverTimestamp()
          : Timestamp.fromDate(expense.createdAt!),
    };
    final batch = _db.batch()..set(_users.doc(uid).collection('expenses').doc(expense.id), data);
    if (_house case final house?) {
      final copy = _houses.doc(house.id).collection('expenses').doc(expense.id);
      if (expense.houseId == house.id) {
        batch.set(copy, data);
      } else if (replacing?.houseId == house.id) {
        batch.delete(copy);
      }
    }
    return _friendly(batch.commit);
  }

  Future<void> deleteExpense(Expense expense) {
    final batch = _db.batch()..delete(_users.doc(uid).collection('expenses').doc(expense.id));
    if (expense.houseId != null && !isFromPastHouse(expense)) {
      batch.delete(_houses.doc(expense.houseId).collection('expenses').doc(expense.id));
    }
    return _friendly(batch.commit);
  }

  // --- Errors ----------------------------------------------------------------

  static Future<void> _friendly(Future<void> Function() action) async {
    try {
      await action();
    } on FirebaseException catch (e) {
      throw AppError(friendlyMessage(e.code));
    }
  }

  @override
  void dispose() {
    _authSub?.cancel();
    _stopListening();
    super.dispose();
  }
}

String friendlyMessage(String code) => switch (code) {
  'email-already-in-use' => 'That email already has an account. Sign in instead.',
  'invalid-credential' ||
  'wrong-password' ||
  'user-not-found' ||
  'INVALID_LOGIN_CREDENTIALS' => "That email and password don't match. Check them and try again.",
  'invalid-email' => "That email address doesn't look right.",
  'weak-password' => 'Choose a longer password, at least 8 characters.',
  'too-many-requests' => 'Too many tries. Wait a few minutes, then try again.',
  'network-request-failed' ||
  'unavailable' ||
  'deadline-exceeded' => "Can't reach the server. Check your internet connection and try again.",
  'permission-denied' => "That change wasn't allowed. The house may have changed, so check it and try again.",
  _ => 'Something went wrong. Please try again.',
};

/// Six characters without look-alikes (no 0/O, 1/I/L).
String newInviteCode([Random? random]) {
  const letters = 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  final r = random ?? Random.secure();
  return List.generate(6, (_) => letters[r.nextInt(letters.length)]).join();
}

/// Makes [AppState] available to every screen: `AppScope.of(context)`.
class AppScope extends InheritedNotifier<AppState> {
  const AppScope({super.key, required AppState state, required super.child}) : super(notifier: state);

  static AppState of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!.notifier!;
}
