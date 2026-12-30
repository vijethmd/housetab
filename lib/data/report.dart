import 'models.dart';
import 'money.dart';
import 'period.dart';

/// The figures behind a report screen and its PDF.
class Report {
  Report._({
    required this.period,
    required this.expenses,
    required this.total,
    required this.previousTotal,
    required this.inProgress,
    required this.buckets,
    required this.byCategory,
    required this.byPerson,
  });

  final Period period;

  /// Newest first.
  final List<Expense> expenses;
  final int total;

  /// The period before. While this one is still running, only the part of the
  /// last one up to the same day, so half a month isn't compared with a whole.
  final int previousTotal;
  final bool inProgress;

  /// Spending per bar of the chart, in order.
  final List<int> buckets;

  /// Largest first.
  final List<MapEntry<Category, int>> byCategory;
  final List<MapEntry<String, int>> byPerson;

  /// [all] should cover both the period and the one before it.
  factory Report.from(Period period, Iterable<Expense> all, {DateTime? now}) {
    final today = dateOnly(now ?? DateTime.now());
    final previous = period.previous;
    final inProgress = period.contains(today);
    final daysIn = _daysBetween(period.start, today) + 1;
    bool comparable(Expense e) =>
        previous.contains(e.day) && (!inProgress || _daysBetween(previous.start, e.day) < daysIn);
    final current = all.where((e) => period.contains(e.day)).toList()..sort(newestFirst);
    final buckets = List.filled(period.bucketCount, 0);
    final categories = <Category, int>{};
    final people = <String, int>{};
    for (final e in current) {
      buckets[period.bucketOf(e.day)] += e.amount;
      categories[e.category] = (categories[e.category] ?? 0) + e.amount;
      people[e.userId] = (people[e.userId] ?? 0) + e.amount;
    }
    return Report._(
      period: period,
      expenses: current,
      total: sumOf(current),
      previousTotal: sumOf(all.where(comparable)),
      inProgress: inProgress,
      buckets: buckets,
      byCategory: _largestFirst(categories),
      byPerson: _largestFirst(people),
    );
  }

  /// Change from the previous period in percent, or null with nothing to compare.
  int? get changePercent =>
      previousTotal == 0 ? null : ((total - previousTotal) * 100 / previousTotal).round();

  /// For example "12% more than at this point in November", or null. A jump
  /// too big for a percentage to mean much gives the amount instead.
  String? comparison(String currency) {
    final change = changePercent;
    if (change == null) return null;
    final before = period.previous.title.split(' ').first;
    final than = switch ((period.kind, inProgress)) {
      (PeriodKind.week, true) => 'at this point last week',
      (PeriodKind.week, false) => 'the week before',
      (_, true) => 'at this point in $before',
      (_, false) => before,
    };
    if (change == 0) return 'About the same as $than';
    final size = change > 200 ? formatRounded(total - previousTotal, currency) : '${change.abs()}%';
    return '$size ${change > 0 ? 'more' : 'less'} than $than';
  }

  static List<MapEntry<K, int>> _largestFirst<K>(Map<K, int> totals) =>
      totals.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
}

int sumOf(Iterable<Expense> expenses) => expenses.fold(0, (sum, e) => sum + e.amount);

int newestFirst(Expense a, Expense b) {
  final byDay = b.day.compareTo(a.day);
  if (byDay != 0) return byDay;
  // An expense that is still saving has no time yet; it is the newest.
  final far = DateTime(9999);
  return (b.createdAt ?? far).compareTo(a.createdAt ?? far);
}

// In UTC, because a local day can be 23 or 25 hours when the clocks change.
int _daysBetween(DateTime a, DateTime b) =>
    DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;

/// What one person paid towards the house in a period.
class PersonShare {
  const PersonShare({required this.uid, required this.paid, required this.overShare});

  final String uid;
  final int paid;

  /// Above (+) or below (-) an equal share.
  final int overShare;
}

/// Splits a house report equally between everyone who lives there now, plus
/// anyone who has left but paid something in that period. Largest first.
({int share, List<PersonShare> people}) splitEqually(Report report, List<String> members) {
  final paid = {for (final uid in members) uid: 0, ...Map.fromEntries(report.byPerson)};
  if (paid.isEmpty) return (share: 0, people: []);
  final share = (report.total / paid.length).round();
  final people = [
    for (final MapEntry(key: uid, value: amount) in paid.entries)
      PersonShare(uid: uid, paid: amount, overShare: amount - share),
  ]..sort((a, b) => b.paid.compareTo(a.paid));
  return (share: share, people: people);
}
