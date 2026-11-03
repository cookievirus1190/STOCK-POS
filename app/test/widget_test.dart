import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:simple_pos/core/database/pos_database.dart';
import 'package:simple_pos/main.dart';
import 'package:simple_pos/state/pos_provider.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  testWidgets(
    'App launches completely offline from first launch -> setup -> POS counter without sync badge on POS',
    (WidgetTester tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      final db = await PosDatabase.openAt(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfiNoIsolate,
      );
      addTearDown(db.close);

      final provider = PosProvider(db: db);
      await provider.initialize(runAutoBackup: false);

      await tester.pumpWidget(SimplePosApp(provider: provider));
      await tester.pumpAndSettle();

      // Step 1: First Launch screen visible
      expect(find.text('Welcome to Simple POS'), findsOneWidget);
      await tester.tap(find.text('NEXT: OPTIONAL PIN'));
      await tester.pumpAndSettle();

      // Step 2: Skip optional PIN
      expect(find.text('2. Optional Settings PIN'), findsOneWidget);
      await tester.tap(find.text('SKIP PIN & NEXT'));
      await tester.pumpAndSettle();

      // Step 3: Load Wholesale Sample Items
      expect(find.text('3. Initial Products'), findsOneWidget);
      await tester.tap(find.text('LOAD WHOLESALE SAMPLE ITEMS'));
      await tester.pumpAndSettle();

      // Lands on main POS counter with shop name, sample items, stock badges, and Pay button
      expect(find.text('Mabuhay Wholesale'), findsOneWidget);
      expect(find.text('Sinandomeng Rice'), findsOneWidget);
      expect(find.text('250 kg left'), findsOneWidget);
      expect(find.text('PAY'), findsOneWidget);

      // Sync chip must NEVER appear on POS screen
      expect(find.textContaining('Last synced'), findsNothing);
    },
  );
}
