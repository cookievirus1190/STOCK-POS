import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/theme.dart';
import '../state/pos_provider.dart';

/// Touch-friendly numeric PIN pad adapted from Tinda POS `pin_pad.dart`.
class PinPad extends StatelessWidget {
  final String pin;
  final int maxLength;
  final ValueChanged<String> onPinChanged;
  final VoidCallback? onSubmit;

  const PinPad({
    super.key,
    required this.pin,
    this.maxLength = 6,
    required this.onPinChanged,
    this.onSubmit,
  });

  void _appendDigit(String digit) {
    if (pin.length < maxLength) {
      onPinChanged(pin + digit);
    }
  }

  void _backspace() {
    if (pin.isNotEmpty) {
      onPinChanged(pin.substring(0, pin.length - 1));
    }
  }

  void _clear() {
    onPinChanged('');
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Masked PIN dots
        Container(
          height: 48,
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          decoration: BoxDecoration(
            color: PosTheme.bgDark,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: PosTheme.borderMid),
          ),
          child: pin.isEmpty
              ? const Text(
                  'Enter PIN (4–6 digits)',
                  style: TextStyle(color: PosTheme.textDim, fontSize: 13),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(pin.length, (_) {
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      width: 14,
                      height: 14,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: PosTheme.borderGreen,
                      ),
                    );
                  }),
                ),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: 276,
          child: Column(
            children: [
              _buildRow(['1', '2', '3']),
              const SizedBox(height: 8),
              _buildRow(['4', '5', '6']),
              const SizedBox(height: 8),
              _buildRow(['7', '8', '9']),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _buildActionBtn('CLR', PosTheme.accentAmber, _clear),
                  _buildDigitBtn('0'),
                  _buildIconBtn(Icons.backspace_outlined, PosTheme.borderRed, _backspace),
                ],
              ),
              if (onSubmit != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  height: 46,
                  child: ElevatedButton(
                    onPressed: pin.length >= 4 ? onSubmit : null,
                    child: const Text('UNLOCK'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildRow(List<String> digits) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: digits.map(_buildDigitBtn).toList(),
    );
  }

  Widget _buildDigitBtn(String digit) {
    return InkWell(
      onTap: () => _appendDigit(digit),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 86,
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: PosTheme.tileDark,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: PosTheme.borderDark),
        ),
        child: Text(
          digit,
          style: const TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.bold,
            color: PosTheme.textWhite,
          ),
        ),
      ),
    );
  }

  Widget _buildActionBtn(String label, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 86,
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
      ),
    );
  }

  Widget _buildIconBtn(IconData icon, Color color, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 86,
        height: 54,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.5)),
        ),
        child: Icon(icon, color: color, size: 22),
      ),
    );
  }
}

/// Optional Settings PIN Gate Dialog.
/// Guards only: void sale, stock adjust, item/price edit, backup/restore, and settings.
/// If no Settings PIN is configured, [guard] runs [onAuthorized] immediately.
class PinGateDialog extends StatefulWidget {
  final String actionTitle;
  final bool isCreatingFirstPin;

  const PinGateDialog({
    super.key,
    required this.actionTitle,
    this.isCreatingFirstPin = false,
  });

  /// Checks whether a Settings PIN is configured; if not, runs [onAuthorized]
  /// directly unless [requirePinSetupIfMissing] is true (used for viewing
  /// past dates or locking End-of-Day).
  static Future<bool> guard(
    BuildContext context, {
    required String actionTitle,
    bool requirePinSetupIfMissing = false,
    FutureOr<void> Function()? onAuthorized,
  }) async {
    final provider = context.read<PosProvider>();
    if (!provider.hasPin && !requirePinSetupIfMissing) {
      await onAuthorized?.call();
      return true;
    }

    final authorized = await showDialog<bool>(
      context: context,
      builder: (_) => PinGateDialog(
        actionTitle: actionTitle,
        isCreatingFirstPin: !provider.hasPin && requirePinSetupIfMissing,
      ),
    );
    if (authorized == true) {
      await onAuthorized?.call();
      return true;
    }
    return false;
  }

  @override
  State<PinGateDialog> createState() => _PinGateDialogState();
}

class _PinGateDialogState extends State<PinGateDialog> {
  String _pin = '';
  String? _errorText;

  Future<void> _verify() async {
    final provider = context.read<PosProvider>();
    if (widget.isCreatingFirstPin) {
      if (_pin.length < 4) {
        setState(() => _errorText = 'PIN must be 4 to 6 digits.');
        return;
      }
      await provider.updatePin(_pin);
      if (mounted) Navigator.of(context).pop(true);
      return;
    }

    if (provider.verifyPin(_pin)) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _pin = '';
        _errorText = 'Incorrect PIN. Please try again.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: PosTheme.panelDark,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: PosTheme.borderMid, width: 1.5),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Icon(Icons.lock_outline, color: PosTheme.accentAmber, size: 20),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      widget.actionTitle,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: PosTheme.textWhite,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: PosTheme.textMuted, size: 20),
                    onPressed: () => Navigator.of(context).pop(false),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (widget.isCreatingFirstPin) ...[
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: PosTheme.accentBlue.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: PosTheme.borderBlue),
                  ),
                  child: const Text(
                    'No PIN set yet. Create a 4–6 digit Owner PIN now to protect past dates and settings.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 12, color: PosTheme.textLight),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (_errorText != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: PosTheme.accentRed.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: PosTheme.borderRed),
                  ),
                  child: Text(
                    _errorText!,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: PosTheme.borderRed,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              PinPad(
                pin: _pin,
                onPinChanged: (val) {
                  setState(() {
                    _pin = val;
                    _errorText = null;
                  });
                },
                onSubmit: _verify,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

