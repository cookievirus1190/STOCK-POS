import 'package:flutter/material.dart';

import '../core/constants/theme.dart';
import '../core/utils/currency_formatter.dart';
import '../models/models.dart';

/// POS Wholesale Product Tile with live stock badge.
/// Adapted from Tinda POS `item_card.dart`.
///
/// Stock badge rules:
/// - Normal (`stock_milli > low_stock_milli`): `"48.5 kg left"` or `"12 pcs left"`
/// - Low (`0 < stock_milli <= low_stock_milli`): Amber highlight
/// - Out (`stock_milli <= 0`): Red `"Out"` (or `"Out (-2.5 kg)"` when negative)
/// - Never blocks a sale: tile always remains tappable.
class ItemCard extends StatelessWidget {
  final PosItem item;
  final int cartQtyMilli;
  final VoidCallback onTap;

  const ItemCard({
    super.key,
    required this.item,
    required this.cartQtyMilli,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isInCart = cartQtyMilli > 0;
    final catColor = PosTheme.getCategoryColor(item.category);
    final hasPhoto = item.imageBytes != null;

    Color stockBgColor;
    Color stockBorderColor;
    Color stockTextColor;

    if (item.isOutOfStock) {
      stockBgColor = const Color(0xFF991B1B);
      stockBorderColor = const Color(0xFFDC2626);
      stockTextColor = const Color(0xFFFCA5A5);
    } else if (item.isLowStock) {
      stockBgColor = const Color(0xFFFEF3C7);
      stockBorderColor = const Color(0xFFF59E0B);
      stockTextColor = const Color(0xFF92400E);
    } else {
      stockBgColor = hasPhoto
          ? Colors.black.withValues(alpha: 0.62)
          : const Color(0xFFF1F5F9);
      stockBorderColor = hasPhoto
          ? Colors.white.withValues(alpha: 0.25)
          : PosTheme.borderMid;
      stockTextColor = hasPhoto ? Colors.white : PosTheme.textLight;
    }

    final borderColor = isInCart
        ? PosTheme.brandBlue
        : (item.isOutOfStock
            ? PosTheme.borderRed.withValues(alpha: 0.65)
            : PosTheme.borderMid);

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(6),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: borderColor,
              width: isInCart ? 2.2 : 1.0,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Background: Full-Bleed Photo OR Clean Soft Commercial Tile
              if (hasPhoto) ...[
                Positioned.fill(
                  child: Image.memory(
                    item.imageBytes!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                ),
                // Gentle top vignette so top-left price & top-right stock remain readable
                Positioned(
                  top: 0,
                  left: 0,
                  right: 0,
                  height: 36,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Colors.black.withValues(alpha: 0.52),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ] else ...[
                Positioned.fill(
                  child: Container(
                    color: isInCart
                        ? PosTheme.brandBlueLight
                        : const Color(0xFFF8FAFC),
                    alignment: Alignment.center,
                    padding: const EdgeInsets.only(bottom: 22),
                    child: Icon(
                      item.isKg
                          ? Icons.scale_outlined
                          : Icons.inventory_2_outlined,
                      size: 32,
                      color: catColor.withValues(alpha: 0.28),
                    ),
                  ),
                ),
              ],

              // 2. Top Row: Price at Top-Left & Stock Badge at Top-Right (matching reference POS)
              Positioned(
                top: 6,
                left: 6,
                right: 6,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: hasPhoto
                            ? Colors.black.withValues(alpha: 0.62)
                            : Colors.white,
                        borderRadius: BorderRadius.circular(4),
                        border: hasPhoto
                            ? null
                            : Border.all(color: PosTheme.borderDark),
                      ),
                      child: Text(
                        item.formattedPrice,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: hasPhoto ? Colors.white : PosTheme.brandBlue,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: stockBgColor,
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: stockBorderColor, width: 0.8),
                        ),
                        child: Text(
                          item.stockBadgeText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: stockTextColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 3. Bottom Translucent Overlay Band with Item Name + Round Cart Badge
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  constraints: const BoxConstraints(minHeight: 38),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: hasPhoto
                        ? const Color(0xB81E293B)
                        : const Color(0xD9334155),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: isInCart ? TextAlign.left : TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            height: 1.15,
                          ),
                        ),
                      ),
                      if (isInCart) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF0F172A),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.5),
                              width: 1,
                            ),
                          ),
                          child: Text(
                            MoneyStockFormatter.formatQtyMilli(
                              cartQtyMilli,
                              item.unitType,
                            ),
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

