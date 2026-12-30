import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'models.dart';
import 'money.dart';
import 'report.dart';

const _ink = PdfColor.fromInt(0xFF141A2E);
const _muted = PdfColor.fromInt(0xFF5B6378);
const _line = PdfColor.fromInt(0xFFD5D9E4);

/// A printable report: totals, who paid, categories, then every expense.
Future<Uint8List> buildReportPdf({
  required Report report,
  required String currency,
  required Profile me,
  House? house,
}) async {
  // The PDF's built-in fonts have no rupee sign, so bring our own.
  final theme = pw.ThemeData.withFont(
    base: pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Regular.ttf')),
    bold: pw.Font.ttf(await rootBundle.load('assets/fonts/Roboto-Bold.ttf')),
  );
  String money(int amount) => formatMoney(amount, currency);
  final title = house?.name ?? "${me.name}'s spending";
  final document = pw.Document(title: '$title, ${report.period.title}', author: 'HouseTab');

  final sections = <pw.Widget>[
    pw.Text(
      title,
      style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold, color: _ink),
    ),
    pw.Text(report.period.title, style: const pw.TextStyle(fontSize: 13, color: _muted)),
    pw.SizedBox(height: 18),
    pw.Text(
      money(report.total),
      style: pw.TextStyle(fontSize: 30, fontWeight: pw.FontWeight.bold, color: _ink),
    ),
    pw.Text(
      report.comparison(currency) ?? 'Total spent',
      style: const pw.TextStyle(fontSize: 11, color: _muted),
    ),
  ];

  if (house != null) {
    final (:share, :people) = splitEqually(report, house.memberIds);
    sections.addAll([
      _heading('Who paid'),
      _table(
        head: ['Person', 'Paid', if (people.length > 1) 'Against an equal share of ${money(share)}'],
        rows: [
          for (final p in people)
            [
              house.nameOf(p.uid),
              money(p.paid),
              if (people.length > 1)
                p.overShare == 0
                    ? 'Even'
                    : '${money(p.overShare.abs())} ${p.overShare > 0 ? 'over' : 'under'}',
            ],
        ],
        rightAligned: {1, 2},
      ),
    ]);
  }

  sections.addAll([
    _heading('Where it went'),
    _table(
      head: ['Category', 'Amount', 'Share'],
      rows: [
        for (final MapEntry(key: category, value: amount) in report.byCategory)
          [category.label, money(amount), '${(amount * 100 / report.total).round()}%'],
      ],
      rightAligned: {1, 2},
    ),
    _heading('All expenses'),
    _table(
      head: ['Date', 'What', 'Category', if (house != null) 'Paid by', 'Amount'],
      rows: [
        for (final e in report.expenses.reversed)
          [
            DateFormat('d MMM y').format(e.day),
            e.label,
            e.category.label,
            if (house != null) house.nameOf(e.userId),
            money(e.amount),
          ],
      ],
      rightAligned: {if (house != null) 4 else 3},
      widths: {0: const pw.FixedColumnWidth(72), 1: const pw.FlexColumnWidth(3)},
    ),
  ]);

  document.addPage(
    pw.MultiPage(
      theme: theme,
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(44),
      footer: (context) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text(
          'Page ${context.pageNumber} of ${context.pagesCount}',
          style: const pw.TextStyle(fontSize: 9, color: _muted),
        ),
      ),
      build: (_) => sections,
    ),
  );
  return document.save();
}

pw.Widget _heading(String text) => pw.Padding(
  padding: const pw.EdgeInsets.only(top: 24, bottom: 6),
  child: pw.Text(
    text,
    style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold, color: _ink),
  ),
);

pw.Widget _table({
  required List<String> head,
  required List<List<String>> rows,
  required Set<int> rightAligned,
  Map<int, pw.TableColumnWidth>? widths,
}) => pw.TableHelper.fromTextArray(
  headers: head,
  data: rows,
  columnWidths: widths,
  border: const pw.TableBorder(horizontalInside: pw.BorderSide(color: _line, width: 0.5)),
  headerStyle: pw.TextStyle(fontSize: 9.5, fontWeight: pw.FontWeight.bold, color: _muted),
  cellStyle: const pw.TextStyle(fontSize: 10.5, color: _ink),
  cellPadding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 4),
  headerAlignments: {for (var i = 0; i < head.length; i++) i: _align(rightAligned.contains(i))},
  cellAlignments: {for (var i = 0; i < head.length; i++) i: _align(rightAligned.contains(i))},
);

pw.Alignment _align(bool right) => right ? pw.Alignment.centerRight : pw.Alignment.centerLeft;
