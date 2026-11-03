import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/theme.dart';
import '../core/utils/currency_formatter.dart';
import '../models/models.dart';
import '../state/pos_provider.dart';
import 'receipt_dialog.dart';

/// Screen 2: Checkout Modal
/// Adapted from Tinda POS `checkout_dialog.dart`.
///
/// Strict plain scope:
/// - Total due
/// - Quick cash buttons: Exact, ₱100, ₱500, ₱1000 (+ custom amount field)
/// - Payment label: Cash / GCash / Other
/// - Live change due
class CheckoutDialog extends StatefulWidget {
  const CheckoutDialog({super.key});

  @override
  State<CheckoutDialog> createState() => _CheckoutDialogState();
}

class _CheckoutDialogState extends State<CheckoutDialog> {
  String _paymentMethod = PaymentMethodLabel.cash;
  late final TextEditingController _paidController;
  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    final totalCents = context.read<PosProvider>().cartTotalCents;
    _paidController = TextEditingController(
      text: MoneyStockFormatter.formatCentsPlain(totalCents),
    );
  }

  @override
  void dispose() {
    _paidController.dispose();
    super.dispose();
  }

  void _setPaidCents(int cents) {
    setState(() {
      _paidController.text = MoneyStockFormatter.formatCentsPlain(cents);
    });
  }

  Future<void> _confirmSale(PosProvider provider) async {
    if (_isSubmitting) return;
    final totalCents = provider.cartTotalCents;
    final paidCents = _paymentMethod == PaymentMethodLabel.cash
        ? (MoneyStockFormatter.parsePesosToCents(_paidController.text) ?? -1)
        : totalCents;

    if (paidCents < totalCents) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Paid amount must be at least the total due.'),
          backgroundColor: PosTheme.accentRed,
        ),
      );
      return;
    }

    setState(() => _isSubmitting = true);
    try {
      final sale = await provider.checkout(
        paidCents: paidCents,
        paymentMethod: _paymentMethod,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      await showDialog<void>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ReceiptDialog(sale: sale),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Sale failed: $e'),
          backgroundColor: PosTheme.accentRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PosProvider>();
    final totalCents = provider.cartTotalCents;
    final isCash = _paymentMethod == PaymentMethodLabel.cash;
    final enteredPaidCents = isCash
        ? (MoneyStockFormatter.parsePesosToCents(_paidController.text) ?? 0)
        : totalCents;
    final changeCents = enteredPaidCents - totalCents;
    final isSufficient = enteredPaidCents >= totalCents;

    return Dialog(
      backgroundColor: PosTheme.panelDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: PosTheme.borderMid, width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'CHECKOUT',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w900,
                      color: PosTheme.textWhite,
                      letterSpacing: 0.6,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: PosTheme.textMuted),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const Divider(height: 18),

              // Total Due Banner
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: PosTheme.bgDark,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: PosTheme.borderMid),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'TOTAL DUE',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: PosTheme.textMuted,
                      ),
                    ),
                    Text(
                      MoneyStockFormatter.formatCents(totalCents),
                      style: const TextStyle(
                        fontFamily: 'Courier',
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                        color: PosTheme.textWhite,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Payment Label: Cash | GCash | Other
              const Text(
                'PAYMENT LABEL',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: PosTheme.textMuted,
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: PaymentMethodLabel.all.map((method) {
                  final selected = _paymentMethod == method;
                  final accent = method == PaymentMethodLabel.gcash
                      ? PosTheme.borderBlue
                      : (method == PaymentMethodLabel.other
                          ? PosTheme.accentAmber
                          : PosTheme.borderGreen);
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: InkWell(
                        onTap: () {
                          setState(() {
                            _paymentMethod = method;
                            _paidController.text =
                                MoneyStockFormatter.formatCentsPlain(totalCents);
                          });
                        },
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          height: 44,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: selected
                                ? accent.withValues(alpha: 0.22)
                                : PosTheme.tileDark,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: selected ? accent : PosTheme.borderDark,
                              width: selected ? 1.8 : 1.0,
                            ),
                          ),
                          child: Text(
                            PaymentMethodLabel.displayName(method).toUpperCase(),
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w900,
                              color: selected ? PosTheme.textWhite : PosTheme.textMuted,
                            ),
                          ),
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 16),

              if (isCash) ...[
                // Quick Cash Buttons: Exact / ₱100 / ₱500 / ₱1000
                const Text(
                  'QUICK CASH',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: PosTheme.textMuted,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _quickCashButton('Exact', totalCents),
                    const SizedBox(width: 6),
                    _quickCashButton('₱100', 10000),
                    const SizedBox(width: 6),
                    _quickCashButton('₱500', 50000),
                    const SizedBox(width: 6),
                    _quickCashButton('₱1000', 100000),
                  ],
                ),
                const SizedBox(height: 14),

                // Cash Tendered Field
                TextField(
                  controller: _paidController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(
                    fontFamily: 'Courier',
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: PosTheme.textWhite,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Cash Received (₱)',
                    prefixText: '₱ ',
                    prefixStyle: TextStyle(
                      fontFamily: 'Courier',
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: PosTheme.accentAmber,
                    ),
                  ),
                ),
                const SizedBox(height: 14),
              ],

              // Change Due Box
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  color: PosTheme.bgDark,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isSufficient ? PosTheme.borderGreen : PosTheme.borderRed,
                  ),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      isSufficient ? 'CHANGE DUE' : 'SHORT BY',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: isSufficient
                            ? PosTheme.textMuted
                            : const Color(0xFFFCA5A5),
                      ),
                    ),
                    Text(
                      MoneyStockFormatter.formatCents(changeCents.abs()),
                      style: TextStyle(
                        fontFamily: 'Courier',
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: isSufficient
                            ? PosTheme.borderGreen
                            : PosTheme.borderRed,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // Confirm Button
              SizedBox(
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: (_isSubmitting || !isSufficient)
                      ? null
                      : () => _confirmSale(provider),
                  icon: _isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline, size: 22),
                  label: Text(
                    'COMPLETE SALE • ${MoneyStockFormatter.formatCents(totalCents)}',
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _quickCashButton(String label, int cents) {
    final current = MoneyStockFormatter.parsePesosToCents(_paidController.text);
    final selected = current == cents;
    return Expanded(
      child: InkWell(
        onTap: () => _setPaidCents(cents),
        borderRadius: BorderRadius.circular(6),
        child: Container(
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected
                ? PosTheme.accentGreen.withValues(alpha: 0.25)
                : PosTheme.tileDark,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: selected ? PosTheme.borderGreen : PosTheme.borderDark,
              width: selected ? 1.8 : 1.0,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w900,
              color: selected ? PosTheme.borderGreen : PosTheme.textWhite,
            ),
          ),
        ),
      ),
    );
  }
}

