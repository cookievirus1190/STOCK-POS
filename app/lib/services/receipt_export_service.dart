import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:share_plus/share_plus.dart';

import '../core/utils/business_date.dart';
import '../core/utils/currency_formatter.dart';
import '../models/models.dart';

/// Generates & shares digital receipts (PDF and PNG image) and CSV exports
/// via the Android system share sheet (no physical printer needed).
class ReceiptExportService {
  /// Builds a clean thermal-style PDF receipt using built-in ASCII-safe fonts
  /// so it works 100% offline with zero network font downloads.
  static Future<Uint8List> generateReceiptPdfBytes({
    required Sale sale,
    required String shopName,
    required String receiptFooter,
  }) async {
    final doc = pw.Document();
    final formattedDate = BusinessDateUtil.formatDisplayDateTime(sale.createdAt);

    doc.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        margin: const pw.EdgeInsets.all(14),
        build: (pw.Context context) {
          return pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.stretch,
            children: [
              pw.Center(
                child: pw.Text(
                  shopName.toUpperCase(),
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(
                    font: pw.Font.courierBold(),
                    fontSize: 13,
                  ),
                ),
              ),
              if (sale.isVoided) ...[
                pw.SizedBox(height: 4),
                pw.Container(
                  padding: const pw.EdgeInsets.symmetric(vertical: 3, horizontal: 6),
                  decoration: pw.BoxDecoration(
                    border: pw.Border.all(width: 1),
                  ),
                  child: pw.Center(
                    child: pw.Text(
                      '*** VOIDED (${sale.voidReason ?? ''}) ***',
                      textAlign: pw.TextAlign.center,
                      style: pw.TextStyle(
                        font: pw.Font.courierBold(),
                        fontSize: 9,
                      ),
                    ),
                  ),
                ),
              ],
              pw.SizedBox(height: 6),
              pw.Divider(thickness: 0.8),
              _pdfMetaRow('Receipt No:', sale.receiptNo),
              _pdfMetaRow('Date:', formattedDate),
              _pdfMetaRow(
                'Payment:',
                PaymentMethodLabel.displayName(sale.paymentMethod),
              ),
              pw.Divider(thickness: 0.8),
              pw.SizedBox(height: 4),
              ...sale.items.map((line) {
                final qtyStr = MoneyStockFormatter.formatQtyMilli(
                  line.qtyMilli,
                  line.unitType,
                  fixedDecimals: line.unitType == UnitType.kg,
                );
                final unitStr = MoneyStockFormatter.formatCentsAscii(
                  line.unitPriceCents,
                );
                final lineTotalStr = MoneyStockFormatter.formatCentsAscii(
                  line.lineTotalCents,
                );
                return pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 5),
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                        line.nameSnapshot,
                        style: pw.TextStyle(
                          font: pw.Font.courierBold(),
                          fontSize: 9.5,
                        ),
                      ),
                      pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            '  $qtyStr x $unitStr',
                            style: pw.TextStyle(
                              font: pw.Font.courier(),
                              fontSize: 8.5,
                            ),
                          ),
                          pw.Text(
                            lineTotalStr,
                            style: pw.TextStyle(
                              font: pw.Font.courierBold(),
                              fontSize: 9,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              }),
              pw.Divider(thickness: 0.8),
              _pdfTotalRow(
                'TOTAL',
                MoneyStockFormatter.formatCentsAscii(sale.totalCents),
                bold: true,
              ),
              _pdfTotalRow(
                'PAID',
                MoneyStockFormatter.formatCentsAscii(sale.paidCents),
              ),
              _pdfTotalRow(
                'CHANGE',
                MoneyStockFormatter.formatCentsAscii(sale.changeCents),
              ),
              if (receiptFooter.trim().isNotEmpty) ...[
                pw.SizedBox(height: 8),
                pw.Divider(thickness: 0.5),
                pw.Center(
                  child: pw.Text(
                    receiptFooter.trim(),
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      font: pw.Font.courier(),
                      fontSize: 8.5,
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );

    return doc.save();
  }

  static pw.Widget _pdfMetaRow(String label, String value) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(
            label,
            style: pw.TextStyle(font: pw.Font.courier(), fontSize: 8.5),
          ),
          pw.Text(
            value,
            style: pw.TextStyle(font: pw.Font.courierBold(), fontSize: 8.5),
          ),
        ],
      ),
    );
  }

  static pw.Widget _pdfTotalRow(
    String label,
    String value, {
    bool bold = false,
  }) {
    final font = bold ? pw.Font.courierBold() : pw.Font.courier();
    final size = bold ? 11.0 : 9.0;
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(vertical: 1.5),
      child: pw.Row(
        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
        children: [
          pw.Text(label, style: pw.TextStyle(font: font, fontSize: size)),
          pw.Text(value, style: pw.TextStyle(font: font, fontSize: size)),
        ],
      ),
    );
  }

  static Future<void> shareReceiptPdf({
    required Sale sale,
    required String shopName,
    required String receiptFooter,
  }) async {
    final bytes = await generateReceiptPdfBytes(
      sale: sale,
      shopName: shopName,
      receiptFooter: receiptFooter,
    );
    final tempDir = await getTemporaryDirectory();
    final file = File(p.join(tempDir.path, 'receipt_${sale.receiptNo}.pdf'));
    await file.writeAsBytes(bytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        subject: '$shopName — Receipt ${sale.receiptNo}',
        text: 'Receipt ${sale.receiptNo} (${MoneyStockFormatter.formatCents(sale.totalCents)})',
      ),
    );
  }

  static Future<void> shareReceiptImageBytes({
    required Uint8List pngBytes,
    required Sale sale,
    required String shopName,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final file = File(p.join(tempDir.path, 'receipt_${sale.receiptNo}.png'));
    await file.writeAsBytes(pngBytes, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/png')],
        subject: '$shopName — Receipt ${sale.receiptNo}',
        text: 'Receipt ${sale.receiptNo} (${MoneyStockFormatter.formatCents(sale.totalCents)})',
      ),
    );
  }

  static Future<void> shareCsvReport({
    required String csvContent,
    required String startDate,
    required String endDate,
    required String shopName,
  }) async {
    final tempDir = await getTemporaryDirectory();
    final fileName = 'sales_report_${startDate}_to_$endDate.csv';
    final file = File(p.join(tempDir.path, fileName));
    await file.writeAsString(csvContent, flush: true);

    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'text/csv')],
        subject: '$shopName — Sales Report ($startDate to $endDate)',
        text: '$shopName Sales Report ($startDate to $endDate)',
      ),
    );
  }
}

