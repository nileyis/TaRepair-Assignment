import 'dart:convert';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../models/report.dart';
import 'admin_decision_rules.dart';

class AdminSummaryExport {
  const AdminSummaryExport._();

  static Future<void> share({
    required Map<String, int> counts,
    required DateTime fetchedAt,
    required bool pdf,
  }) async {
    final date = dateOnly(fetchedAt.toUtc().add(const Duration(hours: 8)));
    final name = 'tarepair-summary-$date.${pdf ? 'pdf' : 'csv'}';
    final total = counts.values.fold<int>(0, (sum, n) => sum + n);
    if (!pdf) {
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              utf8.encode(aggregateCsv(counts)),
              mimeType: 'text/csv',
            ),
          ],
          fileNameOverrides: [name],
          subject: 'TARepair maintenance summary',
        ),
      );
      return;
    }
    final document = pw.Document();
    document.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(40),
        build: (_) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              'TARepair',
              style: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 25,
                color: PdfColors.blue900,
              ),
            ),
            pw.SizedBox(height: 6),
            pw.Text(
              'Maintenance category summary',
              style: const pw.TextStyle(fontSize: 18),
            ),
            pw.SizedBox(height: 12),
            pw.Text('Snapshot date (MYT): $date'),
            pw.Text(
              'Scope: up to 600 newest reports in the selected 90-day sample.',
            ),
            pw.SizedBox(height: 20),
            pw.Text(
              'Total reports: $total',
              style: const pw.TextStyle(fontSize: 16),
            ),
            pw.SizedBox(height: 12),
            for (final entry in counts.entries)
              pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                  vertical: 10,
                  horizontal: 8,
                ),
                decoration: const pw.BoxDecoration(
                  border: pw.Border(
                    bottom: pw.BorderSide(color: PdfColors.grey300),
                  ),
                ),
                child: pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [pw.Text(entry.key), pw.Text('${entry.value}')],
                ),
              ),
            pw.SizedBox(height: 24),
            pw.Text(
              'Aggregate counts only. No reporter identities, photographs, descriptions or exact coordinates.',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
            ),
          ],
        ),
      ),
    );
    await SharePlus.instance.share(
      ShareParams(
        files: [
          XFile.fromData(await document.save(), mimeType: 'application/pdf'),
        ],
        fileNameOverrides: [name],
        subject: 'TARepair maintenance summary',
      ),
    );
  }
}
