import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../core/constants/cloud_defaults.dart';
import '../core/constants/theme.dart';
import '../core/utils/crypto_util.dart';
import '../models/models.dart';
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
    final provider = context.read<PosProvider>();
    final secret1 = TextEditingController();
    final secret2 = TextEditingController();
    bool usePassword = provider.isPasswordMode;
    bool obscure = true;
    String? errorText;

    final result = await showDialog<({String secret, bool isPassword})>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) => AlertDialog(
          backgroundColor: PosTheme.panelDark,
          title: Text(
            provider.hasPin ? 'Change Owner Lock' : 'Set Owner Lock',
          ),
          content: SizedBox(
            width: 390,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'Choose how you want to unlock restricted features on this tablet.',
                  style: TextStyle(fontSize: 12.5, color: PosTheme.textMuted),
                ),
                const SizedBox(height: 12),
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment<bool>(
                      value: false,
                      icon: Icon(Icons.dialpad, size: 16),
                      label: Text('PIN (4–6 digits)'),
                    ),
                    ButtonSegment<bool>(
                      value: true,
                      icon: Icon(Icons.password, size: 16),
                      label: Text('Password'),
                    ),
                  ],
                  selected: {usePassword},
                  onSelectionChanged: (selection) {
                    setModalState(() {
                      usePassword = selection.first;
                      secret1.clear();
                      secret2.clear();
                      errorText = null;
                    });
                  },
                ),
                const SizedBox(height: 14),
                TextField(
                  controller: secret1,
                  obscureText: obscure,
                  keyboardType:
                      usePassword ? TextInputType.text : TextInputType.number,
                  maxLength: usePassword ? 32 : 6,
                  decoration: InputDecoration(
                    labelText: usePassword
                        ? 'New Password (min 4 characters)'
                        : 'New PIN (4–6 digits)',
                    counterText: '',
                    errorText: errorText,
                    suffixIcon: IconButton(
                      icon: Icon(
                        obscure
                            ? Icons.visibility_outlined
                            : Icons.visibility_off_outlined,
                        size: 19,
                      ),
                      onPressed: () => setModalState(() => obscure = !obscure),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: secret2,
                  obscureText: obscure,
                  keyboardType:
                      usePassword ? TextInputType.text : TextInputType.number,
                  maxLength: usePassword ? 32 : 6,
                  decoration: InputDecoration(
                    labelText: usePassword
                        ? 'Confirm New Password'
                        : 'Confirm New PIN',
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
                final a = secret1.text.trim();
                final b = secret2.text.trim();
                if (usePassword) {
                  if (a.length < 4) {
                    setModalState(
                      () => errorText = 'Password must be at least 4 characters.',
                    );
                    return;
                  }
                } else if (!RegExp(r'^\d{4,6}$').hasMatch(a)) {
                  setModalState(() => errorText = 'PIN must be 4 to 6 digits.');
                  return;
                }
                if (a != b) {
                  setModalState(
                    () => errorText =
                        usePassword ? 'Passwords do not match.' : 'PINs do not match.',
                  );
                  return;
                }
                Navigator.of(ctx).pop((secret: a, isPassword: usePassword));
              },
              child: const Text('SAVE LOCK'),
            ),
          ],
        ),
      ),
    );

    secret1.dispose();
    secret2.dispose();
    if (result == null || !mounted) return;
    await context.read<PosProvider>().updateOwnerAuth(
          secret: result.secret,
          isPassword: result.isPassword,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.isPassword
              ? 'Owner password saved.'
              : 'Owner PIN saved.',
        ),
      ),
    );
  }

  Future<void> _removePin() async {
    await context.read<PosProvider>().updateOwnerAuth(
          secret: null,
          isPassword: false,
        );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Owner lock removed. All features are now open.'),
      ),
    );
  }

  Future<void> _confirmLoadPresets({required bool replace}) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(replace ? 'Reset Catalog to Preset?' : 'Add Preset Items?'),
        content: Text(
          replace
              ? 'This will deactivate or clear current catalog items and replace them with all 92 preset items (chicken cuts, chicken parts, hotdogs, frozen foods, and grocery items, with ₱1.00 / 0 stock placeholders for unpriced items).\n\nSales and receipt history will remain intact.'
              : 'This will add any missing preset items (all 92 chicken cuts, chicken parts, hotdogs, frozen foods, and grocery items, with ₱1.00 / 0 stock placeholders for unpriced items) to your current catalog.\n\nExisting items and prices will not be modified.',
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
              // 1. Owner Lock & Cashier Restrictions
              _buildOwnerLockCard(provider),
              const SizedBox(height: 16),

              // 2. Shop Name & Receipt Footer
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

              // 3. Owner Phone View (Live Sales & Stock)
              _sectionCard(
                title: 'OWNER PHONE VIEW (LIVE SALES & STOCK)',
                icon: Icons.phone_android_outlined,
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
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Expanded(
                          child: Text(
                            'See live sales, daily progress, and stock levels from your phone. Your shop records are always saved on this tablet first — even without internet.',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: PosTheme.textMuted,
                            ),
                          ),
                        ),
                        if (CloudDefaults.hasPreconfiguredBackend) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(
                                color: const Color(0xFF16A34A),
                              ),
                            ),
                            child: const Text(
                              'Built-in Cloud Ready',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF15803D),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (CloudDefaults.hasPreconfiguredBackend ||
                        cfg.isConfigured) ...[
                      const SizedBox(height: 10),
                      Material(
                        color: Colors.transparent,
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          value: _ownerLinkEnabled,
                          activeThumbColor: PosTheme.borderGreen,
                          title: const Text(
                            'Enable Live Sync to Owner Phone',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 13.5,
                            ),
                          ),
                          subtitle: const Text(
                            'Syncs automatically after each sale and every 2 minutes',
                            style: TextStyle(
                              fontSize: 12,
                              color: PosTheme.textMuted,
                            ),
                          ),
                          onChanged: (v) =>
                              setState(() => _ownerLinkEnabled = v),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _ownerPinCtrl,
                              keyboardType: TextInputType.number,
                              maxLength: 6,
                              decoration: const InputDecoration(
                                labelText: 'Owner Phone PIN (Default: 1234)',
                                counterText: '',
                                hintText: '4–6 digits',
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          SizedBox(
                            height: 48,
                            child: ElevatedButton.icon(
                              onPressed: _isSyncing
                                  ? null
                                  : () => _saveOwnerLink(syncImmediately: true),
                              icon: const Icon(
                                Icons.cloud_done_outlined,
                                size: 17,
                              ),
                              label: Text(
                                _isSyncing ? 'SAVING...' : 'SAVE PIN & SYNC',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    if (_shopCodeCtrl.text.trim().isNotEmpty &&
                        _supabaseUrlCtrl.text.trim().isNotEmpty) ...[
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: PosTheme.bgDark,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: PosTheme.borderMid),
                        ),
                        child: Wrap(
                          spacing: 20,
                          runSpacing: 14,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: QrImageView(
                                data: qrData,
                                version: QrVersions.auto,
                                size: 152,
                              ),
                            ),
                            ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 460),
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
                                    'Opens your live dashboard instantly — no typing needed. Scan again if you change the Owner Phone PIN.',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: PosTheme.textMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 8,
                                    children: [
                                      ElevatedButton.icon(
                                        onPressed: _isSyncing ? null : _syncNow,
                                        icon: const Icon(
                                          Icons.cloud_upload_outlined,
                                          size: 16,
                                        ),
                                        label: Text(
                                          _isSyncing ? 'SYNCING...' : 'SYNC NOW',
                                        ),
                                      ),
                                      OutlinedButton.icon(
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
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 10),
                    Theme(
                      data: Theme.of(context).copyWith(
                        dividerColor: Colors.transparent,
                      ),
                      child: ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        initiallyExpanded: !cfg.isConfigured &&
                            !CloudDefaults.hasPreconfiguredBackend,
                        leading: const Icon(
                          Icons.tune,
                          size: 19,
                          color: PosTheme.textMuted,
                        ),
                        title: const Text(
                          'Server Connection (Advanced / Pre-configured)',
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: PosTheme.textLight,
                          ),
                        ),
                        children: [
                          const SizedBox(height: 6),
                          if (!CloudDefaults.hasPreconfiguredBackend &&
                              !cfg.isConfigured) ...[
                            Material(
                              color: Colors.transparent,
                              child: SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                value: _ownerLinkEnabled,
                                activeThumbColor: PosTheme.borderGreen,
                                title: const Text(
                                  'Enable Automatic Cloud Sync',
                                  style: TextStyle(fontWeight: FontWeight.bold),
                                ),
                                onChanged: (v) =>
                                    setState(() => _ownerLinkEnabled = v),
                              ),
                            ),
                            const SizedBox(height: 10),
                          ],
                          TextField(
                            controller: _supabaseUrlCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Project URL',
                              hintText: 'https://xxxxxxxxxxxx.supabase.co',
                            ),
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _anonKeyCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Public Anon Key',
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
                                    labelText: 'Shop Code',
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
                              if (!CloudDefaults.hasPreconfiguredBackend &&
                                  !cfg.isConfigured) ...[
                                const SizedBox(width: 12),
                                Expanded(
                                  child: TextField(
                                    controller: _ownerPinCtrl,
                                    keyboardType: TextInputType.number,
                                    maxLength: 6,
                                    decoration: const InputDecoration(
                                      labelText: 'Owner Phone PIN (Default: 1234)',
                                      counterText: '',
                                      hintText: '4–6 digits',
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 12),
                          TextField(
                            controller: _ownerViewUrlCtrl,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText: 'Owner Phone Web Link (Optional)',
                              hintText: 'https://your-owner-view.netlify.app',
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              ElevatedButton.icon(
                                onPressed: _isSyncing
                                    ? null
                                    : () => _saveOwnerLink(syncImmediately: true),
                                icon: const Icon(
                                  Icons.cloud_done_outlined,
                                  size: 18,
                                ),
                                label: Text(
                                  _isSyncing
                                      ? 'SAVING & SYNCING...'
                                      : 'SAVE & TEST SYNC',
                                ),
                              ),
                              OutlinedButton.icon(
                                onPressed: () =>
                                    _saveOwnerLink(syncImmediately: false),
                                icon: const Icon(Icons.save_outlined, size: 18),
                                label: const Text('SAVE ONLY'),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 4. Default Preset Menu
              _sectionCard(
                title: 'PRESET MENU CATALOG',
                icon: Icons.restaurant_menu_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Full preset catalog with 92 items across Chicken, Product, Hotdog, Frozen, and Grocery (25 with official SRP prices + 67 unpriced items with ₱1.00 / 0 stock placeholders ready to edit in-app).',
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
                          label: const Text('LOAD MISSING ITEMS'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _confirmLoadPresets(replace: true),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: PosTheme.borderRed,
                            side: const BorderSide(color: PosTheme.borderRed),
                          ),
                          icon: const Icon(Icons.restart_alt, size: 18),
                          label: const Text('RESET & REPLACE ALL'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 5. Offline Backup & Restore
              _sectionCard(
                title: 'BACKUP & RESTORE (OFFLINE)',
                icon: Icons.backup_outlined,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Save a backup copy of your shop records (sales, receipts, stock, and items) to Google Drive, Messenger, or USB. Daily backups are also kept automatically for 7 days on this tablet.',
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
                          label: const Text('SAVE BACKUP COPY'),
                        ),
                        OutlinedButton.icon(
                          onPressed: _pickAndRestoreBackup,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: PosTheme.accentAmber,
                            side: const BorderSide(color: PosTheme.accentAmber),
                          ),
                          icon: const Icon(Icons.restore_outlined, size: 18),
                          label: const Text('RESTORE FROM BACKUP'),
                        ),
                      ],
                    ),
                    if (_rotatingBackups.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      const Text(
                        'AUTOMATIC DAILY BACKUPS (LAST 7 DAYS):',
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
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOwnerLockCard(PosProvider provider) {
    final r = provider.restrictions;
    final hasLock = provider.hasPin;
    final modeLabel = provider.isPasswordMode ? 'Password' : 'PIN';

    Widget presetChip(String label, CashierRestrictions preset) {
      final selected = hasLock && r.matches(preset);
      return ChoiceChip(
        label: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: selected ? FontWeight.bold : FontWeight.w600,
          ),
        ),
        selected: selected,
        onSelected: hasLock
            ? (_) => provider.updateCashierRestrictions(preset)
            : null,
      );
    }

    Widget toggleRow({
      required String title,
      required String subtitle,
      required bool value,
      required ValueChanged<bool> onChanged,
    }) {
      return Material(
        color: Colors.transparent,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: value,
          activeThumbColor: PosTheme.borderGreen,
          title: Text(
            title,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: hasLock ? PosTheme.textWhite : PosTheme.textMuted,
            ),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(fontSize: 12, color: PosTheme.textMuted),
          ),
          onChanged: hasLock ? onChanged : null,
        ),
      );
    }

    return _sectionCard(
      title: 'OWNER LOCK & CASHIER RESTRICTIONS',
      icon: Icons.admin_panel_settings_outlined,
      trailing: hasLock
          ? Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: provider.isOwnerMode
                    ? const Color(0xFFDCFCE7)
                    : const Color(0xFFFEF3C7),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(
                  color: provider.isOwnerMode
                      ? const Color(0xFF16A34A)
                      : const Color(0xFFD97706),
                ),
              ),
              child: Text(
                provider.isOwnerMode ? 'Owner Mode Active' : 'Protected by $modeLabel',
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: provider.isOwnerMode
                      ? const Color(0xFF15803D)
                      : const Color(0xFFB45309),
                ),
              ),
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      hasLock
                          ? 'Protected by Owner $modeLabel'
                          : 'No Owner Lock set (all features open)',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 14,
                        color: hasLock
                            ? PosTheme.borderGreen
                            : PosTheme.textMuted,
                      ),
                    ),
                    const SizedBox(height: 3),
                    const Text(
                      'Choose what is off-limits to the cashier below. Cashiers can always ring up sales and view today\'s receipts.',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: PosTheme.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ElevatedButton.icon(
                    onPressed: _showChangePinDialog,
                    icon: const Icon(Icons.lock_outline, size: 17),
                    label: Text(
                      hasLock ? 'CHANGE PIN / PASSWORD' : 'SET OWNER LOCK',
                    ),
                  ),
                  if (hasLock && provider.isOwnerMode)
                    OutlinedButton.icon(
                      onPressed: () {
                        provider.lockCashierMode();
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text('Locked back to Cashier Mode.'),
                          ),
                        );
                      },
                      icon: const Icon(Icons.lock, size: 16),
                      label: const Text('LOCK NOW'),
                    ),
                  if (hasLock)
                    OutlinedButton(
                      onPressed: _removePin,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PosTheme.borderRed,
                        side: const BorderSide(color: PosTheme.borderRed),
                      ),
                      child: const Text('REMOVE LOCK'),
                    ),
                ],
              ),
            ],
          ),
          const Divider(height: 24),
          const Text(
            'QUICK PRESETS',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: PosTheme.textMuted,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              presetChip('Strict Cashier', CashierRestrictions.strictCashier),
              presetChip('Trusted Staff', CashierRestrictions.trustedStaff),
              presetChip('Open (Settings Only)', CashierRestrictions.open),
            ],
          ),
          if (!hasLock) ...[
            const SizedBox(height: 8),
            const Text(
              'Set an Owner PIN or Password above to turn on cashier restrictions.',
              style: TextStyle(
                fontSize: 12,
                fontStyle: FontStyle.italic,
                color: PosTheme.accentAmber,
              ),
            ),
          ],
          const SizedBox(height: 12),
          const Text(
            'REQUIRE OWNER UNLOCK FOR:',
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              color: PosTheme.textMuted,
              letterSpacing: 0.4,
            ),
          ),
          const SizedBox(height: 4),
          toggleRow(
            title: 'Sales Reports & Store Summary',
            subtitle: 'Hide daily totals, top items, and payment breakdowns',
            value: r.lockReports,
            onChanged: (v) =>
                provider.updateCashierRestrictions(r.copyWith(lockReports: v)),
          ),
          toggleRow(
            title: 'Past Dates & Sales History',
            subtitle: 'Cashiers only see today\'s receipts and totals',
            value: r.lockPastDates,
            onChanged: (v) =>
                provider.updateCashierRestrictions(r.copyWith(lockPastDates: v)),
          ),
          toggleRow(
            title: 'Manage Items & Edit Prices',
            subtitle: 'Prevent changing product names, photos, or prices',
            value: r.lockItems,
            onChanged: (v) =>
                provider.updateCashierRestrictions(r.copyWith(lockItems: v)),
          ),
          toggleRow(
            title: 'Stock Adjustments',
            subtitle: 'Prevent adding stock or changing physical counts',
            value: r.lockStock,
            onChanged: (v) =>
                provider.updateCashierRestrictions(r.copyWith(lockStock: v)),
          ),
          toggleRow(
            title: 'Void Receipts',
            subtitle: 'Require approval before cancelling a completed sale',
            value: r.lockVoidSale,
            onChanged: (v) =>
                provider.updateCashierRestrictions(r.copyWith(lockVoidSale: v)),
          ),
          toggleRow(
            title: 'Close End-of-Day',
            subtitle: 'Prevent cashier from locking daily sales',
            value: r.lockCloseDay,
            onChanged: (v) =>
                provider.updateCashierRestrictions(r.copyWith(lockCloseDay: v)),
          ),
          toggleRow(
            title: 'Reopen a Locked Day',
            subtitle: 'Protect closed daily totals from being unlocked',
            value: r.lockReopenDay,
            onChanged: (v) =>
                provider.updateCashierRestrictions(r.copyWith(lockReopenDay: v)),
          ),
          toggleRow(
            title: 'Export Sales CSV',
            subtitle: 'Prevent exporting sales spreadsheets',
            value: r.lockExportBackup,
            onChanged: (v) => provider
                .updateCashierRestrictions(r.copyWith(lockExportBackup: v)),
          ),
        ],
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
