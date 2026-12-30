import 'dart:math';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:housetab/data/app_state.dart';
import 'package:housetab/data/models.dart';
import 'package:housetab/data/money.dart';
import 'package:housetab/data/period.dart';
import 'package:housetab/data/report.dart';
import 'package:housetab/ui/expense_sheet.dart';
import 'package:housetab/ui/spend_chart.dart';

Expense expense(String day, int amount, {String by = 'asha', Category category = Category.groceries}) =>
    Expense(
      id: '$day-$amount-$by',
      userId: by,
      amount: amount,
      title: '',
      category: category,
      day: parseDay(day),
      createdAt: DateTime(2026),
    );

Period period(PeriodKind kind, String day) => Period.containing(kind, parseDay(day));

void main() {
  group('money', () {
    test('groups rupees the Indian way and drops empty decimals', () {
      expect(formatMoney(12500000, 'INR'), '₹1,25,000');
      expect(formatMoney(125050, 'INR'), '₹1,250.50');
      expect(formatMoney(12500000, 'USD'), r'$125,000');
      expect(formatMoney(0, 'INR'), '₹0');
    });

    test('every offered currency formats with a symbol', () {
      for (final code in currencies.keys) {
        expect(currencySymbol(code), isNotEmpty);
        expect(formatMoney(123400, code), contains('1,234'));
      }
    });

    test('shortens for chart axes', () {
      expect(formatCompact(95000, 'INR'), '₹950');
      expect(formatCompact(1200000, 'INR'), '₹12K');
      expect(formatCompact(15000000, 'INR'), '₹1.5L');
      expect(formatCompact(1000000000, 'INR'), '₹1Cr');
      expect(formatCompact(250000000, 'USD'), r'$2.5M');
    });

    test('reads typed amounts exactly', () {
      expect(parseMoney('250'), 25000);
      expect(parseMoney('99.5'), 9950);
      expect(parseMoney('0.07'), 7);
      expect(parseMoney('.5'), 50);
      expect(parseMoney('1.1'), 110);
      for (final bad in ['', '0', '0.00', '.', 'abc', '-5', '1.234', '1,250']) {
        expect(parseMoney(bad), isNull, reason: bad);
      }
    });

    test('typed and saved amounts round-trip', () {
      for (final amount in [7, 50, 9950, 25000, 125055, 99999999999]) {
        expect(parseMoney(moneyToInput(amount)), amount);
      }
    });

    test('picks a currency from the phone region', () {
      expect(currencyForLocale('en_IN'), 'INR');
      expect(currencyForLocale('de_DE'), 'EUR');
      expect(currencyForLocale('en_Latn_GB'), 'GBP');
      expect(currencyForLocale('en'), 'USD');
    });

    test('the amount box ignores grouping commas and extra decimals', () {
      TestWidgetsFlutterBinding.ensureInitialized();
      String type(String before, String after) => AmountFormatter()
          .formatEditUpdate(
            TextEditingValue(text: before),
            TextEditingValue(
              text: after,
              selection: TextSelection.collapsed(offset: after.length),
            ),
          )
          .text;
      expect(type('1', '1,250'), '1250');
      expect(type('9.99', '9.999'), '9.99');
      expect(type('12', '12a'), '12');
    });
  });

  group('periods', () {
    test('weeks run Monday to Sunday, across months and years', () {
      final week = period(PeriodKind.week, '2027-01-02');
      expect(dayKey(week.start), '2026-12-28');
      expect(dayKey(week.end), '2027-01-04');
      expect(week.title, '28 Dec 2026 – 3 Jan 2027');
      expect(week.bucketOf(parseDay('2027-01-03')), 6);
      expect(period(PeriodKind.week, '2026-12-28'), week);
      expect(period(PeriodKind.week, '2026-12-27'), week.previous);
    });

    test('months know their length', () {
      expect(period(PeriodKind.month, '2028-02-10').bucketCount, 29);
      expect(period(PeriodKind.month, '2026-02-10').bucketCount, 28);
      expect(period(PeriodKind.month, '2026-12-31').next.title, 'January 2027');
      expect(period(PeriodKind.month, '2026-01-31').previous.title, 'December 2025');
    });

    test('years have twelve bars', () {
      final year = period(PeriodKind.year, '2026-06-01');
      expect(year.bucketCount, 12);
      expect(year.bucketTitle(year.bucketOf(parseDay('2026-12-31'))), 'December 2026');
      expect(year.contains(parseDay('2027-01-01')), isFalse);
    });

    test('stepping forwards and back never skips or repeats a day', () {
      for (final kind in PeriodKind.values) {
        var p = period(kind, '2024-01-01');
        for (var i = 0; i < 120; i++) {
          expect(p.next.start, p.end);
          expect(p.next.previous, p);
          p = p.next;
        }
      }
    });
  });

  group('reports', () {
    final december = period(PeriodKind.month, '2026-12-01');
    final all = [
      expense('2026-12-01', 1000000, category: Category.rent),
      expense('2026-12-15', 50000, by: 'ravi'),
      expense('2026-12-15', 25000),
      expense('2026-12-31', 5000, by: 'ravi'),
      expense('2026-11-05', 300000),
      expense('2026-11-28', 600000),
      expense('2026-10-31', 777),
      expense('2027-01-01', 777),
    ];

    test('adds up by day, category and person', () {
      final report = Report.from(december, all, now: DateTime(2027, 2));
      expect(report.total, 1080000);
      expect(report.expenses, hasLength(4));
      expect(dayKey(report.expenses.first.day), '2026-12-31');
      expect(report.buckets[14], 75000);
      expect(report.buckets.reduce((a, b) => a + b), report.total);
      expect(report.byCategory.map((e) => (e.key, e.value)), [
        (Category.rent, 1000000),
        (Category.groceries, 80000),
      ]);
      expect(report.byPerson.map((e) => (e.key, e.value)), [('asha', 1025000), ('ravi', 55000)]);
    });

    test('a finished month compares with all of the month before', () {
      final report = Report.from(december, all, now: DateTime(2027, 2));
      expect(report.previousTotal, 900000);
      expect(report.comparison('INR'), '20% more than November');
    });

    test('a month in progress compares with the same point last month', () {
      final report = Report.from(december, all, now: DateTime(2026, 12, 10));
      expect(report.previousTotal, 300000);
      expect(report.comparison('INR'), '₹7,800 more than at this point in November');
    });

    test('week and year comparisons read naturally', () {
      final week = Report.from(period(PeriodKind.week, '2026-12-16'), [
        expense('2026-12-14', 100),
        expense('2026-12-07', 200),
      ], now: DateTime(2026, 12, 16));
      expect(week.comparison('INR'), '50% less than at this point last week');
      final year = Report.from(period(PeriodKind.year, '2026-01-01'), [
        expense('2026-03-01', 100),
        expense('2025-03-01', 100),
      ], now: DateTime(2027, 2));
      expect(year.comparison('INR'), 'About the same as 2025');
    });

    test('nothing before means nothing to compare', () {
      final report = Report.from(period(PeriodKind.year, '2026-01-01'), all, now: DateTime(2026, 12, 29));
      expect(report.comparison('INR'), isNull);
    });

    test('equal shares include people who paid nothing or have moved out', () {
      final report = Report.from(december, [
        expense('2026-12-01', 60000),
        expense('2026-12-02', 30000, by: 'moved-out'),
      ], now: DateTime(2027, 2));
      final (:share, :people) = splitEqually(report, ['asha', 'ravi']);
      expect(share, 30000);
      expect({for (final p in people) p.uid: p.overShare}, {'asha': 30000, 'moved-out': 0, 'ravi': -30000});
    });
  });

  test('chart gridlines are few, whole and clear the tallest bar', () {
    for (final max in [1, 99, 100, 101, 1050, 99999, 420000, 1234567, 100000000, 98765432100]) {
      final scale = AxisScale.forMax(max);
      expect(scale.max, greaterThanOrEqualTo(max), reason: '$max');
      expect(scale.lines.length, inInclusiveRange(1, 4), reason: '$max');
      expect(scale.lines.every((v) => v % 100 == 0), isTrue, reason: '$max');
      expect(scale.lines.last, scale.max, reason: '$max');
    }
  });

  test('invite codes avoid look-alike characters', () {
    for (var i = 0; i < 500; i++) {
      expect(newInviteCode(Random(i)), matches(RegExp(r'^[A-HJKMNP-Z2-9]{6}$')));
    }
  });
}
