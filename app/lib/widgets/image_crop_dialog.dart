import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../core/constants/theme.dart';

/// Built-in interactive square crop & fit dialog for item photos.
///
/// Allows the user to:
/// - Pan/drag and pinch-zoom the selected image inside a square item box
/// - Adjust zoom via a slider (convenient on both touch tablets and emulators)
/// - Rotate 90° steps
/// - Switch between "Crop to Square" (`BoxFit.cover`) and "Fit Entire Photo" (`BoxFit.contain`)
/// - Captures a compact, consistent `200×200` PNG encoded as Base64 for SQLite storage.
class ImageCropDialog extends StatefulWidget {
  final Uint8List imageBytes;

  const ImageCropDialog({
    super.key,
    required this.imageBytes,
  });

  static Future<String?> show(
    BuildContext context, {
    required Uint8List imageBytes,
  }) {
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => ImageCropDialog(imageBytes: imageBytes),
    );
  }

  @override
  State<ImageCropDialog> createState() => _ImageCropDialogState();
}

class _ImageCropDialogState extends State<ImageCropDialog> {
  static const double _viewportSize = 250.0;
  static const double _outputSize = 300.0;

  final GlobalKey _repaintKey = GlobalKey();
  final TransformationController _transformController =
      TransformationController();

  double _scale = 1.0;
  int _quarterTurns = 0;
  bool _fitEntireImage = false;
  bool _isSaving = false;

  @override
  void dispose() {
    _transformController.dispose();
    super.dispose();
  }

  void _applySliderZoom(double newScale) {
    final currentMatrix = _transformController.value.clone();
    final translation = currentMatrix.getTranslation();
    // Keep center anchored while scaling
    final prevScale = _scale;
    final ratio = newScale / prevScale;
    final center = _viewportSize / 2;
    final nx = center - (center - translation.x) * ratio;
    final ny = center - (center - translation.y) * ratio;

    setState(() {
      _scale = newScale;
      _transformController.value = Matrix4.identity()
        ..translateByDouble(nx, ny, 0.0, 1.0)
        ..scaleByDouble(newScale, newScale, 1.0, 1.0);
    });
  }

  void _resetTransform() {
    setState(() {
      _scale = 1.0;
      _quarterTurns = 0;
      _transformController.value = Matrix4.identity();
    });
  }

  void _rotate90() {
    setState(() {
      _quarterTurns = (_quarterTurns + 1) % 4;
    });
  }

  Future<void> _cropAndSave() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    try {
      await WidgetsBinding.instance.endOfFrame;
      final boundary = _repaintKey.currentContext?.findRenderObject()
          as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }

      final ui.Image captured = await boundary.toImage(
        pixelRatio: _outputSize / _viewportSize,
      );
      final ByteData? byteData = await captured.toByteData(
        format: ui.ImageByteFormat.png,
      );
      captured.dispose();

      if (byteData == null) {
        if (mounted) Navigator.of(context).pop();
        return;
      }

      final pngBytes = byteData.buffer.asUint8List();
      final encoded = base64Encode(pngBytes);
      if (mounted) {
        Navigator.of(context).pop(encoded);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isSaving = false);
      }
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
        constraints: const BoxConstraints(maxWidth: 440),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Row(
                    children: [
                      Icon(
                        Icons.crop_outlined,
                        color: PosTheme.borderGreen,
                        size: 20,
                      ),
                      SizedBox(width: 8),
                      Text(
                        'Crop & Fit Item Photo',
                        style: TextStyle(
                          fontSize: 16.5,
                          fontWeight: FontWeight.w900,
                          color: PosTheme.textWhite,
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, color: PosTheme.textMuted),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              const Text(
                'Drag to position and zoom so the item fits cleanly inside its tile box.',
                style: TextStyle(fontSize: 12, color: PosTheme.textMuted),
              ),
              const SizedBox(height: 12),

              // Fit Mode Toggle
              Row(
                children: [
                  Expanded(
                    child: _modeChip(
                      label: 'Crop Square',
                      icon: Icons.crop_square,
                      selected: !_fitEntireImage,
                      onTap: () => setState(() => _fitEntireImage = false),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _modeChip(
                      label: 'Fit Whole Photo',
                      icon: Icons.fit_screen_outlined,
                      selected: _fitEntireImage,
                      onTap: () {
                        setState(() {
                          _fitEntireImage = true;
                          _scale = 1.0;
                          _transformController.value = Matrix4.identity();
                        });
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // Square Crop Viewport + Rule-of-Thirds Overlay
              Center(
                child: Container(
                  width: _viewportSize + 4,
                  height: _viewportSize + 4,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: PosTheme.borderGreen, width: 2),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Stack(
                      children: [
                        // Captured region
                        RepaintBoundary(
                          key: _repaintKey,
                          child: Container(
                            width: _viewportSize,
                            height: _viewportSize,
                            color: const Color(0xFF0E1017),
                            child: InteractiveViewer(
                              transformationController: _transformController,
                              minScale: 0.6,
                              maxScale: 4.5,
                              boundaryMargin: const EdgeInsets.all(120),
                              onInteractionEnd: (_) {
                                final s = _transformController.value
                                    .getMaxScaleOnAxis()
                                    .clamp(0.6, 4.5);
                                setState(() => _scale = s);
                              },
                              child: SizedBox(
                                width: _viewportSize,
                                height: _viewportSize,
                                child: RotatedBox(
                                  quarterTurns: _quarterTurns,
                                  child: Image.memory(
                                    widget.imageBytes,
                                    fit: _fitEntireImage
                                        ? BoxFit.contain
                                        : BoxFit.cover,
                                    width: _viewportSize,
                                    height: _viewportSize,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),

                        // Non-captured 3x3 Crop Grid Overlay
                        IgnorePointer(
                          child: CustomPaint(
                            size: const Size(_viewportSize, _viewportSize),
                            painter: _CropGridPainter(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Zoom Slider & Rotate / Reset Controls
              Row(
                children: [
                  const Icon(
                    Icons.zoom_out,
                    size: 18,
                    color: PosTheme.textMuted,
                  ),
                  Expanded(
                    child: Slider(
                      value: _scale.clamp(0.6, 4.5),
                      min: 0.6,
                      max: 4.5,
                      activeColor: PosTheme.borderGreen,
                      inactiveColor: PosTheme.tileDark,
                      onChanged: _applySliderZoom,
                    ),
                  ),
                  const Icon(
                    Icons.zoom_in,
                    size: 18,
                    color: PosTheme.textMuted,
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Rotate 90°',
                    onPressed: _rotate90,
                    icon: Transform.rotate(
                      angle: math.pi / 4,
                      child: const Icon(
                        Icons.rotate_right,
                        color: PosTheme.textLight,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Reset Position',
                    onPressed: _resetTransform,
                    icon: const Icon(
                      Icons.restart_alt,
                      color: PosTheme.accentAmber,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _isSaving ? null : () => Navigator.of(context).pop(),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: PosTheme.textLight,
                        side: const BorderSide(color: PosTheme.borderMid),
                        minimumSize: const Size.fromHeight(46),
                      ),
                      child: const Text('CANCEL'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: _isSaving ? null : _cropAndSave,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: PosTheme.accentGreen,
                        minimumSize: const Size.fromHeight(46),
                      ),
                      icon: const Icon(Icons.check, size: 18),
                      label: Text(_isSaving ? 'CROPPING...' : 'CROP & USE PHOTO'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _modeChip({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 10),
        decoration: BoxDecoration(
          color: selected
              ? PosTheme.accentGreen.withValues(alpha: 0.22)
              : PosTheme.cardDark,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? PosTheme.borderGreen : PosTheme.borderDark,
            width: selected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 15,
              color: selected ? PosTheme.borderGreen : PosTheme.textMuted,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: selected ? PosTheme.textWhite : PosTheme.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CropGridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..strokeWidth = 1.0;

    final thirdW = size.width / 3;
    final thirdH = size.height / 3;

    for (var i = 1; i <= 2; i++) {
      canvas.drawLine(
        Offset(thirdW * i, 0),
        Offset(thirdW * i, size.height),
        paint,
      );
      canvas.drawLine(
        Offset(0, thirdH * i),
        Offset(size.width, thirdH * i),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

