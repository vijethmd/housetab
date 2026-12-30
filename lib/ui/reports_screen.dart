import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../data/app_state.dart';
import '../data/models.dart';
import '../data/money.dart';
import '../data/period.dart';
import '../data/report.dart';
import '../data/report_pdf.dart';
import 'house_screen.dart' show shareOrigin;
import 'spend_chart.dart';
import 'theme.dart';
import 'widgets.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  bool _forHouse = true;
  Period _period = Period.containing(PeriodKind.month, DateTime.now());

  /// Switching from a past year to months lands on that year's last month, not
  /// on today, so you stay around the time you were looking at.
  void _setKind(PeriodKind kind) => setState(() {
    final now = DateTime.now();
    final lastDay = DateTime(_period.end.year, _period.end.month, _period.end.day - 1);
    _period = Period.containing(kind, _period.contains(now) ? now : lastDay);
  });

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final house = app.house;
    final forHouse = _forHouse && house != null;
    return SafeArea(
      bottom: false,
      child: PageWidth(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: [
            SizedBox(
              height: 44,
              child: Row(
                children: [
                  const SizedBox(width: 4),
                  Expanded(child: Text('Reports', style: context.text.headlineSmall)),
                  if (house != null)
                    SizedBox(
                      width: 146,
                      child: Segmented(
                        options: const {true: 'House', false: 'Mine'},
                        selected: forHouse,
                        onChanged: (value) => setState(() => _forHouse = value),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Segmented(
              options: {for (final kind in PeriodKind.values) kind: kind.label},
              selected: _period.kind,
              onChanged: _setKind,
            ),
            const SizedBox(height: 4),
            PeriodStepper(
              period: _period,
              label: _period.title,
              onChanged: (value) => setState(() => _period = value),
            ),
            const SizedBox(height: 4),
            ReportLoader(
              period: _period,
              forHouse: forHouse,
              builder: (context, loaded) => ReportBody(
                loaded: loaded,
                builder: (report) => _ReportView(report: report, house: forHouse ? house : null),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportView extends StatelessWidget {
  const _ReportView({required this.report, required this.house});

  final Report report;

  /// Null for a personal report.
  final House? house;

  @override
  Widget build(BuildContext context) {
    if (report.expenses.isEmpty) {
      return Panel(
        padding: EdgeInsets.zero,
        child: Notice(
          icon: Icons.bar_chart_outlined,
          title: 'No spending in ${report.period.title}',
          body: 'Expenses you add show up here right away.',
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Total(key: ValueKey((report.period, house?.id)), report: report, house: house),
        if (house case final house?) ...[const SizedBox(height: 12), _WhoPaid(report: report, house: house)],
        const SizedBox(height: 12),
        _Categories(report: report),
        const SizedBox(height: 16),
        _SharePdf(report: report, house: house),
      ],
    );
  }
}

class _Total extends StatefulWidget {
  const _Total({super.key, required this.report, required this.house});

  final Report report;
  final House? house;

  @override
  State<_Total> createState() => _TotalState();
}

class _TotalState extends State<_Total> {
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final report = widget.report;
    final currency = AppScope.of(context).currency;
    final muted = context.text.bodyMedium?.copyWith(color: c.muted);
    final selected = _selected;
    final count = report.expenses.length;
    final comparison = report.comparison(currency);
    final change = report.changePercent ?? 0;

    final String title;
    final int amount;
    final Widget detail;
    if (selected != null) {
      final n = report.expenses.where((e) => report.period.bucketOf(e.day) == selected).length;
      title = report.period.bucketTitle(selected);
      amount = report.buckets[selected];
      detail = Text(n == 1 ? '1 expense' : '$n expenses', style: muted);
    } else {
      title = widget.house == null ? 'You spent' : '${widget.house!.name} spent';
      amount = report.total;
      detail = comparison == null
          ? Text(count == 1 ? '1 expense' : '$count expenses', style: muted)
          : Row(
              children: [
                if (change != 0) ...[
                  Icon(change > 0 ? Icons.arrow_upward : Icons.arrow_downward, size: 16, color: c.muted),
                  const SizedBox(width: 4),
                ],
                Expanded(child: Text(comparison, style: muted)),
              ],
            );
    }

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              formatMoney(amount, currency),
              key: const Key('reportTotal'),
              style: context.text.displaySmall?.copyWith(fontSize: 38),
            ),
          ),
          const SizedBox(height: 2),
          detail,
          const SizedBox(height: 20),
          SpendChart(
            report: report,
            currency: currency,
            selected: selected,
            onSelect: (index) => setState(() => _selected = index),
          ),
        ],
      ),
    );
  }
}

class _WhoPaid extends StatelessWidget {
  const _WhoPaid({required this.report, required this.house});

  final Report report;
  final House house;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final c = context.colors;
    final small = context.text.bodySmall?.copyWith(color: c.muted);
    final (:share, :people) = splitEqually(report, house.memberIds);
    // Always the same left-to-right order, so colours don't trade places.
    final inHouseOrder = people.where((p) => p.paid > 0).toList()
      ..sort((a, b) => house.colorIndexOf(a.uid).compareTo(house.colorIndexOf(b.uid)));

    String versusShare(PersonShare p) {
      if (p.overShare.abs() < 100) return 'Even with an equal share';
      final amount = formatRounded(p.overShare.abs(), app.currency);
      return p.overShare > 0 ? '$amount over an equal share' : '$amount under an equal share';
    }

    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Who paid', style: context.text.titleMedium),
          if (people.length > 1) ...[
            const SizedBox(height: 2),
            Text(
              'Split equally, that is about ${formatRounded(share, app.currency)} each',
              style: context.text.bodyMedium?.copyWith(color: c.muted),
            ),
          ],
          const SizedBox(height: 16),
          ExcludeSemantics(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 8,
                child: Row(
                  children: [
                    for (final (i, p) in inHouseOrder.indexed) ...[
                      if (i > 0) const SizedBox(width: 2),
                      Expanded(
                        // Flex must fit a small whole number, so use thousandths.
                        flex: (p.paid * 1000 / report.total).round().clamp(1, 1000),
                        child: ColoredBox(
                          color: c.person(house.colorIndexOf(p.uid)),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          for (final p in people)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Avatar(name: house.nameOf(p.uid), color: c.person(house.colorIndexOf(p.uid)), size: 36),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          p.uid == app.uid ? '${house.nameOf(p.uid)} (you)' : house.nameOf(p.uid),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.bodyLarge,
                        ),
                        if (people.length > 1) Text(versusShare(p), style: small),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Amount(p.paid),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Categories extends StatelessWidget {
  const _Categories({required this.report});

  final Report report;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    final largest = report.byCategory.first.value;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Where it went', style: context.text.titleMedium),
          const SizedBox(height: 8),
          for (final MapEntry(key: category, value: amount) in report.byCategory)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Icon(category.icon, size: 22, color: c.muted),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(child: Text(category.label, style: context.text.bodyLarge)),
                            Amount(amount),
                          ],
                        ),
                        const SizedBox(height: 6),
                        FractionallySizedBox(
                          widthFactor: (amount / largest).clamp(0.01, 1),
                          child: Container(
                            height: 6,
                            decoration: BoxDecoration(
                              color: c.accent,
                              borderRadius: const BorderRadius.horizontal(right: Radius.circular(3)),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _SharePdf extends StatefulWidget {
  const _SharePdf({required this.report, required this.house});

  final Report report;
  final House? house;

  @override
  State<_SharePdf> createState() => _SharePdfState();
}

class _SharePdfState extends State<_SharePdf> {
  bool _busy = false;

  Future<void> _share() async {
    final app = AppScope.of(context);
    final origin = shareOrigin(context);
    setState(() => _busy = true);
    try {
      final pdf = await buildReportPdf(
        report: widget.report,
        currency: app.currency,
        me: app.profile!,
        house: widget.house,
      );
      final name = '${widget.house?.name ?? 'My spending'} ${widget.report.period.title}.pdf';
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(pdf, mimeType: 'application/pdf', name: name)],
          fileNameOverrides: [name],
          sharePositionOrigin: origin,
        ),
      );
    } catch (_) {
      showMessage("Couldn't make the PDF. Please try again.");
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => PressScale(
    child: OutlinedButton.icon(
      onPressed: _busy ? null : _share,
      icon: const Icon(Icons.picture_as_pdf_outlined, size: 20),
      label: const Text('Share as PDF'),
    ),
  );
}
