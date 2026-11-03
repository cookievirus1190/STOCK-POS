import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/theme.dart';
import '../core/utils/currency_formatter.dart';
import '../models/models.dart';
import '../state/pos_provider.dart';
import '../widgets/cart_sidebar.dart';
import '../widgets/end_of_day_dialog.dart';
import '../widgets/item_card.dart';
import 'checkout_dialog.dart';
import 'kilo_weight_dialog.dart';

/// Screen 1: Main Wholesale POS Counter Screen
/// Adapted from Tinda POS `pos_screen.dart`.
///
/// Contains ONLY:
/// - Category tabs (+ quick search filter)
/// - Item grid with live stock badges
/// - Cart sidebar with **Pay** button
/// (Never displays cloud sync status on the POS screen.)
class PosScreen extends StatefulWidget {
  final VoidCallback onNavigateToItems;

  const PosScreen({
    super.key,
    required this.onNavigateToItems,
  });

  @override
  State<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends State<PosScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _showCartOnCompact = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _handleTileTap(PosProvider provider, PosItem item) async {
    if (item.isKg) {
      final grams = await showDialog<int>(
        context: context,
        builder: (_) => KiloWeightDialog(item: item),
      );
      if (grams != null && grams > 0) {
        provider.addKgItemToCart(item, qtyMilli: grams);
      }
    } else {
      provider.addPieceItemToCart(item, pieces: 1);
    }
  }

  void _openCheckout() {
    final provider = context.read<PosProvider>();
    if (provider.isTodayClosed) {
      EndOfDayDialog.show(context);
      return;
    }
    showDialog<void>(
      context: context,
      builder: (_) => const CheckoutDialog(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PosProvider>();

    return LayoutBuilder(
      builder: (context, constraints) {
        final isTabletWide = constraints.maxWidth >= 780;

        if (isTabletWide) {
          final cartWidth = (constraints.maxWidth * 0.34).clamp(320.0, 420.0);
          return Row(
            children: [
              Expanded(child: _buildCatalogArea(provider)),
              SizedBox(
                width: cartWidth,
                child: CartSidebar(onPay: _openCheckout),
              ),
            ],
          );
        }

        // Compact / Portrait tablet fallback
        return Column(
          children: [
            Expanded(
              child: _showCartOnCompact
                  ? CartSidebar(onPay: _openCheckout)
                  : _buildCatalogArea(provider),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: const BoxDecoration(
                color: PosTheme.headerDark,
                border: Border(
                  top: BorderSide(color: PosTheme.borderDark, width: 1.5),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => setState(
                        () => _showCartOnCompact = !_showCartOnCompact,
                      ),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PosTheme.textWhite,
                        side: const BorderSide(color: PosTheme.borderLighter),
                        minimumSize: const Size.fromHeight(46),
                      ),
                      icon: Icon(
                        _showCartOnCompact
                            ? Icons.grid_view_outlined
                            : Icons.shopping_cart_outlined,
                      ),
                      label: Text(
                        _showCartOnCompact
                            ? 'BACK TO ITEMS'
                            : 'CART (${provider.cart.length})',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: provider.cart.isEmpty ? null : _openCheckout,
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(46),
                      ),
                      icon: const Icon(Icons.payments_outlined),
                      label: Text(
                        'PAY ${MoneyStockFormatter.formatCents(provider.cartTotalCents)}',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildCatalogArea(PosProvider provider) {
    final categories = provider.categories;
    final items = provider.filteredPosItems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (provider.isTodayClosed)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: const BoxDecoration(
              color: Color(0xFFFEF3C7),
              border: Border(
                bottom: BorderSide(color: Color(0xFFF59E0B), width: 1.2),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.lock_outline,
                  color: Color(0xFFB45309),
                  size: 18,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'End-of-Day completed: Sales for ${provider.todayBusinessDate} are locked (${MoneyStockFormatter.formatCents(provider.todayClosure!.totalSalesCents)}).',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => EndOfDayDialog.show(context),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF92400E),
                    side: const BorderSide(color: Color(0xFFD97706)),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                  ),
                  icon: const Icon(Icons.lock_open, size: 15),
                  label: const Text(
                    'EOD / REOPEN',
                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ],
            ),
          ),

        // Top Search & Category Bar (Clean Commercial White Header)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(
              bottom: BorderSide(color: PosTheme.borderDark, width: 1),
            ),
          ),
          child: Row(
            children: [
              // Clean Search Input on Left (like reference image 2)
              SizedBox(
                width: 220,
                height: 38,
                child: TextField(
                  controller: _searchController,
                  onChanged: provider.setPosSearchQuery,
                  style: const TextStyle(fontSize: 13.5),
                  decoration: InputDecoration(
                    hintText: 'Search All Items',
                    fillColor: const Color(0xFFF8FAFC),
                    prefixIcon: const Icon(
                      Icons.search,
                      size: 18,
                      color: PosTheme.textMuted,
                    ),
                    suffixIcon: provider.posSearchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 16),
                            padding: EdgeInsets.zero,
                            onPressed: () {
                              _searchController.clear();
                              provider.setPosSearchQuery('');
                            },
                          )
                        : null,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ),
              const SizedBox(width: 12),

              // Smooth Category Tabs
              Expanded(
                child: SizedBox(
                  height: 38,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: categories.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 6),
                    itemBuilder: (context, index) {
                      final cat = categories[index];
                      final isSelected = provider.selectedCategory == cat;

                      return InkWell(
                        onTap: () => provider.selectCategory(cat),
                        borderRadius: BorderRadius.circular(6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: isSelected
                                ? PosTheme.brandBlue
                                : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                              color: isSelected
                                  ? PosTheme.brandBlue
                                  : PosTheme.borderDark,
                            ),
                          ),
                          child: Text(
                            cat,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight:
                                  isSelected ? FontWeight.w700 : FontWeight.w600,
                              color: isSelected
                                  ? Colors.white
                                  : PosTheme.textLight,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
          ),
        ),

        // Item Grid
        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.inventory_2_outlined,
                        size: 46,
                        color: PosTheme.textDim,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        provider.activeItems.isEmpty
                            ? 'No active items in catalog yet'
                            : 'No items match your filter',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: PosTheme.textMuted,
                        ),
                      ),
                      if (provider.activeItems.isEmpty) ...[
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: widget.onNavigateToItems,
                          icon: const Icon(Icons.add),
                          label: const Text('ADD ITEMS'),
                        ),
                      ],
                    ],
                  ),
                )
              : LayoutBuilder(
                  builder: (context, gridConstraints) {
                    final w = gridConstraints.maxWidth;
                    final cols = w >= 880
                        ? 5
                        : (w >= 660 ? 4 : (w >= 440 ? 3 : 2));

                    return GridView.builder(
                      padding: const EdgeInsets.all(8),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: cols,
                        crossAxisSpacing: 8,
                        mainAxisSpacing: 8,
                        childAspectRatio: 1.08,
                      ),
                      itemCount: items.length,
                      itemBuilder: (context, index) {
                        final item = items[index];
                        final cartMilli =
                            provider.getCartQtyMilliForItem(item.id);
                        return ItemCard(
                          item: item,
                          cartQtyMilli: cartMilli,
                          onTap: () => _handleTileTap(provider, item),
                        );
                      },
                    );
                  },
                ),
        ),
      ],
    );
  }
}

