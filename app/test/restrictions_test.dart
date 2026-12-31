import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'package:simple_pos/core/constants/cloud_defaults.dart';
import 'package:simple_pos/core/database/pos_database.dart';
import 'package:simple_pos/models/models.dart';
import 'package:simple_pos/state/pos_provider.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
  });

  group('CashierRestrictions & Owner Lock (PIN / Password)', () {
    test('presets and JSON round-trip preserve every flag', () {
      const defaults = CashierRestrictions.strictCashier;
      expect(defaults.lockReports, isTrue);
      expect(defaults.lockPastDates, isTrue);
      expect(defaults.lockItems, isTrue);
      expect(defaults.lockStock, isTrue);
      expect(defaults.lockVoidSale, isTrue);
      expect(defaults.lockCloseDay, isFalse);
      expect(defaults.lockReopenDay, isTrue);
      expect(defaults.lockExportBackup, isTrue);

      final roundTrip = CashierRestrictions.fromJson(defaults.toJson());
      expect(roundTrip.matches(defaults), isTrue);

      const staff = CashierRestrictions.trustedStaff;
      expect(staff.lockStock, isFalse);
      expect(staff.lockReports, isTrue);

      const open = CashierRestrictions.open;
      expect(open.lockReports, isFalse);
      expect(open.lockItems, isFalse);
      expect(open.lockStock, isFalse);
      expect(open.lockVoidSale, isFalse);
    });

    test('supports PIN, custom password, Owner Mode toggle, and persisted restrictions', () async {
      final db = await PosDatabase.openAt(
        path: inMemoryDatabasePath,
        factory: databaseFactoryFfiNoIsolate,
      );
      addTearDown(db.close);

      final provider = PosProvider(db: db);
      await provider.initialize(runAutoBackup: false);

      // With no lock set, nothing is restricted
      expect(provider.hasPin, isFalse);
      expect(provider.isRestricted(provider.restrictions.lockReports), isFalse);
      expect(provider.isSettingsLocked, isFalse);

      // Set numeric PIN -> Owner Mode starts active right after setting
      await provider.updateOwnerAuth(secret: '2468', isPassword: false);
      expect(provider.hasPin, isTrue);
      expect(provider.isPasswordMode, isFalse);
      expect(provider.verifyPin('2468'), isTrue);
      expect(provider.verifyPin('9999'), isFalse);
      expect(provider.isOwnerMode, isTrue);
      expect(provider.isRestricted(provider.restrictions.lockReports), isFalse);

      // Lock back to Cashier Mode -> restrictions apply
      provider.lockCashierMode();
      expect(provider.isOwnerMode, isFalse);
      expect(provider.isSettingsLocked, isTrue);
      expect(provider.isRestricted(provider.restrictions.lockReports), isTrue);
      expect(provider.isRestricted(provider.restrictions.lockCloseDay), isFalse);

      // Custom restrictions persist across reloadFromDatabase
      await provider.updateCashierRestrictions(CashierRestrictions.trustedStaff);
      await provider.reloadFromDatabase();
      expect(provider.restrictions.lockStock, isFalse);
      expect(provider.restrictions.lockReports, isTrue);
      expect(provider.isRestricted(provider.restrictions.lockStock), isFalse);
      expect(provider.isRestricted(provider.restrictions.lockReports), isTrue);

      // Switch to custom alphanumeric password
      await provider.updateOwnerAuth(secret: 'Store@2026', isPassword: true);
      expect(provider.isPasswordMode, isTrue);
      expect(provider.verifyPin('Store@2026'), isTrue);
      expect(provider.verifyPin('2468'), isFalse);

      // Reload keeps password mode
      await provider.reloadFromDatabase();
      expect(provider.isPasswordMode, isTrue);
      expect(provider.verifyPin('Store@2026'), isTrue);

      // Removing lock clears everything
      await provider.updateOwnerAuth(secret: null, isPassword: false);
      expect(provider.hasPin, isFalse);
      expect(provider.isPasswordMode, isFalse);
      expect(provider.isOwnerMode, isFalse);
      expect(provider.isSettingsLocked, isFalse);
    });
  });

  group('CloudDefaults resolution', () {
    test('keeps sync disabled by default when no build-time defaults are set', () {
      expect(CloudDefaults.hasPreconfiguredBackend, isFalse);
      expect(CloudDefaults.resolveEnabled(null), isFalse);
      expect(CloudDefaults.resolveEnabled('0'), isFalse);
      expect(CloudDefaults.resolveEnabled('1'), isTrue);
    });

    test('saved values always override empty build-time defaults', () {
      expect(
        CloudDefaults.resolveSupabaseUrl('https://saved.supabase.co'),
        'https://saved.supabase.co',
      );
      expect(CloudDefaults.resolveAnonKey('  anon-key-123  '), 'anon-key-123');
      expect(
        CloudDefaults.resolveOwnerViewUrl('https://owner.netlify.app'),
        'https://owner.netlify.app',
      );
      expect(CloudDefaults.resolveSupabaseUrl(''), '');
      expect(CloudDefaults.resolveAnonKey(null), '');
    });
  });
}
