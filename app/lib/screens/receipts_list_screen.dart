import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/theme.dart';
import '../core/utils/business_date.dart';
import '../core/utils/currency_formatter.dart';
import '../models/models.dart';
import '../state/pos_provider.dart';
import '../widgets/end_of_day_dialog.dart';
import '../widgets/pin_pad.dart';
import 'receipt_dialog.dart';

/// Screen 4: Receipts List
/// - Defaults to **Today's** receipts & progress only.
/// - Viewing other dates requires entering the Owner/Settings PIN.
/// - Includes the **End of Day (Push & Lock)** action.
/// - Receipts belonging to a locked (End-of-Day) date cannot be voided.
class ReceiptsListScreen extends StatefulWidget {
  const ReceiptsListScreen({super.key});

  @override
  State<ReceiptsListScreen> createState() => _ReceiptsListScreenState();
}

class _ReceiptsListScreenState extends State<ReceiptsListScreen> {
  final TextEditingController _searchController = TextEditingController();
  late String _selectedDate;
  bool _showAllDates = false;
  bool _historyUnlocked = false;

  List<Sale> _sales = [];
  Set<String> _lockedDates = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _selectedDate = BusinessDateUtil.todayManila();
    _loadSales();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadSales() async {
    setState(() => _isLoading = true);
    final provider = context.read<PosProvider>();
    final closures = await provider.db.getDayClosures(limit: 365);
    final results = await provider.db.getSales(
      searchQuery: _searchController.text,
      startDate: _showAllDates ? null : _selectedDate,
      endDate: _showAllDates ? null : _selectedDate,
      limit: 300,
    );
    if (!mounted) return;
    setState(() {
      _lockedDates = closures.map((c) => c.businessDate).toSet();
      _sales = results;
      _isLoading = false;
    });
  }

  Future<void> _unlockAndPickOtherDate() async {
    if (!_historyUnlocked) {
      final ok = await PinGateDialog.guard(
        context,
        actionTitle: 'Unlock Past Dates Receipts',
        requirePinSetupIfMissing: true,
      );
      if (!ok || !mounted) return;
      setState(() => _historyUnlocked = true);
    }

    final manilaNow = BusinessDateUtil.toManilaDateTime(DateTime.now());
    final initial = DateTime.tryParse(_selectedDate) ?? manilaNow;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: DateTime(manilaNow.year + 2, 12, 31),
    );
    if (picked == null || !mounted) return;

    setState(() {
      _showAllDates = false;
      _selectedDate = DateFormat('yyyy-MM-dd').format(picked);
    });
    await _loadSales();
  }

  Future<void> _toggleAllDatesHistory() async {
    if (!_historyUnlocked) {
      final ok = await PinGateDialog.guard(
        context,
        actionTitle: 'Unlock All Dates History',
        requirePinSetupIfMissing: true,
      );
      if (!ok || !mounted) return;
    }
    setState(() {
      _historyUnlocked = true;
      _showAllDates = !_showAllDates;
      if (!_showAllDates) {
        _selectedDate = BusinessDateUtil.todayManila();
      }
    });
    await _loadSales();
  }

  Future<void> _lockBackToToday() async {
    setState(() {
      _historyUnlocked = false;
      _showAllDates = false;
      _selectedDate = BusinessDateUtil.todayManila();
    });
    await _loadSales();
  }

  Future<void> _openEndOfDay() async {
    final targetDate =
        _showAllDates ? BusinessDateUtil.todayManila() : _selectedDate;
    final changed = await EndOfDayDialog.show(
      context,
      businessDate: targetDate,
    );
    if (changed && mounted) {
      await _loadSales();
    }
  }

  Future<void> _promptVoidSale(Sale sale) async {
    if (_lockedDates.contains(sale.businessDate)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Sales for ${sale.businessDate} are locked (End-of-Day completed).',
          ),
          backgroundColor: PosTheme.accentRed,
        ),
      );
      return;
    }

    await PinGateDialog.guard(
      context,
      actionTitle: 'Authorize Void (${sale.receiptNo})',
      onAuthorized: () => _showVoidReasonDialog(sale),
    );
  }

  Future<void> _showVoidReasonDialog(Sale sale) async {
    final reasonController = TextEditingController();
    String selectedPreset = 'Wrong weight / item punched';

    final confirmedReason = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: PosTheme.panelDark,
          title: Text(
            'Void Receipt #${sale.receiptNo}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          content: SizedBox(
            width: 420,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PosTheme.accentRed.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: PosTheme.borderRed),
                  ),
                  child: Text(
                    'Total: ${MoneyStockFormatter.formatCents(sale.totalCents)}\nVoiding will restore stock for all ${sale.items.length} line(s) and exclude this sale from sales totals.',
                    style:
                        const TextStyle(fontSize: 12.5, color: PosTheme.textLight),
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  initialValue: selectedPreset,
                  dropdownColor: PosTheme.cardDark,
                  decoration: const InputDecoration(labelText: 'Void Reason'),
                  items: const [
                    DropdownMenuItem(
                      value: 'Wrong weight / item punched',
                      child: Text('Wrong weight / item punched'),
                    ),
                    DropdownMenuItem(
                      value: 'Customer cancelled order',
                      child: Text('Customer cancelled order'),
                    ),
                    DropdownMenuItem(
                      value: 'Duplicate entry',
                      child: Text('Duplicate entry'),
                    ),
                    DropdownMenuItem(
                      value: 'Other',
                      child: Text('Other (specify below)'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      setModalState(() => selectedPreset = v);
                    }
                  },
                ),
                if (selectedPreset == 'Other') ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: reasonController,
                    autofocus: true,
                    decoration: const InputDecoration(
                      labelText: 'Specify Reason',
                      hintText: 'Enter reason for voiding...',
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: PosTheme.accentRed,
                side: const BorderSide(color: PosTheme.borderRed),
              ),
              onPressed: () {
                final reason = selectedPreset == 'Other'
                    ? reasonController.text.trim()
                    : selectedPreset;
                if (reason.isEmpty) return;
                Navigator.of(ctx).pop(reason);
              },
              child: const Text('VOID & RESTORE STOCK'),
            ),
          ],
        ),
      ),
    );

    if (confirmedReason == null || !mounted) return;

    try {
      await context.read<PosProvider>().voidSale(
            saleId: sale.id,
            reason: confirmedReason,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Receipt ${sale.receiptNo} voided and stock restored.'),
        ),
      );
      await _loadSales();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Void failed: $e'),
          backgroundColor: PosTheme.accentRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final todayStr = BusinessDateUtil.todayManila();
    final isViewingToday = !_showAllDates && _selectedDate == todayStr;
    final activeDateLocked =
        !_showAllDates && _lockedDates.contains(_selectedDate);

    final completedSales = _sales.where((s) => !s.isVoided).toList();
    final voidedCount = _sales.length - completedSales.length;
    final dayTotalCents =
        completedSales.fold<int>(0, (sum, s) => sum + s.totalCents);

    return Column(
      children: [
        // Day Progress & PIN-Gated Date Filter Header
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            color: PosTheme.panelDark,
            border: Border(
              bottom: BorderSide(color: PosTheme.borderDark, width: 1),
            ),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: isViewingToday
                          ? PosTheme.accentGreen.withValues(alpha: 0.2)
                          : PosTheme.accentBlue.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: isViewingToday
                            ? PosTheme.borderGreen
                            : PosTheme.borderBlue,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isViewingToday
                              ? Icons.today_outlined
                              : Icons.calendar_month_outlined,
                          size: 16,
                          color: isViewingToday
                              ? PosTheme.borderGreen
                              : PosTheme.borderBlue,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          _showAllDates
                              ? 'ALL DATES (PIN UNLOCKED)'
                              : (isViewingToday
                                  ? 'TODAY • $_selectedDate'
                                  : 'DATE • $_selectedDate'),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w900,
                            color: PosTheme.textWhite,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (activeDateLocked) ...[
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: PosTheme.accentAmber.withValues(alpha: 0.22),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: PosTheme.accentAmber),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.lock,
                            size: 14,
                            color: PosTheme.accentAmber,
                          ),
                          SizedBox(width: 4),
                          Text(
                            'LOCKED (END OF DAY)',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              color: PosTheme.accentAmber,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(width: 14),
                  Text(
                    'Sales: ${MoneyStockFormatter.formatCents(dayTotalCents)} (${completedSales.length} completed${voidedCount > 0 ? ', $voidedCount voided' : ''})',
                    style: const TextStyle(
                      fontFamily: 'Courier',
                      fontSize: 13.5,
                      fontWeight: FontWeight.w900,
                      color: PosTheme.borderGreen,
                    ),
                  ),
                ],
              ),

              // Date History (PIN-gated) + End-of-Day Button
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: _unlockAndPickOtherDate,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: PosTheme.textLight,
                      side: const BorderSide(color: PosTheme.borderMid),
                    ),
                    icon: Icon(
                      _historyUnlocked ? Icons.date_range : Icons.lock_outline,
                      size: 16,
                      color: _historyUnlocked
                          ? PosTheme.borderBlue
                          : PosTheme.accentAmber,
                    ),
                    label: Text(
                      _historyUnlocked ? 'Pick Date' : 'Other Dates (PIN)',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  OutlinedButton.icon(
                    onPressed: _toggleAllDatesHistory,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _showAllDates
                          ? PosTheme.borderBlue
                          : PosTheme.textLight,
                      side: BorderSide(
                        color: _showAllDates
                            ? PosTheme.borderBlue
                            : PosTheme.borderMid,
                      ),
                    ),
                    icon: Icon(
                      _historyUnlocked ? Icons.history : Icons.lock_outline,
                      size: 16,
                    ),
                    label: Text(
                      _showAllDates ? 'Showing All' : 'All History (PIN)',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  if (_historyUnlocked || !isViewingToday)
                    TextButton.icon(
                      onPressed: _lockBackToToday,
                      icon: const Icon(
                        Icons.lock_clock,
                        size: 16,
                        color: PosTheme.borderGreen,
                      ),
                      label: const Text(
                        'Lock to Today',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: PosTheme.borderGreen,
                        ),
                      ),
                    ),
                  ElevatedButton.icon(
                    onPressed: _openEndOfDay,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: activeDateLocked
                          ? PosTheme.cardDark
                          : PosTheme.accentGreen,
                      side: BorderSide(
                        color: activeDateLocked
                            ? PosTheme.accentAmber
                            : PosTheme.borderGreen,
                      ),
                    ),
                    icon: Icon(
                      activeDateLocked
                          ? Icons.lock_outline
                          : Icons.cloud_upload_outlined,
                      size: 17,
                    ),
                    label: Text(
                      activeDateLocked ? 'VIEW EOD LOCK' : 'END OF DAY',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),

        // Search Toolbar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            color: PosTheme.headerDark,
            border: Border(
              bottom: BorderSide(color: PosTheme.borderDark, width: 1),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => _loadSales(),
                  decoration: InputDecoration(
                    hintText:
                        'Search by receipt number (YYYYMMDD-0001) or item name...',
                    prefixIcon: const Icon(Icons.search, size: 20),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              _loadSales();
                            },
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              IconButton(
                tooltip: 'Refresh',
                onPressed: _loadSales,
                icon: const Icon(Icons.refresh, color: PosTheme.textLight),
              ),
            ],
          ),
        ),

        Expanded(
          child: _isLoading
              ? const Center(child: CircularProgressIndicator())
              : _sales.isEmpty
                  ? Center(
                      child: Text(
                        isViewingToday
                            ? 'No receipts recorded for Today ($_selectedDate) yet.'
                            : 'No receipts found for the selected filter.',
                        style: const TextStyle(
                          color: PosTheme.textMuted,
                          fontSize: 15,
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: _sales.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, index) {
                        final sale = _sales[index];
                        return _buildReceiptCard(sale);
                      },
                    ),
        ),
      ],
    );
  }

  Widget _buildReceiptCard(Sale sale) {
    final isVoided = sale.isVoided;
    final isDateLocked = _lockedDates.contains(sale.businessDate);
    final summaryLines = sale.items
        .map(
          (i) =>
              '${i.nameSnapshot} (${MoneyStockFormatter.formatQtyMilli(i.qtyMilli, i.unitType, fixedDecimals: i.unitType == UnitType.kg)})',
        )
        .join(', ');

    return InkWell(
      onTap: () {
        showDialog<void>(
          context: context,
          builder: (_) => ReceiptDialog(sale: sale),
        );
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: isVoided ? const Color(0xFF1E1418) : PosTheme.panelDark,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isVoided
                ? PosTheme.borderRed.withValues(alpha: 0.6)
                : PosTheme.borderDark,
            width: 1.3,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        sale.receiptNo,
                        style: const TextStyle(
                          fontFamily: 'Courier',
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900,
                          color: PosTheme.textWhite,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: (isVoided
                                  ? PosTheme.accentRed
                                  : PosTheme.accentGreen)
                              .withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: isVoided
                                ? PosTheme.borderRed
                                : PosTheme.borderGreen,
                          ),
                        ),
                        child: Text(
                          isVoided ? 'VOIDED' : 'COMPLETED',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            color: isVoided
                                ? const Color(0xFFFCA5A5)
                                : PosTheme.borderGreen,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: PosTheme.tileDark,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          PaymentMethodLabel.displayName(sale.paymentMethod)
                              .toUpperCase(),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: PosTheme.textLight,
                          ),
                        ),
                      ),
                      if (isDateLocked) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: PosTheme.accentAmber.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: PosTheme.accentAmber),
                          ),
                          child: const Text(
                            'LOCKED EOD',
                            style: TextStyle(
                              fontSize: 9.5,
                              fontWeight: FontWeight.w900,
                              color: PosTheme.accentAmber,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    BusinessDateUtil.formatDisplayDateTime(sale.createdAt),
                    style: const TextStyle(
                      fontSize: 12,
                      color: PosTheme.textMuted,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    summaryLines,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      color: PosTheme.textLight,
                    ),
                  ),
                  if (isVoided && sale.voidReason != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Void reason: ${sale.voidReason}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontStyle: FontStyle.italic,
                        color: Color(0xFFFCA5A5),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  MoneyStockFormatter.formatCents(sale.totalCents),
                  style: TextStyle(
                    fontFamily: 'Courier',
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: isVoided ? PosTheme.textDim : PosTheme.borderGreen,
                    decoration:
                        isVoided ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () {
                        showDialog<void>(
                          context: context,
                          builder: (_) => ReceiptDialog(sale: sale),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PosTheme.textLight,
                        side: const BorderSide(color: PosTheme.borderMid),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                      ),
                      icon: const Icon(Icons.receipt_long_outlined, size: 15),
                      label: const Text(
                        'OPEN',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    if (!isVoided && !isDateLocked) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => _promptVoidSale(sale),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: PosTheme.borderRed,
                          side: const BorderSide(color: PosTheme.borderRed),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                        ),
                        icon: const Icon(Icons.cancel_outlined, size: 15),
                        label: const Text(
                          'VOID',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
