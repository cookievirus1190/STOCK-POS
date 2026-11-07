import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../core/constants/theme.dart';
import '../core/utils/crypto_util.dart';
import '../state/pos_provider.dart';

/// Screen 8: Settings
/// - Shop name & receipt footer
/// - Optional Settings PIN (set / change / remove)
/// - Backup & Restore (Backup now via share sheet, daily rotating copies, validated Restore)
/// - Owner phone link (Supabase URL + anon key + shop code + owner PIN + QR code + "Last synced hh:mm" chip)
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final TextEditingController _shopNameCtrl;
  late final TextEditingController _footerCtrl;

  late final TextEditingController _supabaseUrlCtrl;
  late final TextEditingController _anonKeyCtrl;
  late final TextEditingController _shopCodeCtrl;
  late final TextEditingController _ownerPinCtrl;
  late final TextEditingController _ownerViewUrlCtrl;
  bool _ownerLinkEnabled = false;
  bool _isSyncing = false;

  List<File> _rotatingBackups = [];

  @override
  void initState() {
    super.initState();
    final provider = context.read<PosProvider>();
    _shopNameCtrl = TextEditingController(text: provider.shopName);
    _footerCtrl = TextEditingController(text: provider.receiptFooter);

    final cfg = provider.ownerLinkConfig;
    _ownerLinkEnabled = cfg.enabled;
    _supabaseUrlCtrl = TextEditingController(text: cfg.supabaseUrl);
    _anonKeyCtrl = TextEditingController(text: cfg.anonKey);
    _shopCodeCtrl = TextEditingController(text: cfg.shopCode);
    _ownerPinCtrl = TextEditingController(text: cfg.ownerPin);
    _ownerViewUrlCtrl = TextEditingController(text: cfg.ownerViewUrl);

    _loadRotatingBackups();
  }

  @override
  void dispose() {
    _shopNameCtrl.dispose();
    _footerCtrl.dispose();
    _supabaseUrlCtrl.dispose();
    _anonKeyCtrl.dispose();
    _shopCodeCtrl.dispose();
    _ownerPinCtrl.dispose();
    _ownerViewUrlCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadRotatingBackups() async {
    try {
      final list = await context
          .read<PosProvider>()
          .backupService
          .listRotatingBackups();
      if (mounted) {
        setState(() => _rotatingBackups = list);
      }
    } catch (_) {}
  }

  Future<void> _saveShopInfo() async {
    await context.read<PosProvider>().updateShopInfo(
          shopName: _shopNameCtrl.text,
          receiptFooter: _footerCtrl.text,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Shop name & receipt footer saved.')),
    );
  }

  Future<void> _showChangePinDialog() async {
    final pin1 = TextEditingController();
    final pin2 = TextEditingController();
    String? errorText;

    final newPin = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: PosTheme.panelDark,
          title: const Text('Set Settings PIN'),
          content: SizedBox(
            width: 360,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: pin1,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: InputDecoration(
                    labelText: 'New PIN (4–6 digits)',
                    counterText: '',
                    errorText: errorText,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: pin2,
                  obscureText: true,
                  keyboardType: TextInputType.number,
                  maxLength: 6,
                  decoration: const InputDecoration(
                    labelText: 'Confirm New PIN',
                    counterText: '',
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('CANCEL'),
            ),
            ElevatedButton(
              onPressed: () {
                final a = pin1.text.trim();
                final b = pin2.text.trim();
                if (!RegExp(r'^\d{4,6}$').hasMatch(a)) {
                  setModalState(() => errorText = 'PIN must be 4 to 6 digits.');
                  return;
                }
                if (a != b) {
                  setModalState(() => errorText = 'PINs do not match.');
                  return;
                }
                Navigator.of(ctx).pop(a);
              },
              child: const Text('SAVE PIN'),
            ),
          ],
        ),
      ),
    );

    if (newPin == null || !mounted) return;
    await context.read<PosProvider>().updatePin(newPin);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Settings PIN updated.')),
    );
  }

  Future<void> _removePin() async {
    await context.read<PosProvider>().updatePin(null);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Settings PIN removed.')),
    );
  }

  Future<void> _confirmLoadPresets({required bool replace}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(replace ? 'Reset Catalog to Preset?' : 'Add Preset Items?'),
        content: Text(
          replace
              ? 'This will deactivate or clear current catalog items and replace them with the 25 preset poultry cuts, chicken parts, and hotdog products with SRP prices.\n\nSales and receipt history will remain intact.'
              : 'This will add any missing preset poultry cuts, chicken parts, and hotdog products (with official SRP prices) to your current catalog.\n\nExisting items and prices will not be modified.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: replace
                ? ElevatedButton.styleFrom(backgroundColor: PosTheme.borderRed)
                : null,
            child: Text(replace ? 'RESET & LOAD' : 'ADD PRESETS'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final count = await context
          .read<PosProvider>()
          .loadPresetCatalog(clearExisting: replace);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            replace
                ? 'Catalog reset: $count preset items loaded successfully.'
                : 'Added $count new preset items to catalog.',
          ),
          backgroundColor: PosTheme.borderGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to load presets: $e'),
          backgroundColor: PosTheme.borderRed,
        ),
      );
    }
  }

  Future<void> _backupNow() async {
    try {
      await context.read<PosProvider>().backupNowAndShare();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Backup failed: $e'),
          backgroundColor: PosTheme.accentRed,
        ),
      );
    }
  }

  Future<void> _pickAndRestoreBackup() async {
    final picked = await FilePicker.pickFile(
      dialogTitle: 'Select Simple POS Backup (.db)',
      type: FileType.any,
    );
    if (picked == null || picked.path == null || !mounted) return;
    await _validateAndConfirmRestore(picked.path!);
  }

  Future<void> _validateAndConfirmRestore(String filePath) async {
    final provider = context.read<PosProvider>();
    final validation = await provider.validateBackup(filePath);
    if (!mounted) return;

    if (!validation.isValid) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          backgroundColor: PosTheme.panelDark,
          title: const Text('Invalid Backup File'),
          content: Text(
            validation.errorMessage ?? 'Could not validate backup.',
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: PosTheme.panelDark,
        title: const Text('Confirm Database Restore'),
        content: SizedBox(
          width: 420,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Backup verified successfully:',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: PosTheme.borderGreen,
                ),
              ),
              const SizedBox(height: 10),
              Text('• Shop Name: ${validation.shopName}'),
              Text('• Schema Version: v${validation.schemaVersion}'),
              Text('• Items: ${validation.itemsCount}'),
              Text('• Sales / Receipts: ${validation.salesCount}'),
              Text('• Stock Movements: ${validation.movementsCount}'),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: PosTheme.accentRed.withValues(alpha: 0.22),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: PosTheme.borderRed),
                ),
                child: const Text(
                  'Warning: Restoring will replace all current data on this tablet with the backup file.',
                  style: TextStyle(fontSize: 12.5, color: PosTheme.borderRed),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: PosTheme.accentRed,
              side: const BorderSide(color: PosTheme.borderRed),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('REPLACE & RESTORE'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      await provider.restoreBackup(filePath);
      if (!mounted) return;
      _shopNameCtrl.text = provider.shopName;
      _footerCtrl.text = provider.receiptFooter;
      final cfg = provider.ownerLinkConfig;
      _ownerLinkEnabled = cfg.enabled;
      _supabaseUrlCtrl.text = cfg.supabaseUrl;
      _anonKeyCtrl.text = cfg.anonKey;
      _shopCodeCtrl.text = cfg.shopCode;
      _ownerPinCtrl.text = cfg.ownerPin;
      _ownerViewUrlCtrl.text = cfg.ownerViewUrl;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Database restored successfully.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Restore failed: $e'),
          backgroundColor: PosTheme.accentRed,
        ),
      );
    }
  }

  Future<void> _saveOwnerLink({bool syncImmediately = false}) async {
    final provider = context.read<PosProvider>();
    final current = provider.ownerLinkConfig;

    final url = _supabaseUrlCtrl.text.trim();
    final anon = _anonKeyCtrl.text.trim();
    if (syncImmediately && url.isNotEmpty && anon.isNotEmpty) {
      setState(() => _ownerLinkEnabled = true);
    }

    if (_ownerLinkEnabled) {
      if (url.isEmpty || anon.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Paste your Supabase Project URL and Anon Key first.'),
            backgroundColor: PosTheme.accentRed,
          ),
        );
        return;
      }
      final rawPin = _ownerPinCtrl.text.trim();
      final effectivePin = rawPin.isEmpty ? '1234' : rawPin;
      if (!RegExp(r'^\d{4,6}$').hasMatch(effectivePin)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Owner View PIN must be 4 to 6 digits.'),
            backgroundColor: PosTheme.accentRed,
          ),
        );
        return;
      }
      _ownerPinCtrl.text = effectivePin;
    }

    final updated = current.copyWith(
      enabled: _ownerLinkEnabled,
      supabaseUrl: url,
      anonKey: anon,
      shopCode: _shopCodeCtrl.text.trim().isEmpty
          ? CryptoUtil.generateShopCode()
          : _shopCodeCtrl.text.trim().toUpperCase(),
      ownerPin: _ownerPinCtrl.text.trim().isEmpty
          ? '1234'
          : _ownerPinCtrl.text.trim(),
      ownerViewUrl: _ownerViewUrlCtrl.text.trim(),
    );

    _shopCodeCtrl.text = updated.shopCode;
    await provider.saveOwnerLinkConfig(updated);
    if (!mounted) return;

    if (syncImmediately && _ownerLinkEnabled) {
      await _syncNow();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Supabase sync settings saved.')),
      );
    }
  }

  Future<void> _syncNow() async {
    if (_isSyncing) return;
    setState(() => _isSyncing = true);
    final res = await context.read<PosProvider>().syncNow();
    if (!mounted) return;
    setState(() => _isSyncing = false);

    if (res.skipped) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Configure & enable Owner Phone Link first.'),
        ),
      );
    } else if (res.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Synced to cloud mirror.')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Sync failed (will retry automatically): ${res.errorMessage}'),
          backgroundColor: PosTheme.accentRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PosProvider>();
    final cfg = provider.ownerLinkConfig;
    final previewConfig = cfg.copyWith(
      enabled: _ownerLinkEnabled,
      supabaseUrl: _supabaseUrlCtrl.text,
      anonKey: _anonKeyCtrl.text,
      shopCode: _shopCodeCtrl.text,
      ownerPin: _ownerPinCtrl.text,
      ownerViewUrl: _ownerViewUrlCtrl.text,
    );
    final qrData = previewConfig.buildQrUrl();

    return SingleChildScrollView(
      padding: const EdgeInsets.all(18),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // 1. Shop Name & Receipt Footer
              _sectionCard(
                title: 'SHOP & RECEIPT DETAILS',
                icon: Icons.storefront_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _shopNameCtrl,
                      decoration: const InputDecoration(labelText: 'Shop Name'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _footerCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Receipt Footer',
                      ),
                    ),
                    const SizedBox(height: 14),
                    Align(
                      alignment: Alignment.centerRight,
                      child: ElevatedButton.icon(
                        onPressed: _saveShopInfo,
                        icon: const Icon(Icons.save_outlined, size: 18),
                        label: const Text('SAVE SHOP DETAILS'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 2. Optional Settings PIN
              _sectionCard(
                title: 'SETTINGS PIN (OPTIONAL)',
                icon: Icons.lock_outline,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            provider.hasPin
                                ? 'Status: PIN Enabled (salted SHA-256)'
                                : 'Status: No PIN Set',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: provider.hasPin
                                  ? PosTheme.borderGreen
                                  : PosTheme.textMuted,
                            ),
                          ),
                          const SizedBox(height: 4),
                          const Text(
                            'Guards: viewing past dates in Receipts & Reports, unlocking a closed End-of-Day, voiding sales, stock adjustments, item/price edits, backup/restore, and settings.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: PosTheme.textMuted,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Wrap(
                      spacing: 8,
                      children: [
                        ElevatedButton(
                          onPressed: _showChangePinDialog,
                          child: Text(
                            provider.hasPin ? 'CHANGE PIN' : 'SET PIN',
                          ),
                        ),
                        if (provider.hasPin)
                          OutlinedButton(
                            onPressed: _removePin,
                            style: OutlinedButton.styleFrom(
                              foregroundColor: PosTheme.borderRed,
                              side: const BorderSide(color: PosTheme.borderRed),
                            ),
                            child: const Text('REMOVE PIN'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 3. Default Preset Menu (Poultry & Meats)
              _sectionCard(
                title: 'DEFAULT PRESET MENU (POULTRY & MEAT)',
                icon: Icons.restaurant_menu_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Decoded official price list with 25 items: Fresh Chicken cuts (kg), Chicken parts & offal (kg), and packaged Hotdogs & processed meats (pcs) with standard SRP prices.',
                      style: TextStyle(fontSize: 12.5, color: PosTheme.textMuted),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => _confirmLoadPresets(replace: false),
                          icon: const Icon(Icons.playlist_add, size: 18),
                          label: const Text('LOAD PRESET MENU (ADD MISSING)'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _confirmLoadPresets(replace: true),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: PosTheme.borderRed,
                            side: const BorderSide(color: PosTheme.borderRed),
                          ),
                          icon: const Icon(Icons.restart_alt, size: 18),
                          label: const Text('RESET & REPLACE ALL WITH PRESETS'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 4. Offline Backup & Restore
              _sectionCard(
                title: 'BACKUP & RESTORE (OFFLINE)',
                icon: Icons.backup_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Export the SQLite database file to Google Drive, Messenger, USB, or nearby phone. Automatic daily backups keep the last 7 business days in app storage.',
                      style: TextStyle(fontSize: 12.5, color: PosTheme.textMuted),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ElevatedButton.icon(
                          onPressed: _backupNow,
                          icon: const Icon(Icons.ios_share_outlined, size: 18),
                          label: const Text('BACKUP NOW (SHARE DB)'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _pickAndRestoreBackup,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: PosTheme.accentAmber,
                            side: const BorderSide(color: PosTheme.accentAmber),
                          ),
                          icon: const Icon(Icons.restore_outlined, size: 18),
                          label: const Text('RESTORE FROM FILE...'),
                        ),
                      ],
                    ),
                    if (_rotatingBackups.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      const Text(
                        'AUTOMATIC DAILY BACKUPS (KEEP 7):',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: PosTheme.textMuted,
                        ),
                      ),
                      const SizedBox(height: 8),
                      ..._rotatingBackups.map((file) {
                        final name = p.basename(file.path);
                        return Container(
                          margin: const EdgeInsets.only(bottom: 6),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: PosTheme.bgDark,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: PosTheme.borderDark),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  name,
                                  style: const TextStyle(
                                    fontFamily: 'Courier',
                                    fontSize: 12.5,
                                    color: PosTheme.textLight,
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: () {
                                  SharePlus.instance.share(
                                    ShareParams(files: [XFile(file.path)]),
                                  );
                                },
                                child: const Text('Share'),
                              ),
                              TextButton(
                                onPressed: () =>
                                    _validateAndConfirmRestore(file.path),
                                child: const Text(
                                  'Restore',
                                  style: TextStyle(color: PosTheme.accentAmber),
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 4. Supabase Cloud Sync & Owner Phone Link
              _sectionCard(
                title: 'SUPABASE CLOUD SYNC & OWNER VIEW',
                icon: Icons.cloud_sync_outlined,
                trailing: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: PosTheme.bgDark,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: cfg.lastSyncedAt != null
                          ? PosTheme.borderGreen
                          : PosTheme.borderMid,
                    ),
                  ),
                  child: Text(
                    'Last synced ${provider.formattedLastSyncTime}',
                    style: TextStyle(
                      fontFamily: 'Courier',
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: cfg.lastSyncedAt != null
                          ? PosTheme.borderGreen
                          : PosTheme.textMuted,
                    ),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Data is always saved first on this tablet (offline-safe). Enabling Supabase pushes items, photos, stock movements, receipts, and locked End-of-Day sales to your Supabase project automatically.',
                      style: TextStyle(fontSize: 12.5, color: PosTheme.textMuted),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: PosTheme.bgDark,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: PosTheme.borderMid),
                      ),
                      child: const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'SIMPLE 3-STEP SUPABASE SETUP:',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              color: PosTheme.accentAmber,
                              letterSpacing: 0.4,
                            ),
                          ),
                          SizedBox(height: 4),
                          Text(
                            '1. Create a free project at supabase.com\n'
                            '2. In Supabase SQL Editor, paste & run: supabase/migrations/20261103000000_simple_pos_mirror.sql\n'
                            '3. Copy your Project URL & Anon Public Key (Project Settings → API) below and tap SAVE & TEST PUSH.',
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.45,
                              color: PosTheme.textLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Material(
                      color: Colors.transparent,
                      child: SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        value: _ownerLinkEnabled,
                        activeThumbColor: PosTheme.borderGreen,
                        title: const Text(
                          'Enable Supabase Cloud Sync',
                          style: TextStyle(fontWeight: FontWeight.bold),
                        ),
                        onChanged: (v) => setState(() => _ownerLinkEnabled = v),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: _supabaseUrlCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: '1. Supabase Project URL (Required)',
                        hintText: 'https://xxxxxxxxxxxx.supabase.co',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _anonKeyCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: '2. Supabase Anon Public Key (Required)',
                        hintText: 'eyJhbGciOiJIUzI1NiIsInR5cCI6...',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _shopCodeCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              labelText: 'Shop Code (Auto-generated)',
                              suffixIcon: IconButton(
                                tooltip: 'Generate new code',
                                icon: const Icon(Icons.refresh, size: 18),
                                onPressed: () {
                                  setState(() {
                                    _shopCodeCtrl.text =
                                        CryptoUtil.generateShopCode();
                                  });
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _ownerPinCtrl,
                            keyboardType: TextInputType.number,
                            maxLength: 6,
                            decoration: const InputDecoration(
                              labelText: 'Owner Phone PIN (Default: 1234)',
                              counterText: '',
                              hintText: '4–6 digits (defaults to 1234 if blank)',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _ownerViewUrlCtrl,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        labelText: 'Owner View Web App URL (Optional — for QR code)',
                        hintText: 'https://your-owner-view.netlify.app',
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        ElevatedButton.icon(
                          onPressed: _isSyncing
                              ? null
                              : () => _saveOwnerLink(syncImmediately: true),
                          icon: const Icon(Icons.cloud_done_outlined, size: 18),
                          label: Text(
                            _isSyncing
                                ? 'SAVING & SYNCING...'
                                : 'SAVE & TEST PUSH',
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _saveOwnerLink(syncImmediately: false),
                          icon: const Icon(Icons.save_outlined, size: 18),
                          label: const Text('SAVE ONLY'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _isSyncing ? null : _syncNow,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: PosTheme.borderBlue,
                            side: const BorderSide(color: PosTheme.borderBlue),
                          ),
                          icon: const Icon(Icons.cloud_upload_outlined, size: 18),
                          label: Text(_isSyncing ? 'SYNCING...' : 'SYNC NOW'),
                        ),
                      ],
                    ),

                    if (_shopCodeCtrl.text.trim().isNotEmpty &&
                        _supabaseUrlCtrl.text.trim().isNotEmpty) ...[
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: PosTheme.bgDark,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: PosTheme.borderMid),
                        ),
                        child: Wrap(
                          spacing: 20,
                          runSpacing: 16,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: QrImageView(
                                data: qrData,
                                version: QrVersions.auto,
                                size: 164,
                              ),
                            ),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 480),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'Scan with Owner Phone Camera',
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: PosTheme.textWhite,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    'Shop Code: ${_shopCodeCtrl.text.trim().toUpperCase()}',
                                    style: const TextStyle(
                                      fontFamily: 'Courier',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w900,
                                      color: PosTheme.accentAmber,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Opens owner-view with your Shop Code & Supabase project prefilled. Enter your Owner Phone PIN once on your phone to view live sales & stock.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: PosTheme.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  TextButton.icon(
                                    onPressed: () {
                                      Clipboard.setData(
                                        ClipboardData(text: qrData),
                                      );
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Owner link copied to clipboard.',
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.copy, size: 15),
                                    label: const Text('Copy Link'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionCard({
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: PosTheme.panelDark,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosTheme.borderDark),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, color: PosTheme.borderGreen, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w900,
                    color: PosTheme.textWhite,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
          const Divider(height: 22),
          child,
        ],
      ),
    );
  }
}
