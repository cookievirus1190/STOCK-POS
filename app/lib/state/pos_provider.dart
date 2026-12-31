import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/constants/cloud_defaults.dart';
import '../core/database/pos_database.dart';
import '../core/utils/business_date.dart';
import '../core/utils/crypto_util.dart';
import '../models/models.dart';
import '../services/backup_service.dart';
import '../services/cloud_sync_service.dart';

/// Central application state using the `provider` ChangeNotifier pattern.
class PosProvider extends ChangeNotifier {
  static const Uuid _uuid = Uuid();
  static const String _prefSelectedCategory = 'ui_selected_category';

  final PosDatabase db;
  final BackupService backupService;
  late final CloudSyncService syncService;
  final SharedPreferences? prefs;

  bool _isInitialized = false;
  bool _isFirstLaunchDone = false;
  String _shopName = 'Simple POS';
  String _receiptFooter = 'Thank you for your business!';
  String? _pinHash;
  String _pinMode = 'pin'; // 'pin' | 'password'
  CashierRestrictions _restrictions = CashierRestrictions.strictCashier;
  bool _isOwnerMode = false;
  OwnerLinkConfig _ownerLinkConfig = const OwnerLinkConfig();

  List<PosItem> _allItems = [];
  final List<CartLine> _cart = [];
  bool _cartRestoredOnce = false;
  String _selectedCategory = 'All';
  String _posSearchQuery = '';
  String _nextReceiptPreview = '';
  DayClosure? _todayClosure;

  PosProvider({
    required this.db,
    BackupService? backupService,
    CloudSyncService? syncService,
    this.prefs,
  }) : backupService = backupService ?? BackupService() {
    this.syncService = syncService ??
        CloudSyncService(
          posDb: db,
          onSyncSuccess: (syncedAtIso) {
            _ownerLinkConfig = _ownerLinkConfig.copyWith(
              lastSyncedAt: syncedAtIso,
            );
            notifyListeners();
          },
        );
  }

  bool get isInitialized => _isInitialized;
  bool get isFirstLaunchDone => _isFirstLaunchDone;
  String get shopName => _shopName;
  String get receiptFooter => _receiptFooter;
  bool get hasPin => _pinHash != null && _pinHash!.isNotEmpty;
  bool get isPasswordMode => _pinMode == 'password';
  bool get isOwnerMode => _isOwnerMode;
  CashierRestrictions get restrictions => _restrictions;
  bool isRestricted(bool flag) => hasPin && !_isOwnerMode && flag;
  bool get isSettingsLocked => hasPin && !_isOwnerMode;
  OwnerLinkConfig get ownerLinkConfig => _ownerLinkConfig;

  List<PosItem> get allItems => List.unmodifiable(_allItems);
  List<PosItem> get activeItems =>
      _allItems.where((i) => i.active).toList(growable: false);

  List<String> get categories {
    final set = <String>{'All'};
    for (final item in activeItems) {
      final cat = item.category?.trim() ?? '';
      if (cat.isNotEmpty) {
        set.add(cat);
      }
    }
    return set.toList(growable: false);
  }

  String get selectedCategory => _selectedCategory;
  String get posSearchQuery => _posSearchQuery;
  String get nextReceiptPreview => _nextReceiptPreview;
  DayClosure? get todayClosure => _todayClosure;
  bool get isTodayClosed => _todayClosure != null;
  String get todayBusinessDate => BusinessDateUtil.todayManila();

  List<PosItem> get filteredPosItems {
    var list = activeItems;
    if (_selectedCategory != 'All') {
      list = list
          .where((i) => (i.category ?? '').toLowerCase() == _selectedCategory.toLowerCase())
          .toList();
    }
    if (_posSearchQuery.trim().isNotEmpty) {
      final q = _posSearchQuery.trim().toLowerCase();
      list = list.where((i) => i.name.toLowerCase().contains(q)).toList();
    }
    return list;
  }

  List<CartLine> get cart => List.unmodifiable(_cart);
  int get cartTotalCents =>
      _cart.fold<int>(0, (sum, line) => sum + line.lineTotalCents);

  /// Returns total `qty_milli` currently in cart for [itemId].
  int getCartQtyMilliForItem(String itemId) {
    return _cart
        .where((c) => c.item.id == itemId)
        .fold<int>(0, (sum, c) => sum + c.qtyMilli);
  }

  // ===========================================================================
  // INITIALIZATION & FIRST LAUNCH
  // ===========================================================================

  Future<void> initialize({bool runAutoBackup = true}) async {
    _selectedCategory = prefs?.getString(_prefSelectedCategory) ?? 'All';
    await reloadFromDatabase();
    _isInitialized = true;
    notifyListeners();

    if (_isFirstLaunchDone && runAutoBackup) {
      try {
        await backupService.runDailyAutoBackupIfNeeded(db);
      } catch (_) {
        // Non-fatal if external storage is temporarily unavailable
      }
    }
    await syncService.refreshTimerState();
  }

  Future<void> reloadFromDatabase() async {
    final settings = await db.getAllSettings();
    _isFirstLaunchDone = settings[SettingsKeys.firstLaunchDone] == '1';
    _shopName = (settings[SettingsKeys.shopName]?.trim().isNotEmpty ?? false)
        ? settings[SettingsKeys.shopName]!.trim()
        : 'Simple POS';
    _receiptFooter = settings[SettingsKeys.receiptFooter] ??
        'Thank you for buying wholesale!';
    _pinHash = settings[SettingsKeys.pinHash];
    _pinMode = settings[SettingsKeys.pinMode] == 'password' ? 'password' : 'pin';
    if (!hasPin) {
      _isOwnerMode = false;
    }

    final rawRestrictions = settings[SettingsKeys.cashierRestrictionsJson];
    if (rawRestrictions != null && rawRestrictions.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawRestrictions) as Map<String, dynamic>;
        _restrictions = CashierRestrictions.fromJson(decoded);
      } catch (_) {
        _restrictions = CashierRestrictions.strictCashier;
      }
    } else {
      _restrictions = CashierRestrictions.strictCashier;
    }

    var shopCode = settings[SettingsKeys.shopCode] ?? '';
    var deviceSecret = settings[SettingsKeys.deviceSecret] ?? '';
    if (shopCode.isEmpty) {
      shopCode = CryptoUtil.generateShopCode();
      await db.setSetting(SettingsKeys.shopCode, shopCode);
    }
    if (deviceSecret.isEmpty) {
      deviceSecret = CryptoUtil.generateDeviceSecret();
      await db.setSetting(SettingsKeys.deviceSecret, deviceSecret);
    }

    _ownerLinkConfig = OwnerLinkConfig(
      enabled: CloudDefaults.resolveEnabled(
        settings[SettingsKeys.ownerLinkEnabled],
      ),
      supabaseUrl: CloudDefaults.resolveSupabaseUrl(
        settings[SettingsKeys.supabaseUrl],
      ),
      anonKey: CloudDefaults.resolveAnonKey(
        settings[SettingsKeys.supabaseAnonKey],
      ),
      shopCode: shopCode,
      ownerPin: settings[SettingsKeys.ownerPin] ?? '',
      deviceSecret: deviceSecret,
      ownerViewUrl: CloudDefaults.resolveOwnerViewUrl(
        settings[SettingsKeys.ownerViewUrl],
      ),
      lastSyncedAt: settings[SettingsKeys.lastSyncedAt],
    );

    _allItems = await db.getItems(includeInactive: true);
    if (!categories.contains(_selectedCategory)) {
      _selectedCategory = 'All';
    }

    // Refresh cart item snapshots in case prices/names changed, or restore saved cart on launch
    final itemsById = {for (final i in _allItems) i.id: i};
    if (!_cartRestoredOnce) {
      _cartRestoredOnce = true;
      final savedCartRaw = settings[SettingsKeys.activeCartJson];
      if (savedCartRaw != null && savedCartRaw.isNotEmpty && _cart.isEmpty) {
        try {
          final decoded = jsonDecode(savedCartRaw) as List<dynamic>;
          for (final entry in decoded) {
            final map = entry as Map<String, dynamic>;
            final itemId = map['item_id'] as String?;
            final qtyMilli = (map['qty_milli'] as num?)?.toInt() ?? 0;
            final item = itemId != null ? itemsById[itemId] : null;
            if (item != null && item.active && qtyMilli > 0) {
              _cart.add(
                CartLine(
                  id: (map['id'] as String?) ?? _uuid.v4(),
                  item: item,
                  qtyMilli: qtyMilli,
                ),
              );
            }
          }
        } catch (_) {}
      }
    } else {
      for (var idx = _cart.length - 1; idx >= 0; idx--) {
        final updated = itemsById[_cart[idx].item.id];
        if (updated == null || !updated.active) {
          _cart.removeAt(idx);
        } else {
          _cart[idx] = _cart[idx].copyWith(item: updated);
        }
      }
    }

    _todayClosure = await db.getDayClosure(BusinessDateUtil.todayManila());
    _nextReceiptPreview = await db.peekNextReceiptNumber();
    notifyListeners();
  }

  void _persistCartToDb() {
    if (!db.isOpen) return;
    if (_cart.isEmpty) {
      unawaited(db.setSetting(SettingsKeys.activeCartJson, null));
      return;
    }
    final payload = _cart
        .map(
          (c) => {
            'id': c.id,
            'item_id': c.item.id,
            'qty_milli': c.qtyMilli,
          },
        )
        .toList();
    unawaited(db.setSetting(SettingsKeys.activeCartJson, jsonEncode(payload)));
  }

  Future<void> flushDatabase() async {
    try {
      await db.checkpointWal();
    } catch (_) {}
  }

  Future<void> completeFirstLaunch({
    required String shopName,
    String receiptFooter = 'Thank you for buying wholesale!',
    String? pin,
    bool isPassword = false,
    required bool loadSamples,
  }) async {
    final cleanShop =
        shopName.trim().isEmpty ? 'Simple POS' : shopName.trim();
    final hasSecret = pin != null && pin.trim().isNotEmpty;
    final saltedHash = hasSecret
        ? CryptoUtil.hashPinWithSalt(pin.trim())
        : null;

    await db.setSettingsBatch({
      SettingsKeys.shopName: cleanShop,
      SettingsKeys.receiptFooter: receiptFooter.trim(),
      SettingsKeys.pinHash: saltedHash,
      SettingsKeys.pinMode: hasSecret && isPassword ? 'password' : 'pin',
      SettingsKeys.firstLaunchDone: '1',
    });

    if (loadSamples) {
      final existing = await db.getItems(includeInactive: true);
      if (existing.isEmpty) {
        await db.loadSampleCatalog();
      }
    }

    await reloadFromDatabase();
    try {
      await backupService.runDailyAutoBackupIfNeeded(db);
    } catch (_) {}
    if (_ownerLinkConfig.isConfigured) {
      await syncService.refreshTimerState();
      syncService.triggerBackgroundPush();
    }
  }

  // ===========================================================================
  // PIN VERIFICATION & SETTINGS
  // ===========================================================================

  bool verifyPin(String enteredPin) {
    if (!hasPin) return true;
    return CryptoUtil.verifyPin(enteredPin, _pinHash);
  }

  Future<void> updateShopInfo({
    required String shopName,
    required String receiptFooter,
  }) async {
    final cleanShop =
        shopName.trim().isEmpty ? 'Simple POS' : shopName.trim();
    await db.setSettingsBatch({
      SettingsKeys.shopName: cleanShop,
      SettingsKeys.receiptFooter: receiptFooter.trim(),
    });
    _shopName = cleanShop;
    _receiptFooter = receiptFooter.trim();
    notifyListeners();
    syncService.triggerBackgroundPush();
  }

  void unlockOwnerMode() {
    if (!hasPin) return;
    _isOwnerMode = true;
    notifyListeners();
  }

  void lockCashierMode() {
    _isOwnerMode = false;
    notifyListeners();
  }

  Future<void> updateOwnerAuth({
    String? secret,
    required bool isPassword,
  }) async {
    if (secret == null || secret.trim().isEmpty) {
      await db.setSettingsBatch({
        SettingsKeys.pinHash: null,
        SettingsKeys.pinMode: 'pin',
      });
      _pinHash = null;
      _pinMode = 'pin';
      _isOwnerMode = false;
    } else {
      final mode = isPassword ? 'password' : 'pin';
      final hashed = CryptoUtil.hashPinWithSalt(secret.trim());
      await db.setSettingsBatch({
        SettingsKeys.pinHash: hashed,
        SettingsKeys.pinMode: mode,
      });
      _pinHash = hashed;
      _pinMode = mode;
      _isOwnerMode = true;
    }
    notifyListeners();
  }

  Future<void> updatePin(String? newPin) =>
      updateOwnerAuth(secret: newPin, isPassword: false);

  Future<void> updateCashierRestrictions(CashierRestrictions next) async {
    await db.setSetting(
      SettingsKeys.cashierRestrictionsJson,
      jsonEncode(next.toJson()),
    );
    _restrictions = next;
    notifyListeners();
  }

  // ===========================================================================
  // POS FILTERS & CART OPERATIONS
  // ===========================================================================

  void selectCategory(String category) {
    _selectedCategory = category;
    prefs?.setString(_prefSelectedCategory, category);
    notifyListeners();
  }

  void setPosSearchQuery(String query) {
    _posSearchQuery = query;
    notifyListeners();
  }

  /// Adds 1 piece (`+1000` milli) of a `pc` item to the cart (merging with existing line).
  void addPieceItemToCart(PosItem item, {int pieces = 1}) {
    if (pieces <= 0) return;
    final addMilli = pieces * 1000;
    final existingIdx = _cart.indexWhere((c) => c.item.id == item.id);
    if (existingIdx >= 0) {
      final current = _cart[existingIdx];
      _cart[existingIdx] = current.copyWith(
        qtyMilli: current.qtyMilli + addMilli,
      );
    } else {
      _cart.add(
        CartLine(
          id: _uuid.v4(),
          item: item,
          qtyMilli: addMilli,
        ),
      );
    }
    _persistCartToDb();
    notifyListeners();
  }

  /// Adds a weighed `kg` item (`qtyMilli` in integer grams) to the cart.
  void addKgItemToCart(PosItem item, {required int qtyMilli}) {
    if (qtyMilli <= 0) return;
    final existingIdx = _cart.indexWhere((c) => c.item.id == item.id);
    if (existingIdx >= 0) {
      final current = _cart[existingIdx];
      _cart[existingIdx] = current.copyWith(
        qtyMilli: current.qtyMilli + qtyMilli,
      );
    } else {
      _cart.add(
        CartLine(
          id: _uuid.v4(),
          item: item,
          qtyMilli: qtyMilli,
        ),
      );
    }
    _persistCartToDb();
    notifyListeners();
  }

  void updateCartLineQtyMilli(String cartLineId, int newQtyMilli) {
    if (newQtyMilli <= 0) {
      removeCartLine(cartLineId);
      return;
    }
    final idx = _cart.indexWhere((c) => c.id == cartLineId);
    if (idx < 0) return;
    _cart[idx] = _cart[idx].copyWith(qtyMilli: newQtyMilli);
    _persistCartToDb();
    notifyListeners();
  }

  void removeCartLine(String cartLineId) {
    _cart.removeWhere((c) => c.id == cartLineId);
    _persistCartToDb();
    notifyListeners();
  }

  void clearCart() {
    _cart.clear();
    _persistCartToDb();
    notifyListeners();
  }

  // ===========================================================================
  // CHECKOUT, VOIDS & END-OF-DAY
  // ===========================================================================

  Future<Sale> checkout({
    required int paidCents,
    required String paymentMethod,
  }) async {
    if (_cart.isEmpty) {
      throw StateError('Cart is empty.');
    }

    final drafts = _cart
        .map(
          (line) => SaleItemDraft(
            itemId: line.item.id,
            nameSnapshot: line.item.name,
            unitType: line.item.unitType,
            unitPriceCents: line.item.priceCents,
            qtyMilli: line.qtyMilli,
            lineTotalCents: line.lineTotalCents,
          ),
        )
        .toList();

    final sale = await db.recordSale(
      drafts: drafts,
      paidCents: paidCents,
      paymentMethod: paymentMethod,
    );

    _cart.clear();
    _persistCartToDb();
    await reloadFromDatabase();
    syncService.triggerBackgroundPush();
    try {
      await backupService.runDailyAutoBackupIfNeeded(db);
    } catch (_) {}
    return sale;
  }

  Future<Sale> voidSale({
    required String saleId,
    required String reason,
  }) async {
    final voided = await db.voidSale(saleId: saleId, reason: reason);
    await reloadFromDatabase();
    syncService.triggerBackgroundPush();
    return voided;
  }

  /// End-of-Day: locks sales for [businessDate] (defaults to Today in Asia/Manila),
  /// updates the daily local backup, and pushes all sales + EOD lock to Supabase.
  Future<({DayClosure closure, CloudPushResult pushResult})> closeDayAndPush({
    String? businessDate,
    String? note,
  }) async {
    final targetDate = businessDate ?? BusinessDateUtil.todayManila();
    final closure = await db.closeAndLockDay(
      businessDate: targetDate,
      note: note,
    );
    if (targetDate == BusinessDateUtil.todayManila()) {
      _cart.clear();
      _persistCartToDb();
    }
    await reloadFromDatabase();
    try {
      await backupService.runDailyAutoBackupIfNeeded(
        db,
        forceOverwriteToday: true,
      );
    } catch (_) {}

    final pushResult = await syncService.pushPending();
    _ownerLinkConfig = await syncService.loadConfig();
    notifyListeners();
    return (closure: closure, pushResult: pushResult);
  }

  Future<void> unlockDay(String businessDate) async {
    await db.unlockDay(businessDate);
    await reloadFromDatabase();
  }

  // ===========================================================================
  // STOCK & ITEMS MANAGEMENT
  // ===========================================================================

  Future<void> addStock({
    required String itemId,
    required int deltaMilli,
    String? note,
  }) async {
    await db.addStock(itemId: itemId, deltaMilli: deltaMilli, note: note);
    await reloadFromDatabase();
    syncService.triggerBackgroundPush();
  }

  Future<void> setActualCount({
    required String itemId,
    required int countedMilli,
    String? note,
  }) async {
    await db.setActualCount(
      itemId: itemId,
      countedMilli: countedMilli,
      note: note,
    );
    await reloadFromDatabase();
    syncService.triggerBackgroundPush();
  }

  Future<PosItem> createItem({
    required String name,
    String? category,
    required String unitType,
    required int priceCents,
    required int lowStockMilli,
    required int startingStockMilli,
    String? imageBase64,
  }) async {
    final item = await db.createItem(
      name: name,
      category: category,
      unitType: unitType,
      priceCents: priceCents,
      lowStockMilli: lowStockMilli,
      startingStockMilli: startingStockMilli,
      imageBase64: imageBase64,
    );
    await reloadFromDatabase();
    syncService.triggerBackgroundPush();
    return item;
  }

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
  }) async {
    final item = await db.updateItem(
      id: id,
      name: name,
      category: category,
      unitType: unitType,
      priceCents: priceCents,
      lowStockMilli: lowStockMilli,
      imageBase64: imageBase64,
      clearImage: clearImage,
      active: active,
    );
    await reloadFromDatabase();
    syncService.triggerBackgroundPush();
    return item;
  }

  /// Loads the default preset catalog (poultry cuts, parts, hotdogs with SRP).
  /// If [clearExisting] is true, resets/replaces existing items.
  /// If [clearExisting] is false, only inserts items that aren't already present.
  Future<int> loadPresetCatalog({bool clearExisting = false}) async {
    final count = await db.loadSampleCatalog(clearExisting: clearExisting);
    await reloadFromDatabase();
    syncService.triggerBackgroundPush();
    return count;
  }

  // ===========================================================================
  // BACKUP, RESTORE & OWNER PHONE LINK
  // ===========================================================================

  Future<File> backupNowAndShare() async {
    return backupService.shareBackupNow(db);
  }

  Future<BackupValidationResult> validateBackup(String filePath) {
    return backupService.validateBackupFile(filePath, factory: db.factory);
  }

  Future<void> restoreBackup(String filePath) async {
    _cart.clear();
    await backupService.restoreFromBackupFile(
      posDb: db,
      backupFilePath: filePath,
    );
    await reloadFromDatabase();
    await syncService.refreshTimerState();
    syncService.triggerBackgroundPush();
  }

  Future<void> saveOwnerLinkConfig(OwnerLinkConfig config) async {
    await syncService.saveConfig(config);
    _ownerLinkConfig = await syncService.loadConfig();
    notifyListeners();
    if (_ownerLinkConfig.isConfigured) {
      syncService.triggerBackgroundPush();
    }
  }

  Future<CloudPushResult> syncNow() async {
    final res = await syncService.pushPending();
    _ownerLinkConfig = await syncService.loadConfig();
    notifyListeners();
    return res;
  }

  String get formattedLastSyncTime {
    final raw = _ownerLinkConfig.lastSyncedAt;
    if (raw == null || raw.isEmpty) return 'Never';
    return BusinessDateUtil.formatTimeHm(raw);
  }

  @override
  void dispose() {
    syncService.dispose();
    super.dispose();
  }
}

