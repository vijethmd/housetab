import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

enum Category {
  groceries('Groceries', Icons.shopping_basket_outlined),
  rent('Rent', Icons.key_outlined),
  utilities('Utilities', Icons.bolt_outlined),
  internet('Internet', Icons.wifi),
  eatingOut('Eating out', Icons.restaurant_outlined),
  household('Household', Icons.cleaning_services_outlined),
  transport('Transport', Icons.directions_bus_outlined),
  health('Health', Icons.medical_services_outlined),
  fun('Fun', Icons.confirmation_number_outlined),
  other('Other', Icons.more_horiz);

  const Category(this.label, this.icon);

  final String label;
  final IconData icon;

  static Category parse(Object? value) => values.firstWhere((c) => c.name == value, orElse: () => other);
}

/// A calendar day, saved as text ("2026-12-29") so an expense stays on the
/// same day for everyone in the house, whatever time zone their phone is in.
String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

DateTime parseDay(String key) {
  final parts = key.split('-').map(int.parse).toList();
  return DateTime(parts[0], parts[1], parts[2]);
}

DateTime dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);

class Expense {
  const Expense({
    required this.id,
    required this.userId,
    required this.amount,
    required this.title,
    required this.category,
    required this.day,
    this.houseId,
    this.createdAt,
  });

  final String id;

  /// Who paid.
  final String userId;

  /// The house this was added to, or null when it is personal only.
  final String? houseId;

  /// In hundredths of the currency (paise, cents).
  final int amount;
  final String title;
  final Category category;
  final DateTime day;

  /// Null until the server has confirmed the save.
  final DateTime? createdAt;

  String get label => title.isEmpty ? category.label : title;

  factory Expense.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data()!;
    return Expense(
      id: doc.id,
      userId: data['userId'] as String,
      houseId: data['houseId'] as String?,
      amount: (data['amount'] as num).toInt(),
      title: data['title'] as String? ?? '',
      category: Category.parse(data['category']),
      day: parseDay(data['day'] as String),
      createdAt: (data['createdAt'] as Timestamp?)?.toDate(),
    );
  }
}

class Profile {
  const Profile({required this.uid, required this.email, required this.name, required this.currency});

  final String uid;
  final String email;
  final String name;
  final String currency;
}

class House {
  const House({
    required this.id,
    required this.name,
    required this.currency,
    required this.ownerId,
    required this.inviteCode,
    required this.memberIds,
    required this.people,
    required this.names,
  });

  final String id;
  final String name;
  final String currency;
  final String ownerId;
  final String inviteCode;

  /// Who lives here now.
  final List<String> memberIds;

  /// Everyone who has ever lived here, in the order they arrived. A person's
  /// place in this list never moves, so neither does their colour.
  final List<String> people;
  final Map<String, String> names;

  String nameOf(String uid) => names[uid] ?? 'Former member';
  int colorIndexOf(String uid) => people.indexOf(uid);

  factory House.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data()!;
    return House(
      id: doc.id,
      name: data['name'] as String,
      currency: data['currency'] as String,
      ownerId: data['ownerId'] as String,
      inviteCode: data['inviteCode'] as String,
      memberIds: List<String>.from(data['memberIds'] as List),
      people: List<String>.from(data['people'] as List),
      names: Map<String, String>.from(data['names'] as Map),
    );
  }
}
