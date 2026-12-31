import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../core/constants/theme.dart';
import '../core/utils/business_date.dart';
import '../core/utils/currency_formatter.dart';
import '../models/models.dart';
import '../services/receipt_export_service.dart';
import '../state/pos_provider.dart';
import '../widgets/end_of_day_dialog.dart';
import '../widgets/pin_pad.dart';

enum _ReportRangePreset { today, yesterday, last7Days, last30Days, custom }

/// Screen 7: Sales Reports, End-of-Day Lock & CSV Export
/// - Defaults to **Today** only.
/// - Viewing other dates / historical ranges requires the Owner/Settings PIN.
/// - Includes **End of Day (Push & Lock Sales)** for closing and locking daily sales.
class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  _ReportRangePreset _preset = _ReportRangePreset.today;
  bool _historyUnlocked = false;
  late String _startDate;
  late String _endDate;

  SalesReportSummary? _report;
  List<DayClosure> _closures = [];
  bool _isLoading = true;
  bool _isExporting = false;

  @override
  void initState() {
    super.initState();
    _applyPreset(_ReportRangePreset.today, reload: false);
    _loadReport();
  }

  Future<void> _selectPreset(_ReportRangePreset preset) async {
    final provider = context.read<PosProvider>();
    final needsGate = preset != _ReportRangePreset.today &&
        provider.isRestricted(provider.restrictions.lockPastDates) &&
        !_historyUnlocked;
    if (needsGate) {
      final ok = await PinGateDialog.guard(
        context,
        actionTitle: 'Unlock Historical Sales Reports',
        restrictionEnabled: provider.restrictions.lockPastDates,
      );
      if (!ok || !mounted) return;
      setState(() => _historyUnlocked = true);
    }
    _applyPreset(preset);
  }

  void _applyPreset(_ReportRangePreset preset, {bool reload = true}) {
    final manilaNow = BusinessDateUtil.toManilaDateTime(DateTime.now());
    final fmt = DateFormat('yyyy-MM-dd');

    switch (preset) {
      case _ReportRangePreset.today:
        _startDate = fmt.format(manilaNow);
        _endDate = _startDate;
        break;
      case _ReportRangePreset.yesterday:
        final y = manilaNow.subtract(const Duration(days: 1));
        _startDate = fmt.format(y);
        _endDate = _startDate;
        break;
      case _ReportRangePreset.last7Days:
        _endDate = fmt.format(manilaNow);
        _startDate = fmt.format(manilaNow.subtract(const Duration(days: 6)));
        break;
      case _ReportRangePreset.last30Days:
        _endDate = fmt.format(manilaNow);
        _startDate = fmt.format(manilaNow.subtract(const Duration(days: 29)));
        break;
      case _ReportRangePreset.custom:
        break;
    }

    _preset = preset;
    if (reload) {
      _loadReport();
    }
  }

  Future<void> _pickCustomDateRange() async {
    final provider = context.read<PosProvider>();
    final needsGate =
        provider.isRestricted(provider.restrictions.lockPastDates) &&
            !_historyUnlocked;
    if (needsGate) {
      final ok = await PinGateDialog.guard(
        context,
        actionTitle: 'Unlock Custom Date Range',
        restrictionEnabled: provider.restrictions.lockPastDates,
      );
      if (!ok || !mounted) return;
      setState(() => _historyUnlocked = true);
    }

    final manilaNow = BusinessDateUtil.toManilaDateTime(DateTime.now());
    final initialStart = DateTime.tryParse(_startDate) ?? manilaNow;
    final initialEnd = DateTime.tryParse(_endDate) ?? manilaNow;

    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(manilaNow.year + 2, 12, 31),
      initialDateRange: DateTimeRange(start: initialStart, end: initialEnd),
    );
    if (picked == null || !mounted) return;

    final fmt = DateFormat('yyyy-MM-dd');
    setState(() {
      _preset = _ReportRangePreset.custom;
      _startDate = fmt.format(picked.start);
      _endDate = fmt.format(picked.end);
    });
    await _loadReport();
  }

  void _lockToTodayOnly() {
    setState(() {
      _historyUnlocked = false;
      _applyPreset(_ReportRangePreset.today, reload: false);
    });
    _loadReport();
  }

  Future<void> _loadReport() async {
    setState(() => _isLoading = true);
    final provider = context.read<PosProvider>();
    final summary = await provider.db.getSalesReport(
      startDate: _startDate,
      endDate: _endDate,
    );
    final closures = await provider.db.getDayClosures(limit: 30);
    if (!mounted) return;
    setState(() {
      _report = summary;
      _closures = closures;
      _isLoading = false;
    });
  }

  Future<void> _openEndOfDay({String? date}) async {
    final target = date ??
        (_startDate == _endDate ? _startDate : BusinessDateUtil.todayManila());
    final updated = await EndOfDayDialog.show(context, businessDate: target);
    if (updated && mounted) {
      await _loadReport();
    }
  }

  Future<void> _exportCsv() async {
    if (_isExporting) return;
    final provider = context.read<PosProvider>();
    final allowed = await PinGateDialog.guard(
      context,
      actionTitle: 'Export Sales CSV',
      restrictionEnabled: provider.restrictions.lockExportBackup,
    );
    if (!allowed || !mounted) return;
    setState(() => _isExporting = true);
    try {
      final csv = await provider.db.generateReportCsv(
        startDate: _startDate,
        endDate: _endDate,
      );
      await ReceiptExportService.shareCsvReport(
        csvContent: csv,
        startDate: _startDate,
        endDate: _endDate,
        shopName: provider.shopName,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('CSV export failed: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PosProvider>();
    final canViewPast = !provider.isRestricted(provider.restrictions.lockPastDates) ||
        _historyUnlocked;
    final r = _report;
    final todayStr = BusinessDateUtil.todayManila();
    final activeSingleDate = _startDate == _endDate ? _startDate : todayStr;
    final activeClosure = _closures
        .where((c) => c.businessDate == activeSingleDate)
        .firstOrNull;
    final avgSaleCents = (r != null && r.completedSalesCount > 0)
        ? (r.totalSalesCents / r.completedSalesCount).round()
        : 0;

    return Column(
      children: [
        // Range Selector (PIN-gated for other dates) & CSV Export Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            color: PosTheme.headerDark,
            border: Border(
              bottom: BorderSide(color: PosTheme.borderDark, width: 1),
            ),
          ),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _rangeBtn('Today ($todayStr)', _ReportRangePreset.today, locked: false),
                  _rangeBtn(
                    'Yesterday',
                    _ReportRangePreset.yesterday,
                    locked: !canViewPast,
                  ),
                  _rangeBtn(
                    'Last 7 Days',
                    _ReportRangePreset.last7Days,
                    locked: !canViewPast,
                  ),
                  _rangeBtn(
                    'Last 30 Days',
                    _ReportRangePreset.last30Days,
                    locked: !canViewPast,
                  ),
                  OutlinedButton.icon(
                    onPressed: _pickCustomDateRange,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: _preset == _ReportRangePreset.custom
                          ? PosTheme.borderGreen
                          : PosTheme.textLight,
                      side: BorderSide(
                        color: _preset == _ReportRangePreset.custom
                            ? PosTheme.borderGreen
                            : PosTheme.borderMid,
                      ),
                    ),
                    icon: Icon(
                      canViewPast
                          ? Icons.date_range_outlined
                          : Icons.lock_outline,
                      size: 16,
                      color: canViewPast
                          ? PosTheme.textLight
                          : PosTheme.accentAmber,
                    ),
                    label: Text(
                      _preset == _ReportRangePreset.custom
                          ? (_startDate == _endDate
                              ? _startDate
                              : '$_startDate → $_endDate')
                          : (canViewPast ? 'Pick Dates' : 'Other Dates'),
                    ),
                  ),
                  if (_historyUnlocked &&
                      provider.isRestricted(provider.restrictions.lockPastDates))
                    TextButton.icon(
                      onPressed: _lockToTodayOnly,
                      icon: const Icon(
                        Icons.today_outlined,
                        size: 16,
                        color: PosTheme.borderGreen,
                      ),
                      label: const Text(
                        'Back to Today',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: PosTheme.borderGreen,
                        ),
                      ),
                    ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ElevatedButton.icon(
                    onPressed: () => _openEndOfDay(date: activeSingleDate),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: activeClosure != null
                          ? PosTheme.cardDark
                          : PosTheme.accentGreen,
                      side: BorderSide(
                        color: activeClosure != null
                            ? PosTheme.accentAmber
                            : PosTheme.borderGreen,
                      ),
                    ),
                    icon: Icon(
                      activeClosure != null
                          ? Icons.lock_outline
                          : Icons.cloud_upload_outlined,
                      size: 18,
                    ),
                    label: Text(
                      activeClosure != null
                          ? 'DAY LOCKED ($activeSingleDate)'
                          : 'END OF DAY (PUSH & LOCK)',
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton.icon(
                    onPressed: _isExporting ? null : _exportCsv,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: PosTheme.accentBlue,
                      side: const BorderSide(color: PosTheme.borderBlue),
                    ),
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: const Text('EXPORT CSV'),
                  ),
                ],
              ),
            ],
          ),
        ),

        Expanded(
          child: _isLoading || r == null
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // End-of-Day Status Banner for the active day
                      Container(
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: activeClosure != null
                              ? PosTheme.accentAmber.withValues(alpha: 0.14)
                              : PosTheme.accentGreen.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: activeClosure != null
                                ? PosTheme.accentAmber
                                : PosTheme.borderGreen,
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              activeClosure != null
                                  ? Icons.verified_outlined
                                  : Icons.timelapse_outlined,
                              color: activeClosure != null
                                  ? PosTheme.accentAmber
                                  : PosTheme.borderGreen,
                              size: 24,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    activeClosure != null
                                        ? 'End-of-Day Locked for ${activeClosure.businessDate} (${MoneyStockFormatter.formatCents(activeClosure.totalSalesCents)})'
                                        : 'Active Business Day ($activeSingleDate) — Open for Sales',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: PosTheme.textWhite,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    activeClosure != null
                                        ? 'Closed at ${BusinessDateUtil.formatDisplayDateTime(activeClosure.closedAt)} • ${activeClosure.synced ? 'Synced to Owner Phone' : 'Saved on tablet (pending sync)'}${activeClosure.note != null ? ' • Note: ${activeClosure.note}' : ''}'
                                        : 'When closing the shop, tap "Close & Lock Day" to lock today\'s receipts and update your Owner Phone summary.',
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: PosTheme.textLight,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 10),
                            OutlinedButton.icon(
                              onPressed: () =>
                                  _openEndOfDay(date: activeSingleDate),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: PosTheme.textWhite,
                                side: BorderSide(
                                  color: activeClosure != null
                                      ? PosTheme.accentAmber
                                      : PosTheme.borderGreen,
                                ),
                              ),
                              icon: Icon(
                                activeClosure != null
                                    ? Icons.manage_history
                                    : Icons.lock_clock_outlined,
                                size: 17,
                              ),
                              label: Text(
                                activeClosure != null
                                    ? 'Manage Lock'
                                    : 'Close & Lock Day',
                              ),
                            ),
                          ],
                        ),
                      ),

                      // KPI Summary Cards
                      Wrap(
                        spacing: 12,
                        runSpacing: 12,
                        children: [
                          _kpiCard(
                            title: 'TOTAL SALES',
                            value: MoneyStockFormatter.formatCents(
                              r.totalSalesCents,
                            ),
                            subtitle: _startDate == _endDate
                                ? 'Date: $_startDate'
                                : '$_startDate to $_endDate',
                            accent: PosTheme.borderGreen,
                          ),
                          _kpiCard(
                            title: 'COMPLETED SALES',
                            value: '${r.completedSalesCount}',
                            subtitle: r.voidedSalesCount > 0
                                ? 'Avg ${MoneyStockFormatter.formatCents(avgSaleCents)} • ${r.voidedSalesCount} voided'
                                : 'Avg ${MoneyStockFormatter.formatCents(avgSaleCents)} per sale',
                            accent: PosTheme.borderBlue,
                          ),
                          _kpiCard(
                            title: 'QUANTITY SOLD',
                            value: MoneyStockFormatter.formatQtyMilli(
                              r.totalKgSoldMilli,
                              UnitType.kg,
                              fixedDecimals: true,
                            ),
                            subtitle:
                                '${MoneyStockFormatter.formatGramsMilli(r.totalKgSoldMilli)} • Plus ${MoneyStockFormatter.formatQtyMilli(r.totalPcSoldMilli, UnitType.pc)}',
                            accent: PosTheme.accentAmber,
                          ),
                          _kpiCard(
                            title: 'PAYMENT BREAKDOWN',
                            value:
                                'Cash ${MoneyStockFormatter.formatCents(r.cashCents)}',
                            subtitle:
                                'GCash ${MoneyStockFormatter.formatCents(r.gcashCents)} • Other ${MoneyStockFormatter.formatCents(r.otherCents)}',
                            accent: PosTheme.catMiscBorder,
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Top Items & kg/pcs Sold Per Item
                      _sectionContainer(
                        title: 'TOP ITEMS & QUANTITY SOLD PER ITEM',
                        subtitle: 'Ordered by revenue (voided sales excluded)',
                        child: r.itemBreakdowns.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(16),
                                child: Text(
                                  'No completed sales in this period.',
                                  style: TextStyle(color: PosTheme.textMuted),
                                ),
                              )
                            : Column(
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          flex: 4,
                                          child: Text(
                                            'ITEM',
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: PosTheme.textMuted,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 2,
                                          child: Text(
                                            'QTY / WEIGHT SOLD',
                                            textAlign: TextAlign.right,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: PosTheme.textMuted,
                                            ),
                                          ),
                                        ),
                                        Expanded(
                                          flex: 2,
                                          child: Text(
                                            'REVENUE',
                                            textAlign: TextAlign.right,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: PosTheme.textMuted,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const Divider(height: 1),
                                  ...r.itemBreakdowns.asMap().entries.map((entry) {
                                    final idx = entry.key;
                                    final b = entry.value;
                                    return Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 10,
                                      ),
                                      decoration: BoxDecoration(
                                        color: idx.isEven
                                            ? Colors.transparent
                                            : PosTheme.cardDark.withValues(alpha: 0.4),
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            flex: 4,
                                            child: Text(
                                              '${idx + 1}. ${b.name}',
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w700,
                                                color: PosTheme.textWhite,
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            flex: 2,
                                            child: Text(
                                              MoneyStockFormatter.formatQtyMilli(
                                                b.qtySoldMilli,
                                                b.unitType,
                                                fixedDecimals:
                                                    b.unitType == UnitType.kg,
                                              ),
                                              textAlign: TextAlign.right,
                                              style: const TextStyle(
                                                fontFamily: 'Courier',
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.bold,
                                                color: PosTheme.borderBlue,
                                              ),
                                            ),
                                          ),
                                          Expanded(
                                            flex: 2,
                                            child: Text(
                                              MoneyStockFormatter.formatCents(
                                                b.revenueCents,
                                              ),
                                              textAlign: TextAlign.right,
                                              style: const TextStyle(
                                                fontFamily: 'Courier',
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.w900,
                                                color: PosTheme.borderGreen,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    );
                                  }),
                                ],
                              ),
                      ),
                      const SizedBox(height: 20),

                      // Low-Stock List
                      _sectionContainer(
                        title:
                            'LOW-STOCK & OUT-OF-STOCK ITEMS (${r.lowStockItems.length})',
                        subtitle:
                            'Current active items at or below their low-stock warning level',
                        child: r.lowStockItems.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(16),
                                child: Text(
                                  'All active items are sufficiently stocked.',
                                  style: TextStyle(color: PosTheme.borderGreen),
                                ),
                              )
                            : Column(
                                children: r.lowStockItems.map((item) {
                                  final isOut = item.isOutOfStock;
                                  final color = isOut
                                      ? PosTheme.borderRed
                                      : PosTheme.accentAmber;
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color:
                                                    color.withValues(alpha: 0.2),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                                border: Border.all(color: color),
                                              ),
                                              child: Text(
                                                isOut ? 'OUT' : 'LOW',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w900,
                                                  color: color,
                                                ),
                                              ),
                                            ),
                                            const SizedBox(width: 10),
                                            Text(
                                              item.name,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.bold,
                                                color: PosTheme.textWhite,
                                              ),
                                            ),
                                          ],
                                        ),
                                        Text(
                                          '${MoneyStockFormatter.formatQtyMilli(item.stockMilli, item.unitType, fixedDecimals: item.isKg)} (low ≤ ${MoneyStockFormatter.formatQtyMilli(item.lowStockMilli, item.unitType)})',
                                          style: TextStyle(
                                            fontFamily: 'Courier',
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: color,
                                          ),
                                        ),
                                      ],
                                    ),
                                  );
                                }).toList(),
                              ),
                      ),

                      if (canViewPast && _closures.isNotEmpty) ...[
                        const SizedBox(height: 20),
                        _sectionContainer(
                          title:
                              'LOCKED END-OF-DAY HISTORY (${_closures.length})',
                          subtitle:
                              'Finalized daily sales summaries locked on the tablet',
                          child: Column(
                            children: _closures.map((c) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Row(
                                      children: [
                                        const Icon(
                                          Icons.lock,
                                          size: 16,
                                          color: PosTheme.accentAmber,
                                        ),
                                        const SizedBox(width: 8),
                                        Text(
                                          c.businessDate,
                                          style: const TextStyle(
                                            fontFamily: 'Courier',
                                            fontSize: 14,
                                            fontWeight: FontWeight.w900,
                                            color: PosTheme.textWhite,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Text(
                                          '${c.completedSalesCount} sales (${c.voidedSalesCount} voided)',
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: PosTheme.textMuted,
                                          ),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      children: [
                                        Text(
                                          MoneyStockFormatter.formatCents(
                                            c.totalSalesCents,
                                          ),
                                          style: const TextStyle(
                                            fontFamily: 'Courier',
                                            fontSize: 14.5,
                                            fontWeight: FontWeight.w900,
                                            color: PosTheme.borderGreen,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        TextButton(
                                          onPressed: () => _openEndOfDay(
                                            date: c.businessDate,
                                          ),
                                          child: const Text('Details'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
        ),
      ],
    );
  }

  Widget _rangeBtn(
    String label,
    _ReportRangePreset preset, {
    required bool locked,
  }) {
    final selected = _preset == preset;
    return InkWell(
      onTap: () => _selectPreset(preset),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: selected
              ? PosTheme.accentGreen.withValues(alpha: 0.25)
              : PosTheme.cardDark,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? PosTheme.borderGreen : PosTheme.borderDark,
            width: selected ? 1.6 : 1.0,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (locked) ...[
              const Icon(
                Icons.lock_outline,
                size: 14,
                color: PosTheme.accentAmber,
              ),
              const SizedBox(width: 4),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.bold,
                color: selected ? PosTheme.textWhite : PosTheme.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _kpiCard({
    required String title,
    required String value,
    required String subtitle,
    required Color accent,
  }) {
    return Container(
      width: 245,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PosTheme.panelDark,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: accent.withValues(alpha: 0.55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              color: PosTheme.textMuted,
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Courier',
              fontSize: 20,
              fontWeight: FontWeight.w900,
              color: accent,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5, color: PosTheme.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _sectionContainer({
    required String title,
    required String subtitle,
    required Widget child,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: PosTheme.panelDark,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: PosTheme.borderDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: PosTheme.textWhite,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosTheme.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          child,
        ],
      ),
    );
  }
}
