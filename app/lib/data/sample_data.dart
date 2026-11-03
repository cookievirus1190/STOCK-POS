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

/// Starter catalog for a Philippine wholesale rice, sugar, feeds & packaging shop.
class SampleData {
  static const List<SampleCatalogItem> wholesaleSamples = [
    SampleCatalogItem(
      name: 'Sinandomeng Rice',
      category: 'Rice',
      unitType: UnitType.kg,
      priceCents: 5200, // ₱52.00/kg
      startingStockMilli: 250000, // 250 kg (5 sacks)
      lowStockMilli: 25000, // 25 kg
    ),
    SampleCatalogItem(
      name: 'Dinorado Rice',
      category: 'Rice',
      unitType: UnitType.kg,
      priceCents: 5800, // ₱58.00/kg
      startingStockMilli: 150000, // 150 kg
      lowStockMilli: 25000,
    ),
    SampleCatalogItem(
      name: 'Jasmine Fragrant Rice',
      category: 'Rice',
      unitType: UnitType.kg,
      priceCents: 6000, // ₱60.00/kg
      startingStockMilli: 100000, // 100 kg
      lowStockMilli: 20000,
    ),
    SampleCatalogItem(
      name: 'Malagkit (Glutinous Rice)',
      category: 'Rice',
      unitType: UnitType.kg,
      priceCents: 6800, // ₱68.00/kg
      startingStockMilli: 50000, // 50 kg
      lowStockMilli: 10000,
    ),
    SampleCatalogItem(
      name: 'Brown Sugar',
      category: 'Sugar',
      unitType: UnitType.kg,
      priceCents: 7200, // ₱72.00/kg
      startingStockMilli: 100000, // 100 kg
      lowStockMilli: 15000,
    ),
    SampleCatalogItem(
      name: 'Washed Sugar',
      category: 'Sugar',
      unitType: UnitType.kg,
      priceCents: 7800, // ₱78.00/kg
      startingStockMilli: 100000, // 100 kg
      lowStockMilli: 15000,
    ),
    SampleCatalogItem(
      name: 'Refined White Sugar',
      category: 'Sugar',
      unitType: UnitType.kg,
      priceCents: 8600, // ₱86.00/kg
      startingStockMilli: 75000, // 75 kg
      lowStockMilli: 15000,
    ),
    SampleCatalogItem(
      name: 'Hog Grower Feeds',
      category: 'Feeds',
      unitType: UnitType.kg,
      priceCents: 4100, // ₱41.00/kg
      startingStockMilli: 200000, // 200 kg
      lowStockMilli: 25000,
    ),
    SampleCatalogItem(
      name: 'Chick Booster Feeds',
      category: 'Feeds',
      unitType: UnitType.kg,
      priceCents: 4600, // ₱46.00/kg
      startingStockMilli: 100000, // 100 kg
      lowStockMilli: 15000,
    ),
    SampleCatalogItem(
      name: 'Cracked Corn (Mais)',
      category: 'Feeds',
      unitType: UnitType.kg,
      priceCents: 3400, // ₱34.00/kg
      startingStockMilli: 150000, // 150 kg
      lowStockMilli: 20000,
    ),
    SampleCatalogItem(
      name: 'Empty Woven Sack (50kg)',
      category: 'Misc',
      unitType: UnitType.pc,
      priceCents: 1500, // ₱15.00/pc
      startingStockMilli: 120000, // 120 pcs
      lowStockMilli: 20000, // 20 pcs
    ),
    SampleCatalogItem(
      name: 'Cooking Oil (1L Bottle)',
      category: 'Misc',
      unitType: UnitType.pc,
      priceCents: 9500, // ₱95.00/pc
      startingStockMilli: 36000, // 36 pcs
      lowStockMilli: 6000, // 6 pcs
    ),
    SampleCatalogItem(
      name: 'Plastic Straw Twine Roll',
      category: 'Misc',
      unitType: UnitType.pc,
      priceCents: 4500, // ₱45.00/pc
      startingStockMilli: 25000, // 25 pcs
      lowStockMilli: 5000, // 5 pcs
    ),
  ];
}

