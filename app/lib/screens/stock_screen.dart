import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/theme.dart';
import '../core/utils/business_date.dart';
import '../core/utils/currency_formatter.dart';
import '../models/models.dart';
import '../state/pos_provider.dart';
import '../widgets/pin_pad.dart';

enum _StockFilter { all, low, out }

/// Screen 5: Stock Management
/// - Search & All / Low / Out filter
/// - "+ Add stock" (kg or pcs) -> atomic delta + `restock` movement
/// - "Set actual count" -> atomic `delta = counted - current` + `count` movement
/// - "History" -> per-item movement log
class StockScreen extends StatefulWidget {
  const StockScreen({super.key});

  @override
  State<StockScreen> createState() => _StockScreenState();
}

class _StockScreenState extends State<StockScreen> {
  final TextEditingController _searchController = TextEditingController();
  _StockFilter _filter = _StockFilter.all;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _openAddStockDialog(PosItem item) async {
    await PinGateDialog.guard(
      context,
      actionTitle: 'Add Stock — ${item.name}',
      restrictionEnabled: context.read<PosProvider>().restrictions.lockStock,
      onAuthorized: () => _showAddStockModal(item),
    );
  }

  Future<void> _showAddStockModal(PosItem item) async {
    final qtyController = TextEditingController();
    final noteController = TextEditingController();
    var useGrams = false;
    String? errorText;

    final confirmed = await showDialog<({int deltaMilli, String note})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: PosTheme.panelDark,
          title: Text(
            '+ Add Stock — ${item.name}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
          ),
          content: SizedBox(
            width: 410,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Current stock: ${MoneyStockFormatter.formatQtyMilli(item.stockMilli, item.unitType, fixedDecimals: item.isKg)}${item.isKg ? ' (${MoneyStockFormatter.formatGramsMilli(item.stockMilli)})' : ''}',
                  style: const TextStyle(fontSize: 13, color: PosTheme.textMuted),
                ),
                if (item.isKg) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      const Text(
                        'Enter in:',
                        style: TextStyle(fontSize: 12, color: PosTheme.textMuted),
                      ),
                      const SizedBox(width: 10),
                      ChoiceChip(
                        label: const Text('Kilograms (kg)'),
                        selected: !useGrams,
                        onSelected: (v) {
                          if (v) {
                            setModalState(() {
                              useGrams = false;
                              errorText = null;
                            });
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        label: const Text('Grams (g)'),
                        selected: useGrams,
                        onSelected: (v) {
                          if (v) {
                            setModalState(() {
                              useGrams = true;
                              errorText = null;
                            });
                          }
                        },
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: qtyController,
                  autofocus: true,
                  keyboardType: TextInputType.numberWithOptions(
                    decimal: item.isKg && !useGrams,
                  ),
                  decoration: InputDecoration(
                    labelText: item.isKg
                        ? (useGrams
                            ? 'Quantity to Add (grams)'
                            : 'Quantity to Add (kg, up to 3 decimals)')
                        : 'Quantity to Add (pieces)',
                    suffixText: item.isKg ? (useGrams ? 'g' : 'kg') : 'pcs',
                    errorText: errorText,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: noteController,
                  decoration: const InputDecoration(
                    labelText: 'Note (Optional)',
                    hintText: 'e.g. Morning delivery - 5 sacks',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              onPressed: () {
                final milli = (item.isKg && useGrams)
                    ? MoneyStockFormatter.parseGramsToMilli(qtyController.text)
                    : MoneyStockFormatter.parseQtyToMilli(
                        qtyController.text,
                        item.unitType,
                      );
                if (milli == null || milli <= 0) {
                  setModalState(() {
                    errorText = item.isKg
                        ? (useGrams
                            ? 'Enter a positive whole number of grams.'
                            : 'Enter a positive kg weight (max 3 decimals).')
                        : 'Enter a positive whole number of pieces.';
                  });
                  return;
                }
                Navigator.of(ctx).pop((
                  deltaMilli: milli,
                  note: noteController.text.trim(),
                ));
              },
              child: const Text('ADD STOCK'),
            ),
          ],
        ),
      ),
    );

    if (confirmed == null || !mounted) return;
    await context.read<PosProvider>().addStock(
          itemId: item.id,
          deltaMilli: confirmed.deltaMilli,
          note: confirmed.note,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Added ${MoneyStockFormatter.formatQtyMilli(confirmed.deltaMilli, item.unitType)} to ${item.name}.',
        ),
      ),
    );
  }

  Future<void> _openSetActualCountDialog(PosItem item) async {
    await PinGateDialog.guard(
      context,
      actionTitle: 'Set Actual Count — ${item.name}',
      restrictionEnabled: context.read<PosProvider>().restrictions.lockStock,
      onAuthorized: () => _showSetActualCountModal(item),
    );
  }

  Future<void> _showSetActualCountModal(PosItem item) async {
    final qtyController = TextEditingController(
      text: MoneyStockFormatter.formatQtyMilli(
        item.stockMilli < 0 ? 0 : item.stockMilli,
        item.unitType,
        includeUnit: false,
      ),
    );
    final noteController = TextEditingController();
    var useGrams = false;
    String? errorText;

    final confirmed = await showDialog<({int countedMilli, String note})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final parsedCount = (item.isKg && useGrams)
              ? MoneyStockFormatter.parseGramsToMilli(
                  qtyController.text,
                  allowZero: true,
                  allowNegative: false,
                )
              : MoneyStockFormatter.parseQtyToMilli(
                  qtyController.text,
                  item.unitType,
                  allowZero: true,
                  allowNegative: false,
                );
          final previewDelta =
              parsedCount != null ? parsedCount - item.stockMilli : null;

          return AlertDialog(
            backgroundColor: PosTheme.panelDark,
            title: Text(
              'Set Actual Count — ${item.name}',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Current recorded stock: ${MoneyStockFormatter.formatQtyMilli(item.stockMilli, item.unitType, fixedDecimals: item.isKg)}${item.isKg ? ' (${MoneyStockFormatter.formatGramsMilli(item.stockMilli)})' : ''}',
                    style: const TextStyle(
                      fontSize: 13,
                      color: PosTheme.textMuted,
                    ),
                  ),
                  if (item.isKg) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        const Text(
                          'Count in:',
                          style: TextStyle(fontSize: 12, color: PosTheme.textMuted),
                        ),
                        const SizedBox(width: 10),
                        ChoiceChip(
                          label: const Text('Kilograms (kg)'),
                          selected: !useGrams,
                          onSelected: (v) {
                            if (v && useGrams) {
                              final currentVal =
                                  MoneyStockFormatter.parseGramsToMilli(
                                    qtyController.text,
                                    allowZero: true,
                                  );
                              setModalState(() {
                                useGrams = false;
                                errorText = null;
                                if (currentVal != null) {
                                  qtyController.text =
                                      MoneyStockFormatter.formatQtyMilli(
                                        currentVal,
                                        UnitType.kg,
                                        includeUnit: false,
                                      );
                                }
                              });
                            }
                          },
                        ),
                        const SizedBox(width: 8),
                        ChoiceChip(
                          label: const Text('Grams (g)'),
                          selected: useGrams,
                          onSelected: (v) {
                            if (v && !useGrams) {
                              final currentVal =
                                  MoneyStockFormatter.parseQtyToMilli(
                                    qtyController.text,
                                    UnitType.kg,
                                    allowZero: true,
                                  );
                              setModalState(() {
                                useGrams = true;
                                errorText = null;
                                if (currentVal != null) {
                                  qtyController.text = currentVal.toString();
                                }
                              });
                            }
                          },
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: qtyController,
                    autofocus: true,
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: item.isKg && !useGrams,
                    ),
                    onChanged: (_) => setModalState(() => errorText = null),
                    decoration: InputDecoration(
                      labelText: item.isKg
                          ? (useGrams
                              ? 'Actual Physical Count (grams)'
                              : 'Actual Physical Count (kg, up to 3 decimals)')
                          : 'Actual Physical Count (pieces)',
                      suffixText: item.isKg ? (useGrams ? 'g' : 'kg') : 'pcs',
                      errorText: errorText,
                    ),
                  ),
                  if (previewDelta != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: PosTheme.bgDark,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: PosTheme.borderMid),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Adjustment Delta (counted − current):',
                            style: TextStyle(
                              fontSize: 12,
                              color: PosTheme.textMuted,
                            ),
                          ),
                          Text(
                            MoneyStockFormatter.formatQtyMilli(
                              previewDelta,
                              item.unitType,
                              fixedDecimals: item.isKg,
                              showPlusSign: true,
                            ),
                            style: TextStyle(
                              fontFamily: 'Courier',
                              fontSize: 13.5,
                              fontWeight: FontWeight.w900,
                              color: previewDelta >= 0
                                  ? PosTheme.borderGreen
                                  : PosTheme.accentAmber,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: noteController,
                    decoration: const InputDecoration(
                      labelText: 'Reason / Note (Optional)',
                      hintText: 'e.g. End-of-week physical sack count',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('CANCEL'),
              ),
              ElevatedButton(
                onPressed: () {
                  final counted = (item.isKg && useGrams)
                      ? MoneyStockFormatter.parseGramsToMilli(
                          qtyController.text,
                          allowZero: true,
                          allowNegative: false,
                        )
                      : MoneyStockFormatter.parseQtyToMilli(
                          qtyController.text,
                          item.unitType,
                          allowZero: true,
                          allowNegative: false,
                        );
                  if (counted == null || counted < 0) {
                    setModalState(() {
                      errorText = item.isKg
                          ? (useGrams
                              ? 'Enter a valid non-negative gram count.'
                              : 'Enter a valid non-negative kg count (max 3 decimals).')
                          : 'Enter a valid non-negative whole piece count.';
                    });
                    return;
                  }
                  Navigator.of(ctx).pop((
                    countedMilli: counted,
                    note: noteController.text.trim(),
                  ));
                },
                child: const Text('SAVE COUNT'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed == null || !mounted) return;
    await context.read<PosProvider>().setActualCount(
          itemId: item.id,
          countedMilli: confirmed.countedMilli,
          note: confirmed.note,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Updated physical count for ${item.name}.')),
    );
  }

  Future<void> _showMovementHistory(PosItem item) async {
    final movements =
        await context.read<PosProvider>().db.getMovementsForItem(item.id);
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: PosTheme.panelDark,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: const BorderSide(color: PosTheme.borderMid, width: 1.5),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560, maxHeight: 540),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Stock History — ${item.name}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 16.5,
                              fontWeight: FontWeight.bold,
                              color: PosTheme.textWhite,
                            ),
                          ),
                          Text(
                            'Current: ${MoneyStockFormatter.formatQtyMilli(item.stockMilli, item.unitType, fixedDecimals: item.isKg)}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: PosTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: PosTheme.textMuted),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                const Divider(height: 16),
                Expanded(
                  child: movements.isEmpty
                      ? const Center(
                          child: Text(
                            'No stock movements recorded yet.',
                            style: TextStyle(color: PosTheme.textMuted),
                          ),
                        )
                      : ListView.separated(
                          itemCount: movements.length,
                          separatorBuilder: (_, _) =>
                              const Divider(height: 1, color: PosTheme.borderDark),
                          itemBuilder: (context, idx) {
                            final m = movements[idx];
                            final isPositive = m.deltaMilli >= 0;
                            return Padding(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              child: Row(
                                children: [
                                  Container(
                                    width: 72,
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 3,
                                      horizontal: 6,
                                    ),
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: PosTheme.tileDark,
                                      borderRadius: BorderRadius.circular(4),
                                      border: Border.all(color: PosTheme.borderMid),
                                    ),
                                    child: Text(
                                      m.type.toUpperCase(),
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w900,
                                        color: PosTheme.textLight,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          BusinessDateUtil.formatDisplayDateTime(
                                            m.createdAt,
                                          ),
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: PosTheme.textLight,
                                          ),
                                        ),
                                        if (m.note != null &&
                                            m.note!.trim().isNotEmpty)
                                          Text(
                                            m.note!,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                              color: PosTheme.textMuted,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    MoneyStockFormatter.formatQtyMilli(
                                      m.deltaMilli,
                                      item.unitType,
                                      fixedDecimals: item.isKg,
                                      showPlusSign: true,
                                    ),
                                    style: TextStyle(
                                      fontFamily: 'Courier',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: isPositive
                                          ? PosTheme.borderGreen
                                          : PosTheme.borderRed,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PosProvider>();
    var items = provider.activeItems;

    if (_filter == _StockFilter.low) {
      items = items
          .where((i) => i.stockMilli <= i.lowStockMilli)
          .toList();
    } else if (_filter == _StockFilter.out) {
      items = items.where((i) => i.stockMilli <= 0).toList();
    }

    final q = _searchController.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      items = items
          .where(
            (i) =>
                i.name.toLowerCase().contains(q) ||
                (i.category ?? '').toLowerCase().contains(q),
          )
          .toList();
    }

    final lowOrOutCount = provider.activeItems
        .where((i) => i.stockMilli <= i.lowStockMilli)
        .length;
    final outCount =
        provider.activeItems.where((i) => i.stockMilli <= 0).length;

    return Column(
      children: [
        // Filter & Search Bar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            color: PosTheme.headerDark,
            border: Border(
              bottom: BorderSide(color: PosTheme.borderDark, width: 1),
            ),
          ),
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 280,
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search stock items...',
                    prefixIcon: const Icon(Icons.search, size: 19),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 17),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          )
                        : null,
                  ),
                ),
              ),
              _buildFilterChip(
                label: 'All (${provider.activeItems.length})',
                selected: _filter == _StockFilter.all,
                color: PosTheme.borderGreen,
                onTap: () => setState(() => _filter = _StockFilter.all),
              ),
              _buildFilterChip(
                label: 'Low / Out ($lowOrOutCount)',
                selected: _filter == _StockFilter.low,
                color: PosTheme.accentAmber,
                onTap: () => setState(() => _filter = _StockFilter.low),
              ),
              _buildFilterChip(
                label: 'Out Only ($outCount)',
                selected: _filter == _StockFilter.out,
                color: PosTheme.borderRed,
                onTap: () => setState(() => _filter = _StockFilter.out),
              ),
            ],
          ),
        ),

        Expanded(
          child: items.isEmpty
              ? const Center(
                  child: Text(
                    'No matching items.',
                    style: TextStyle(color: PosTheme.textMuted, fontSize: 15),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _buildStockRow(items[index]),
                ),
        ),
      ],
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool selected,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? color.withValues(alpha: 0.22) : PosTheme.cardDark,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? color : PosTheme.borderDark,
            width: selected ? 1.6 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: selected ? PosTheme.textWhite : PosTheme.textMuted,
          ),
        ),
      ),
    );
  }

  Widget _buildStockRow(PosItem item) {
    Color statusColor = PosTheme.borderGreen;
    String statusTag = 'OK';
    if (item.isOutOfStock) {
      statusColor = PosTheme.borderRed;
      statusTag = 'OUT';
    } else if (item.isLowStock) {
      statusColor = PosTheme.accentAmber;
      statusTag = 'LOW';
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: PosTheme.panelDark,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: item.isOutOfStock
              ? PosTheme.borderRed.withValues(alpha: 0.7)
              : (item.isLowStock
                  ? PosTheme.accentAmber.withValues(alpha: 0.6)
                  : PosTheme.borderDark),
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 10,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 220),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: statusColor),
                      ),
                      child: Text(
                        statusTag,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w900,
                          color: statusColor,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      item.name,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: PosTheme.textWhite,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${item.category ?? 'General'} • Alert at ≤ ${MoneyStockFormatter.formatQtyMilli(item.lowStockMilli, item.unitType)}',
                  style: const TextStyle(fontSize: 12, color: PosTheme.textMuted),
                ),
              ],
            ),
          ),

          // Current Stock Readout
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: PosTheme.bgDark,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: statusColor.withValues(alpha: 0.7)),
            ),
            child: Text(
              MoneyStockFormatter.formatQtyMilli(
                item.stockMilli,
                item.unitType,
                fixedDecimals: item.isKg,
              ),
              style: TextStyle(
                fontFamily: 'Courier',
                fontSize: 17,
                fontWeight: FontWeight.w900,
                color: item.isOutOfStock
                    ? PosTheme.borderRed
                    : (item.isLowStock
                        ? PosTheme.accentAmber
                        : PosTheme.textWhite),
              ),
            ),
          ),

          // Actions: + Add stock, Set actual count, History
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () => _openAddStockDialog(item),
                style: ElevatedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                icon: const Icon(Icons.add, size: 17),
                label: const Text('Add stock'),
              ),
              OutlinedButton.icon(
                onPressed: () => _openSetActualCountDialog(item),
                style: OutlinedButton.styleFrom(
                  foregroundColor: PosTheme.accentAmber,
                  side: const BorderSide(color: PosTheme.accentAmber),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                icon: const Icon(Icons.fact_check_outlined, size: 17),
                label: const Text('Set actual count'),
              ),
              OutlinedButton.icon(
                onPressed: () => _showMovementHistory(item),
                style: OutlinedButton.styleFrom(
                  foregroundColor: PosTheme.textLight,
                  side: const BorderSide(color: PosTheme.borderMid),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                icon: const Icon(Icons.history, size: 17),
                label: const Text('History'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

