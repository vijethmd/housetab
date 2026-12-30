import 'dart:math' as math;

import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

import '../data/money.dart';
import '../data/period.dart';
import '../data/report.dart';
import 'theme.dart';

/// Spending over a period, one bar per day or month. Tap or drag across it to
/// read a single bar; the figure above the chart shows its value.
class SpendChart extends StatefulWidget {
  const SpendChart({
    super.key,
    required this.report,
    required this.currency,
    required this.selected,
    required this.onSelect,
  });

  final Report report;
  final String currency;
  final int? selected;
  final ValueChanged<int?> onSelect;

  @override
  State<SpendChart> createState() => _SpendChartState();
}

class _SpendChartState extends State<SpendChart> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 280));
  late final _grow = CurvedAnimation(parent: _controller, curve: easeOut);
  List<double> _from = const [];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_from.isEmpty) {
      _from = List.filled(widget.report.buckets.length, 0);
      MediaQuery.disableAnimationsOf(context) ? _controller.value = 1 : _controller.forward();
    }
  }

  @override
  void didUpdateWidget(SpendChart old) {
    super.didUpdateWidget(old);
    final now = widget.report.buckets;
    final before = old.report.buckets;
    if (listEquals(now, before) && old.report.period == widget.report.period) return;
    // Same period: bars move to their new height. New period: they grow afresh.
    _from = old.report.period == widget.report.period
        ? [for (final v in before) v.toDouble()]
        : List.filled(now.length, 0);
    MediaQuery.disableAnimationsOf(context) ? _controller.value = 1 : _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _grow.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _select(int? index) {
    if (index == widget.selected) return;
    HapticFeedback.selectionClick();
    widget.onSelect(index);
  }

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final report = widget.report;
    final period = report.period;
    final count = report.buckets.length;
    final scaler = MediaQuery.textScalerOf(context);
    final label = context.text.bodySmall!.copyWith(fontSize: 11, height: 1.2, color: c.muted);
    final scale = AxisScale.forMax(report.buckets.fold(0, math.max));

    TextPainter paintText(String text, {TextStyle? style}) => TextPainter(
      text: TextSpan(text: text, style: style ?? label),
      textDirection: Directionality.of(context),
      textScaler: scaler,
      maxLines: 1,
    )..layout();

    final ticks = [for (final value in scale.lines) paintText(formatCompact(value, widget.currency))];
    final gutter = ticks.fold(0.0, (w, t) => math.max(w, t.width)) + 8;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final slot = (width - gutter) / count;
        int indexAt(Offset position) => ((position.dx - gutter) / slot).floor().clamp(0, count - 1);
        final current = widget.selected;

        String describe(int i) =>
            '${period.bucketTitle(i)}, ${formatMoney(report.buckets[i], widget.currency)}';
        final after = math.min((current ?? -1) + 1, count - 1);
        final before = math.max((current ?? count) - 1, 0);

        return Semantics(
          label: 'Spending chart for ${period.title}',
          value: current == null ? 'No bar chosen' : describe(current),
          increasedValue: describe(after),
          decreasedValue: describe(before),
          onIncrease: () => _select(after),
          onDecrease: () => _select(before),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) {
              final index = indexAt(d.localPosition);
              _select(index == widget.selected ? null : index);
            },
            onHorizontalDragUpdate: (d) => _select(indexAt(d.localPosition)),
            child: AnimatedBuilder(
              animation: _grow,
              builder: (context, _) => CustomPaint(
                size: Size(width, 184),
                painter: _ChartPainter(
                  values: [
                    for (var i = 0; i < count; i++) _from[i] + (report.buckets[i] - _from[i]) * _grow.value,
                  ],
                  max: scale.max,
                  lines: scale.lines,
                  ticks: ticks,
                  gutter: gutter,
                  axis: _axisLabels(
                    period,
                    slot,
                    paintText,
                    label.copyWith(color: c.ink, fontWeight: FontWeight.w700),
                  ),
                  selected: widget.selected,
                  colors: c,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Labels under the bars. Months show only every seventh day, and names
  /// shorten to one letter when they wouldn't fit. Today's is bold.
  Map<int, TextPainter> _axisLabels(
    Period period,
    double slot,
    TextPainter Function(String, {TextStyle? style}) paintText,
    TextStyle todayStyle,
  ) {
    final now = DateTime.now();
    final today = period.contains(now) ? period.bucketOf(now) : -1;
    if (period.kind == PeriodKind.month) {
      return {
        for (var i = 0; i < period.bucketCount; i += 7)
          i: paintText('${i + 1}', style: i == today ? todayStyle : null),
      };
    }
    final format = DateFormat(period.kind == PeriodKind.year ? 'MMM' : 'EEE');
    final names = [for (var i = 0; i < period.bucketCount; i++) format.format(period.bucketStart(i))];
    final fits = names.every((name) => paintText(name, style: todayStyle).width <= slot - 2);
    return {
      for (final (i, name) in names.indexed)
        i: paintText(fits ? name : name.substring(0, 1), style: i == today ? todayStyle : null),
    };
  }
}

/// Round-number gridlines that just clear the tallest bar.
class AxisScale {
  const AxisScale(this.max, this.lines);

  final double max;

  /// Values to label, in hundredths, lowest first and without zero.
  final List<int> lines;

  factory AxisScale.forMax(int hundredths) {
    if (hundredths <= 0) return const AxisScale(1, []);
    final value = hundredths / 100;
    // Never less than one unit apart, so labels stay whole numbers.
    final rough = math.max(value / 4, 1.0);
    final power = math.pow(10, (math.log(rough) / math.ln10 + 1e-9).floor()).toDouble();
    final step = [1, 2, 5, 10].map((m) => m * power).firstWhere((s) => s >= rough - 1e-9);
    final count = math.max((value / step - 1e-9).ceil(), 1);
    return AxisScale(step * count * 100, [for (var i = 1; i <= count; i++) (step * i * 100).round()]);
  }
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.values,
    required this.max,
    required this.lines,
    required this.ticks,
    required this.gutter,
    required this.axis,
    required this.selected,
    required this.colors,
  });

  final List<double> values;
  final double max;
  final List<int> lines;
  final List<TextPainter> ticks;
  final double gutter;
  final Map<int, TextPainter> axis;
  final int? selected;
  final Palette colors;

  @override
  void paint(Canvas canvas, Size size) {
    final axisHeight = axis.values.fold(0.0, (h, t) => math.max(h, t.height)) + 8;
    final top = ticks.isEmpty ? 0.0 : ticks.first.height / 2;
    final bottom = size.height - axisHeight;
    final height = bottom - top;
    final line = Paint()
      ..color = colors.line
      ..strokeWidth = 1;

    for (final (i, value) in lines.indexed) {
      final y = bottom - height * value / max;
      canvas.drawLine(Offset(gutter, y), Offset(size.width, y), line);
      ticks[i].paint(canvas, Offset(gutter - 8 - ticks[i].width, y - ticks[i].height / 2));
    }

    final slot = (size.width - gutter) / values.length;
    // Always at least two pixels of air between bars, and never chunky.
    final barWidth = math.min(24.0, math.min(slot - 2, math.max(slot * 0.62, 4.0)));
    final bar = Paint();
    for (final (i, value) in values.indexed) {
      final center = gutter + slot * (i + 0.5);
      if (value > 0) {
        bar.color = selected == null || selected == i ? colors.accent : colors.barDim;
        final barHeight = math.max(height * value / max, 2.0);
        final radius = Radius.circular(math.min(4, barWidth / 2));
        canvas.drawRRect(
          RRect.fromRectAndCorners(
            Rect.fromLTWH(center - barWidth / 2, bottom - barHeight, barWidth, barHeight),
            topLeft: radius,
            topRight: radius,
          ),
          bar,
        );
      }
      if (axis[i] case final text?) {
        final x = (center - text.width / 2).clamp(gutter, size.width - text.width);
        text.paint(canvas, Offset(x, bottom + 8));
      }
    }
    canvas.drawLine(
      Offset(gutter, bottom),
      Offset(size.width, bottom),
      Paint()
        ..color = colors.muted.withValues(alpha: 0.5)
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(_ChartPainter old) => true;
}
