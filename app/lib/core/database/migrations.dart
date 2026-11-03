import 'package:sqflite/sqflite.dart';

/// Sequential SQLite schema migration runner for Simple POS.
class MigrationRunner {
  static const int currentVersion = 2;

  static const List<String> requiredTables = [
    'items',
    'sales',
    'sale_items',
    'stock_movements',
    'settings',
  ];

  static final Map<int, Future<void> Function(DatabaseExecutor db)> _migrations = {
    1: _migrateV1,
    2: _migrateV2,
  };

  static Future<void> onCreate(Database db, int version) async {
    await runMigrations(db, 0, version);
  }

  static Future<void> onUpgrade(Database db, int oldVersion, int newVersion) async {
    await runMigrations(db, oldVersion, newVersion);
  }

  static Future<void> runMigrations(
    DatabaseExecutor db,
    int fromVersion,
    int toVersion,
  ) async {
    for (var v = fromVersion + 1; v <= toVersion; v++) {
      final step = _migrations[v];
      if (step == null) {
        throw StateError('Missing database migration for schema version $v');
      }
      await step(db);
    }
  }

  /// Schema v1 — Exact specification tables + supporting query indexes.
  static Future<void> _migrateV1(DatabaseExecutor db) async {
    await db.execute('''
CREATE TABLE items (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL,
  category TEXT,
  unit_type TEXT NOT NULL CHECK(unit_type IN ('kg','pc')),
  price_cents INTEGER NOT NULL,
  stock_milli INTEGER NOT NULL DEFAULT 0,
  low_stock_milli INTEGER NOT NULL DEFAULT 5000,
  active INTEGER NOT NULL DEFAULT 1,
  updated_at TEXT NOT NULL
)
''');

    await db.execute('''
CREATE TABLE sales (
  id TEXT PRIMARY KEY,
  receipt_no TEXT UNIQUE NOT NULL,
  business_date TEXT NOT NULL,
  total_cents INTEGER NOT NULL,
  paid_cents INTEGER NOT NULL,
  change_cents INTEGER NOT NULL,
  payment_method TEXT NOT NULL DEFAULT 'cash',
  status TEXT NOT NULL DEFAULT 'completed',
  void_reason TEXT,
  created_at TEXT NOT NULL,
  voided_at TEXT,
  synced INTEGER NOT NULL DEFAULT 0
)
''');

    await db.execute('''
CREATE TABLE sale_items (
  id TEXT PRIMARY KEY,
  sale_id TEXT NOT NULL REFERENCES sales(id),
  item_id TEXT NOT NULL,
  name_snapshot TEXT NOT NULL,
  unit_type TEXT NOT NULL,
  unit_price_cents INTEGER NOT NULL,
  qty_milli INTEGER NOT NULL,
  line_total_cents INTEGER NOT NULL
)
''');

    await db.execute('''
CREATE TABLE stock_movements (
  id TEXT PRIMARY KEY,
  item_id TEXT NOT NULL,
  delta_milli INTEGER NOT NULL,
  type TEXT NOT NULL,
  ref_id TEXT,
  note TEXT,
  created_at TEXT NOT NULL,
  synced INTEGER NOT NULL DEFAULT 0
)
''');

    await db.execute('''
CREATE TABLE settings (
  key TEXT PRIMARY KEY,
  value TEXT
)
''');

    // Performance indexes for offline reports, receipt lookups, and sync queues
    await db.execute(
      'CREATE INDEX idx_items_active_name ON items(active, name)',
    );
    await db.execute(
      'CREATE INDEX idx_sales_business_date ON sales(business_date, status)',
    );
    await db.execute(
      'CREATE INDEX idx_sales_synced ON sales(synced)',
    );
    await db.execute(
      'CREATE INDEX idx_sale_items_sale_id ON sale_items(sale_id)',
    );
    await db.execute(
      'CREATE INDEX idx_stock_movements_item_id ON stock_movements(item_id, created_at DESC)',
    );
    await db.execute(
      'CREATE INDEX idx_stock_movements_synced ON stock_movements(synced)',
    );
  }

  /// Schema v2 — Optional cropped item thumbnail (`image_base64`) and
  /// End-of-Day (`day_closures`) locked sales summary table.
  static Future<void> _migrateV2(DatabaseExecutor db) async {
    final columns = await db.rawQuery('PRAGMA table_info(items)');
    final hasImageCol = columns.any((c) => c['name'] == 'image_base64');
    if (!hasImageCol) {
      await db.execute('ALTER TABLE items ADD COLUMN image_base64 TEXT');
    }

    await db.execute('''
CREATE TABLE IF NOT EXISTS day_closures (
  business_date TEXT PRIMARY KEY,
  total_sales_cents INTEGER NOT NULL,
  completed_sales_count INTEGER NOT NULL,
  voided_sales_count INTEGER NOT NULL,
  cash_cents INTEGER NOT NULL DEFAULT 0,
  gcash_cents INTEGER NOT NULL DEFAULT 0,
  other_cents INTEGER NOT NULL DEFAULT 0,
  total_kg_milli INTEGER NOT NULL DEFAULT 0,
  total_pcs_milli INTEGER NOT NULL DEFAULT 0,
  note TEXT,
  closed_at TEXT NOT NULL,
  synced INTEGER NOT NULL DEFAULT 0
)
''');

    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_day_closures_synced ON day_closures(synced)',
    );
  }
}
