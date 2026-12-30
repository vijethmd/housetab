import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../data/money.dart';
import '../data/period.dart';
import '../data/report.dart';
import 'expense_sheet.dart';
import 'house_art.dart';
import 'theme.dart';
import 'widgets.dart';

/// One month of spending: the house's or just your own.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.onSetUpHouse});

  final VoidCallback onSetUpHouse;

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _forHouse = true;
  Period _month = Period.containing(PeriodKind.month, DateTime.now());

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final forHouse = _forHouse && app.house != null;
    return ReportLoader(
      period: _month,
      forHouse: forHouse,
      builder: (context, loaded) => ListView(
        padding: EdgeInsets.zero,
        children: [
          _Header(
            report: loaded.report,
            month: _month,
            forHouse: forHouse,
            onScope: (value) => setState(() => _forHouse = value),
            onMonth: (value) => setState(() => _month = value),
          ),
          PageWidth(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (app.house == null) _HousePrompt(onTap: widget.onSetUpHouse),
                  ReportBody(
                    loaded: loaded,
                    builder: (report) => report.expenses.isEmpty
                        ? Notice(
                            icon: Icons.receipt_long_outlined,
                            title: 'Nothing in ${DateFormat('MMMM').format(report.period.start)} yet',
                            body: 'Tap the + button to add an expense.',
                          )
                        : Column(children: _days(report, forHouse)),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _days(Report report, bool forHouse) {
    final days = <DateTime, List<Expense>>{};
    for (final e in report.expenses) {
      days.putIfAbsent(e.day, () => []).add(e);
    }
    return [
      for (final MapEntry(key: day, value: expenses) in days.entries)
        _Day(day: day, expenses: expenses, forHouse: forHouse),
    ];
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.report,
    required this.month,
    required this.forHouse,
    required this.onScope,
    required this.onMonth,
  });

  final Report? report;
  final Period month;
  final bool forHouse;
  final ValueChanged<bool> onScope;
  final ValueChanged<Period> onMonth;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final house = app.house;
    final thisYear = month.start.year == DateTime.now().year;
    final money = app.currency;

    String detail() {
      final r = report;
      if (r == null) return '';
      if (forHouse) {
        final mine = sumOf(r.expenses.where((e) => e.userId == app.uid));
        return mine == 0 ? 'None of it paid by you' : '${formatMoney(mine, money)} paid by you';
      }
      if (house == null) return 'Only you can see this';
      final shared = sumOf(r.expenses.where((e) => e.houseId == house.id));
      return shared == 0 ? 'None of it for the house' : '${formatMoney(shared, money)} of it for the house';
    }

    return NightSky(
      houseOnRight: true,
      child: SafeArea(
        bottom: false,
        child: PageWidth(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    if (house != null)
                      SizedBox(
                        width: 146,
                        child: Segmented(
                          options: const {true: 'House', false: 'Mine'},
                          selected: forHouse,
                          onChanged: onScope,
                          onNight: true,
                        ),
                      ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 190),
                          child: PeriodStepper(
                            period: month,
                            label: DateFormat(thisYear ? 'MMMM' : 'MMM y').format(month.start),
                            onChanged: onMonth,
                            onNight: true,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(bottom: 26),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              forHouse ? '${house!.name} spent' : 'You spent',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: context.text.bodyMedium?.copyWith(color: Palette.nightMuted),
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                report == null ? ' ' : formatMoney(report!.total, money),
                                style: context.text.displaySmall?.copyWith(color: Palette.nightText),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              detail(),
                              style: context.text.bodyMedium?.copyWith(color: Palette.nightMuted),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    HouseArt(
                      lit: [
                        for (final id in house?.memberIds ?? <String>[])
                          context.colors.person(house!.colorIndexOf(id)),
                      ],
                      width: 124,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _HousePrompt extends StatelessWidget {
  const _HousePrompt({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Live with other people?', style: context.text.titleMedium),
          const SizedBox(height: 4),
          Text(
            'Create a house or join one with an invite code, and everyone sees what the home costs.',
            style: context.text.bodyMedium?.copyWith(color: context.colors.muted),
          ),
          const SizedBox(height: 16),
          PressScale(
            child: FilledButton(onPressed: onTap, child: const Text('Set up your house')),
          ),
        ],
      ),
    ),
  );
}

class _Day extends StatelessWidget {
  const _Day({required this.day, required this.expenses, required this.forHouse});

  final DateTime day;
  final List<Expense> expenses;
  final bool forHouse;

  @override
  Widget build(BuildContext context) {
    final style = context.text.bodySmall?.copyWith(color: context.colors.muted, fontWeight: FontWeight.w600);
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Row(
              children: [
                Expanded(child: Text(describeDay(day), style: style)),
                Amount(sumOf(expenses), style: style),
              ],
            ),
          ),
          Panel(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, e) in expenses.indexed) ...[
                  if (i > 0) const Divider(indent: 70),
                  _ExpenseRow(expense: e, forHouse: forHouse),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpenseRow extends StatelessWidget {
  const _ExpenseRow({required this.expense, required this.forHouse});

  final Expense expense;
  final bool forHouse;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = context.colors;
    final house = app.house;
    final mine = expense.userId == app.uid;
    final payer = house?.nameOf(expense.userId) ?? '';
    final shared = expense.houseId != null;
    final small = context.text.bodySmall?.copyWith(color: c.muted);

    return InkWell(
      onTap: () => mine
          ? showExpenseSheet(context, expense: expense)
          : showMessage('Only $payer can change this expense.'),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(color: c.tint, borderRadius: BorderRadius.circular(13)),
              child: Icon(expense.category.icon, size: 21, color: c.accent),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    expense.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodyLarge,
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      if (forHouse) ...[
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: c.person(house!.colorIndexOf(expense.userId)),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                      ] else if (shared) ...[
                        Icon(Icons.cottage_outlined, size: 14, color: c.muted),
                        const SizedBox(width: 4),
                      ],
                      Flexible(
                        child: Text(
                          forHouse
                              ? (mine ? 'You' : payer)
                              : app.isFromPastHouse(expense)
                              ? 'Added to a past house'
                              : shared
                              ? 'Added to ${house!.name}'
                              : 'Only you',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: small,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Amount(expense.amount),
          ],
        ),
      ),
    );
  }
}

String describeDay(DateTime day) {
  final today = dateOnly(DateTime.now());
  final daysAgo = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  if (daysAgo == 0) return 'Today';
  if (daysAgo == 1) return 'Yesterday';
  return DateFormat(day.year == today.year ? 'EEE d MMM' : 'EEE d MMM y').format(day);
}
