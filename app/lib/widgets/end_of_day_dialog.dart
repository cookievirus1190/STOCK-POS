import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/theme.dart';
import '../core/utils/business_date.dart';
import '../core/utils/currency_formatter.dart';
import '../models/models.dart';
import '../state/pos_provider.dart';
import 'pin_pad.dart';

/// End-of-Day (EOD) Sales Summary, Cloud Push & Day Lock Dialog.
///
/// When confirmed:
/// 1. Atomically locks the business day in `day_closures` (no further sales or
///    voids allowed for that date unless reopened).
/// 2. Saves an updated daily local `.db` backup on the tablet.
/// 3. Immediately pushes all pending sales, stock movements, item snapshots,
///    and the locked EOD summary to Supabase.
class EndOfDayDialog extends StatefulWidget {
  final String businessDate;
  final SalesReportSummary summary;
  final DayClosure? existingClosure;

  const EndOfDayDialog({
    super.key,
    required this.businessDate,
    required this.summary,
    this.existingClosure,
  });

  static Future<bool> show(
    BuildContext context, {
    String? businessDate,
  }) async {
    final targetDate = businessDate ?? BusinessDateUtil.todayManila();
    final provider = context.read<PosProvider>();
    final summary = await provider.db.getSalesReport(
      startDate: targetDate,
      endDate: targetDate,
    );
    final existing = await provider.db.getDayClosure(targetDate);
    if (!context.mounted) return false;

    final res = await showDialog<bool>(
      context: context,
      builder: (_) => EndOfDayDialog(
        businessDate: targetDate,
        summary: summary,
        existingClosure: existing,
      ),
    );
    return res == true;
  }

  @override
  State<EndOfDayDialog> createState() => _EndOfDayDialogState();
}

class _EndOfDayDialogState extends State<EndOfDayDialog> {
  late final TextEditingController _noteController;
  bool _isProcessing = false;

  @override
  void initState() {
    super.initState();
    _noteController = TextEditingController(
      text: widget.existingClosure?.note ?? '',
    );
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _confirmCloseAndPush() async {
    if (_isProcessing) return;
    final provider = context.read<PosProvider>();
    final allowed = await PinGateDialog.guard(
      context,
      actionTitle: 'Close & Lock End-of-Day',
      restrictionEnabled: provider.restrictions.lockCloseDay,
    );
    if (!allowed || !mounted) return;
    setState(() => _isProcessing = true);

    try {
      final result = await provider.closeDayAndPush(
        businessDate: widget.businessDate,
        note: _noteController.text.trim(),
      );

      if (!mounted) return;
      final pushMsg = result.pushResult.skipped
          ? 'Saved & locked on tablet (Owner Phone link not enabled yet).'
          : (result.pushResult.success
              ? 'Synced & locked to Owner Phone!'
              : 'Locked on tablet; Owner Phone sync queued (${result.pushResult.errorMessage ?? 'offline'}).');

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'End-of-Day (${widget.businessDate}) locked! $pushMsg',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _isProcessing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to close day: $e'),
          backgroundColor: PosTheme.accentRed,
        ),
      );
    }
  }

  Future<void> _unlockDay() async {
    if (_isProcessing) return;
    final provider = context.read<PosProvider>();
    final allowed = await PinGateDialog.guard(
      context,
      actionTitle: 'Reopen Locked Day',
      restrictionEnabled: provider.restrictions.lockReopenDay,
    );
    if (!allowed || !mounted) return;
    setState(() => _isProcessing = true);
    try {
      await provider.unlockDay(widget.businessDate);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Reopened ${widget.businessDate} for additional sales/edits.',
          ),
        ),
      );
      Navigator.of(context).pop(true);
    } catch (e) {
      if (mounted) {
        setState(() => _isProcessing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.summary;
    final isAlreadyLocked = widget.existingClosure != null;

    return Dialog(
      backgroundColor: PosTheme.panelDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: PosTheme.borderMid, width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 500),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        isAlreadyLocked ? Icons.lock : Icons.lock_clock_outlined,
                        color: isAlreadyLocked
                            ? PosTheme.accentAmber
                            : PosTheme.borderGreen,
                        size: 22,
                      ),
                      const SizedBox(width: 8),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'End-of-Day Sales (${widget.businessDate})',
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: PosTheme.textWhite,
                            ),
                          ),
                          Text(
                            isAlreadyLocked
                                ? 'Locked at ${BusinessDateUtil.formatDisplayDateTime(widget.existingClosure!.closedAt)}'
                                : 'Close, sync to Owner Phone & lock sales for this day',
                            style: const TextStyle(
                              fontSize: 12,
                              color: PosTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: PosTheme.textMuted),
                    onPressed: () => Navigator.of(context).pop(false),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Main Total Box
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isAlreadyLocked
                        ? PosTheme.accentAmber
                        : PosTheme.brandBlue,
                    width: 1.5,
                  ),
                ),
                child: Column(
                  children: [
                    const Text(
                      'FINAL DAY SALES TOTAL',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.bold,
                        color: PosTheme.textMuted,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      MoneyStockFormatter.formatCents(s.totalSalesCents),
                      style: const TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: PosTheme.brandBlue,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${s.completedSalesCount} completed receipt(s)  •  ${s.voidedSalesCount} voided',
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: PosTheme.textLight,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Breakdown rows
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: PosTheme.bgDark,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: PosTheme.borderDark),
                ),
                child: Column(
                  children: [
                    _summaryRow(
                      'Cash Sales',
                      MoneyStockFormatter.formatCents(s.cashCents),
                    ),
                    const SizedBox(height: 6),
                    _summaryRow(
                      'GCash Sales',
                      MoneyStockFormatter.formatCents(s.gcashCents),
                    ),
                    const SizedBox(height: 6),
                    _summaryRow(
                      'Other Payments',
                      MoneyStockFormatter.formatCents(s.otherCents),
                    ),
                    const Divider(height: 16),
                    _summaryRow(
                      'Total Weight Sold (kg / g)',
                      '${MoneyStockFormatter.formatQtyMilli(s.totalKgSoldMilli, UnitType.kg, fixedDecimals: true)} (${MoneyStockFormatter.formatGramsMilli(s.totalKgSoldMilli)})',
                    ),
                    const SizedBox(height: 6),
                    _summaryRow(
                      'Total Pieces Sold',
                      MoneyStockFormatter.formatQtyMilli(
                        s.totalPcSoldMilli,
                        UnitType.pc,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              TextField(
                controller: _noteController,
                decoration: const InputDecoration(
                  labelText: 'Closing Note / Remarks (Optional)',
                  hintText: 'e.g. Cash drawer verified by owner',
                ),
              ),
              const SizedBox(height: 12),

              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: PosTheme.accentAmber.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: PosTheme.accentAmber.withValues(alpha: 0.6),
                  ),
                ),
                child: const Text(
                  'Locking the day prevents receipts from this date from being voided or modified, saves a tablet backup, and syncs the final daily total to your Owner Phone.',
                  style: TextStyle(fontSize: 12, color: PosTheme.textLight),
                ),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  if (isAlreadyLocked) ...[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isProcessing ? null : _unlockDay,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PosTheme.accentAmber,
                          side: const BorderSide(color: PosTheme.accentAmber),
                          minimumSize: const Size.fromHeight(48),
                        ),
                        icon: const Icon(Icons.lock_open, size: 17),
                        label: const Text('REOPEN DAY'),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ] else ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isProcessing
                            ? null
                            : () => Navigator.of(context).pop(false),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PosTheme.textLight,
                          side: const BorderSide(color: PosTheme.borderMid),
                          minimumSize: const Size.fromHeight(48),
                        ),
                        child: const Text('CANCEL'),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isProcessing ? null : _confirmCloseAndPush,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: PosTheme.accentGreen,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                      label: Text(
                        _isProcessing
                            ? 'PUSHING & LOCKING...'
                            : (isAlreadyLocked
                                ? 'RE-PUSH & UPDATE LOCK'
                                : 'PUSH & LOCK DAY SALES'),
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

  Widget _summaryRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12.5, color: PosTheme.textMuted),
        ),
        Text(
          value,
          style: const TextStyle(
            fontFamily: 'Courier',
            fontSize: 13.5,
            fontWeight: FontWeight.w800,
            color: PosTheme.textWhite,
          ),
        ),
      ],
    );
  }
}

