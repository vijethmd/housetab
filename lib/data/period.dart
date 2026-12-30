import 'package:intl/intl.dart';

import 'models.dart';

enum PeriodKind {
  week('Week'),
  month('Month'),
  year('Year');

  const PeriodKind(this.label);
  final String label;
}

/// A week (Monday to Sunday), calendar month or calendar year.
class Period {
  const Period._(this.kind, this.start, this.end);

  final PeriodKind kind;
  final DateTime start;

  /// The first day after the period.
  final DateTime end;

  factory Period.containing(PeriodKind kind, DateTime day) {
    switch (kind) {
      case PeriodKind.week:
        final monday = DateTime(day.year, day.month, day.day - (day.weekday - 1));
        return Period._(kind, monday, DateTime(monday.year, monday.month, monday.day + 7));
      case PeriodKind.month:
        return Period._(kind, DateTime(day.year, day.month), DateTime(day.year, day.month + 1));
      case PeriodKind.year:
        return Period._(kind, DateTime(day.year), DateTime(day.year + 1));
    }
  }

  Period get previous => Period.containing(kind, DateTime(start.year, start.month, start.day - 1));
  Period get next => Period.containing(kind, end);

  bool contains(DateTime day) => !day.isBefore(start) && day.isBefore(end);

  /// One bar per day for weeks and months, one per month for years.
  int get bucketCount => switch (kind) {
    PeriodKind.week => 7,
    PeriodKind.month => DateTime(start.year, start.month + 1, 0).day,
    PeriodKind.year => 12,
  };

  int bucketOf(DateTime day) => switch (kind) {
    PeriodKind.week => day.weekday - 1,
    PeriodKind.month => day.day - 1,
    PeriodKind.year => day.month - 1,
  };

  DateTime bucketStart(int index) => switch (kind) {
    PeriodKind.year => DateTime(start.year, index + 1),
    _ => DateTime(start.year, start.month, start.day + index),
  };

  /// For example "28 Dec 2026 – 3 Jan 2027", "December 2026", "2026".
  String get title {
    switch (kind) {
      case PeriodKind.week:
        final last = DateTime(end.year, end.month, end.day - 1);
        final from = start.year != last.year
            ? DateFormat('d MMM y')
            : start.month != last.month
            ? DateFormat('d MMM')
            : DateFormat('d');
        return '${from.format(start)} – ${DateFormat('d MMM y').format(last)}';
      case PeriodKind.month:
        return DateFormat('MMMM y').format(start);
      case PeriodKind.year:
        return DateFormat('y').format(start);
    }
  }

  String bucketTitle(int index) =>
      DateFormat(kind == PeriodKind.year ? 'MMMM y' : 'EEE d MMM').format(bucketStart(index));

  @override
  bool operator ==(Object other) => other is Period && other.kind == kind && other.start == start;

  @override
  int get hashCode => Object.hash(kind, start);

  @override
  String toString() => '$kind ${dayKey(start)}';
}
