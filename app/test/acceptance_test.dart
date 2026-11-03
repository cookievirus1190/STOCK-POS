import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:simple_pos/core/constants/theme.dart';
import 'package:simple_pos/core/database/migrations.dart';
import 'package:simple_pos/core/database/pos_database.dart';
import 'package:simple_pos/core/utils/currency_formatter.dart';
import 'package:simple_pos/models/models.dart';
import 'package:simple_pos/services/backup_service.dart';
import 'package:simple_pos/services/cloud_sync_service.dart';
import 'package:simple_pos/widgets/item_card.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  Future<PosDatabase> openInMemoryDb() async {
    return PosDatabase.openAt(
      path: inMemoryDatabasePath,
      factory: databaseFactoryFfiNoIsolate,
    );
  }

  group('Simple POS Acceptance Tests (sqflite_common_ffi in-memory)', () {
    test(
      '1. Selling 12.5 kg of rice (stock 50.000 kg, ₱52/kg) -> stock 37.500 kg, total ₱650.00, one sale movement of -12500',
      () async {
        final db = await openInMemoryDb();
        addTearDown(db.close);

        final rice = await db.createItem(
          name: 'Sinandomeng Rice',
          category: 'Rice',
          unitType: UnitType.kg,
          priceCents: 5200, // ₱52.00/kg
          startingStockMilli: 50000, // 50.000 kg
        );
        expect(rice.stockMilli, 50000);

        final draft = SaleItemDraft.fromItem(
          item: rice,
          qtyMilli: 12500, // 12.500 kg
        );
        expect(draft.lineTotalCents, 65000); // ₱650.00

        final sale = await db.recordSale(
          drafts: [draft],
          paidCents: 65000,
          paymentMethod: PaymentMethodLabel.cash,
        );

        expect(sale.totalCents, 65000);
        expect(MoneyStockFormatter.formatCents(sale.totalCents), '₱650.00');

        final updatedRice = (await db.getItemById(rice.id))!;
        expect(updatedRice.stockMilli, 37500); // 37.500 kg
        expect(
          MoneyStockFormatter.formatQtyMilli(
            updatedRice.stockMilli,
            UnitType.kg,
            fixedDecimals: true,
          ),
          '37.500 kg',
        );

        final movements = await db.getMovementsForItem(rice.id);
        final saleMovements =
            movements.where((m) => m.type == MovementType.sale).toList();
        expect(saleMovements.length, 1);
        expect(saleMovements.single.deltaMilli, -12500);
        expect(saleMovements.single.refId, sale.id);
      },
    );

    test(
      '2. "₱200 worth" at ₱52/kg -> 3.846 kg; line total equals ₱200.00 (±₱0.01 1g quantization rounding)',
      () async {
        final db = await openInMemoryDb();
        addTearDown(db.close);

        final rice = await db.createItem(
          name: 'Rice',
          unitType: UnitType.kg,
          priceCents: 5200, // ₱52.00/kg
          startingStockMilli: 50000,
        );

        // Compute kg (in integer grams) for ₱200.00 (20,000 centavos)
        final qtyMilli = MoneyStockFormatter.computeKgMilliFromPesoCents(
          targetPesoCents: 20000,
          pricePerKgCents: rice.priceCents,
        );
        expect(qtyMilli, 3846); // 3.846 kg
        expect(
          MoneyStockFormatter.formatQtyMilli(
            qtyMilli,
            UnitType.kg,
            fixedDecimals: true,
          ),
          '3.846 kg',
        );

        // Line total = round(price_per_kg_cents * kg) = round(5200 * 3.846) = 19999 (₱199.99)
        final lineTotalCents = MoneyStockFormatter.computeLineTotalCents(
          unitPriceCents: rice.priceCents,
          qtyMilli: qtyMilli,
        );
        expect(lineTotalCents, 19999);
        expect((lineTotalCents - 20000).abs(), lessThanOrEqualTo(1));

        final sale = await db.recordSale(
          drafts: [SaleItemDraft.fromItem(item: rice, qtyMilli: qtyMilli)],
          paidCents: 20000,
        );
        expect(sale.totalCents, 19999);
        expect(sale.changeCents, 1);

        final afterRice = (await db.getItemById(rice.id))!;
        expect(afterRice.stockMilli, 50000 - 3846);
      },
    );

    test(
      '3. Selling 3 pcs (stock 10) -> 7. Voiding restores stock and excludes the sale from totals',
      () async {
        final db = await openInMemoryDb();
        addTearDown(db.close);

        final sack = await db.createItem(
          name: 'Empty Sack',
          category: 'Misc',
          unitType: UnitType.pc,
          priceCents: 1500, // ₱15.00/pc
          startingStockMilli: 10000, // 10 pcs
        );

        final saleTime = DateTime.utc(2026, 11, 3, 2, 0, 0);
        final sale = await db.recordSale(
          drafts: [
            SaleItemDraft.fromItem(
              item: sack,
              qtyMilli: 3000, // 3 pcs
            ),
          ],
          paidCents: 4500,
          now: saleTime,
        );

        final afterSale = (await db.getItemById(sack.id))!;
        expect(afterSale.stockMilli, 7000); // 7 pcs

        final reportBeforeVoid = await db.getSalesReport(
          startDate: sale.businessDate,
          endDate: sale.businessDate,
        );
        expect(reportBeforeVoid.totalSalesCents, 4500);
        expect(reportBeforeVoid.completedSalesCount, 1);
        expect(reportBeforeVoid.voidedSalesCount, 0);

        // Void the sale
        final voidedSale = await db.voidSale(
          saleId: sale.id,
          reason: 'Customer cancelled',
          now: saleTime.add(const Duration(minutes: 5)),
        );
        expect(voidedSale.isVoided, isTrue);
        expect(voidedSale.voidReason, 'Customer cancelled');

        // Stock restored back to 10 pcs
        final afterVoid = (await db.getItemById(sack.id))!;
        expect(afterVoid.stockMilli, 10000);

        // Excluded from report totals
        final reportAfterVoid = await db.getSalesReport(
          startDate: sale.businessDate,
          endDate: sale.businessDate,
        );
        expect(reportAfterVoid.totalSalesCents, 0);
        expect(reportAfterVoid.completedSalesCount, 0);
        expect(reportAfterVoid.voidedSalesCount, 1);
        expect(reportAfterVoid.itemBreakdowns, isEmpty);
      },
    );

    test(
      '4. "Set actual count" 30.000 kg from 37.500 -> movement -7500',
      () async {
        final db = await openInMemoryDb();
        addTearDown(db.close);

        final rice = await db.createItem(
          name: 'Dinorado Rice',
          unitType: UnitType.kg,
          priceCents: 5800,
          startingStockMilli: 37500, // 37.500 kg
        );

        final countMovement = await db.setActualCount(
          itemId: rice.id,
          countedMilli: 30000, // 30.000 kg
          note: 'Weekly physical count',
        );

        expect(countMovement.type, MovementType.count);
        expect(countMovement.deltaMilli, -7500);

        final updated = (await db.getItemById(rice.id))!;
        expect(updated.stockMilli, 30000);
      },
    );

    testWidgets(
      '5. Overselling makes stock negative, sale is not blocked, and tile shows negative stock in red',
      (WidgetTester tester) async {
        final db = await openInMemoryDb();
        addTearDown(db.close);

        final sugar = await db.createItem(
          name: 'Brown Sugar',
          category: 'Sugar',
          unitType: UnitType.kg,
          priceCents: 7200,
          startingStockMilli: 5000, // 5.000 kg
        );

        // Sell 8.500 kg (exceeds 5.000 kg stock by 3.500 kg)
        final sale = await db.recordSale(
          drafts: [
            SaleItemDraft.fromItem(item: sugar, qtyMilli: 8500),
          ],
          paidCents: 100000,
        );
        expect(sale.status, SaleStatus.completed);

        final oversoldItem = (await db.getItemById(sugar.id))!;
        expect(oversoldItem.stockMilli, -3500);
        expect(oversoldItem.isOutOfStock, isTrue);
        expect(oversoldItem.stockBadgeText, 'Out (-3.5 kg)');

        // Render ItemCard and verify negative stock is shown in red and tappable
        var tappedCount = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: PosTheme.themeData,
            home: Scaffold(
              body: SizedBox(
                width: 220,
                height: 200,
                child: ItemCard(
                  item: oversoldItem,
                  cartQtyMilli: 0,
                  onTap: () => tappedCount++,
                ),
              ),
            ),
          ),
        );

        final badgeFinder = find.text('Out (-3.5 kg)');
        expect(badgeFinder, findsOneWidget);

        final badgeText = tester.widget<Text>(badgeFinder);
        expect(badgeText.style?.color, const Color(0xFFFCA5A5));

        // Tile remains tappable even while negative
        await tester.tap(find.byType(ItemCard));
        expect(tappedCount, 1);
      },
    );

    test(
      '6. A failed sale transaction writes nothing (full atomic rollback)',
      () async {
        final db = await openInMemoryDb();
        addTearDown(db.close);

        final rice = await db.createItem(
          name: 'Jasmine Rice',
          unitType: UnitType.kg,
          priceCents: 6000,
          startingStockMilli: 50000,
        );

        // Draft 1 is valid; Draft 2 points to a non-existent item ID so the
        // transaction fails mid-way AFTER writing the sale header, receipt counter,
        // first sale_item, and deducting rice stock.
        final validDraft = SaleItemDraft.fromItem(item: rice, qtyMilli: 10000);
        const brokenDraft = SaleItemDraft(
          itemId: 'non-existent-item-id',
          nameSnapshot: 'Ghost Item',
          unitType: UnitType.pc,
          unitPriceCents: 1000,
          qtyMilli: 1000,
          lineTotalCents: 1000,
        );

        final now = DateTime.utc(2026, 11, 3, 3, 0, 0);
        await expectLater(
          () => db.recordSale(
            drafts: [validDraft, brokenDraft],
            paidCents: 100000,
            now: now,
          ),
          throwsA(isA<StateError>()),
        );

        // Verify nothing was written and stock + receipt counter were rolled back
        final sales = await db.getSales();
        expect(sales, isEmpty);

        final saleItemsRows = await db.db.query('sale_items');
        expect(saleItemsRows, isEmpty);

        final riceAfter = (await db.getItemById(rice.id))!;
        expect(riceAfter.stockMilli, 50000);

        final movements = await db.getMovementsForItem(rice.id);
        expect(
          movements.where((m) => m.type == MovementType.sale),
          isEmpty,
        );

        // Next valid sale on the same day still receives sequence 0001
        final validSale = await db.recordSale(
          drafts: [validDraft],
          paidCents: 60000,
          now: now,
        );
        expect(validSale.receiptNo, '20261103-0001');
      },
    );

    test(
      '7. Receipt numbers reset per Asia/Manila business day (YYYYMMDD-0001)',
      () async {
        final db = await openInMemoryDb();
        addTearDown(db.close);

        final item = await db.createItem(
          name: 'Feeds',
          unitType: UnitType.kg,
          priceCents: 4000,
          startingStockMilli: 100000,
        );
        final draft = SaleItemDraft.fromItem(item: item, qtyMilli: 1000);

        // 2026-11-03 10:00 AM Asia/Manila (02:00 UTC)
        final s1 = await db.recordSale(
          drafts: [draft],
          paidCents: 4000,
          now: DateTime.utc(2026, 11, 3, 2, 0),
        );
        // 2026-11-03 11:55 PM Asia/Manila (15:55 UTC)
        final s2 = await db.recordSale(
          drafts: [draft],
          paidCents: 4000,
          now: DateTime.utc(2026, 11, 3, 15, 55),
        );
        // 2026-11-04 12:05 AM Asia/Manila (2026-11-03 16:05 UTC) -> Next Manila day!
        final s3 = await db.recordSale(
          drafts: [draft],
          paidCents: 4000,
          now: DateTime.utc(2026, 11, 3, 16, 5),
        );

        expect(s1.businessDate, '2026-11-03');
        expect(s1.receiptNo, '20261103-0001');

        expect(s2.businessDate, '2026-11-03');
        expect(s2.receiptNo, '20261103-0002');

        expect(s3.businessDate, '2026-11-04');
        expect(s3.receiptNo, '20261104-0001');
      },
    );

    test(
      '8. Backup -> wipe -> restore gives identical data (plus rotating keep-7 pruning)',
      () async {
        final tempDir = await Directory.systemTemp.createTemp('simple_pos_test_');
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final liveDbPath = p.join(tempDir.path, 'live_pos.db');
        final db = await PosDatabase.openAt(
          path: liveDbPath,
          factory: databaseFactoryFfiNoIsolate,
        );
        addTearDown(db.close);

        await db.setSettingsBatch({
          SettingsKeys.shopName: 'Kuya Ben Wholesale',
          SettingsKeys.receiptFooter: 'Salamat po!',
          SettingsKeys.firstLaunchDone: '1',
        });

        final rice = await db.createItem(
          name: 'Sinandomeng Rice',
          category: 'Rice',
          unitType: UnitType.kg,
          priceCents: 5200,
          startingStockMilli: 50000,
        );
        final sack = await db.createItem(
          name: 'Empty Sack',
          category: 'Misc',
          unitType: UnitType.pc,
          priceCents: 1500,
          startingStockMilli: 20000,
        );

        final sale1 = await db.recordSale(
          drafts: [
            SaleItemDraft.fromItem(item: rice, qtyMilli: 12500),
            SaleItemDraft.fromItem(item: sack, qtyMilli: 2000),
          ],
          paidCents: 70000,
          now: DateTime.utc(2026, 11, 3, 4, 0),
        );
        final sale2 = await db.recordSale(
          drafts: [SaleItemDraft.fromItem(item: sack, qtyMilli: 1000)],
          paidCents: 1500,
          now: DateTime.utc(2026, 11, 3, 5, 0),
        );
        await db.voidSale(
          saleId: sale2.id,
          reason: 'Test void',
          now: DateTime.utc(2026, 11, 3, 5, 10),
        );

        // Snapshot exact rows across all 5 tables before backup
        final expectedSettings = await db.db.query('settings', orderBy: 'key ASC');
        final expectedItems = await db.db.query('items', orderBy: 'id ASC');
        final expectedSales = await db.db.query('sales', orderBy: 'id ASC');
        final expectedSaleItems =
            await db.db.query('sale_items', orderBy: 'id ASC');
        final expectedMovements =
            await db.db.query('stock_movements', orderBy: 'id ASC');
        expect(sale1.receiptNo, '20261103-0001');

        final backupService = BackupService();
        final backupPath = p.join(tempDir.path, 'manual_backup.db');
        await backupService.exportDatabaseSnapshot(
          db,
          destinationPath: backupPath,
        );

        final validation = await backupService.validateBackupFile(
          backupPath,
          factory: databaseFactoryFfiNoIsolate,
        );
        expect(validation.isValid, isTrue);
        expect(validation.schemaVersion, MigrationRunner.currentVersion);
        expect(validation.shopName, 'Kuya Ben Wholesale');
        expect(validation.itemsCount, 2);
        expect(validation.salesCount, 2);
        expect(validation.movementsCount, 6);

        // Wipe everything and confirm empty
        await db.wipeAllData();
        expect(await db.getItems(includeInactive: true), isEmpty);
        expect(await db.getSales(), isEmpty);

        // Restore from backup and verify 100% identical tables
        await backupService.restoreFromBackupFile(
          posDb: db,
          backupFilePath: backupPath,
        );

        expect(
          await db.db.query('settings', orderBy: 'key ASC'),
          equals(expectedSettings),
        );
        expect(
          await db.db.query('items', orderBy: 'id ASC'),
          equals(expectedItems),
        );
        expect(
          await db.db.query('sales', orderBy: 'id ASC'),
          equals(expectedSales),
        );
        expect(
          await db.db.query('sale_items', orderBy: 'id ASC'),
          equals(expectedSaleItems),
        );
        expect(
          await db.db.query('stock_movements', orderBy: 'id ASC'),
          equals(expectedMovements),
        );

        // Also verify automatic daily rotating backups keep at most 7
        final rotatingDir = Directory(p.join(tempDir.path, 'rotating'));
        for (var day = 1; day <= 9; day++) {
          await backupService.runDailyAutoBackupIfNeeded(
            db,
            now: DateTime.utc(2026, 11, day, 4, 0),
            overrideBackupDir: rotatingDir,
          );
        }
        final kept = await backupService.listRotatingBackups(
          overrideBackupDir: rotatingDir,
        );
        expect(kept.length, 7);
        expect(p.basename(kept.first.path), 'auto_backup_2026-11-09.db');
        expect(p.basename(kept.last.path), 'auto_backup_2026-11-03.db');
      },
    );

    test(
      '9. Push queue marks rows synced only on success and never double-inserts on retry (mock HTTP)',
      () async {
        final db = await openInMemoryDb();
        addTearDown(db.close);

        // Simulated remote Supabase mirror tables keyed by "SHOP_ID:ROW_ID"
        final remoteItems = <String, Map<String, dynamic>>{};
        final remoteSales = <String, Map<String, dynamic>>{};
        final remoteSaleItems = <String, Map<String, dynamic>>{};
        final remoteMovements = <String, Map<String, dynamic>>{};

        var httpCallCount = 0;
        var shouldFailAfterServerUpsert = false;
        var shouldReturn500BeforeUpsert = false;

        final mockClient = MockClient((http.Request request) async {
          httpCallCount++;
          expect(request.url.path, '/rest/v1/rpc/push_batch');

          if (shouldReturn500BeforeUpsert) {
            return http.Response('{"message":"offline"}', 503);
          }

          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final shopId = body['shop_id'] as String;
          final payload = body['payload'] as Map<String, dynamic>;

          // Upsert by (shop_id, id) exactly like the Postgres push_batch RPC
          for (final item in (payload['items'] as List<dynamic>)) {
            final map = Map<String, dynamic>.from(item as Map);
            remoteItems['$shopId:${map['id']}'] = map;
          }
          for (final sale in (payload['sales'] as List<dynamic>)) {
            final map = Map<String, dynamic>.from(sale as Map);
            remoteSales['$shopId:${map['id']}'] = map;
          }
          for (final si in (payload['sale_items'] as List<dynamic>)) {
            final map = Map<String, dynamic>.from(si as Map);
            remoteSaleItems['$shopId:${map['id']}'] = map;
          }
          for (final mv in (payload['stock_movements'] as List<dynamic>)) {
            final map = Map<String, dynamic>.from(mv as Map);
            remoteMovements['$shopId:${map['id']}'] = map;
          }

          if (shouldFailAfterServerUpsert) {
            // Simulates dropped connection AFTER server committed, forcing client retry!
            return http.Response('Gateway timeout after commit', 504);
          }

          return http.Response(
            jsonEncode({'ok': true, 'shop_id': shopId}),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        final syncService = CloudSyncService(
          posDb: db,
          httpClient: mockClient,
        );
        addTearDown(syncService.dispose);

        // Unconfigured -> zero HTTP calls
        final rice = await db.createItem(
          name: 'Sinandomeng Rice',
          unitType: UnitType.kg,
          priceCents: 5200,
          startingStockMilli: 50000,
        );
        final sale = await db.recordSale(
          drafts: [SaleItemDraft.fromItem(item: rice, qtyMilli: 5000)],
          paidCents: 26000,
        );

        final skippedRes = await syncService.pushPending();
        expect(skippedRes.skipped, isTrue);
        expect(httpCallCount, 0);

        // Configure Owner Phone Link
        await syncService.saveConfig(
          const OwnerLinkConfig(
            enabled: true,
            supabaseUrl: 'https://example.supabase.co',
            anonKey: 'test-anon-key',
            shopCode: 'SHOP01',
            ownerPin: '1234',
            deviceSecret: '0123456789abcdef0123456789abcdef',
          ),
        );

        // 1) Server returns 503 -> rows must remain synced = 0
        shouldReturn500BeforeUpsert = true;
        final failRes1 = await syncService.pushPending();
        expect(failRes1.success, isFalse);
        expect(httpCallCount, 1);
        expect((await db.getUnsyncedSales()).length, 1);
        expect((await db.getUnsyncedMovements()).length, 2);
        expect(await db.getSetting(SettingsKeys.lastSyncedAt), isNull);

        // 2) Server commits upsert, but network drops (504) -> rows stay synced = 0 locally
        shouldReturn500BeforeUpsert = false;
        shouldFailAfterServerUpsert = true;
        final failRes2 = await syncService.pushPending();
        expect(failRes2.success, isFalse);
        expect(httpCallCount, 2);
        expect(remoteSales.length, 1);
        expect(remoteMovements.length, 2);
        expect((await db.getUnsyncedSales()).length, 1);

        // 3) Retry succeeds (200 OK) -> marks rows synced = 1 and NEVER double-inserts!
        shouldFailAfterServerUpsert = false;
        final okRes = await syncService.pushPending(
          now: DateTime.utc(2026, 11, 3, 6, 30),
        );
        expect(okRes.success, isTrue);
        expect(okRes.salesSynced, 1);
        expect(okRes.movementsSynced, 2);
        expect(httpCallCount, 3);

        // Remote mirror still has exact 1 sale, 1 sale_item, 2 movements, 1 item (no duplicates!)
        expect(remoteItems.length, 1);
        expect(remoteSales.length, 1);
        expect(remoteSaleItems.length, 1);
        expect(remoteMovements.length, 2);

        // Local rows are now marked synced = 1
        expect(await db.getUnsyncedSales(), isEmpty);
        expect(await db.getUnsyncedMovements(), isEmpty);
        expect(
          await db.getSetting(SettingsKeys.lastSyncedAt),
          '2026-11-03T06:30:00.000Z',
        );

        // 4) Voiding an already-synced sale re-queues it (`synced = 0`) and updates mirror
        await db.voidSale(saleId: sale.id, reason: 'Wrong entry');
        expect((await db.getUnsyncedSales()).length, 1);
        expect((await db.getUnsyncedMovements()).length, 1);

        final voidSyncRes = await syncService.pushPending();
        expect(voidSyncRes.success, isTrue);
        expect(remoteSales.length, 1); // Still 1 sale, updated in-place to voided!
        expect(remoteSales['SHOP01:${sale.id}']?['status'], SaleStatus.voided);
        expect(remoteMovements.length, 3); // Initial restock + sale + void
      },
    );

    test(
      '10. Grams (g) weight entry, optional item photo persistence, and End-of-Day sales lock & push',
      () async {
        final db = await openInMemoryDb();
        addTearDown(db.close);

        // 1. Grams math: 250 g == 250 qty_milli (0.250 kg)
        final gramsMilli = MoneyStockFormatter.parseGramsToMilli('250');
        expect(gramsMilli, 250);
        expect(MoneyStockFormatter.formatGramsMilli(gramsMilli!), '250 g');
        expect(
          MoneyStockFormatter.formatQtyMilli(
            gramsMilli,
            UnitType.kg,
            fixedDecimals: true,
          ),
          '0.250 kg',
        );

        // 2. Create item with optional cropped photo (1x1 transparent PNG base64)
        const samplePngBase64 =
            'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
        final garlic = await db.createItem(
          name: 'Peeled Garlic',
          category: 'Spices',
          unitType: UnitType.kg,
          priceCents: 16000, // ₱160.00/kg
          startingStockMilli: 5000, // 5.000 kg (5,000 g)
          imageBase64: samplePngBase64,
        );
        expect(garlic.imageBase64, samplePngBase64);
        expect(garlic.imageBytes, isNotNull);

        // Sell 250 g of garlic at ₱160/kg -> ₱40.00 (4,000 centavos)
        final now = DateTime.utc(2026, 11, 3, 4, 0, 0);
        final draft = SaleItemDraft.fromItem(item: garlic, qtyMilli: gramsMilli);
        expect(draft.lineTotalCents, 4000);

        final sale = await db.recordSale(
          drafts: [draft],
          paidCents: 4000,
          now: now,
        );
        expect(sale.businessDate, '2026-11-03');

        final updatedGarlic = (await db.getItemById(garlic.id))!;
        expect(updatedGarlic.stockMilli, 4750); // 4.750 kg (4,750 g)

        // 3. Close & Lock End-of-Day sales for 2026-11-03
        final closure = await db.closeAndLockDay(
          businessDate: '2026-11-03',
          note: 'Cash drawer balanced',
          now: now.add(const Duration(hours: 8)),
        );
        expect(closure.businessDate, '2026-11-03');
        expect(closure.totalSalesCents, 4000);
        expect(closure.completedSalesCount, 1);
        expect(closure.totalKgMilli, 250);
        expect(closure.synced, isFalse);

        // Recording another sale or voiding on a locked date must be rejected
        await expectLater(
          () => db.recordSale(
            drafts: [draft],
            paidCents: 4000,
            now: now.add(const Duration(hours: 9)),
          ),
          throwsA(isA<StateError>()),
        );
        await expectLater(
          () => db.voidSale(saleId: sale.id, reason: 'Late void'),
          throwsA(isA<StateError>()),
        );

        // 4. CloudSyncService pushes day_closures and marks them synced
        final remoteClosures = <String, Map<String, dynamic>>{};
        final mockClient = MockClient((http.Request request) async {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          final shopId = body['shop_id'] as String;
          final payload = body['payload'] as Map<String, dynamic>;
          for (final dc in (payload['day_closures'] as List<dynamic>? ?? [])) {
            final map = Map<String, dynamic>.from(dc as Map);
            remoteClosures['$shopId:${map['business_date']}'] = map;
          }
          return http.Response(
            jsonEncode({'ok': true, 'shop_id': shopId}),
            200,
            headers: {'content-type': 'application/json'},
          );
        });

        final syncService = CloudSyncService(posDb: db, httpClient: mockClient);
        addTearDown(syncService.dispose);
        await syncService.saveConfig(
          const OwnerLinkConfig(
            enabled: true,
            supabaseUrl: 'https://example.supabase.co',
            anonKey: 'test-anon-key',
            shopCode: 'SHOP01',
            ownerPin: '', // empty PIN defaults to 1234 via effectiveOwnerPin
            deviceSecret: '0123456789abcdef0123456789abcdef',
          ),
        );

        final pushRes = await syncService.pushPending();
        expect(pushRes.success, isTrue);
        expect(remoteClosures['SHOP01:2026-11-03']?['total_sales_cents'], 4000);
        expect(await db.getUnsyncedDayClosures(), isEmpty);

        // 5. Unlocking day allows sales/voids again
        await db.unlockDay('2026-11-03');
        expect(await db.getDayClosure('2026-11-03'), isNull);
        final saleAfterUnlock = await db.recordSale(
          drafts: [draft],
          paidCents: 4000,
          now: now.add(const Duration(hours: 10)),
        );
        expect(saleAfterUnlock.status, SaleStatus.completed);
      },
    );
  });
}
