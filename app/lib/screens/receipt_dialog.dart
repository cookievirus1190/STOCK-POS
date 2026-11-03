import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:provider/provider.dart';

import '../core/constants/theme.dart';
import '../core/utils/business_date.dart';
import '../core/utils/currency_formatter.dart';
import '../models/models.dart';
import '../services/receipt_export_service.dart';
import '../state/pos_provider.dart';

/// Screen 3: Digital Receipt View & Share Sheet (Image or PDF).
/// Adapted from Tinda POS `receipt_dialog.dart`.
class ReceiptDialog extends StatefulWidget {
  final Sale sale;

  const ReceiptDialog({
    super.key,
    required this.sale,
  });

  @override
  State<ReceiptDialog> createState() => _ReceiptDialogState();
}

class _ReceiptDialogState extends State<ReceiptDialog> {
  final GlobalKey _receiptBoundaryKey = GlobalKey();
  bool _isSharing = false;

  Future<void> _shareAsImage(String shopName) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      final boundary = _receiptBoundaryKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        throw StateError('Receipt view is not ready to capture.');
      }
      final image = await boundary.toImage(pixelRatio: 3.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      if (byteData == null) {
        throw StateError('Could not encode receipt image.');
      }
      await ReceiptExportService.shareReceiptImageBytes(
        pngBytes: byteData.buffer.asUint8List(),
        sale: widget.sale,
        shopName: shopName,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Share image failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  Future<void> _shareAsPdf(String shopName, String footer) async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    try {
      await ReceiptExportService.shareReceiptPdf(
        sale: widget.sale,
        shopName: shopName,
        receiptFooter: footer,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Share PDF failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSharing = false);
    }
  }

  void _showShareFormatSheet(String shopName, String footer) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: PosTheme.panelDark,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(12)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Share Digital Receipt',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: PosTheme.textWhite,
                ),
              ),
              const SizedBox(height: 12),
              ListTile(
                leading: const Icon(Icons.image_outlined, color: PosTheme.borderBlue),
                title: const Text('Share as Image (PNG)'),
                subtitle: const Text(
                  'Best for Messenger, Viber, or WhatsApp chat',
                  style: TextStyle(fontSize: 12, color: PosTheme.textMuted),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _shareAsImage(shopName);
                },
              ),
              ListTile(
                leading: const Icon(Icons.picture_as_pdf_outlined, color: PosTheme.accentAmber),
                title: const Text('Share as PDF Document'),
                subtitle: const Text(
                  'Clean 80mm receipt PDF for email or file archiving',
                  style: TextStyle(fontSize: 12, color: PosTheme.textMuted),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  _shareAsPdf(shopName, footer);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PosProvider>();
    final shopName = provider.shopName;
    final footer = provider.receiptFooter;
    final sale = widget.sale;

    return Dialog(
      backgroundColor: PosTheme.panelDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: PosTheme.borderMid, width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Capturable white-paper-style receipt card for clean image sharing
              RepaintBoundary(
                key: _receiptBoundaryKey,
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFAFAFA),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: Colors.grey.shade400),
                  ),
                  child: DefaultTextStyle(
                    style: const TextStyle(
                      fontFamily: 'Courier',
                      color: Colors.black87,
                      fontSize: 12.5,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          shopName.toUpperCase(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: Colors.black,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Receipt #${sale.receiptNo}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.black87,
                          ),
                        ),
                        Text(
                          BusinessDateUtil.formatDisplayDateTime(sale.createdAt),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.black54,
                          ),
                        ),
                        Text(
                          'Payment: ${PaymentMethodLabel.displayName(sale.paymentMethod)}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.black54,
                          ),
                        ),
                        if (sale.isVoided) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEE2E2),
                              border: Border.all(color: const Color(0xFFDC2626)),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              'VOIDED: ${sale.voidReason ?? ''}',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: Color(0xFFB91C1C),
                                fontWeight: FontWeight.w900,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ],
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Divider(color: Colors.black38, height: 1),
                        ),

                        // Itemized Lines e.g. "Rice 12.500 kg × ₱52.00 = ₱650.00"
                        ...sale.items.map((line) {
                          final qtyStr = MoneyStockFormatter.formatQtyMilli(
                            line.qtyMilli,
                            line.unitType,
                            fixedDecimals: line.unitType == UnitType.kg,
                          );
                          final unitPriceStr =
                              MoneyStockFormatter.formatCents(line.unitPriceCents);
                          final totalStr =
                              MoneyStockFormatter.formatCents(line.lineTotalCents);

                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  line.nameSnapshot,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: Colors.black,
                                    fontSize: 12.5,
                                  ),
                                ),
                                const SizedBox(height: 1),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '$qtyStr × $unitPriceStr',
                                        style: const TextStyle(
                                          fontSize: 11.5,
                                          color: Colors.black87,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      '= $totalStr',
                                      style: const TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w900,
                                        color: Colors.black,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        }),

                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 10),
                          child: Divider(color: Colors.black38, height: 1),
                        ),

                        _receiptTotalRow(
                          'TOTAL',
                          MoneyStockFormatter.formatCents(sale.totalCents),
                          isBold: true,
                        ),
                        const SizedBox(height: 3),
                        _receiptTotalRow(
                          'PAID (${PaymentMethodLabel.displayName(sale.paymentMethod)})',
                          MoneyStockFormatter.formatCents(sale.paidCents),
                        ),
                        const SizedBox(height: 3),
                        _receiptTotalRow(
                          'CHANGE',
                          MoneyStockFormatter.formatCents(sale.changeCents),
                        ),

                        if (footer.trim().isNotEmpty) ...[
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 10),
                            child: Divider(color: Colors.black26, height: 1),
                          ),
                          Text(
                            footer.trim(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.black54,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // Buttons: Share and Done
              Row(
                children: [
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: OutlinedButton.icon(
                        onPressed: _isSharing
                            ? null
                            : () => _showShareFormatSheet(shopName, footer),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PosTheme.borderBlue,
                          side: const BorderSide(
                            color: PosTheme.borderBlue,
                            width: 1.5,
                          ),
                        ),
                        icon: const Icon(Icons.share_outlined, size: 19),
                        label: const Text(
                          'SHARE',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: SizedBox(
                      height: 48,
                      child: ElevatedButton.icon(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.check, size: 19),
                        label: const Text(
                          'DONE',
                          style: TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _receiptTotalRow(
    String label,
    String value, {
    bool isBold = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: isBold ? 14.5 : 12,
            fontWeight: isBold ? FontWeight.w900 : FontWeight.w600,
            color: Colors.black,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: isBold ? 15.5 : 12,
            fontWeight: isBold ? FontWeight.w900 : FontWeight.bold,
            color: Colors.black,
          ),
        ),
      ],
    );
  }
}

