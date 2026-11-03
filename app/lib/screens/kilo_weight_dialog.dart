import 'package:flutter/material.dart';

import '../core/constants/theme.dart';
import '../core/utils/currency_formatter.dart';
import '../models/models.dart';

enum _KiloEntryMode { byWeightKg, byWeightGrams, byPesoWorth }

/// Wholesale Weight (`kg` or `g`) & "₱ Worth" Dialog for `kg` items.
/// Adapted from Tinda POS `kilo_weight_dialog.dart`.
///
/// Features:
/// - **Kilograms (`kg`):** Accepts `kg` with up to 3 decimals + quick buttons (`0.25`, `0.5`, `1`, `5`, `10`, `25`, `50` kg).
/// - **Grams (`g`):** Accepts integer grams directly (`1 g = 1 qty_milli`) + quick buttons (`50`, `100`, `200`, `250`, `500`, `750`, `1000` g).
/// - **Peso Worth (`₱ Worth`):** Accepts a peso amount ("₱200 worth" -> computes `kg` / `g`).
/// - Line total = `round(price_per_kg_cents * kg)`.
class KiloWeightDialog extends StatefulWidget {
  final PosItem item;
  final int? initialQtyMilli;
  final String confirmVerb;

  const KiloWeightDialog({
    super.key,
    required this.item,
    this.initialQtyMilli,
    this.confirmVerb = 'ADD TO CART',
  });

  @override
  State<KiloWeightDialog> createState() => _KiloWeightDialogState();
}

class _KiloWeightDialogState extends State<KiloWeightDialog> {
  static const List<({String label, int milli})> _quickWeightsKg = [
    (label: '0.25', milli: 250),
    (label: '0.5', milli: 500),
    (label: '1', milli: 1000),
    (label: '5', milli: 5000),
    (label: '10', milli: 10000),
    (label: '25', milli: 25000),
    (label: '50', milli: 50000),
  ];

  static const List<({String label, String grams, int milli})> _quickWeightsGrams = [
    (label: '50g', grams: '50', milli: 50),
    (label: '100g', grams: '100', milli: 100),
    (label: '200g', grams: '200', milli: 200),
    (label: '250g', grams: '250', milli: 250),
    (label: '500g', grams: '500', milli: 500),
    (label: '750g', grams: '750', milli: 750),
    (label: '1000g', grams: '1000', milli: 1000),
  ];

  static const List<({String label, String pesos})> _quickPesos = [
    (label: '₱50', pesos: '50'),
    (label: '₱100', pesos: '100'),
    (label: '₱200', pesos: '200'),
    (label: '₱500', pesos: '500'),
    (label: '₱1,000', pesos: '1000'),
  ];

  _KiloEntryMode _mode = _KiloEntryMode.byWeightKg;
  String _buffer = '1';
  bool _replaceOnNextKey = true;

  @override
  void initState() {
    super.initState();
    if (widget.initialQtyMilli != null && widget.initialQtyMilli! > 0) {
      _buffer = MoneyStockFormatter.formatQtyMilli(
        widget.initialQtyMilli!,
        UnitType.kg,
        includeUnit: false,
      );
    } else {
      _buffer = '1';
    }
    _replaceOnNextKey = true;
  }

  int get _computedQtyMilli {
    switch (_mode) {
      case _KiloEntryMode.byWeightKg:
        return MoneyStockFormatter.parseQtyToMilli(
              _buffer,
              UnitType.kg,
              allowZero: true,
            ) ??
            0;
      case _KiloEntryMode.byWeightGrams:
        return MoneyStockFormatter.parseGramsToMilli(
              _buffer,
              allowZero: true,
            ) ??
            0;
      case _KiloEntryMode.byPesoWorth:
        final targetCents = MoneyStockFormatter.parsePesosToCents(_buffer) ?? 0;
        return MoneyStockFormatter.computeKgMilliFromPesoCents(
          targetPesoCents: targetCents,
          pricePerKgCents: widget.item.priceCents,
        );
    }
  }

  int get _computedLineTotalCents {
    return MoneyStockFormatter.computeLineTotalCents(
      unitPriceCents: widget.item.priceCents,
      qtyMilli: _computedQtyMilli,
    );
  }

  void _switchMode(_KiloEntryMode nextMode) {
    if (_mode == nextMode) return;
    final currentMilli = _computedQtyMilli;
    setState(() {
      _mode = nextMode;
      if (nextMode == _KiloEntryMode.byWeightKg) {
        _buffer = currentMilli > 0
            ? MoneyStockFormatter.formatQtyMilli(
                currentMilli,
                UnitType.kg,
                includeUnit: false,
              )
            : '1';
      } else if (nextMode == _KiloEntryMode.byWeightGrams) {
        _buffer = currentMilli > 0 ? currentMilli.toString() : '250';
      } else {
        _buffer = '200';
      }
      _replaceOnNextKey = true;
    });
  }

  void _selectQuickKg(String kgText) {
    setState(() {
      _mode = _KiloEntryMode.byWeightKg;
      _buffer = kgText;
      _replaceOnNextKey = true;
    });
  }

  void _selectQuickGrams(String gramsText) {
    setState(() {
      _mode = _KiloEntryMode.byWeightGrams;
      _buffer = gramsText;
      _replaceOnNextKey = true;
    });
  }

  void _selectQuickPeso(String pesoText) {
    setState(() {
      _mode = _KiloEntryMode.byPesoWorth;
      _buffer = pesoText;
      _replaceOnNextKey = true;
    });
  }

  void _pressKey(String token) {
    if (_mode == _KiloEntryMode.byWeightGrams && token == '.') {
      // Grams are whole integers
      return;
    }
    final maxDecimals = _mode == _KiloEntryMode.byWeightKg
        ? 3
        : (_mode == _KiloEntryMode.byPesoWorth ? 2 : 0);

    setState(() {
      var current = _replaceOnNextKey ? '' : _buffer;
      _replaceOnNextKey = false;

      if (token == '.') {
        if (current.contains('.')) return;
        current = current.isEmpty ? '0.' : '$current.';
      } else {
        if (current == '0') {
          current = token == '00' ? '0' : token;
        } else {
          final candidate = '$current$token';
          final parts = candidate.split('.');
          final maxWholeDigits = _mode == _KiloEntryMode.byWeightGrams ? 7 : 6;
          if (parts[0].length > maxWholeDigits) return;
          if (parts.length == 2 && parts[1].length > maxDecimals) {
            final allowed =
                maxDecimals - (current.split('.').elementAtOrNull(1)?.length ?? 0);
            if (allowed <= 0) return;
            current = '$current${token.substring(0, allowed)}';
          } else {
            current = candidate;
          }
        }
      }
      _buffer = current.isEmpty ? '0' : current;
    });
  }

  void _backspace() {
    setState(() {
      _replaceOnNextKey = false;
      if (_buffer.length <= 1) {
        _buffer = '0';
      } else {
        _buffer = _buffer.substring(0, _buffer.length - 1);
      }
    });
  }

  void _clear() {
    setState(() {
      _replaceOnNextKey = false;
      _buffer = '0';
    });
  }

  void _confirm() {
    final milli = _computedQtyMilli;
    if (milli <= 0) return;
    Navigator.of(context).pop(milli);
  }

  @override
  Widget build(BuildContext context) {
    final qtyMilli = _computedQtyMilli;
    final totalCents = _computedLineTotalCents;
    final formattedKg = MoneyStockFormatter.formatQtyMilli(
      qtyMilli,
      UnitType.kg,
      fixedDecimals: true,
    );
    final formattedGrams = MoneyStockFormatter.formatGramsMilli(qtyMilli);
    final imgBytes = widget.item.imageBytes;

    final accentColor = _mode == _KiloEntryMode.byWeightKg
        ? PosTheme.borderGreen
        : (_mode == _KiloEntryMode.byWeightGrams
            ? PosTheme.accentAmber
            : PosTheme.borderBlue);

    return Dialog(
      backgroundColor: PosTheme.panelDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: PosTheme.borderMid, width: 1.5),
      ),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 600),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                children: [
                  if (imgBytes != null) ...[
                    Container(
                      width: 44,
                      height: 44,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: PosTheme.bgDark,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: PosTheme.borderMid),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: Image.memory(
                          imgBytes,
                          fit: BoxFit.contain,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: PosTheme.accentBlue.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: PosTheme.borderBlue),
                    ),
                    child: const Text(
                      'WEIGHT ITEM',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: PosTheme.borderBlue,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.item.name,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w900,
                            color: PosTheme.textWhite,
                          ),
                        ),
                        Text(
                          '${MoneyStockFormatter.formatCents(widget.item.priceCents)} / kg  •  Stock: ${widget.item.stockBadgeText}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: widget.item.isOutOfStock
                                ? const Color(0xFFFCA5A5)
                                : (widget.item.isLowStock
                                    ? PosTheme.accentAmber
                                    : PosTheme.textMuted),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: PosTheme.textMuted),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // 3-Way Mode Switcher: Kilograms (kg) | Grams (g) | Peso Worth (₱)
              Row(
                children: [
                  Expanded(
                    child: _buildModeTab(
                      label: 'Kilo (kg)',
                      icon: Icons.scale_outlined,
                      selected: _mode == _KiloEntryMode.byWeightKg,
                      activeColor: PosTheme.borderGreen,
                      onTap: () => _switchMode(_KiloEntryMode.byWeightKg),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _buildModeTab(
                      label: 'Grams (g)',
                      icon: Icons.grain_outlined,
                      selected: _mode == _KiloEntryMode.byWeightGrams,
                      activeColor: PosTheme.accentAmber,
                      onTap: () => _switchMode(_KiloEntryMode.byWeightGrams),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _buildModeTab(
                      label: '₱ Worth',
                      icon: Icons.payments_outlined,
                      selected: _mode == _KiloEntryMode.byPesoWorth,
                      activeColor: PosTheme.borderBlue,
                      onTap: () => _switchMode(_KiloEntryMode.byPesoWorth),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Quick Presets Row
              if (_mode == _KiloEntryMode.byWeightKg) ...[
                const Text(
                  'QUICK WEIGHTS (KILOGRAMS)',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: PosTheme.textMuted,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: _quickWeightsKg.map((preset) {
                    final isSelected = qtyMilli == preset.milli;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: InkWell(
                          onTap: () => _selectQuickKg(preset.label),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? PosTheme.accentGreen.withValues(alpha: 0.35)
                                  : PosTheme.cardDark,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isSelected
                                    ? PosTheme.borderGreen
                                    : PosTheme.borderDark,
                                width: isSelected ? 1.8 : 1.0,
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  preset.label,
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w900,
                                    color: isSelected
                                        ? PosTheme.borderGreen
                                        : PosTheme.textWhite,
                                  ),
                                ),
                                const Text(
                                  'kg',
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    color: PosTheme.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ] else if (_mode == _KiloEntryMode.byWeightGrams) ...[
                const Text(
                  'QUICK WEIGHTS (GRAMS — 1,000 g = 1 kg)',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: PosTheme.textMuted,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: _quickWeightsGrams.map((preset) {
                    final isSelected = qtyMilli == preset.milli;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: InkWell(
                          onTap: () => _selectQuickGrams(preset.grams),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 9),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? PosTheme.accentAmber.withValues(alpha: 0.28)
                                  : PosTheme.cardDark,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isSelected
                                    ? PosTheme.accentAmber
                                    : PosTheme.borderDark,
                                width: isSelected ? 1.8 : 1.0,
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  preset.grams,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w900,
                                    color: isSelected
                                        ? PosTheme.accentAmber
                                        : PosTheme.textWhite,
                                  ),
                                ),
                                const Text(
                                  'grams',
                                  style: TextStyle(
                                    fontSize: 9,
                                    color: PosTheme.textMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ] else ...[
                const Text(
                  'QUICK PESO WORTH',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: PosTheme.textMuted,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: _quickPesos.map((preset) {
                    final selected = _buffer == preset.pesos;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        child: InkWell(
                          onTap: () => _selectQuickPeso(preset.pesos),
                          borderRadius: BorderRadius.circular(6),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 10),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: selected
                                  ? PosTheme.accentBlue.withValues(alpha: 0.3)
                                  : PosTheme.cardDark,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: selected
                                    ? PosTheme.borderBlue
                                    : PosTheme.borderDark,
                                width: selected ? 1.8 : 1.0,
                              ),
                            ),
                            child: Text(
                              preset.label,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w900,
                                color: selected
                                    ? PosTheme.borderBlue
                                    : PosTheme.textWhite,
                              ),
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
              const SizedBox(height: 12),

              // Digital Readout Box
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.black,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: accentColor, width: 1.5),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _mode == _KiloEntryMode.byWeightKg
                              ? 'ENTERED KILOGRAMS ($formattedGrams)'
                              : (_mode == _KiloEntryMode.byWeightGrams
                                  ? 'ENTERED GRAMS (= $formattedKg)'
                                  : 'TARGET PESO AMOUNT'),
                          style: const TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: PosTheme.textMuted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _mode == _KiloEntryMode.byWeightKg
                              ? '$_buffer kg'
                              : (_mode == _KiloEntryMode.byWeightGrams
                                  ? '$_buffer g'
                                  : '₱$_buffer'),
                          style: TextStyle(
                            fontFamily: 'Courier',
                            fontSize: 26,
                            fontWeight: FontWeight.w900,
                            color: accentColor,
                          ),
                        ),
                      ],
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          _mode == _KiloEntryMode.byPesoWorth
                              ? 'COMPUTED: $formattedKg ($formattedGrams)'
                              : 'LINE TOTAL',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: PosTheme.accentAmber,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          MoneyStockFormatter.formatCents(totalCents),
                          style: const TextStyle(
                            fontFamily: 'Courier',
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: PosTheme.textWhite,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              // Numeric Touch Keypad
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: PosTheme.panelDarkAlt,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: PosTheme.borderDark),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        _keypadDigit('7'),
                        const SizedBox(width: 6),
                        _keypadDigit('8'),
                        const SizedBox(width: 6),
                        _keypadDigit('9'),
                        const SizedBox(width: 6),
                        _keypadAction('CLR', _clear, PosTheme.borderRed),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        _keypadDigit('4'),
                        const SizedBox(width: 6),
                        _keypadDigit('5'),
                        const SizedBox(width: 6),
                        _keypadDigit('6'),
                        const SizedBox(width: 6),
                        _keypadAction('⌫', _backspace, PosTheme.accentAmber),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        _keypadDigit('1'),
                        const SizedBox(width: 6),
                        _keypadDigit('2'),
                        const SizedBox(width: 6),
                        _keypadDigit('3'),
                        const SizedBox(width: 6),
                        _mode == _KiloEntryMode.byWeightGrams
                            ? _keypadDigit('000')
                            : _keypadDigit('.'),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        _keypadDigit('0', flex: 2),
                        const SizedBox(width: 6),
                        _keypadDigit('00', flex: 2),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // Action Bar
              Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: OutlinedButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PosTheme.textLight,
                        side: const BorderSide(color: PosTheme.borderMid),
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: const Text('CANCEL'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 4,
                    child: ElevatedButton.icon(
                      onPressed: qtyMilli > 0 ? _confirm : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: PosTheme.accentGreen,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      icon: const Icon(Icons.check_circle_outline, size: 19),
                      label: Text(
                        _mode == _KiloEntryMode.byWeightGrams
                            ? '${widget.confirmVerb} • $formattedGrams / $formattedKg (${MoneyStockFormatter.formatCents(totalCents)})'
                            : '${widget.confirmVerb} • $formattedKg (${MoneyStockFormatter.formatCents(totalCents)})',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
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

  Widget _buildModeTab({
    required String label,
    required IconData icon,
    required bool selected,
    required Color activeColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: selected ? activeColor.withValues(alpha: 0.18) : PosTheme.cardDark,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? activeColor : PosTheme.borderDark,
            width: selected ? 1.6 : 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? activeColor : PosTheme.textMuted,
            ),
            const SizedBox(width: 5),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: selected ? PosTheme.textWhite : PosTheme.textMuted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _keypadDigit(String token, {int flex = 1}) {
    return Expanded(
      flex: flex,
      child: InkWell(
        onTap: () => _pressKey(token),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: PosTheme.tileDark,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: PosTheme.borderDark),
          ),
          child: Text(
            token,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: PosTheme.textWhite,
            ),
          ),
        ),
      ),
    );
  }

  Widget _keypadAction(String label, VoidCallback onTap, Color color) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: color.withValues(alpha: 0.6)),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
        ),
      ),
    );
  }
}
