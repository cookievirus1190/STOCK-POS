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
      stockBgColor = hasPhoto
          ? const Color(0xD9450A0A)
          : PosTheme.accentRed.withValues(alpha: 0.32);
      stockBorderColor = PosTheme.borderRed;
      stockTextColor = const Color(0xFFFCA5A5);
    } else if (item.isLowStock) {
      stockBgColor = hasPhoto
          ? const Color(0xD9451A03)
          : PosTheme.accentAmber.withValues(alpha: 0.22);
      stockBorderColor = PosTheme.accentAmber;
      stockTextColor = const Color(0xFFFDE68A);
    } else {
      stockBgColor = hasPhoto
          ? Colors.black.withValues(alpha: 0.75)
          : PosTheme.bgDark.withValues(alpha: 0.65);
      stockBorderColor = PosTheme.borderMid;
      stockTextColor = PosTheme.textLight;
    }

    final borderColor = isInCart
        ? PosTheme.borderGreen
        : (item.isOutOfStock
            ? PosTheme.borderRed.withValues(alpha: 0.7)
            : catColor.withValues(alpha: 0.65));

    return Material(
      color: isInCart ? PosTheme.tileHoverDark : PosTheme.tileDark,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            border: Border.all(
              color: borderColor,
              width: isInCart ? 2.0 : 1.3,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              // 1. Full-Tile Background Image (when item has a photo)
              if (hasPhoto) ...[
                Positioned.fill(
                  child: Image.memory(
                    item.imageBytes!,
                    fit: BoxFit.cover,
                    gaplessPlayback: true,
                  ),
                ),
                // Subtle top & bottom gradient scrims so all original texts remain 100% legible
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.30, 0.52, 1.0],
                        colors: [
                          Colors.black.withValues(alpha: 0.55),
                          Colors.transparent,
                          Colors.black.withValues(alpha: 0.50),
                          Colors.black.withValues(alpha: 0.86),
                        ],
                      ),
                    ),
                  ),
                ),
              ],

              // 2. Main Tile Content (Unit tag, Cart badge, Item name, Price, Stock badge)
              Padding(
                padding: EdgeInsets.all(hasPhoto ? 6 : 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Top Row: Unit Type Tag & In-Cart Quantity Badge
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: hasPhoto
                                ? Colors.black.withValues(alpha: 0.75)
                                : (item.isKg ? PosTheme.accentBlue : catColor)
                                    .withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(3),
                            border: Border.all(
                              color: item.isKg ? PosTheme.borderBlue : catColor,
                              width: 0.9,
                            ),
                          ),
                          child: Text(
                            item.isKg ? 'KILO (kg)' : 'PIECE (pc)',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w800,
                              color: item.isKg
                                  ? PosTheme.borderBlue
                                  : PosTheme.textWhite,
                            ),
                          ),
                        ),
                        if (isInCart)
                          Flexible(
                            child: Container(
                              margin: const EdgeInsets.only(left: 4),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 5,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: PosTheme.borderGreen,
                                borderRadius: BorderRadius.circular(3),
                              ),
                              child: Text(
                                MoneyStockFormatter.formatQtyMilli(
                                  cartQtyMilli,
                                  item.unitType,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.black,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),

                    // Center / Bottom Content
                    if (hasPhoto)
                      // Loyverse-style bottom dark translucent band keeping name, price & stock crisp
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.68),
                          borderRadius: BorderRadius.circular(5),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              item.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w900,
                                color: PosTheme.textWhite,
                                height: 1.12,
                                shadows: [
                                  Shadow(
                                    color: Colors.black,
                                    blurRadius: 4,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.formattedPrice,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w900,
                                color: PosTheme.borderGreen,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: stockBgColor,
                                borderRadius: BorderRadius.circular(4),
                                border: Border.all(
                                  color: stockBorderColor,
                                  width: 1,
                                ),
                              ),
                              child: Text(
                                item.stockBadgeText,
                                textAlign: TextAlign.center,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w800,
                                  color: stockTextColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      // Classic solid-tile layout when no photo is set
                      Expanded(
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Text(
                              item.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: PosTheme.textWhite,
                                height: 1.15,
                              ),
                            ),
                          ),
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            item.formattedPrice,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w900,
                              color: PosTheme.borderGreen,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: stockBgColor,
                              borderRadius: BorderRadius.circular(4),
                              border: Border.all(
                                color: stockBorderColor,
                                width: 1,
                              ),
                            ),
                            child: Text(
                              item.stockBadgeText,
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: stockTextColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

