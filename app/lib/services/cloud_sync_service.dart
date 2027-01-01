import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants/cloud_defaults.dart';
import '../core/database/pos_database.dart';
import '../core/utils/crypto_util.dart';
import '../models/models.dart';

class CloudPushResult {
  final bool skipped;
  final bool success;
  final int salesSynced;
  final int movementsSynced;
  final int closuresSynced;
  final String? syncedAtIso;
  final String? errorMessage;

  const CloudPushResult({
    this.skipped = false,
    required this.success,
    this.salesSynced = 0,
    this.movementsSynced = 0,
    this.closuresSynced = 0,
    this.syncedAtIso,
    this.errorMessage,
  });
}

/// Optional one-way background sync from the shop tablet -> Supabase mirror.
///
/// Key guarantees:
/// - Zero network calls when Owner Phone Link is not configured.
/// - Runs every 2 minutes when configured, plus asynchronously after each sale
///   or stock/item change.
/// - Idempotent: uploads `synced = 0` rows (`sales`, `sale_items`, `stock_movements`)
///   plus a current `items` snapshot to `POST /rest/v1/rpc/push_batch`, which
///   upserts by `(shop_id, id)`.
/// - Marks ONLY the uploaded batch IDs `synced = 1` upon HTTP 2xx success.
/// - Failures are silent and automatically retried later.
class CloudSyncService {
  static const Duration periodicInterval = Duration(minutes: 2);
  static const Duration requestTimeout = Duration(seconds: 15);

  final PosDatabase posDb;
  final http.Client _httpClient;
  final void Function(String syncedAtIso)? onSyncSuccess;

  Timer? _periodicTimer;
  Future<CloudPushResult>? _inFlight;
  bool _pendingFollowUp = false;

  CloudSyncService({
    required this.posDb,
    http.Client? httpClient,
    this.onSyncSuccess,
  }) : _httpClient = httpClient ?? http.Client();

  Future<OwnerLinkConfig> loadConfig() async {
    final settings = await posDb.getAllSettings();
    return OwnerLinkConfig(
      enabled: CloudDefaults.resolveEnabled(
        settings[SettingsKeys.ownerLinkEnabled],
      ),
      supabaseUrl: CloudDefaults.resolveSupabaseUrl(
        settings[SettingsKeys.supabaseUrl],
      ),
      anonKey: CloudDefaults.resolveAnonKey(
        settings[SettingsKeys.supabaseAnonKey],
      ),
      shopCode: settings[SettingsKeys.shopCode] ?? '',
      ownerPin: settings[SettingsKeys.ownerPin] ?? '',
      deviceSecret: settings[SettingsKeys.deviceSecret] ?? '',
      ownerViewUrl: CloudDefaults.resolveOwnerViewUrl(
        settings[SettingsKeys.ownerViewUrl],
      ),
      lastSyncedAt: settings[SettingsKeys.lastSyncedAt],
    );
  }

  Future<void> saveConfig(OwnerLinkConfig config) async {
    await posDb.setSettingsBatch({
      SettingsKeys.ownerLinkEnabled: config.enabled ? '1' : '0',
      SettingsKeys.supabaseUrl: config.supabaseUrl.trim(),
      SettingsKeys.supabaseAnonKey: config.anonKey.trim(),
      SettingsKeys.shopCode: config.shopCode.trim().toUpperCase(),
      SettingsKeys.ownerPin: config.ownerPin.trim(),
      SettingsKeys.deviceSecret: config.deviceSecret.trim(),
      SettingsKeys.ownerViewUrl: config.ownerViewUrl.trim(),
    });
    await refreshTimerState();
  }

  /// Starts or stops the 2-minute periodic timer depending on whether
  /// Owner Phone Link is currently configured.
  Future<void> refreshTimerState() async {
    _periodicTimer?.cancel();
    _periodicTimer = null;

    if (!posDb.isOpen) return;
    final config = await loadConfig();
    if (!config.isConfigured) {
      // Strictly no timers or network traffic when unconfigured.
      return;
    }

    _periodicTimer = Timer.periodic(periodicInterval, (_) {
      triggerBackgroundPush();
    });
  }

  /// Fire-and-forget trigger called after sales, voids, stock changes, or item edits.
  void triggerBackgroundPush() {
    unawaited(pushPending());
  }

  /// Pushes unsynced rows + current items snapshot once.
  /// Coalesces overlapping triggers safely.
  Future<CloudPushResult> pushPending({DateTime? now}) async {
    if (_inFlight != null) {
      _pendingFollowUp = true;
      return _inFlight!;
    }

    final future = _executePush(now: now);
    _inFlight = future;
    try {
      final firstResult = await future;
      if (_pendingFollowUp) {
        _pendingFollowUp = false;
        _inFlight = null;
        return await pushPending(now: now);
      }
      return firstResult;
    } finally {
      _inFlight = null;
    }
  }

  Future<CloudPushResult> _executePush({DateTime? now}) async {
    if (!posDb.isOpen) {
      return const CloudPushResult(skipped: true, success: false);
    }

    final config = await loadConfig();
    if (!config.isConfigured) {
      return const CloudPushResult(skipped: true, success: false);
    }

    try {
      final shopName =
          (await posDb.getSetting(SettingsKeys.shopName)) ?? 'Simple POS';
      final allItems = await posDb.getItems(includeInactive: true);
      final unsyncedSales = await posDb.getUnsyncedSales();
      final unsyncedMovements = await posDb.getUnsyncedMovements();
      final unsyncedClosures = await posDb.getUnsyncedDayClosures();

      final saleItemsPayload = <Map<String, Object?>>[];
      for (final sale in unsyncedSales) {
        for (final line in sale.items) {
          saleItemsPayload.add(line.toDbMap());
        }
      }

      final cleanBaseUrl = config.supabaseUrl
          .trim()
          .replaceAll(RegExp(r'/+$'), '');
      final endpoint = Uri.parse('$cleanBaseUrl/rest/v1/rpc/push_batch');

      final ownerPinHash = CryptoUtil.hashOwnerPin(
        shopCode: config.shopCode,
        ownerPin: config.effectiveOwnerPin,
      );

      final requestBody = {
        'shop_id': config.shopCode.trim().toUpperCase(),
        'secret': config.deviceSecret.trim(),
        'payload': {
          'shop_name': shopName,
          'owner_pin_hash': ownerPinHash,
          'items': allItems.map((i) => i.toCloudSnapshotMap()).toList(),
          'sales': unsyncedSales
              .map(
                (s) => {
                  'id': s.id,
                  'receipt_no': s.receiptNo,
                  'business_date': s.businessDate,
                  'total_cents': s.totalCents,
                  'paid_cents': s.paidCents,
                  'change_cents': s.changeCents,
                  'payment_method': s.paymentMethod,
                  'status': s.status,
                  'void_reason': s.voidReason,
                  'created_at': s.createdAt,
                  'voided_at': s.voidedAt,
                },
              )
              .toList(),
          'sale_items': saleItemsPayload,
          'stock_movements': unsyncedMovements
              .map(
                (m) => {
                  'id': m.id,
                  'item_id': m.itemId,
                  'delta_milli': m.deltaMilli,
                  'type': m.type,
                  'ref_id': m.refId,
                  'note': m.note,
                  'created_at': m.createdAt,
                },
              )
              .toList(),
          'day_closures':
              unsyncedClosures.map((d) => d.toCloudMap()).toList(),
        },
      };

      final anonKey = config.anonKey.trim();
      final headers = <String, String>{
        'Content-Type': 'application/json',
        'apikey': anonKey,
        // Legacy JWT anon keys (eyJ...) double as Bearer tokens;
        // new sb_publishable_* keys must be sent in the apikey header only.
        if (anonKey.startsWith('eyJ')) 'Authorization': 'Bearer $anonKey',
      };
      final response = await _httpClient
          .post(
            endpoint,
            headers: headers,
            body: jsonEncode(requestBody),
          )
          .timeout(requestTimeout);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        final syncedAtIso = (now ?? DateTime.now()).toUtc().toIso8601String();
        final saleIds = unsyncedSales.map((s) => s.id).toList();
        final movementIds = unsyncedMovements.map((m) => m.id).toList();
        final closureDates =
            unsyncedClosures.map((c) => c.businessDate).toList();

        await posDb.markBatchSynced(
          saleIds: saleIds,
          movementIds: movementIds,
          closureDates: closureDates,
          syncedAtIso: syncedAtIso,
        );
        onSyncSuccess?.call(syncedAtIso);

        return CloudPushResult(
          success: true,
          salesSynced: saleIds.length,
          movementsSynced: movementIds.length,
          closuresSynced: closureDates.length,
          syncedAtIso: syncedAtIso,
        );
      }

      var friendlyError = 'HTTP ${response.statusCode}: ${response.body}';
      if (response.statusCode == 404 || response.body.contains('PGRST202')) {
        friendlyError =
            'Supabase connected, but the SQL tables/functions are not installed yet. Tap "COPY SQL SETUP SCRIPT" below and run it in Supabase SQL Editor.';
      } else if (response.statusCode == 401) {
        friendlyError =
            'Invalid Supabase Anon Key (HTTP 401). Copy the "anon public" key from Supabase Project Settings → API.';
      }

      // Non-2xx: leave synced = 0 so rows retry cleanly later.
      return CloudPushResult(
        success: false,
        errorMessage: friendlyError,
      );
    } catch (e) {
      // Silent failure when offline or unreachable; rows remain synced = 0.
      return CloudPushResult(
        success: false,
        errorMessage: e.toString(),
      );
    }
  }

  void dispose() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
  }
}
