import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:uuid/uuid.dart';

import '../../data/sample_data.dart';
import '../../models/models.dart';
import '../utils/business_date.dart';
import '../utils/currency_formatter.dart';
import 'migrations.dart';

/// Settings table well-known keys.
class SettingsKeys {
  static const String shopName = 'shop_name';
  static const String receiptFooter = 'receipt_footer';
  static const String pinHash = 'settings_pin_hash';
  static const String pinMode = 'settings_pin_mode'; // 'pin' | 'password'
  static const String cashierRestrictionsJson = 'cashier_restrictions_json';
  static const String firstLaunchDone = 'first_launch_done';
  static const String activeCartJson = 'active_cart_json';

  // Optional Owner Phone Link settings
  static const String ownerLinkEnabled = 'owner_link_enabled';
  static const String supabaseUrl = 'owner_supabase_url';
  static const String supabaseAnonKey = 'owner_supabase_anon_key';
  static const String shopCode = 'owner_shop_code';
  static const String ownerPin = 'owner_view_pin';
  static const String deviceSecret = 'owner_device_secret';
  static const String ownerViewUrl = 'owner_view_url';
  static const String lastSyncedAt = 'owner_last_synced_at';
}

/// Offline-first local SQLite database — single source of truth for Simple POS.
///
/// Key invariants:
/// 1. Every stock change is a relative delta (`stock_milli = stock_milli + ?`)
///    executed inside a single SQLite transaction alongside a `stock_movements` insert.
/// 2. Absolute stock is NEVER written from UI state.
/// 3. Sales, sale lines, stock deductions, movement logs, and daily receipt
///    sequence increments execute atomically in one transaction.
class PosDatabase {
  static const String defaultFileName = 'simple_pos.db';
  static const Uuid _uuid = Uuid();

  final DatabaseFactory _factory;
  final String _dbPath;
  Database? _db;

  PosDatabase._(this._factory, this._dbPath);

  String get dbPath => _dbPath;
  DatabaseFactory get factory => _factory;
  bool get isOpen => _db != null && _db!.isOpen;

  Database get db {
    final instance = _db;
    if (instance == null || !instance.isOpen) {
      throw StateError('PosDatabase is not open. Call open() first.');
    }
    return instance;
  }

  /// Opens the default on-device database (`simple_pos.db` with WAL enabled).
  static Future<PosDatabase> openDefault() async {
    final databasesDir = await getDatabasesPath();
    final path = p.join(databasesDir, defaultFileName);
    return openAt(path: path, factory: databaseFactory);
  }

  /// Opens a database at [path] using [factory] (supports `databaseFactoryFfi`
  /// and `inMemoryDatabasePath` for acceptance tests).
  static Future<PosDatabase> openAt({
    required String path,
    DatabaseFactory? factory,
  }) async {
    final effectiveFactory = factory ?? databaseFactory;
    final instance = PosDatabase._(effectiveFactory, path);
    await instance.open();
    return instance;
  }

  Future<void> open() async {
    if (_db != null && _db!.isOpen) return;

    _db = await _factory.openDatabase(
      _dbPath,
      options: OpenDatabaseOptions(
        version: MigrationRunner.currentVersion,
        onConfigure: (Database database) async {
          await database.execute('PRAGMA foreign_keys = ON');
          if (_dbPath != inMemoryDatabasePath) {
            // Use rawQuery because PRAGMA journal_mode returns a result row on Android SQLite.
            await database.rawQuery('PRAGMA journal_mode = WAL');
          }
        },
        onCreate: MigrationRunner.onCreate,
        onUpgrade: MigrationRunner.onUpgrade,
      ),
    );
  }

  Future<void> close() async {
    final current = _db;
    _db = null;
    if (current != null && current.isOpen) {
      await current.close();
    }
  }

  /// Checkpoints WAL into the main DB file so file-level copies contain 100%
  /// of committed transactions.
  Future<void> checkpointWal() async {
    if (_dbPath == inMemoryDatabasePath || !isOpen) return;
    await db.rawQuery('PRAGMA wal_checkpoint(TRUNCATE)');
  }

  // ===========================================================================
  // SETTINGS
  // ===========================================================================

  Future<String?> getSetting(String key) async {
    final rows = await db.query(
      'settings',
      columns: ['value'],
      where: 'key = ?',
      whereArgs: [key],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return rows.first['value'] as String?;
  }

  Future<Map<String, String>> getAllSettings() async {
    final rows = await db.query('settings');
    final result = <String, String>{};
    for (final row in rows) {
      final k = row['key'] as String?;
      final v = row['value'] as String?;
      if (k != null && v != null) {
        result[k] = v;
      }
    }
    return result;
  }

  Future<void> setSetting(String key, String? value) async {
    if (value == null) {
      await db.delete('settings', where: 'key = ?', whereArgs: [key]);
    } else {
      await db.insert(
        'settings',
        {'key': key, 'value': value},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
  }

  Future<void> setSettingsBatch(Map<String, String?> entries) async {
    await db.transaction((txn) async {
      for (final entry in entries.entries) {
        if (entry.value == null) {
          await txn.delete('settings', where: 'key = ?', whereArgs: [entry.key]);
        } else {
          await txn.insert(
            'settings',
            {'key': entry.key, 'value': entry.value},
            conflictAlgorithm: ConflictAlgorithm.replace,
          );
        }
      }
    });
  }

  // ===========================================================================
  // ITEMS & ATOMIC STOCK OPERATIONS
  // ===========================================================================

  Future<List<PosItem>> getItems({bool includeInactive = false}) async {
    final rows = await db.query(
      'items',
      where: includeInactive ? null : 'active = 1',
      orderBy: 'category ASC, name ASC',
    );
    return rows.map(PosItem.fromDbMap).toList();
  }

  Future<PosItem?> getItemById(String id) async {
    final rows = await db.query(
      'items',
      where: 'id = ?',
      whereArgs: [id],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return PosItem.fromDbMap(rows.first);
  }

  /// Creates an item and, if [startingStockMilli] != 0, atomically applies the
  /// starting stock delta and records a `restock` movement in the same transaction.
  Future<PosItem> createItem({
    String? id,
    required String name,
    String? category,
    required String unitType,
    required int priceCents,
    int startingStockMilli = 0,
    int lowStockMilli = 5000,
    String? imageBase64,
    bool active = true,
    DateTime? now,
  }) async {
    if (unitType != UnitType.kg && unitType != UnitType.pc) {
      throw ArgumentError.value(unitType, 'unitType', 'Must be kg or pc');
    }
    if (priceCents < 0) {
      throw ArgumentError.value(priceCents, 'priceCents', 'Cannot be negative');
    }

    final itemId = id ?? _uuid.v4();
    final ts = (now ?? DateTime.now()).toUtc().toIso8601String();
    final cleanName = name.trim();
    final cleanCategory = (category == null || category.trim().isEmpty)
        ? 'General'
        : category.trim();

    await db.transaction((txn) async {
      await txn.insert('items', {
        'id': itemId,
        'name': cleanName,
        'category': cleanCategory,
        'unit_type': unitType,
        'price_cents': priceCents,
        'stock_milli': 0,
        'low_stock_milli': lowStockMilli,
        'image_base64': imageBase64,
        'active': active ? 1 : 0,
        'updated_at': ts,
      });

      if (startingStockMilli != 0) {
        await _applyStockDeltaInTxn(
          txn,
          itemId: itemId,
          deltaMilli: startingStockMilli,
          type: MovementType.restock,
          note: 'Initial stock',
          timestampIso: ts,
        );
      }
    });

    return (await getItemById(itemId))!;
  }

  /// Updates item details (name, category, unit_type, price, low-stock threshold, image, active).
  /// NEVER modifies `stock_milli` directly — stock changes must use [addStock] or [setActualCount].
  Future<PosItem> updateItem({
    required String id,
    required String name,
    String? category,
    String? unitType,
    required int priceCents,
    required int lowStockMilli,
    String? imageBase64,
    bool clearImage = false,
    required bool active,
    DateTime? now,
  }) async {
    if (priceCents < 0) {
      throw ArgumentError.value(priceCents, 'priceCents', 'Cannot be negative');
    }
    final ts = (now ?? DateTime.now()).toUtc().toIso8601String();
    final cleanCategory = (category == null || category.trim().isEmpty)
        ? 'General'
        : category.trim();

    final values = <String, Object?>{
      'name': name.trim(),
      'category': cleanCategory,
      'price_cents': priceCents,
      'low_stock_milli': lowStockMilli,
      'active': active ? 1 : 0,
      'updated_at': ts,
    };
    if (clearImage) {
      values['image_base64'] = null;
    } else if (imageBase64 != null) {
      values['image_base64'] = imageBase64;
    }
    if (unitType != null) {
      if (unitType != UnitType.kg && unitType != UnitType.pc) {
        throw ArgumentError.value(unitType, 'unitType', 'Must be kg or pc');
      }
      values['unit_type'] = unitType;
    }

    final updated = await db.update(
      'items',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
    if (updated != 1) {
      throw StateError('Item $id not found');
    }
    return (await getItemById(id))!;
  }

  /// Loads starter sample items in one atomic transaction.
  /// If [clearExisting] is true:
  /// - If no sales exist yet, purges existing items and stock movements.
  /// - If sales exist, deactivates existing items (`active = 0`) to preserve FK integrity.
  /// If [clearExisting] is false (default):
  /// - Inserts preset items whose names do not already exist in the catalog.
  Future<int> loadSampleCatalog({DateTime? now, bool clearExisting = false}) async {
    final ts = (now ?? DateTime.now()).toUtc().toIso8601String();
    int addedCount = 0;
    await db.transaction((txn) async {
      if (clearExisting) {
        final salesCount = Sqflite.firstIntValue(
              await txn.rawQuery('SELECT COUNT(*) FROM sale_items'),
            ) ??
            0;
        if (salesCount > 0) {
          await txn.update('items', {'active': 0, 'updated_at': ts});
        } else {
          await txn.delete('stock_movements');
          await txn.delete('items');
        }
      }

      final existingRows = await txn.query('items', columns: ['name']);
      final existingNames = existingRows
          .map((r) => (r['name'] as String).trim().toLowerCase())
          .toSet();

      for (final sample in SampleData.wholesaleSamples) {
        final lowerName = sample.name.trim().toLowerCase();
        if (!clearExisting && existingNames.contains(lowerName)) {
          continue;
        }

        final itemId = _uuid.v4();
        await txn.insert('items', {
          'id': itemId,
          'name': sample.name,
          'category': sample.category,
          'unit_type': sample.unitType,
          'price_cents': sample.priceCents,
          'stock_milli': 0,
          'low_stock_milli': sample.lowStockMilli,
          'active': 1,
          'updated_at': ts,
        });

        if (sample.startingStockMilli != 0) {
          await _applyStockDeltaInTxn(
            txn,
            itemId: itemId,
            deltaMilli: sample.startingStockMilli,
            type: MovementType.restock,
            note: 'Preset starting stock',
            timestampIso: ts,
          );
        }
        existingNames.add(lowerName);
        addedCount++;
      }
    });
    return addedCount;
  }

  /// "+ Add stock": atomically adds [deltaMilli] to `items.stock_milli` and inserts
  /// a `restock` row in `stock_movements`.
  Future<StockMovement> addStock({
    required String itemId,
    required int deltaMilli,
    String? note,
    DateTime? now,
  }) async {
    if (deltaMilli == 0) {
      throw ArgumentError.value(deltaMilli, 'deltaMilli', 'Delta cannot be zero');
    }
    final ts = (now ?? DateTime.now()).toUtc().toIso8601String();
    late StockMovement movement;

    await db.transaction((txn) async {
      movement = await _applyStockDeltaInTxn(
        txn,
        itemId: itemId,
        deltaMilli: deltaMilli,
        type: MovementType.restock,
        note: (note == null || note.trim().isEmpty) ? 'Restock' : note.trim(),
        timestampIso: ts,
      );
    });

    return movement;
  }

  /// "Set actual count": reads the authoritative `stock_milli` inside the DB
  /// transaction, computes `delta = countedMilli - currentStockMilli`, updates
  /// `items.stock_milli` by `delta`, and records a `count` movement.
  Future<StockMovement> setActualCount({
    required String itemId,
    required int countedMilli,
    String? note,
    DateTime? now,
  }) async {
    final ts = (now ?? DateTime.now()).toUtc().toIso8601String();
    late StockMovement movement;

    await db.transaction((txn) async {
      final rows = await txn.query(
        'items',
        columns: ['stock_milli'],
        where: 'id = ?',
        whereArgs: [itemId],
        limit: 1,
      );
      if (rows.isEmpty) {
        throw StateError('Item $itemId not found');
      }
      final currentStockMilli = (rows.first['stock_milli'] as num).toInt();
      final deltaMilli = countedMilli - currentStockMilli;

      movement = await _applyStockDeltaInTxn(
        txn,
        itemId: itemId,
        deltaMilli: deltaMilli,
        type: MovementType.count,
        note: (note == null || note.trim().isEmpty)
            ? 'Physical count adjustment'
            : note.trim(),
        timestampIso: ts,
      );
    });

    return movement;
  }

  Future<List<StockMovement>> getMovementsForItem(
    String itemId, {
    int limit = 100,
  }) async {
    final rows = await db.query(
      'stock_movements',
      where: 'item_id = ?',
      whereArgs: [itemId],
      orderBy: 'created_at DESC, rowid DESC',
      limit: limit,
    );
    return rows.map(StockMovement.fromDbMap).toList();
  }

  Future<StockMovement> _applyStockDeltaInTxn(
    Transaction txn, {
    required String itemId,
    required int deltaMilli,
    required String type,
    String? refId,
    String? note,
    required String timestampIso,
  }) async {
    final updatedRows = await txn.rawUpdate(
      'UPDATE items SET stock_milli = stock_milli + ?, updated_at = ? WHERE id = ?',
      [deltaMilli, timestampIso, itemId],
    );
    if (updatedRows != 1) {
      throw StateError('Item not found during stock delta: $itemId');
    }

    final movement = StockMovement(
      id: _uuid.v4(),
      itemId: itemId,
      deltaMilli: deltaMilli,
      type: type,
      refId: refId,
      note: note,
      createdAt: timestampIso,
      synced: false,
    );
    await txn.insert('stock_movements', movement.toDbMap());
    return movement;
  }

  // ===========================================================================
  // SALES, RECEIPT COUNTER & VOIDS (ATOMIC TRANSACTIONS)
  // ===========================================================================

  /// Previews what the next receipt number for [now] will look like without
  /// mutating the database.
  Future<String> peekNextReceiptNumber({DateTime? now}) async {
    final effectiveNow = now ?? DateTime.now();
    final businessDate = BusinessDateUtil.getBusinessDateString(effectiveNow);
    final compact = BusinessDateUtil.compactFromBusinessDate(businessDate);
    final seqKey = 'receipt_seq_$compact';

    final storedStr = await getSetting(seqKey);
    final storedSeq = int.tryParse(storedStr ?? '') ?? 0;

    final existingRows = await db.rawQuery(
      'SELECT COUNT(*) AS cnt FROM sales WHERE business_date = ?',
      [businessDate],
    );
    final existingCount = (existingRows.first['cnt'] as num?)?.toInt() ?? 0;
    final nextSeq = (storedSeq > existingCount ? storedSeq : existingCount) + 1;
    return BusinessDateUtil.formatReceiptNumber(businessDate, nextSeq);
  }

  /// Records a complete sale (sale header + sale_items + relative stock deductions
  /// + stock_movements + daily receipt counter) inside ONE SQLite transaction.
  ///
  /// Never blocks on low or zero/negative stock: overselling makes stock negative.
  /// If anything throws mid-transaction, SQLite rolls back everything so nothing
  /// is written.
  Future<Sale> recordSale({
    required List<SaleItemDraft> drafts,
    required int paidCents,
    String paymentMethod = PaymentMethodLabel.cash,
    DateTime? now,
  }) async {
    if (drafts.isEmpty) {
      throw ArgumentError('Cannot record a sale with zero items.');
    }
    for (final d in drafts) {
      if (d.qtyMilli <= 0) {
        throw ArgumentError('Sale item quantity must be positive.');
      }
    }

    final totalCents = drafts.fold<int>(0, (sum, d) => sum + d.lineTotalCents);
    if (paidCents < totalCents) {
      throw ArgumentError(
        'Paid amount ($paidCents) is less than total ($totalCents).',
      );
    }
    final changeCents = paidCents - totalCents;

    final effectiveNow = now ?? DateTime.now();
    final tsIso = effectiveNow.toUtc().toIso8601String();
    final businessDate = BusinessDateUtil.getBusinessDateString(effectiveNow);
    final compactDate = BusinessDateUtil.compactFromBusinessDate(businessDate);
    final seqSettingKey = 'receipt_seq_$compactDate';

    final saleId = _uuid.v4();
    late Sale completedSale;

    await db.transaction((txn) async {
      final locked = await txn.query(
        'day_closures',
        columns: ['business_date'],
        where: 'business_date = ?',
        whereArgs: [businessDate],
        limit: 1,
      );
      if (locked.isNotEmpty) {
        throw StateError(
          'Sales for $businessDate are already closed and locked for End-of-Day.',
        );
      }

      // 1. Compute & increment daily Asia/Manila receipt sequence inside txn
      final seqRows = await txn.query(
        'settings',
        columns: ['value'],
        where: 'key = ?',
        whereArgs: [seqSettingKey],
        limit: 1,
      );
      final storedSeq = seqRows.isEmpty
          ? 0
          : (int.tryParse((seqRows.first['value'] as String?) ?? '') ?? 0);

      final maxRows = await txn.rawQuery(
        'SELECT receipt_no FROM sales WHERE business_date = ? ORDER BY receipt_no DESC LIMIT 1',
        [businessDate],
      );
      var maxExistingSeq = 0;
      if (maxRows.isNotEmpty) {
        final lastNo = maxRows.first['receipt_no'] as String? ?? '';
        final parts = lastNo.split('-');
        if (parts.length == 2) {
          maxExistingSeq = int.tryParse(parts[1]) ?? 0;
        }
      }

      final nextSeq =
          (storedSeq > maxExistingSeq ? storedSeq : maxExistingSeq) + 1;
      final receiptNo =
          BusinessDateUtil.formatReceiptNumber(businessDate, nextSeq);

      await txn.insert(
        'settings',
        {'key': seqSettingKey, 'value': nextSeq.toString()},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );

      // 2. Insert sales header
      final saleRow = Sale(
        id: saleId,
        receiptNo: receiptNo,
        businessDate: businessDate,
        totalCents: totalCents,
        paidCents: paidCents,
        changeCents: changeCents,
        paymentMethod: paymentMethod,
        status: SaleStatus.completed,
        createdAt: tsIso,
        synced: false,
      );
      await txn.insert('sales', saleRow.toDbMap());

      // 3. Insert sale_items + deduct stock_milli + insert stock_movements
      final createdItems = <SaleItem>[];
      for (final draft in drafts) {
        final saleItem = SaleItem(
          id: _uuid.v4(),
          saleId: saleId,
          itemId: draft.itemId,
          nameSnapshot: draft.nameSnapshot,
          unitType: draft.unitType,
          unitPriceCents: draft.unitPriceCents,
          qtyMilli: draft.qtyMilli,
          lineTotalCents: draft.lineTotalCents,
        );
        await txn.insert('sale_items', saleItem.toDbMap());
        createdItems.add(saleItem);

        await _applyStockDeltaInTxn(
          txn,
          itemId: draft.itemId,
          deltaMilli: -draft.qtyMilli,
          type: MovementType.sale,
          refId: saleId,
          note: 'Receipt $receiptNo',
          timestampIso: tsIso,
        );
      }

      completedSale = Sale(
        id: saleRow.id,
        receiptNo: saleRow.receiptNo,
        businessDate: saleRow.businessDate,
        totalCents: saleRow.totalCents,
        paidCents: saleRow.paidCents,
        changeCents: saleRow.changeCents,
        paymentMethod: saleRow.paymentMethod,
        status: saleRow.status,
        createdAt: saleRow.createdAt,
        synced: false,
        items: createdItems,
      );
    });

    return completedSale;
  }

  /// Voids a completed sale in ONE atomic transaction:
  /// - Updates `sales` (`status = 'voided'`, `void_reason`, `voided_at`, `synced = 0`)
  /// - Restores `+qty_milli` to `items.stock_milli` for each line
  /// - Inserts `void` rows in `stock_movements`
  Future<Sale> voidSale({
    required String saleId,
    required String reason,
    DateTime? now,
  }) async {
    final cleanReason = reason.trim();
    if (cleanReason.isEmpty) {
      throw ArgumentError('Void reason is required.');
    }
    final tsIso = (now ?? DateTime.now()).toUtc().toIso8601String();

    await db.transaction((txn) async {
      final saleRows = await txn.query(
        'sales',
        where: 'id = ?',
        whereArgs: [saleId],
        limit: 1,
      );
      if (saleRows.isEmpty) {
        throw StateError('Sale $saleId not found.');
      }
      final existingStatus = saleRows.first['status'] as String;
      if (existingStatus != SaleStatus.completed) {
        throw StateError('Sale $saleId is already voided.');
      }
      final saleBusinessDate = saleRows.first['business_date'] as String;
      final locked = await txn.query(
        'day_closures',
        columns: ['business_date'],
        where: 'business_date = ?',
        whereArgs: [saleBusinessDate],
        limit: 1,
      );
      if (locked.isNotEmpty) {
        throw StateError(
          'Cannot void receipt: sales for $saleBusinessDate are locked (End-of-Day completed).',
        );
      }
      final receiptNo = saleRows.first['receipt_no'] as String;

      final lineRows = await txn.query(
        'sale_items',
        where: 'sale_id = ?',
        whereArgs: [saleId],
      );

      await txn.update(
        'sales',
        {
          'status': SaleStatus.voided,
          'void_reason': cleanReason,
          'voided_at': tsIso,
          'synced': 0, // Re-queue for cloud mirror update
        },
        where: 'id = ?',
        whereArgs: [saleId],
      );

      for (final line in lineRows) {
        final itemId = line['item_id'] as String;
        final qtyMilli = (line['qty_milli'] as num).toInt();

        await _applyStockDeltaInTxn(
          txn,
          itemId: itemId,
          deltaMilli: qtyMilli,
          type: MovementType.voided,
          refId: saleId,
          note: 'Void $receiptNo: $cleanReason',
          timestampIso: tsIso,
        );
      }
    });

    return (await getSaleById(saleId))!;
  }

  Future<Sale?> getSaleById(String saleId) async {
    final rows = await db.query(
      'sales',
      where: 'id = ?',
      whereArgs: [saleId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final itemRows = await db.query(
      'sale_items',
      where: 'sale_id = ?',
      whereArgs: [saleId],
    );
    final items = itemRows.map(SaleItem.fromDbMap).toList();
    return Sale.fromDbMap(rows.first, items: items);
  }

  /// Lists sales ordered newest-first, optionally filtered by receipt/item search
  /// query and/or business date range.
  Future<List<Sale>> getSales({
    String? searchQuery,
    String? startDate,
    String? endDate,
    int limit = 200,
  }) async {
    final whereParts = <String>[];
    final args = <Object?>[];

    if (startDate != null && startDate.isNotEmpty) {
      whereParts.add('s.business_date >= ?');
      args.add(startDate);
    }
    if (endDate != null && endDate.isNotEmpty) {
      whereParts.add('s.business_date <= ?');
      args.add(endDate);
    }
    if (searchQuery != null && searchQuery.trim().isNotEmpty) {
      final q = '%${searchQuery.trim()}%';
      whereParts.add(
        '(s.receipt_no LIKE ? OR EXISTS ('
        'SELECT 1 FROM sale_items si WHERE si.sale_id = s.id AND si.name_snapshot LIKE ?'
        '))',
      );
      args.addAll([q, q]);
    }

    final whereClause =
        whereParts.isEmpty ? '' : 'WHERE ${whereParts.join(' AND ')}';

    final saleRows = await db.rawQuery(
      'SELECT s.* FROM sales s $whereClause ORDER BY s.created_at DESC, s.receipt_no DESC LIMIT ?',
      [...args, limit],
    );
    if (saleRows.isEmpty) return [];

    final saleIds = saleRows.map((r) => r['id'] as String).toList();
    final placeholders = List.filled(saleIds.length, '?').join(',');
    final itemRows = await db.rawQuery(
      'SELECT * FROM sale_items WHERE sale_id IN ($placeholders)',
      saleIds,
    );

    final itemsBySaleId = <String, List<SaleItem>>{};
    for (final row in itemRows) {
      final item = SaleItem.fromDbMap(row);
      itemsBySaleId.putIfAbsent(item.saleId, () => []).add(item);
    }

    return saleRows
        .map(
          (row) => Sale.fromDbMap(
            row,
            items: itemsBySaleId[row['id'] as String] ?? const [],
          ),
        )
        .toList();
  }

  // ===========================================================================
  // REPORTS & CSV EXPORT
  // ===========================================================================

  /// Computes sales summary for `[startDate, endDate]` (`YYYY-MM-DD` inclusive).
  /// Voided sales are excluded from totals, item quantities, and top items.
  Future<SalesReportSummary> getSalesReport({
    required String startDate,
    required String endDate,
  }) async {
    final totalsRows = await db.rawQuery(
      '''
      SELECT
        COALESCE(SUM(CASE WHEN status = 'completed' THEN total_cents ELSE 0 END), 0) AS total_cents,
        COALESCE(SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END), 0) AS completed_count,
        COALESCE(SUM(CASE WHEN status != 'completed' THEN 1 ELSE 0 END), 0) AS voided_count,
        COALESCE(SUM(CASE WHEN status = 'completed' AND payment_method = 'cash' THEN total_cents ELSE 0 END), 0) AS cash_cents,
        COALESCE(SUM(CASE WHEN status = 'completed' AND payment_method = 'gcash' THEN total_cents ELSE 0 END), 0) AS gcash_cents,
        COALESCE(SUM(CASE WHEN status = 'completed' AND payment_method NOT IN ('cash', 'gcash') THEN total_cents ELSE 0 END), 0) AS other_cents
      FROM sales
      WHERE business_date >= ? AND business_date <= ?
      ''',
      [startDate, endDate],
    );

    final t = totalsRows.first;
    final totalSalesCents = (t['total_cents'] as num).toInt();
    final completedCount = (t['completed_count'] as num).toInt();
    final voidedCount = (t['voided_count'] as num).toInt();
    final cashCents = (t['cash_cents'] as num).toInt();
    final gcashCents = (t['gcash_cents'] as num).toInt();
    final otherCents = (t['other_cents'] as num).toInt();

    final itemRows = await db.rawQuery(
      '''
      SELECT
        si.item_id,
        MAX(si.name_snapshot) AS name_snapshot,
        si.unit_type,
        COALESCE(SUM(si.qty_milli), 0) AS qty_sold_milli,
        COALESCE(SUM(si.line_total_cents), 0) AS revenue_cents
      FROM sale_items si
      INNER JOIN sales s ON s.id = si.sale_id
      WHERE s.status = 'completed'
        AND s.business_date >= ?
        AND s.business_date <= ?
      GROUP BY si.item_id, si.unit_type
      ORDER BY revenue_cents DESC, qty_sold_milli DESC
      ''',
      [startDate, endDate],
    );

    var totalKgMilli = 0;
    var totalPcMilli = 0;
    final breakdowns = <ItemSalesBreakdown>[];
    for (final row in itemRows) {
      final unitType = row['unit_type'] as String;
      final qtyMilli = (row['qty_sold_milli'] as num).toInt();
      if (unitType == UnitType.kg) {
        totalKgMilli += qtyMilli;
      } else {
        totalPcMilli += qtyMilli;
      }
      breakdowns.add(
        ItemSalesBreakdown(
          itemId: row['item_id'] as String,
          name: row['name_snapshot'] as String,
          unitType: unitType,
          qtySoldMilli: qtyMilli,
          revenueCents: (row['revenue_cents'] as num).toInt(),
        ),
      );
    }

    final lowRows = await db.query(
      'items',
      where: 'active = 1 AND stock_milli <= low_stock_milli',
      orderBy: 'stock_milli ASC, name ASC',
    );
    final lowItems = lowRows.map(PosItem.fromDbMap).toList();

    return SalesReportSummary(
      startDate: startDate,
      endDate: endDate,
      totalSalesCents: totalSalesCents,
      completedSalesCount: completedCount,
      voidedSalesCount: voidedCount,
      cashCents: cashCents,
      gcashCents: gcashCents,
      otherCents: otherCents,
      totalKgSoldMilli: totalKgMilli,
      totalPcSoldMilli: totalPcMilli,
      itemBreakdowns: breakdowns,
      lowStockItems: lowItems,
    );
  }

  /// Generates a clean CSV export string for `[startDate, endDate]`.
  Future<String> generateReportCsv({
    required String startDate,
    required String endDate,
  }) async {
    final report = await getSalesReport(startDate: startDate, endDate: endDate);
    final sales = await getSales(
      startDate: startDate,
      endDate: endDate,
      limit: 10000,
    );
    final shopName = (await getSetting(SettingsKeys.shopName)) ?? 'Simple POS';

    final buf = StringBuffer();
    buf.writeln('Shop,${_csvEscape(shopName)}');
    buf.writeln('Report Period,$startDate to $endDate');
    buf.writeln(
      'Total Sales (PHP),${MoneyStockFormatter.formatCentsPlain(report.totalSalesCents)}',
    );
    buf.writeln('Completed Sales,${report.completedSalesCount}');
    buf.writeln('Voided Sales,${report.voidedSalesCount}');
    buf.writeln(
      'Cash (PHP),${MoneyStockFormatter.formatCentsPlain(report.cashCents)}',
    );
    buf.writeln(
      'GCash (PHP),${MoneyStockFormatter.formatCentsPlain(report.gcashCents)}',
    );
    buf.writeln(
      'Other (PHP),${MoneyStockFormatter.formatCentsPlain(report.otherCents)}',
    );
    buf.writeln();

    buf.writeln('ITEM SALES BREAKDOWN');
    buf.writeln('Item,Unit,Quantity Sold,Revenue (PHP)');
    for (final b in report.itemBreakdowns) {
      final qtyStr = MoneyStockFormatter.formatQtyMilli(
        b.qtySoldMilli,
        b.unitType,
        fixedDecimals: b.unitType == UnitType.kg,
        includeUnit: false,
      );
      buf.writeln(
        '${_csvEscape(b.name)},${b.unitType},$qtyStr,${MoneyStockFormatter.formatCentsPlain(b.revenueCents)}',
      );
    }
    buf.writeln();

    buf.writeln('RECEIPTS');
    buf.writeln(
      'Receipt No,Business Date,Created At,Payment Method,Status,Total (PHP),Paid (PHP),Change (PHP),Void Reason',
    );
    for (final s in sales) {
      buf.writeln([
        _csvEscape(s.receiptNo),
        s.businessDate,
        s.createdAt,
        s.paymentMethod,
        s.status,
        MoneyStockFormatter.formatCentsPlain(s.totalCents),
        MoneyStockFormatter.formatCentsPlain(s.paidCents),
        MoneyStockFormatter.formatCentsPlain(s.changeCents),
        _csvEscape(s.voidReason ?? ''),
      ].join(','));
    }

    return buf.toString();
  }

  static String _csvEscape(String value) {
    if (value.contains(',') || value.contains('"') || value.contains('\n')) {
      return '"${value.replaceAll('"', '""')}"';
    }
    return value;
  }

  // ===========================================================================
  // END-OF-DAY (CLOSE & LOCK SALES FOR A BUSINESS DATE)
  // ===========================================================================

  Future<DayClosure?> getDayClosure(String businessDate) async {
    final rows = await db.query(
      'day_closures',
      where: 'business_date = ?',
      whereArgs: [businessDate],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return DayClosure.fromDbMap(rows.first);
  }

  Future<List<DayClosure>> getDayClosures({int limit = 60}) async {
    final rows = await db.query(
      'day_closures',
      orderBy: 'business_date DESC',
      limit: limit,
    );
    return rows.map(DayClosure.fromDbMap).toList();
  }

  /// Atomically computes the final sales summary for [businessDate], writes/locks
  /// the `day_closures` row (`synced = 0`), and prevents any further sales or
  /// voids on that business date.
  Future<DayClosure> closeAndLockDay({
    required String businessDate,
    String? note,
    DateTime? now,
  }) async {
    final tsIso = (now ?? DateTime.now()).toUtc().toIso8601String();
    late DayClosure closure;

    await db.transaction((txn) async {
      final totalsRows = await txn.rawQuery(
        '''
        SELECT
          COALESCE(SUM(CASE WHEN status = 'completed' THEN total_cents ELSE 0 END), 0) AS total_cents,
          COALESCE(SUM(CASE WHEN status = 'completed' THEN 1 ELSE 0 END), 0) AS completed_count,
          COALESCE(SUM(CASE WHEN status != 'completed' THEN 1 ELSE 0 END), 0) AS voided_count,
          COALESCE(SUM(CASE WHEN status = 'completed' AND payment_method = 'cash' THEN total_cents ELSE 0 END), 0) AS cash_cents,
          COALESCE(SUM(CASE WHEN status = 'completed' AND payment_method = 'gcash' THEN total_cents ELSE 0 END), 0) AS gcash_cents,
          COALESCE(SUM(CASE WHEN status = 'completed' AND payment_method NOT IN ('cash', 'gcash') THEN total_cents ELSE 0 END), 0) AS other_cents
        FROM sales
        WHERE business_date = ?
        ''',
        [businessDate],
      );
      final t = totalsRows.first;

      final qtyRows = await txn.rawQuery(
        '''
        SELECT
          COALESCE(SUM(CASE WHEN si.unit_type = 'kg' THEN si.qty_milli ELSE 0 END), 0) AS kg_milli,
          COALESCE(SUM(CASE WHEN si.unit_type = 'pc' THEN si.qty_milli ELSE 0 END), 0) AS pc_milli
        FROM sale_items si
        INNER JOIN sales s ON s.id = si.sale_id
        WHERE s.status = 'completed' AND s.business_date = ?
        ''',
        [businessDate],
      );
      final q = qtyRows.first;

      closure = DayClosure(
        businessDate: businessDate,
        totalSalesCents: (t['total_cents'] as num).toInt(),
        completedSalesCount: (t['completed_count'] as num).toInt(),
        voidedSalesCount: (t['voided_count'] as num).toInt(),
        cashCents: (t['cash_cents'] as num).toInt(),
        gcashCents: (t['gcash_cents'] as num).toInt(),
        otherCents: (t['other_cents'] as num).toInt(),
        totalKgMilli: (q['kg_milli'] as num).toInt(),
        totalPcsMilli: (q['pc_milli'] as num).toInt(),
        note: (note == null || note.trim().isEmpty) ? null : note.trim(),
        closedAt: tsIso,
        synced: false,
      );

      await txn.insert(
        'day_closures',
        closure.toDbMap(),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });

    return closure;
  }

  /// PIN-guarded emergency reopen of a business day if closed early by mistake.
  Future<void> unlockDay(String businessDate) async {
    await db.delete(
      'day_closures',
      where: 'business_date = ?',
      whereArgs: [businessDate],
    );
  }

  // ===========================================================================
  // CLOUD SYNC QUEUE QUERIES
  // ===========================================================================

  Future<List<DayClosure>> getUnsyncedDayClosures({int limit = 60}) async {
    final rows = await db.query(
      'day_closures',
      where: 'synced = 0',
      orderBy: 'business_date ASC',
      limit: limit,
    );
    return rows.map(DayClosure.fromDbMap).toList();
  }

  Future<List<Sale>> getUnsyncedSales({int limit = 200}) async {
    final saleRows = await db.query(
      'sales',
      where: 'synced = 0',
      orderBy: 'created_at ASC',
      limit: limit,
    );
    if (saleRows.isEmpty) return [];

    final saleIds = saleRows.map((r) => r['id'] as String).toList();
    final placeholders = List.filled(saleIds.length, '?').join(',');
    final itemRows = await db.rawQuery(
      'SELECT * FROM sale_items WHERE sale_id IN ($placeholders)',
      saleIds,
    );

    final itemsBySale = <String, List<SaleItem>>{};
    for (final r in itemRows) {
      final si = SaleItem.fromDbMap(r);
      itemsBySale.putIfAbsent(si.saleId, () => []).add(si);
    }

    return saleRows
        .map(
          (r) => Sale.fromDbMap(
            r,
            items: itemsBySale[r['id'] as String] ?? const [],
          ),
        )
        .toList();
  }

  Future<List<StockMovement>> getUnsyncedMovements({int limit = 500}) async {
    final rows = await db.query(
      'stock_movements',
      where: 'synced = 0',
      orderBy: 'created_at ASC',
      limit: limit,
    );
    return rows.map(StockMovement.fromDbMap).toList();
  }

  /// Marks ONLY the specific uploaded IDs as `synced = 1` and records [syncedAtIso].
  Future<void> markBatchSynced({
    required List<String> saleIds,
    required List<String> movementIds,
    List<String> closureDates = const [],
    required String syncedAtIso,
  }) async {
    await db.transaction((txn) async {
      if (saleIds.isNotEmpty) {
        final placeholders = List.filled(saleIds.length, '?').join(',');
        await txn.rawUpdate(
          'UPDATE sales SET synced = 1 WHERE id IN ($placeholders)',
          saleIds,
        );
      }
      if (movementIds.isNotEmpty) {
        final placeholders = List.filled(movementIds.length, '?').join(',');
        await txn.rawUpdate(
          'UPDATE stock_movements SET synced = 1 WHERE id IN ($placeholders)',
          movementIds,
        );
      }
      if (closureDates.isNotEmpty) {
        final placeholders = List.filled(closureDates.length, '?').join(',');
        await txn.rawUpdate(
          'UPDATE day_closures SET synced = 1 WHERE business_date IN ($placeholders)',
          closureDates,
        );
      }
      await txn.insert(
        'settings',
        {'key': SettingsKeys.lastSyncedAt, 'value': syncedAtIso},
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    });
  }

  /// Wipes all rows in all tables (used for testing Backup -> Wipe -> Restore).
  Future<void> wipeAllData() async {
    await db.transaction((txn) async {
      await txn.delete('sale_items');
      await txn.delete('stock_movements');
      await txn.delete('sales');
      await txn.delete('day_closures');
      await txn.delete('items');
      await txn.delete('settings');
    });
  }
}
