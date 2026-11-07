import '../models/models.dart';

class SampleCatalogItem {
  final String name;
  final String category;
  final String unitType;
  final int priceCents;
  final int startingStockMilli;
  final int lowStockMilli;

  const SampleCatalogItem({
    required this.name,
    required this.category,
    required this.unitType,
    required this.priceCents,
    required this.startingStockMilli,
    required this.lowStockMilli,
  });
}

/// Default preset catalog containing poultry cuts, chicken products/parts,
/// and packaged hotdogs/processed meats with their suggested retail prices (SRP).
class SampleData {
  static const List<SampleCatalogItem> wholesaleSamples = [
    // --- CHICKEN CUTS (kg) ---
    SampleCatalogItem(
      name: 'Tagger',
      category: 'Chicken',
      unitType: UnitType.kg,
      priceCents: 18500, // SRP ₱185.00/kg
      startingStockMilli: 25000, // 25.000 kg
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Whole Chicken',
      category: 'Chicken',
      unitType: UnitType.kg,
      priceCents: 20000, // SRP ₱200.00/kg
      startingStockMilli: 30000, // 30.000 kg
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Chicken Breast',
      category: 'Chicken',
      unitType: UnitType.kg,
      priceCents: 21500, // SRP ₱215.00/kg
      startingStockMilli: 25000,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Chicken Thigh (Tie)',
      category: 'Chicken',
      unitType: UnitType.kg,
      priceCents: 21500, // SRP ₱215.00/kg
      startingStockMilli: 25000,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Chicken Wings',
      category: 'Chicken',
      unitType: UnitType.kg,
      priceCents: 21000, // SRP ₱210.00/kg
      startingStockMilli: 25000,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Chicken Backbone',
      category: 'Chicken',
      unitType: UnitType.kg,
      priceCents: 19500, // SRP ₱195.00/kg
      startingStockMilli: 20000,
      lowStockMilli: 5000,
    ),

    // --- PRODUCT / CHICKEN PARTS (kg) ---
    SampleCatalogItem(
      name: 'Chicken Head',
      category: 'Product',
      unitType: UnitType.kg,
      priceCents: 5500, // SRP ₱55.00/kg
      startingStockMilli: 15000,
      lowStockMilli: 3000,
    ),
    SampleCatalogItem(
      name: 'Chicken Feet',
      category: 'Product',
      unitType: UnitType.kg,
      priceCents: 13500, // SRP ₱135.00/kg
      startingStockMilli: 15000,
      lowStockMilli: 3000,
    ),
    SampleCatalogItem(
      name: 'Luto Tinae (LI)',
      category: 'Product',
      unitType: UnitType.kg,
      priceCents: 15000, // SRP ₱150.00/kg
      startingStockMilli: 15000,
      lowStockMilli: 3000,
    ),
    SampleCatalogItem(
      name: 'Hilaw Tinae (SI)',
      category: 'Product',
      unitType: UnitType.kg,
      priceCents: 14000, // SRP ₱140.00/kg
      startingStockMilli: 15000,
      lowStockMilli: 3000,
    ),
    SampleCatalogItem(
      name: 'Chicken Liver',
      category: 'Product',
      unitType: UnitType.kg,
      priceCents: 21500, // SRP ₱215.00/kg
      startingStockMilli: 15000,
      lowStockMilli: 3000,
    ),
    SampleCatalogItem(
      name: 'Chicken Gizzard',
      category: 'Product',
      unitType: UnitType.kg,
      priceCents: 21500, // SRP ₱215.00/kg
      startingStockMilli: 15000,
      lowStockMilli: 3000,
    ),
    SampleCatalogItem(
      name: 'Crops or Boche',
      category: 'Product',
      unitType: UnitType.kg,
      priceCents: 14000, // SRP ₱140.00/kg
      startingStockMilli: 10000,
      lowStockMilli: 2000,
    ),
    SampleCatalogItem(
      name: 'Chicken Proven',
      category: 'Product',
      unitType: UnitType.kg,
      priceCents: 14500, // SRP ₱145.00/kg
      startingStockMilli: 15000,
      lowStockMilli: 3000,
    ),
    SampleCatalogItem(
      name: 'Chicken Fats',
      category: 'Product',
      unitType: UnitType.kg,
      priceCents: 7000, // SRP ₱70.00/kg
      startingStockMilli: 15000,
      lowStockMilli: 3000,
    ),
    SampleCatalogItem(
      name: 'Chicken Spleen',
      category: 'Product',
      unitType: UnitType.kg,
      priceCents: 11000, // SRP ₱110.00/kg
      startingStockMilli: 10000,
      lowStockMilli: 2000,
    ),

    // --- HOTDOG & PROCESSED MEATS (pc / pack) ---
    SampleCatalogItem(
      name: 'Champion Mini 1kg',
      category: 'Hotdog',
      unitType: UnitType.pc,
      priceCents: 14000, // SRP ₱140.00/pack
      startingStockMilli: 20000, // 20 packs
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Champion Mini 250g',
      category: 'Hotdog',
      unitType: UnitType.pc,
      priceCents: 4500, // SRP ₱45.00/pack
      startingStockMilli: 20000,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Champion Jumbo 1kg',
      category: 'Hotdog',
      unitType: UnitType.pc,
      priceCents: 14000, // SRP ₱140.00/pack
      startingStockMilli: 20000,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Champion Jumbo 250g',
      category: 'Hotdog',
      unitType: UnitType.pc,
      priceCents: 4500, // SRP ₱45.00/pack
      startingStockMilli: 20000,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Virginia Premium 250g',
      category: 'Hotdog',
      unitType: UnitType.pc,
      priceCents: 7500, // SRP ₱75.00/pack
      startingStockMilli: 15000,
      lowStockMilli: 4000,
    ),
    SampleCatalogItem(
      name: 'Big Shot Hotdog Balls w/ Cheese 1kg',
      category: 'Hotdog',
      unitType: UnitType.pc,
      priceCents: 21000, // SRP ₱210.00/pack
      startingStockMilli: 15000,
      lowStockMilli: 4000,
    ),
    SampleCatalogItem(
      name: 'Big Shot Hotdog Balls w/ Cheese 500g',
      category: 'Hotdog',
      unitType: UnitType.pc,
      priceCents: 11000, // SRP ₱110.00/pack
      startingStockMilli: 15000,
      lowStockMilli: 4000,
    ),
    SampleCatalogItem(
      name: 'Virginia Chicken Loaf',
      category: 'Hotdog',
      unitType: UnitType.pc,
      priceCents: 4500, // SRP ₱45.00/pack
      startingStockMilli: 20000,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Virginia Chicken Cheesy Roll',
      category: 'Hotdog',
      unitType: UnitType.pc,
      priceCents: 4800, // SRP ₱48.00/pack
      startingStockMilli: 20000,
      lowStockMilli: 5000,
    ),
  ];
}
