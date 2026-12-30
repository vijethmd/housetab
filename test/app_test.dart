import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:housetab/data/app_state.dart';
import 'package:housetab/data/models.dart';
import 'package:housetab/data/period.dart';
import 'package:housetab/data/report.dart';
import 'package:housetab/data/report_pdf.dart';
import 'package:housetab/main.dart';

final today = dateOnly(DateTime.now());

Future<AppState> signedIn(FakeFirebaseFirestore db, String name, {String currency = 'INR'}) async {
  final uid = name.toLowerCase();
  final app = AppState(
    auth: MockFirebaseAuth(
      signedIn: true,
      mockUser: MockUser(uid: uid, email: '$uid@example.com'),
    ),
    db: db,
    defaultCurrency: currency,
  );
  while (app.status != SessionStatus.ready) {
    await Future<void>.delayed(Duration.zero);
  }
  await app.updateName(name);
  await settle();
  return app;
}

Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 20));

Expense milk(AppState app, {bool forHouse = true, int amount = 5000}) => Expense(
  id: app.newExpenseId(),
  userId: app.uid,
  houseId: forHouse ? app.house!.id : null,
  amount: amount,
  title: 'Milk',
  category: Category.groceries,
  day: today,
);

Future<List<Expense>> listOf(AppState app, {required bool forHouse}) => app
    .watchExpenses(forHouse: forHouse, start: today, end: DateTime(today.year, today.month, today.day + 1))
    .first;

void main() {
  group('houses', () {
    late FakeFirebaseFirestore db;
    late AppState asha;
    late AppState ravi;

    setUp(() async {
      db = FakeFirebaseFirestore();
      asha = await signedIn(db, 'Asha');
      ravi = await signedIn(db, 'Ravi');
      await asha.createHouse('Maple House');
      await settle();
      await ravi.joinHouse(asha.house!.inviteCode);
      await settle();
    });

    test('joining with a code puts both people in the same house', () {
      expect(ravi.house!.id, asha.house!.id);
      expect(asha.house!.memberIds, ['asha', 'ravi']);
      expect(asha.house!.nameOf('ravi'), 'Ravi');
      expect(asha.isOwner, isTrue);
      expect(ravi.isOwner, isFalse);
    });

    test('a wrong code explains itself', () async {
      final zoe = await signedIn(db, 'Zoe');
      await expectLater(
        zoe.joinHouse('ZZZZZZ'),
        throwsA(isA<AppError>().having((e) => e.message, 'message', contains('No house uses that code'))),
      );
      expect(zoe.house, isNull);
    });

    test('a house expense shows for everyone, a personal one only for its owner', () async {
      await asha.saveExpense(milk(asha));
      await asha.saveExpense(milk(asha, forHouse: false, amount: 700));
      expect(await listOf(asha, forHouse: false), hasLength(2));
      expect((await listOf(ravi, forHouse: true)).single.amount, 5000);
      expect(await listOf(ravi, forHouse: false), isEmpty);
    });

    test('editing changes both copies; switching the house off removes its copy', () async {
      final first = milk(asha);
      await asha.saveExpense(first);
      final dearer = Expense(
        id: first.id,
        userId: 'asha',
        houseId: first.houseId,
        amount: 9900,
        title: 'Oat milk',
        category: Category.groceries,
        day: today,
      );
      await asha.saveExpense(dearer, replacing: first);
      expect((await listOf(ravi, forHouse: true)).single.title, 'Oat milk');

      final justMine = Expense(
        id: first.id,
        userId: 'asha',
        amount: 9900,
        title: 'Oat milk',
        category: Category.groceries,
        day: today,
      );
      await asha.saveExpense(justMine, replacing: dearer);
      expect(await listOf(ravi, forHouse: true), isEmpty);
      expect(await listOf(asha, forHouse: false), hasLength(1));
    });

    test('deleting removes both copies and undo brings them back', () async {
      await asha.saveExpense(milk(asha));
      final saved = (await listOf(asha, forHouse: false)).single;
      await asha.deleteExpense(saved);
      expect(await listOf(ravi, forHouse: true), isEmpty);
      expect(await listOf(asha, forHouse: false), isEmpty);
      await asha.saveExpense(saved);
      expect(await listOf(ravi, forHouse: true), hasLength(1));
    });

    test('leaving hands the house over and keeps its history', () async {
      await asha.saveExpense(milk(asha));
      final mine = (await listOf(asha, forHouse: false)).single;
      await asha.leaveHouse();
      await settle();
      expect(asha.house, isNull);
      expect(ravi.isOwner, isTrue);
      expect(ravi.house!.nameOf('asha'), 'Asha');
      expect(await listOf(ravi, forHouse: true), hasLength(1));

      // What she paid is now that house's history: deleting hers leaves it.
      expect(asha.isFromPastHouse(mine), isTrue);
      await asha.deleteExpense(mine);
      expect(await listOf(ravi, forHouse: true), hasLength(1));
    });

    test('removing someone changes the invite code', () async {
      final oldCode = asha.house!.inviteCode;
      await asha.removeMember('ravi');
      await settle();
      expect(ravi.house, isNull);
      expect(asha.house!.inviteCode, isNot(oldCode));
      await expectLater(ravi.joinHouse(oldCode), throwsA(isA<AppError>()));
    });

    test('money keeps the currency of the house after leaving or being removed', () async {
      for (final leaves in [true, false]) {
        final zoe = await signedIn(db, leaves ? 'Zoe' : 'Kim', currency: 'USD');
        expect(zoe.currency, 'USD');
        await zoe.joinHouse(asha.house!.inviteCode);
        await settle();
        await (leaves ? zoe.leaveHouse() : asha.removeMember(zoe.uid));
        await settle();
        expect(zoe.house, isNull);
        expect(zoe.currency, 'INR');
      }
    });

    test('people keep their colour when someone else leaves', () async {
      final zoe = await signedIn(db, 'Zoe');
      await zoe.joinHouse(asha.house!.inviteCode);
      await settle();
      final before = asha.house!.colorIndexOf('zoe');
      await ravi.leaveHouse();
      await settle();
      expect(asha.house!.memberIds, ['asha', 'zoe']);
      expect(asha.house!.colorIndexOf('zoe'), before);
    });
  });

  test('makes a PDF with rupees in it', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    final pdf = await buildReportPdf(
      report: Report.from(Period.containing(PeriodKind.month, today), [
        for (var i = 0; i < 90; i++)
          Expense(
            id: '$i',
            userId: i.isEven ? 'asha' : 'gone',
            amount: 12345 + i,
            title: 'Item $i',
            category: Category.values[i % 10],
            day: today,
          ),
      ]),
      currency: 'INR',
      me: const Profile(uid: 'asha', email: '', name: 'Asha', currency: 'INR'),
      house: const House(
        id: 'h',
        name: 'Maple House',
        currency: 'INR',
        ownerId: 'asha',
        inviteCode: 'ABC234',
        memberIds: ['asha'],
        people: ['asha'],
        names: {'asha': 'Asha'},
      ),
    );
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
  });

  group('screens', () {
    Future<void> open(WidgetTester tester, {Size size = const Size(360, 740), double textScale = 1}) async {
      tester.view.physicalSize = size * 3;
      tester.view.devicePixelRatio = 3;
      tester.platformDispatcher.textScaleFactorTestValue = textScale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await tester.pumpWidget(
        HouseTabApp(
          state: AppState(auth: MockFirebaseAuth(), db: FakeFirebaseFirestore(), defaultCurrency: 'INR'),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> signUp(WidgetTester tester) async {
      await tester.enterText(find.byKey(const Key('name')), 'Asha');
      await tester.enterText(find.byKey(const Key('email')), 'asha@example.com');
      await tester.enterText(find.byKey(const Key('password')), 'password123');
      await tester.ensureVisible(find.text('Create account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
    }

    Future<void> createHouse(WidgetTester tester) async {
      await tester.tap(find.text('House'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Create house'),
        200,
        scrollable: find.byType(Scrollable).hitTestable().first,
      );
      await tester.enterText(find.byKey(const Key('houseName')), 'Maple House');
      await tester.ensureVisible(find.text('Create house'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create house'));
      await tester.pumpAndSettle();
    }

    Future<void> addExpense(WidgetTester tester, String amount, {String? title}) async {
      await tester.tap(find.byTooltip('Add expense'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('amount')), amount);
      if (title != null) await tester.enterText(find.byKey(const Key('title')), title);
      await tester.tap(find.byKey(const Key('save')));
      await tester.pumpAndSettle();
    }

    testWidgets('sign up, create a house, add an expense, see it in reports', (tester) async {
      await open(tester);
      await signUp(tester);
      expect(find.text('Set up your house'), findsOneWidget);

      await createHouse(tester);
      expect(find.text('Just you so far'), findsOneWidget);
      expect(find.byKey(const Key('inviteCode')), findsOneWidget);

      await tester.tap(find.text('Expenses'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add expense'));
      await tester.pumpAndSettle();
      final toHouse = tester.widget<SwitchListTile>(find.byKey(const Key('forHouse')));
      expect(toHouse.value, isTrue, reason: 'expenses go to the house by default');
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();

      await addExpense(tester, '250', title: 'Milk');
      expect(find.text('Milk'), findsOneWidget);
      expect(find.text('Maple House spent'), findsOneWidget);
      expect(find.text('₹250 paid by you'), findsOneWidget);

      await tester.tap(find.text('Reports'));
      await tester.pumpAndSettle();
      expect(find.text('Who paid'), findsOneWidget);
      for (final kind in ['Week', 'Year', 'Month']) {
        await tester.tap(find.text(kind));
        await tester.pumpAndSettle();
        expect(tester.widget<Text>(find.byKey(const Key('reportTotal'))).data, '₹250', reason: kind);
      }
    });

    testWidgets('an amount is required', (tester) async {
      await open(tester);
      await signUp(tester);
      await addExpense(tester, '');
      expect(find.text('Enter how much it cost'), findsOneWidget);
    });

    testWidgets('sign-up says what is missing', (tester) async {
      await open(tester);
      await tester.ensureVisible(find.text('Create account'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Use at least 8 characters'), findsOneWidget);
      expect(find.text('Enter your email address'), findsOneWidget);
    });

    // A layout overflow fails a widget test by itself.
    for (final (name, size, scale) in [
      ('a small phone with large text', const Size(320, 568), 1.5),
      ('a tablet on its side', const Size(1180, 820), 1.0),
      ('a phone on its side', const Size(740, 360), 1.0),
    ]) {
      testWidgets('nothing overflows on $name', (tester) async {
        await open(tester, size: size, textScale: scale);
        await signUp(tester);
        await createHouse(tester);
        await addExpense(
          tester,
          '123456789.55',
          title: 'A very long description of something bought for home',
        );
        for (final tab in ['Expenses', 'Reports', 'House', 'You']) {
          await tester.tap(find.text(tab).last);
          await tester.pumpAndSettle();
        }
      });
    }
  });
}
