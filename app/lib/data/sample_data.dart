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
    // --- HOTDOG PLACEHOLDERS (no SRP yet) ---
    SampleCatalogItem(
      name: 'Virginia Premium 1kg',
      category: 'Hotdog',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Big Shot Hotdog Balls 1kg',
      category: 'Hotdog',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Big Shot Hotdog Balls 500g',
      category: 'Hotdog',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),

    // --- FROZEN FOODS PLACEHOLDERS (no SRP yet) ---
    SampleCatalogItem(
      name: 'Big Shot Chicken Siomai 1kg',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Big Shot Beef Siomai 1kg',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Holiday Chicken Siomai 1kg',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Holiday Beef Siomai 1kg',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'El Rancho Burger Patties w/ Cheese 225g',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'El Rancho Corned Beef',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'CDO Burger Patties w/ Cheese',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'CDO Burger Patties',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Virginia Fries 1kg',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Cheese Stick',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Fish Flat 1kg',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Chicken Lumpia',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Chicken Longganisa',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'CDO Chicken Nuggets',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Pampanga\'s Chicken Tocino',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Pampanga\'s Original Tocino',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Pampanga\'s Tenderlicious Tocino',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Crazy Cut Nuggets',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Breast Nuggets',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Orlian 500g',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Tempura 1kg',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Chorizo De Cebu',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Med. Chorizo',
      category: 'Frozen',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),

    // --- GROCERY & CONDIMENTS PLACEHOLDERS (no SRP yet) ---
    SampleCatalogItem(
      name: 'Toyo Pouch (B)',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Toyo Pouch (S)',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Suka (B)',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Suka (S)',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Oil 1/4',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Oil 1/2',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Oil 1kg',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Mafran Catsup Pouch',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Tomato Sauce Pouch',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Tomato Paste Pouch',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Tidbits Pouch',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Blackbeans Pouch',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Greenpeas Pouch',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Coco Mama Pouch',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Dressing Pouch (Orange)',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Dressing Pouch (White)',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Asin',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Vetsin',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Magic Sarap',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Ginisa Mix',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Crispy Mix',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Beef Cubes',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Chicken Cubes',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Sinigang Mix',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Super Q Bihon',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Pancit Canton',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Sago',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Gulaman',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Condensed Milk',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Evap Angel',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Baking',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Yeast',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Flour',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Egg (Med.)',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'BBQ Stick',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Paminta Seeds',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Paminta Powder',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Coloring',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Ice Cubes 1kg',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Ice Cubes 2kg',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
    SampleCatalogItem(
      name: 'Ice Cubes 5kg',
      category: 'Grocery',
      unitType: UnitType.pc,
      priceCents: 100, // Placeholder ₱1.00 — edit in app
      startingStockMilli: 0,
      lowStockMilli: 5000,
    ),
  ];
}
