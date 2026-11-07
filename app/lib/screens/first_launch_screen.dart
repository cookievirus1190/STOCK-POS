import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/theme.dart';
import '../state/pos_provider.dart';

/// First-launch 3-step onboarding:
/// 1. Shop Name (+ optional receipt footer)
/// 2. Optional Settings PIN
/// 3. Load Wholesale Sample Items or Start Empty & Add Items
class FirstLaunchScreen extends StatefulWidget {
  final VoidCallback onOpenItemsAfterSetup;

  const FirstLaunchScreen({
    super.key,
    required this.onOpenItemsAfterSetup,
  });

  @override
  State<FirstLaunchScreen> createState() => _FirstLaunchScreenState();
}

class _FirstLaunchScreenState extends State<FirstLaunchScreen> {
  final _shopNameController = TextEditingController(text: 'Mabuhay Wholesale');
  final _footerController = TextEditingController(
    text: 'Thank you for buying wholesale!',
  );
  final _pinController = TextEditingController();
  final _confirmPinController = TextEditingController();

  int _step = 0;
  bool _usePin = false;
  bool _isSaving = false;
  String? _error;

  @override
  void dispose() {
    _shopNameController.dispose();
    _footerController.dispose();
    _pinController.dispose();
    _confirmPinController.dispose();
    super.dispose();
  }

  void _nextFromStep0() {
    if (_shopNameController.text.trim().isEmpty) {
      setState(() => _error = 'Please enter your shop name.');
      return;
    }
    setState(() {
      _error = null;
      _step = 1;
    });
  }

  void _nextFromStep1() {
    if (_usePin) {
      final p1 = _pinController.text.trim();
      final p2 = _confirmPinController.text.trim();
      if (!RegExp(r'^\d{4,6}$').hasMatch(p1)) {
        setState(() => _error = 'PIN must be 4 to 6 digits.');
        return;
      }
      if (p1 != p2) {
        setState(() => _error = 'PIN confirmation does not match.');
        return;
      }
    }
    setState(() {
      _error = null;
      _step = 2;
    });
  }

  Future<void> _finish({required bool loadSamples}) async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final provider = context.read<PosProvider>();
      await provider.completeFirstLaunch(
        shopName: _shopNameController.text.trim(),
        receiptFooter: _footerController.text.trim(),
        pin: _usePin ? _pinController.text.trim() : null,
        loadSamples: loadSamples,
      );
      if (!loadSamples) {
        widget.onOpenItemsAfterSetup();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Setup failed: $e';
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: PosTheme.bgDark,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 540),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: PosTheme.panelDark,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: PosTheme.borderMid, width: 1.5),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: PosTheme.accentGreen.withValues(alpha: 0.2),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: PosTheme.borderGreen),
                          ),
                          child: const Icon(
                            Icons.storefront_outlined,
                            color: PosTheme.borderGreen,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Welcome to Simple POS',
                                style: TextStyle(
                                  fontSize: 20,
                                  fontWeight: FontWeight.w900,
                                  color: PosTheme.textWhite,
                                ),
                              ),
                              Text(
                                'Offline-first wholesale counter setup (Step ${_step + 1} of 3)',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: PosTheme.textMuted,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    LinearProgressIndicator(
                      value: (_step + 1) / 3,
                      backgroundColor: PosTheme.tileDark,
                      color: PosTheme.borderGreen,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(3),
                    ),
                    const SizedBox(height: 22),

                    if (_error != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: PosTheme.accentRed.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: PosTheme.borderRed),
                        ),
                        child: Text(
                          _error!,
                          style: const TextStyle(
                            color: PosTheme.borderRed,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    if (_step == 0) _buildStep0ShopInfo(),
                    if (_step == 1) _buildStep1Pin(),
                    if (_step == 2) _buildStep2Catalog(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildStep0ShopInfo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '1. Your Shop Name',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: PosTheme.textWhite,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Shown at the top of the POS counter and on every shared digital receipt.',
          style: TextStyle(fontSize: 13, color: PosTheme.textMuted),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _shopNameController,
          decoration: const InputDecoration(
            labelText: 'Shop Name',
            hintText: 'e.g. Mabuhay Rice & Feeds Supply',
          ),
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _footerController,
          decoration: const InputDecoration(
            labelText: 'Receipt Footer (Optional)',
            hintText: 'e.g. Thank you for buying wholesale!',
          ),
        ),
        const SizedBox(height: 22),
        SizedBox(
          height: 48,
          child: ElevatedButton.icon(
            onPressed: _nextFromStep0,
            icon: const Icon(Icons.arrow_forward),
            label: const Text('NEXT: OPTIONAL PIN'),
          ),
        ),
      ],
    );
  }

  Widget _buildStep1Pin() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '2. Optional Settings PIN',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: PosTheme.textWhite,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'No logins are required to sell or view reports. An optional PIN guards only voiding sales, stock adjustments, editing items/prices, backups, and settings.',
          style: TextStyle(fontSize: 13, color: PosTheme.textMuted),
        ),
        const SizedBox(height: 14),
        Material(
          color: Colors.transparent,
          child: SwitchListTile(
            value: _usePin,
            onChanged: (v) => setState(() {
              _usePin = v;
              _error = null;
            }),
            contentPadding: EdgeInsets.zero,
            activeThumbColor: PosTheme.borderGreen,
            title: const Text(
              'Enable Settings PIN',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            subtitle: const Text(
              'Recommended if a helper uses the counter tablet',
              style: TextStyle(fontSize: 12, color: PosTheme.textMuted),
            ),
          ),
        ),
        if (_usePin) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _pinController,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(
              labelText: '4 to 6 Digit PIN',
              counterText: '',
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _confirmPinController,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 6,
            decoration: const InputDecoration(
              labelText: 'Confirm PIN',
              counterText: '',
            ),
          ),
        ],
        const SizedBox(height: 22),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => setState(() {
                  _error = null;
                  _step = 0;
                }),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  foregroundColor: PosTheme.textLight,
                  side: const BorderSide(color: PosTheme.borderMid),
                ),
                child: const Text('BACK'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: ElevatedButton.icon(
                onPressed: _nextFromStep1,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                icon: const Icon(Icons.arrow_forward),
                label: Text(_usePin ? 'SAVE PIN & NEXT' : 'SKIP PIN & NEXT'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildStep2Catalog() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          '3. Initial Products',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: PosTheme.textWhite,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Load preset poultry cuts, chicken parts, and hotdog products with official SRP prices to try right away, or start with a blank catalog and add your own items.',
          style: TextStyle(fontSize: 13, color: PosTheme.textMuted),
        ),
        const SizedBox(height: 20),
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _isSaving ? null : () => _finish(loadSamples: true),
            icon: const Icon(Icons.inventory_2_outlined),
            label: const Text('LOAD DEFAULT PRESET ITEMS'),
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 50,
          child: OutlinedButton.icon(
            onPressed: _isSaving ? null : () => _finish(loadSamples: false),
            style: OutlinedButton.styleFrom(
              foregroundColor: PosTheme.textWhite,
              side: const BorderSide(color: PosTheme.borderLighter, width: 1.4),
            ),
            icon: const Icon(Icons.add_box_outlined),
            label: const Text('START EMPTY & ADD MY ITEMS'),
          ),
        ),
        const SizedBox(height: 14),
        TextButton(
          onPressed: _isSaving
              ? null
              : () => setState(() {
                    _error = null;
                    _step = 1;
                  }),
          child: const Text(
            '← Back to PIN Step',
            style: TextStyle(color: PosTheme.textMuted),
          ),
        ),
      ],
    );
  }
}
