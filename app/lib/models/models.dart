import 'dart:convert';
import 'dart:typed_data';

import '../core/utils/currency_formatter.dart';

class UnitType {
  static const String kg = 'kg';
  static const String pc = 'pc';
}

class PaymentMethodLabel {
  static const String cash = 'cash';
  static const String gcash = 'gcash';
  static const String other = 'other';

  static const List<String> all = [cash, gcash, other];

  static String displayName(String value) {
    switch (value.toLowerCase()) {
      case gcash:
        return 'GCash';
      case other:
        return 'Other';
      case cash:
      default:
        return 'Cash';
    }
  }
}

class MovementType {
  static const String sale = 'sale';
  static const String voided = 'void';
  static const String restock = 'restock';
  static const String count = 'count';
}

class SaleStatus {
  static const String completed = 'completed';
  static const String voided = 'voided';
}

class PosItem {
  static final Map<String, Uint8List> _decodedImageCache = {};

  final String id;
  final String name;
  final String? category;
  final String unitType; // 'kg' | 'pc'
  final int priceCents;
  final int stockMilli;
  final int lowStockMilli;
  final String? imageBase64;
  final bool active;
  final String updatedAt;

  const PosItem({
    required this.id,
    required this.name,
    this.category,
    required this.unitType,
    required this.priceCents,
    required this.stockMilli,
    required this.lowStockMilli,
    this.imageBase64,
    this.active = true,
    required this.updatedAt,
  });

  bool get isKg => unitType == UnitType.kg;
  bool get isPc => unitType == UnitType.pc;
  bool get isOutOfStock => stockMilli <= 0;
  bool get isLowStock => stockMilli > 0 && stockMilli <= lowStockMilli;
  bool get hasImage => imageBase64 != null && imageBase64!.trim().isNotEmpty;

  Uint8List? get imageBytes {
    final raw = imageBase64?.trim();
    if (raw == null || raw.isEmpty) return null;
    final cacheKey = '$id:$updatedAt:${raw.length}';
    final cached = _decodedImageCache[cacheKey];
    if (cached != null) return cached;
    try {
      final decoded = base64Decode(raw);
      if (_decodedImageCache.length > 200) {
        _decodedImageCache.clear();
      }
      _decodedImageCache[cacheKey] = decoded;
      return decoded;
    } catch (_) {
      return null;
    }
  }

  String get stockBadgeText =>
      MoneyStockFormatter.formatTileStockBadge(stockMilli, unitType);

  String get formattedPrice => isKg
      ? '${MoneyStockFormatter.formatCents(priceCents)}/kg'
      : '${MoneyStockFormatter.formatCents(priceCents)}/pc';

  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'name': name,
      'category': category,
      'unit_type': unitType,
      'price_cents': priceCents,
      'stock_milli': stockMilli,
      'low_stock_milli': lowStockMilli,
      'image_base64': imageBase64,
      'active': active ? 1 : 0,
      'updated_at': updatedAt,
    };
  }

  factory PosItem.fromDbMap(Map<String, Object?> map) {
    return PosItem(
      id: map['id'] as String,
      name: map['name'] as String,
      category: map['category'] as String?,
      unitType: map['unit_type'] as String,
      priceCents: (map['price_cents'] as num).toInt(),
      stockMilli: (map['stock_milli'] as num).toInt(),
      lowStockMilli: (map['low_stock_milli'] as num).toInt(),
      imageBase64: map['image_base64'] as String?,
      active: ((map['active'] as num?)?.toInt() ?? 1) == 1,
      updatedAt: map['updated_at'] as String,
    );
  }

  Map<String, Object?> toCloudSnapshotMap() {
    return {
      'id': id,
      'name': name,
      'category': category,
      'unit_type': unitType,
      'price_cents': priceCents,
      'stock_milli': stockMilli,
      'low_stock_milli': lowStockMilli,
      'image_base64': imageBase64,
      'is_low': stockMilli <= lowStockMilli,
      'active': active,
      'updated_at': updatedAt,
    };
  }
}

class CartLine {
  final String id;
  final PosItem item;
  final int qtyMilli;

  const CartLine({
    required this.id,
    required this.item,
    required this.qtyMilli,
  });

  int get lineTotalCents => MoneyStockFormatter.computeLineTotalCents(
        unitPriceCents: item.priceCents,
        qtyMilli: qtyMilli,
      );

  CartLine copyWith({
    PosItem? item,
    int? qtyMilli,
  }) {
    return CartLine(
      id: id,
      item: item ?? this.item,
      qtyMilli: qtyMilli ?? this.qtyMilli,
    );
  }
}

class SaleItemDraft {
  final String itemId;
  final String nameSnapshot;
  final String unitType;
  final int unitPriceCents;
  final int qtyMilli;
  final int lineTotalCents;

  const SaleItemDraft({
    required this.itemId,
    required this.nameSnapshot,
    required this.unitType,
    required this.unitPriceCents,
    required this.qtyMilli,
    required this.lineTotalCents,
  });

  factory SaleItemDraft.fromItem({
    required PosItem item,
    required int qtyMilli,
  }) {
    return SaleItemDraft(
      itemId: item.id,
      nameSnapshot: item.name,
      unitType: item.unitType,
      unitPriceCents: item.priceCents,
      qtyMilli: qtyMilli,
      lineTotalCents: MoneyStockFormatter.computeLineTotalCents(
        unitPriceCents: item.priceCents,
        qtyMilli: qtyMilli,
      ),
    );
  }
}

class SaleItem {
  final String id;
  final String saleId;
  final String itemId;
  final String nameSnapshot;
  final String unitType;
  final int unitPriceCents;
  final int qtyMilli;
  final int lineTotalCents;

  const SaleItem({
    required this.id,
    required this.saleId,
    required this.itemId,
    required this.nameSnapshot,
    required this.unitType,
    required this.unitPriceCents,
    required this.qtyMilli,
    required this.lineTotalCents,
  });

  /// Formats line e.g. `"Rice 12.500 kg × ₱52.00 = ₱650.00"` or `"Sack 3 pcs × ₱15.00 = ₱45.00"`.
  String get formattedReceiptLine {
    final qty = MoneyStockFormatter.formatQtyMilli(
      qtyMilli,
      unitType,
      fixedDecimals: unitType == UnitType.kg,
    );
    final unitPrice = MoneyStockFormatter.formatCents(unitPriceCents);
    final total = MoneyStockFormatter.formatCents(lineTotalCents);
    return '$nameSnapshot $qty × $unitPrice = $total';
  }

  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'sale_id': saleId,
      'item_id': itemId,
      'name_snapshot': nameSnapshot,
      'unit_type': unitType,
      'unit_price_cents': unitPriceCents,
      'qty_milli': qtyMilli,
      'line_total_cents': lineTotalCents,
    };
  }

  factory SaleItem.fromDbMap(Map<String, Object?> map) {
    return SaleItem(
      id: map['id'] as String,
      saleId: map['sale_id'] as String,
      itemId: map['item_id'] as String,
      nameSnapshot: map['name_snapshot'] as String,
      unitType: map['unit_type'] as String,
      unitPriceCents: (map['unit_price_cents'] as num).toInt(),
      qtyMilli: (map['qty_milli'] as num).toInt(),
      lineTotalCents: (map['line_total_cents'] as num).toInt(),
    );
  }
}

class Sale {
  final String id;
  final String receiptNo;
  final String businessDate;
  final int totalCents;
  final int paidCents;
  final int changeCents;
  final String paymentMethod;
  final String status;
  final String? voidReason;
  final String createdAt;
  final String? voidedAt;
  final bool synced;
  final List<SaleItem> items;

  const Sale({
    required this.id,
    required this.receiptNo,
    required this.businessDate,
    required this.totalCents,
    required this.paidCents,
    required this.changeCents,
    required this.paymentMethod,
    required this.status,
    this.voidReason,
    required this.createdAt,
    this.voidedAt,
    this.synced = false,
    this.items = const [],
  });

  bool get isVoided => status != SaleStatus.completed;

  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'receipt_no': receiptNo,
      'business_date': businessDate,
      'total_cents': totalCents,
      'paid_cents': paidCents,
      'change_cents': changeCents,
      'payment_method': paymentMethod,
      'status': status,
      'void_reason': voidReason,
      'created_at': createdAt,
      'voided_at': voidedAt,
      'synced': synced ? 1 : 0,
    };
  }

  factory Sale.fromDbMap(
    Map<String, Object?> map, {
    List<SaleItem> items = const [],
  }) {
    return Sale(
      id: map['id'] as String,
      receiptNo: map['receipt_no'] as String,
      businessDate: map['business_date'] as String,
      totalCents: (map['total_cents'] as num).toInt(),
      paidCents: (map['paid_cents'] as num).toInt(),
      changeCents: (map['change_cents'] as num).toInt(),
      paymentMethod: map['payment_method'] as String,
      status: map['status'] as String,
      voidReason: map['void_reason'] as String?,
      createdAt: map['created_at'] as String,
      voidedAt: map['voided_at'] as String?,
      synced: ((map['synced'] as num?)?.toInt() ?? 0) == 1,
      items: items,
    );
  }
}

class StockMovement {
  final String id;
  final String itemId;
  final int deltaMilli;
  final String type; // sale | void | restock | count
  final String? refId;
  final String? note;
  final String createdAt;
  final bool synced;

  const StockMovement({
    required this.id,
    required this.itemId,
    required this.deltaMilli,
    required this.type,
    this.refId,
    this.note,
    required this.createdAt,
    this.synced = false,
  });

  Map<String, Object?> toDbMap() {
    return {
      'id': id,
      'item_id': itemId,
      'delta_milli': deltaMilli,
      'type': type,
      'ref_id': refId,
      'note': note,
      'created_at': createdAt,
      'synced': synced ? 1 : 0,
    };
  }

  factory StockMovement.fromDbMap(Map<String, Object?> map) {
    return StockMovement(
      id: map['id'] as String,
      itemId: map['item_id'] as String,
      deltaMilli: (map['delta_milli'] as num).toInt(),
      type: map['type'] as String,
      refId: map['ref_id'] as String?,
      note: map['note'] as String?,
      createdAt: map['created_at'] as String,
      synced: ((map['synced'] as num?)?.toInt() ?? 0) == 1,
    );
  }
}

class ItemSalesBreakdown {
  final String itemId;
  final String name;
  final String unitType;
  final int qtySoldMilli;
  final int revenueCents;

  const ItemSalesBreakdown({
    required this.itemId,
    required this.name,
    required this.unitType,
    required this.qtySoldMilli,
    required this.revenueCents,
  });
}

class SalesReportSummary {
  final String startDate;
  final String endDate;
  final int totalSalesCents;
  final int completedSalesCount;
  final int voidedSalesCount;
  final int cashCents;
  final int gcashCents;
  final int otherCents;
  final int totalKgSoldMilli;
  final int totalPcSoldMilli;
  final List<ItemSalesBreakdown> itemBreakdowns;
  final List<PosItem> lowStockItems;

  const SalesReportSummary({
    required this.startDate,
    required this.endDate,
    required this.totalSalesCents,
    required this.completedSalesCount,
    required this.voidedSalesCount,
    required this.cashCents,
    required this.gcashCents,
    required this.otherCents,
    required this.totalKgSoldMilli,
    required this.totalPcSoldMilli,
    required this.itemBreakdowns,
    required this.lowStockItems,
  });
}

class BackupValidationResult {
  final bool isValid;
  final String? errorMessage;
  final int schemaVersion;
  final String shopName;
  final int itemsCount;
  final int salesCount;
  final int movementsCount;
  final String filePath;

  const BackupValidationResult({
    required this.isValid,
    this.errorMessage,
    this.schemaVersion = 0,
    this.shopName = '',
    this.itemsCount = 0,
    this.salesCount = 0,
    this.movementsCount = 0,
    required this.filePath,
  });
}

class DayClosure {
  final String businessDate;
  final int totalSalesCents;
  final int completedSalesCount;
  final int voidedSalesCount;
  final int cashCents;
  final int gcashCents;
  final int otherCents;
  final int totalKgMilli;
  final int totalPcsMilli;
  final String? note;
  final String closedAt;
  final bool synced;

  const DayClosure({
    required this.businessDate,
    required this.totalSalesCents,
    required this.completedSalesCount,
    required this.voidedSalesCount,
    this.cashCents = 0,
    this.gcashCents = 0,
    this.otherCents = 0,
    this.totalKgMilli = 0,
    this.totalPcsMilli = 0,
    this.note,
    required this.closedAt,
    this.synced = false,
  });

  Map<String, Object?> toDbMap() {
    return {
      'business_date': businessDate,
      'total_sales_cents': totalSalesCents,
      'completed_sales_count': completedSalesCount,
      'voided_sales_count': voidedSalesCount,
      'cash_cents': cashCents,
      'gcash_cents': gcashCents,
      'other_cents': otherCents,
      'total_kg_milli': totalKgMilli,
      'total_pcs_milli': totalPcsMilli,
      'note': note,
      'closed_at': closedAt,
      'synced': synced ? 1 : 0,
    };
  }

  factory DayClosure.fromDbMap(Map<String, Object?> map) {
    return DayClosure(
      businessDate: map['business_date'] as String,
      totalSalesCents: (map['total_sales_cents'] as num).toInt(),
      completedSalesCount: (map['completed_sales_count'] as num).toInt(),
      voidedSalesCount: (map['voided_sales_count'] as num).toInt(),
      cashCents: ((map['cash_cents'] as num?)?.toInt()) ?? 0,
      gcashCents: ((map['gcash_cents'] as num?)?.toInt()) ?? 0,
      otherCents: ((map['other_cents'] as num?)?.toInt()) ?? 0,
      totalKgMilli: ((map['total_kg_milli'] as num?)?.toInt()) ?? 0,
      totalPcsMilli: ((map['total_pcs_milli'] as num?)?.toInt()) ?? 0,
      note: map['note'] as String?,
      closedAt: map['closed_at'] as String,
      synced: ((map['synced'] as num?)?.toInt() ?? 0) == 1,
    );
  }

  Map<String, Object?> toCloudMap() {
    return {
      'business_date': businessDate,
      'total_sales_cents': totalSalesCents,
      'completed_sales_count': completedSalesCount,
      'voided_sales_count': voidedSalesCount,
      'cash_cents': cashCents,
      'gcash_cents': gcashCents,
      'other_cents': otherCents,
      'total_kg_milli': totalKgMilli,
      'total_pcs_milli': totalPcsMilli,
      'note': note,
      'closed_at': closedAt,
    };
  }
}

class OwnerLinkConfig {
  final bool enabled;
  final String supabaseUrl;
  final String anonKey;
  final String shopCode;
  final String ownerPin;
  final String deviceSecret;
  final String ownerViewUrl;
  final String? lastSyncedAt;

  const OwnerLinkConfig({
    this.enabled = false,
    this.supabaseUrl = '',
    this.anonKey = '',
    this.shopCode = '',
    this.ownerPin = '',
    this.deviceSecret = '',
    this.ownerViewUrl = '',
    this.lastSyncedAt,
  });

  String get effectiveOwnerPin =>
      ownerPin.trim().isEmpty ? '1234' : ownerPin.trim();

  bool get isConfigured =>
      enabled &&
      supabaseUrl.trim().isNotEmpty &&
      anonKey.trim().isNotEmpty &&
      shopCode.trim().length >= 4 &&
      deviceSecret.trim().length >= 16;

  /// Generates the instant-pairing QR code URL for the owner's phone.
  /// Prefills shop code, Owner Phone PIN, Supabase URL, and public anon key
  /// (NEVER the tablet's device secret).
  String buildQrUrl() {
    final base = ownerViewUrl.trim().isEmpty
        ? 'https://luminous-cocada-d8c2e7.netlify.app'
        : ownerViewUrl.trim();
    final uri = Uri.tryParse(base);
    if (uri == null) return base;
    final params = Map<String, String>.from(uri.queryParameters);
    params['shop'] = shopCode.trim().toUpperCase();
    params['pin'] = effectiveOwnerPin;
    if (supabaseUrl.trim().isNotEmpty) {
      params['url'] = supabaseUrl.trim();
    }
    if (anonKey.trim().isNotEmpty) {
      params['anon'] = anonKey.trim();
    }
    return uri.replace(queryParameters: params).toString();
  }

  OwnerLinkConfig copyWith({
    bool? enabled,
    String? supabaseUrl,
    String? anonKey,
    String? shopCode,
    String? ownerPin,
    String? deviceSecret,
    String? ownerViewUrl,
    String? lastSyncedAt,
  }) {
    return OwnerLinkConfig(
      enabled: enabled ?? this.enabled,
      supabaseUrl: supabaseUrl ?? this.supabaseUrl,
      anonKey: anonKey ?? this.anonKey,
      shopCode: shopCode ?? this.shopCode,
      ownerPin: ownerPin ?? this.ownerPin,
      deviceSecret: deviceSecret ?? this.deviceSecret,
      ownerViewUrl: ownerViewUrl ?? this.ownerViewUrl,
      lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
    );
  }
}

/// Configurable rules defining which features require the Owner PIN/Password
/// when the tablet is in Cashier Mode.
class CashierRestrictions {
  final bool lockReports;
  final bool lockPastDates;
  final bool lockItems;
  final bool lockStock;
  final bool lockVoidSale;
  final bool lockCloseDay;
  final bool lockReopenDay;
  final bool lockExportBackup;

  const CashierRestrictions({
    this.lockReports = true,
    this.lockPastDates = true,
    this.lockItems = true,
    this.lockStock = true,
    this.lockVoidSale = true,
    this.lockCloseDay = false,
    this.lockReopenDay = true,
    this.lockExportBackup = true,
  });

  static const CashierRestrictions strictCashier = CashierRestrictions(
    lockReports: true,
    lockPastDates: true,
    lockItems: true,
    lockStock: true,
    lockVoidSale: true,
    lockCloseDay: false,
    lockReopenDay: true,
    lockExportBackup: true,
  );

  static const CashierRestrictions trustedStaff = CashierRestrictions(
    lockReports: true,
    lockPastDates: true,
    lockItems: true,
    lockStock: false,
    lockVoidSale: true,
    lockCloseDay: false,
    lockReopenDay: true,
    lockExportBackup: true,
  );

  static const CashierRestrictions open = CashierRestrictions(
    lockReports: false,
    lockPastDates: false,
    lockItems: false,
    lockStock: false,
    lockVoidSale: false,
    lockCloseDay: false,
    lockReopenDay: false,
    lockExportBackup: false,
  );

  CashierRestrictions copyWith({
    bool? lockReports,
    bool? lockPastDates,
    bool? lockItems,
    bool? lockStock,
    bool? lockVoidSale,
    bool? lockCloseDay,
    bool? lockReopenDay,
    bool? lockExportBackup,
  }) {
    return CashierRestrictions(
      lockReports: lockReports ?? this.lockReports,
      lockPastDates: lockPastDates ?? this.lockPastDates,
      lockItems: lockItems ?? this.lockItems,
      lockStock: lockStock ?? this.lockStock,
      lockVoidSale: lockVoidSale ?? this.lockVoidSale,
      lockCloseDay: lockCloseDay ?? this.lockCloseDay,
      lockReopenDay: lockReopenDay ?? this.lockReopenDay,
      lockExportBackup: lockExportBackup ?? this.lockExportBackup,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'lock_reports': lockReports,
      'lock_past_dates': lockPastDates,
      'lock_items': lockItems,
      'lock_stock': lockStock,
      'lock_void_sale': lockVoidSale,
      'lock_close_day': lockCloseDay,
      'lock_reopen_day': lockReopenDay,
      'lock_export_backup': lockExportBackup,
    };
  }

  factory CashierRestrictions.fromJson(Map<String, dynamic> map) {
    return CashierRestrictions(
      lockReports: map['lock_reports'] as bool? ?? true,
      lockPastDates: map['lock_past_dates'] as bool? ?? true,
      lockItems: map['lock_items'] as bool? ?? true,
      lockStock: map['lock_stock'] as bool? ?? true,
      lockVoidSale: map['lock_void_sale'] as bool? ?? true,
      lockCloseDay: map['lock_close_day'] as bool? ?? false,
      lockReopenDay: map['lock_reopen_day'] as bool? ?? true,
      lockExportBackup: map['lock_export_backup'] as bool? ?? true,
    );
  }

  bool matches(CashierRestrictions other) {
    return lockReports == other.lockReports &&
        lockPastDates == other.lockPastDates &&
        lockItems == other.lockItems &&
        lockStock == other.lockStock &&
        lockVoidSale == other.lockVoidSale &&
        lockCloseDay == other.lockCloseDay &&
        lockReopenDay == other.lockReopenDay &&
        lockExportBackup == other.lockExportBackup;
  }
}

