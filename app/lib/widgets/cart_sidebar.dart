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
        color: Colors.white,
        border: Border(
          left: BorderSide(color: PosTheme.borderMid, width: 1.0),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Ticket / Cart Header (matches reference screenshots)
          Container(
            height: 54,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                bottom: BorderSide(color: PosTheme.borderDark, width: 1),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.receipt_outlined,
                      size: 19,
                      color: PosTheme.textLight,
                    ),
                    const SizedBox(width: 8),
                    Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Ticket',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: PosTheme.textWhite,
                          ),
                        ),
                        Text(
                          '#${provider.nextReceiptPreview}',
                          style: const TextStyle(
                            fontSize: 11,
                            color: PosTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Row(
                  children: [
                    // Square Item Counter Box [ N ] like in reference screenshots
                    Container(
                      constraints: const BoxConstraints(minWidth: 26),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(4),
                        border: Border.all(color: PosTheme.borderLighter),
                      ),
                      child: Text(
                        '${cart.length}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w800,
                          color: PosTheme.textLight,
                        ),
                      ),
                    ),
                    if (cart.isNotEmpty) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Clear Ticket',
                        onPressed: provider.clearCart,
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 20,
                          color: PosTheme.borderRed,
                        ),
                      ),
                    ],
                  ],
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
                            size: 40,
                            color: PosTheme.borderMid,
                          ),
                          SizedBox(height: 10),
                          Text(
                            'No items in ticket',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: PosTheme.textMuted,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            'Tap an item tile on the left to add it to this sale.',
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
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    itemCount: cart.length,
                    separatorBuilder: (_, _) => const Divider(
                      height: 1,
                      color: PosTheme.borderDark,
                    ),
                    itemBuilder: (context, index) {
                      final line = cart[index];
                      return _buildCartLineCard(context, provider, line);
                    },
                  ),
          ),

          // Total & Royal Blue PAY / CHARGE Button
          Container(
            padding: const EdgeInsets.all(14),
            decoration: const BoxDecoration(
              color: Colors.white,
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
                    Row(
                      children: [
                        const Text(
                          'Total',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: PosTheme.textWhite,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(color: PosTheme.borderMid),
                          ),
                          child: Text(
                            '${cart.length}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: PosTheme.textMuted,
                            ),
                          ),
                        ),
                      ],
                    ),
                    Text(
                      MoneyStockFormatter.formatCents(totalCents),
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w900,
                        color: PosTheme.textWhite,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  height: 52,
                  child: ElevatedButton(
                    onPressed: cart.isEmpty ? null : onPay,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: PosTheme.brandBlue,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: const Color(0xFFE2E8F0),
                      disabledForegroundColor: PosTheme.textMuted,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    child: Text(
                      cart.isEmpty
                          ? 'PAY'
                          : 'PAY  ${MoneyStockFormatter.formatCents(totalCents)}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.4,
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

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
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
                    fontWeight: FontWeight.w700,
                    color: PosTheme.textWhite,
                  ),
                ),
              ),
              Text(
                MoneyStockFormatter.formatCents(line.lineTotalCents),
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: PosTheme.textWhite,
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
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '${line.item.formattedPrice}  •  $formattedQty',
                style: const TextStyle(
                  fontSize: 12,
                  color: PosTheme.textMuted,
                ),
              ),
              if (isKg)
                InkWell(
                  onTap: () => _editKiloWeight(context, provider, line),
                  borderRadius: BorderRadius.circular(4),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: PosTheme.brandBlueLight,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(
                        color: PosTheme.brandBlue.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          formattedQty,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: PosTheme.brandBlue,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(
                          Icons.edit_outlined,
                          size: 12,
                          color: PosTheme.brandBlue,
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
                        constraints: const BoxConstraints(minWidth: 42),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          formattedQty,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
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

