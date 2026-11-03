import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/theme.dart';
import '../core/utils/currency_formatter.dart';
import '../models/models.dart';
import '../screens/kilo_weight_dialog.dart';
import '../state/pos_provider.dart';

/// POS Cart Sidebar adapted from Tinda POS `cart_sidebar.dart`.
/// Strictly plain wholesale scope: itemized lines, quantity editing for `kg` & `pc`,
/// total due, and **Pay** button.
class CartSidebar extends StatelessWidget {
  final VoidCallback onPay;

  const CartSidebar({
    super.key,
    required this.onPay,
  });

  Future<void> _editPieceQuantity(
    BuildContext context,
    PosProvider provider,
    CartLine line,
  ) async {
    final currentPcs = line.qtyMilli ~/ 1000;
    final controller = TextEditingController(text: currentPcs.toString());

    final newPcs = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: PosTheme.panelDark,
        title: Text(
          'Edit Quantity — ${line.item.name}',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Quantity (pieces)',
            suffixText: 'pcs',
          ),
          onSubmitted: (v) {
            final parsed = int.tryParse(v.trim());
            Navigator.of(ctx).pop(parsed);
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              final parsed = int.tryParse(controller.text.trim());
              Navigator.of(ctx).pop(parsed);
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );

    if (newPcs != null) {
      provider.updateCartLineQtyMilli(line.id, newPcs * 1000);
    }
  }

  Future<void> _editKiloWeight(
    BuildContext context,
    PosProvider provider,
    CartLine line,
  ) async {
    final updatedMilli = await showDialog<int>(
      context: context,
      builder: (_) => KiloWeightDialog(
        item: line.item,
        initialQtyMilli: line.qtyMilli,
        confirmVerb: 'UPDATE WEIGHT',
      ),
    );
    if (updatedMilli != null && updatedMilli > 0) {
      provider.updateCartLineQtyMilli(line.id, updatedMilli);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PosProvider>();
    final cart = provider.cart;
    final totalCents = provider.cartTotalCents;

    return Container(
      decoration: const BoxDecoration(
        color: PosTheme.panelReceipt,
        border: Border(
          left: BorderSide(color: PosTheme.borderDark, width: 1.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Cart Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: PosTheme.panelDark,
              border: Border(
                bottom: BorderSide(color: PosTheme.borderDark, width: 1),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'CURRENT SALE',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                        color: PosTheme.textWhite,
                        letterSpacing: 0.6,
                      ),
                    ),
                    Text(
                      'Next Receipt: ${provider.nextReceiptPreview}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: PosTheme.textMuted,
                      ),
                    ),
                  ],
                ),
                if (cart.isNotEmpty)
                  TextButton.icon(
                    onPressed: provider.clearCart,
                    icon: const Icon(
                      Icons.delete_sweep_outlined,
                      size: 18,
                      color: PosTheme.borderRed,
                    ),
                    label: const Text(
                      'Clear',
                      style: TextStyle(color: PosTheme.borderRed, fontSize: 12),
                    ),
                  ),
              ],
            ),
          ),

          // Cart Lines
          Expanded(
            child: cart.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.shopping_basket_outlined,
                            size: 42,
                            color: PosTheme.borderLighter,
                          ),
                          SizedBox(height: 10),
                          Text(
                            'Cart is empty',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: PosTheme.textMuted,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Tap a kilo item to enter weight or tap a piece item to add 1.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              color: PosTheme.textDim,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(10),
                    itemCount: cart.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final line = cart[index];
                      return _buildCartLineCard(context, provider, line);
                    },
                  ),
          ),

          // Total & Pay Button
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              color: PosTheme.panelDark,
              border: Border(
                top: BorderSide(color: PosTheme.borderDark, width: 1.5),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'TOTAL (${cart.length} ${cart.length == 1 ? 'line' : 'lines'})',
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: PosTheme.textMuted,
                      ),
                    ),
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
                const SizedBox(height: 12),
                SizedBox(
                  height: 54,
                  child: ElevatedButton.icon(
                    onPressed: cart.isEmpty ? null : onPay,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: PosTheme.accentGreen,
                      disabledBackgroundColor: PosTheme.tileDark,
                      disabledForegroundColor: PosTheme.textDim,
                    ),
                    icon: const Icon(Icons.payments_outlined, size: 22),
                    label: Text(
                      cart.isEmpty
                          ? 'PAY'
                          : 'PAY • ${MoneyStockFormatter.formatCents(totalCents)}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCartLineCard(
    BuildContext context,
    PosProvider provider,
    CartLine line,
  ) {
    final isKg = line.item.isKg;
    final formattedQty = MoneyStockFormatter.formatQtyMilli(
      line.qtyMilli,
      line.item.unitType,
      fixedDecimals: isKg,
    );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: PosTheme.cardDark,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: PosTheme.borderDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  line.item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: PosTheme.textWhite,
                  ),
                ),
              ),
              Text(
                MoneyStockFormatter.formatCents(line.lineTotalCents),
                style: const TextStyle(
                  fontFamily: 'Courier',
                  fontSize: 14.5,
                  fontWeight: FontWeight.w900,
                  color: PosTheme.borderGreen,
                ),
              ),
              const SizedBox(width: 4),
              InkWell(
                onTap: () => provider.removeCartLine(line.id),
                borderRadius: BorderRadius.circular(4),
                child: const Padding(
                  padding: EdgeInsets.all(4),
                  child: Icon(
                    Icons.close,
                    size: 16,
                    color: PosTheme.textMuted,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '@ ${line.item.formattedPrice}',
                style: const TextStyle(
                  fontSize: 11.5,
                  color: PosTheme.textMuted,
                ),
              ),
              if (isKg)
                InkWell(
                  onTap: () => _editKiloWeight(context, provider, line),
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: PosTheme.accentBlue.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: PosTheme.borderBlue),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.scale_outlined,
                          size: 13,
                          color: PosTheme.borderBlue,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          formattedQty,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: PosTheme.textWhite,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.edit,
                          size: 12,
                          color: PosTheme.borderBlue,
                        ),
                      ],
                    ),
                  ),
                )
              else
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _stepperBtn(
                      icon: Icons.remove,
                      onTap: () => provider.updateCartLineQtyMilli(
                        line.id,
                        line.qtyMilli - 1000,
                      ),
                    ),
                    InkWell(
                      onTap: () => _editPieceQuantity(context, provider, line),
                      child: Container(
                        constraints: const BoxConstraints(minWidth: 46),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          formattedQty,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w900,
                            color: PosTheme.textWhite,
                          ),
                        ),
                      ),
                    ),
                    _stepperBtn(
                      icon: Icons.add,
                      onTap: () => provider.updateCartLineQtyMilli(
                        line.id,
                        line.qtyMilli + 1000,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _stepperBtn({required IconData icon, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        width: 28,
        height: 28,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: PosTheme.tileDark,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: PosTheme.borderMid),
        ),
        child: Icon(icon, size: 15, color: PosTheme.textWhite),
      ),
    );
  }
}

