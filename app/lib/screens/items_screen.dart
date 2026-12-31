import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/theme.dart';
import '../core/utils/currency_formatter.dart';
import '../models/models.dart';
import '../state/pos_provider.dart';
import '../widgets/image_crop_dialog.dart';
import '../widgets/pin_pad.dart';

/// Screen 6: Items Management
/// Add / edit / deactivate-activate items, unit type (`kg` | `pc`), price,
/// optional cropped item photo, low-stock threshold (`kg`/`g` or `pcs`),
/// and starting stock (`kg`/`g` or `pcs`).
class ItemsScreen extends StatefulWidget {
  const ItemsScreen({super.key});

  @override
  State<ItemsScreen> createState() => _ItemsScreenState();
}

class _ItemsScreenState extends State<ItemsScreen> {
  final TextEditingController _searchController = TextEditingController();
  bool _showInactive = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _confirmLoadPresets({required bool replace}) async {
    await PinGateDialog.guard(
      context,
      actionTitle: replace ? 'Reset Catalog to Preset' : 'Load Preset Items',
      restrictionEnabled: context.read<PosProvider>().restrictions.lockItems,
      onAuthorized: () async {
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
      },
    );
  }

  Future<void> _guardedOpenItemForm({PosItem? existing}) async {
    await PinGateDialog.guard(
      context,
      actionTitle: existing == null ? 'Add New Item' : 'Edit ${existing.name}',
      restrictionEnabled: context.read<PosProvider>().restrictions.lockItems,
      onAuthorized: () => _showItemFormModal(existing: existing),
    );
  }

  Future<void> _guardedToggleActive(PosItem item) async {
    await PinGateDialog.guard(
      context,
      actionTitle: '${item.active ? 'Deactivate' : 'Activate'} ${item.name}',
      restrictionEnabled: context.read<PosProvider>().restrictions.lockItems,
      onAuthorized: () async {
        await context.read<PosProvider>().updateItem(
              id: item.id,
              name: item.name,
              category: item.category,
              priceCents: item.priceCents,
              lowStockMilli: item.lowStockMilli,
              active: !item.active,
            );
      },
    );
  }

  Future<String?> _pickAndCropImage(BuildContext modalContext) async {
    final picked = await FilePicker.pickFile(
      type: FileType.image,
      dialogTitle: 'Select Item Photo',
    );
    if (picked == null || picked.path == null) return null;

    final rawBytes = await File(picked.path!).readAsBytes();
    if (rawBytes.isEmpty || !modalContext.mounted) {
      return null;
    }

    return ImageCropDialog.show(modalContext, imageBytes: rawBytes);
  }

  Future<void> _showItemFormModal({PosItem? existing}) async {
    final isEdit = existing != null;
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final categoryCtrl =
        TextEditingController(text: existing?.category ?? 'Chicken');
    var unitType = existing?.unitType ?? UnitType.kg;
    var enterStockInGrams = false;

    final priceCtrl = TextEditingController(
      text: existing != null
          ? MoneyStockFormatter.formatCentsPlain(existing.priceCents)
          : '',
    );
    final lowStockCtrl = TextEditingController(
      text: existing != null
          ? MoneyStockFormatter.formatQtyMilli(
              existing.lowStockMilli,
              existing.unitType,
              includeUnit: false,
            )
          : '10',
    );
    final startingStockCtrl = TextEditingController(text: '0');

    String? currentImageBase64 = existing?.imageBase64;
    bool clearImage = false;
    String? errorText;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          Uint8List? previewBytes;
          if (currentImageBase64 != null && currentImageBase64!.isNotEmpty) {
            try {
              previewBytes = base64Decode(currentImageBase64!);
            } catch (_) {}
          }

          return AlertDialog(
            backgroundColor: PosTheme.panelDark,
            title: Text(
              isEdit ? 'Edit Item' : 'Add Wholesale Item',
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
            ),
            content: SizedBox(
              width: 480,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (errorText != null) ...[
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: PosTheme.accentRed.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: PosTheme.borderRed),
                        ),
                        child: Text(
                          errorText!,
                          style: const TextStyle(
                            color: PosTheme.borderRed,
                            fontSize: 12.5,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // Optional Item Image Picker + Built-in Cropper
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: PosTheme.bgDark,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: PosTheme.borderDark),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 68,
                            height: 68,
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: PosTheme.tileDark,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: PosTheme.borderMid),
                            ),
                            child: previewBytes != null
                                ? ClipRRect(
                                    borderRadius: BorderRadius.circular(5),
                                    child: Image.memory(
                                      previewBytes,
                                      fit: BoxFit.contain,
                                    ),
                                  )
                                : const Icon(
                                    Icons.image_outlined,
                                    size: 28,
                                    color: PosTheme.textDim,
                                  ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Item Photo (Optional)',
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: PosTheme.textWhite,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                const Text(
                                  'Cropped to fit neatly inside the POS tile without covering the item text.',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: PosTheme.textMuted,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 6,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () async {
                                        final cropped =
                                            await _pickAndCropImage(context);
                                        if (cropped != null) {
                                          setModalState(() {
                                            currentImageBase64 = cropped;
                                            clearImage = false;
                                          });
                                        }
                                      },
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: PosTheme.borderGreen,
                                        side: const BorderSide(
                                          color: PosTheme.borderGreen,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                      ),
                                      icon: const Icon(
                                        Icons.crop_outlined,
                                        size: 16,
                                      ),
                                      label: Text(
                                        previewBytes == null
                                            ? 'Add & Crop Photo'
                                            : 'Change Photo',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                                    if (previewBytes != null)
                                      TextButton.icon(
                                        onPressed: () {
                                          setModalState(() {
                                            currentImageBase64 = null;
                                            clearImage = true;
                                          });
                                        },
                                        style: TextButton.styleFrom(
                                          foregroundColor: PosTheme.borderRed,
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                            vertical: 6,
                                          ),
                                        ),
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                        ),
                                        label: const Text(
                                          'Remove',
                                          style: TextStyle(fontSize: 12),
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    TextField(
                      controller: nameCtrl,
                      autofocus: !isEdit,
                      decoration: const InputDecoration(
                        labelText: 'Item Name',
                        hintText: 'e.g. Sinandomeng Rice or Empty Sack',
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: categoryCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        hintText: 'e.g. Rice, Sugar, Feeds, Misc',
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: ['Chicken', 'Product', 'Hotdog', 'Frozen', 'Grocery', 'Misc'].map((preset) {
                        return ActionChip(
                          label:
                              Text(preset, style: const TextStyle(fontSize: 11.5)),
                          backgroundColor: PosTheme.tileDark,
                          onPressed: () {
                            setModalState(() => categoryCtrl.text = preset);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 14),

                    // Unit Type Selector (kg vs pc)
                    const Text(
                      'Unit Type',
                      style: TextStyle(fontSize: 12, color: PosTheme.textMuted),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: _unitRadioTile(
                            label: 'By Weight (kg / g)',
                            selected: unitType == UnitType.kg,
                            enabled: !isEdit,
                            onTap: () =>
                                setModalState(() => unitType = UnitType.kg),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: _unitRadioTile(
                            label: 'Per Piece (pc)',
                            selected: unitType == UnitType.pc,
                            enabled: !isEdit,
                            onTap: () =>
                                setModalState(() => unitType = UnitType.pc),
                          ),
                        ),
                      ],
                    ),
                    if (isEdit)
                      const Padding(
                        padding: EdgeInsets.only(top: 4),
                        child: Text(
                          'Unit type is fixed once created to keep stock movements consistent.',
                          style: TextStyle(fontSize: 11, color: PosTheme.textDim),
                        ),
                      ),
                    const SizedBox(height: 14),

                    TextField(
                      controller: priceCtrl,
                      keyboardType:
                          const TextInputType.numberWithOptions(decimal: true),
                      decoration: InputDecoration(
                        labelText: unitType == UnitType.kg
                            ? 'Price per Kilo (₱/kg)'
                            : 'Price per Piece (₱/pc)',
                        prefixText: '₱ ',
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (unitType == UnitType.kg) ...[
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Stock Entry Unit:',
                            style: TextStyle(
                              fontSize: 12,
                              color: PosTheme.textMuted,
                            ),
                          ),
                          Row(
                            children: [
                              ChoiceChip(
                                label: const Text('Kilograms (kg)'),
                                selected: !enterStockInGrams,
                                onSelected: (selected) {
                                  if (!selected || !enterStockInGrams) return;
                                  final lowMilli =
                                      MoneyStockFormatter.parseGramsToMilli(
                                        lowStockCtrl.text,
                                        allowZero: true,
                                      );
                                  final startMilli =
                                      MoneyStockFormatter.parseGramsToMilli(
                                        startingStockCtrl.text,
                                        allowZero: true,
                                      );
                                  setModalState(() {
                                    enterStockInGrams = false;
                                    if (lowMilli != null) {
                                      lowStockCtrl.text =
                                          MoneyStockFormatter.formatQtyMilli(
                                            lowMilli,
                                            UnitType.kg,
                                            includeUnit: false,
                                          );
                                    }
                                    if (startMilli != null) {
                                      startingStockCtrl.text =
                                          MoneyStockFormatter.formatQtyMilli(
                                            startMilli,
                                            UnitType.kg,
                                            includeUnit: false,
                                          );
                                    }
                                  });
                                },
                              ),
                              const SizedBox(width: 6),
                              ChoiceChip(
                                label: const Text('Grams (g)'),
                                selected: enterStockInGrams,
                                onSelected: (selected) {
                                  if (!selected || enterStockInGrams) return;
                                  final lowMilli =
                                      MoneyStockFormatter.parseQtyToMilli(
                                        lowStockCtrl.text,
                                        UnitType.kg,
                                        allowZero: true,
                                      );
                                  final startMilli =
                                      MoneyStockFormatter.parseQtyToMilli(
                                        startingStockCtrl.text,
                                        UnitType.kg,
                                        allowZero: true,
                                      );
                                  setModalState(() {
                                    enterStockInGrams = true;
                                    if (lowMilli != null) {
                                      lowStockCtrl.text = lowMilli.toString();
                                    }
                                    if (startMilli != null) {
                                      startingStockCtrl.text =
                                          startMilli.toString();
                                    }
                                  });
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                    ],

                    TextField(
                      controller: lowStockCtrl,
                      keyboardType: TextInputType.numberWithOptions(
                        decimal: unitType == UnitType.kg && !enterStockInGrams,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Low-Stock Warning Threshold',
                        suffixText: unitType == UnitType.kg
                            ? (enterStockInGrams ? 'g' : 'kg')
                            : 'pcs',
                      ),
                    ),

                    if (!isEdit) ...[
                      const SizedBox(height: 12),
                      TextField(
                        controller: startingStockCtrl,
                        keyboardType: TextInputType.numberWithOptions(
                          decimal:
                              unitType == UnitType.kg && !enterStockInGrams,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Starting Stock',
                          suffixText: unitType == UnitType.kg
                              ? (enterStockInGrams ? 'g' : 'kg')
                              : 'pcs',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('CANCEL'),
              ),
              ElevatedButton(
                onPressed: () async {
                  final cleanName = nameCtrl.text.trim();
                  if (cleanName.isEmpty) {
                    setModalState(() => errorText = 'Item name is required.');
                    return;
                  }
                  final priceCents =
                      MoneyStockFormatter.parsePesosToCents(priceCtrl.text);
                  if (priceCents == null || priceCents <= 0) {
                    setModalState(
                      () =>
                          errorText = 'Enter a valid price greater than ₱0.00.',
                    );
                    return;
                  }
                  final lowMilli =
                      (unitType == UnitType.kg && enterStockInGrams)
                          ? MoneyStockFormatter.parseGramsToMilli(
                              lowStockCtrl.text,
                              allowZero: true,
                            )
                          : MoneyStockFormatter.parseQtyToMilli(
                              lowStockCtrl.text,
                              unitType,
                              allowZero: true,
                            );
                  if (lowMilli == null || lowMilli < 0) {
                    setModalState(
                      () => errorText = 'Enter a valid low-stock level.',
                    );
                    return;
                  }

                  final provider = context.read<PosProvider>();
                  if (isEdit) {
                    await provider.updateItem(
                      id: existing.id,
                      name: cleanName,
                      category: categoryCtrl.text.trim(),
                      priceCents: priceCents,
                      lowStockMilli: lowMilli,
                      imageBase64: currentImageBase64,
                      clearImage: clearImage,
                      active: existing.active,
                    );
                  } else {
                    final startMilli =
                        (unitType == UnitType.kg && enterStockInGrams)
                            ? MoneyStockFormatter.parseGramsToMilli(
                                startingStockCtrl.text,
                                allowZero: true,
                              )
                            : MoneyStockFormatter.parseQtyToMilli(
                                startingStockCtrl.text,
                                unitType,
                                allowZero: true,
                              );
                    if (startMilli == null || startMilli < 0) {
                      setModalState(
                        () => errorText = 'Enter a valid starting stock.',
                      );
                      return;
                    }
                    await provider.createItem(
                      name: cleanName,
                      category: categoryCtrl.text.trim(),
                      unitType: unitType,
                      priceCents: priceCents,
                      lowStockMilli: lowMilli,
                      startingStockMilli: startMilli,
                      imageBase64: currentImageBase64,
                    );
                  }
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
                child: Text(isEdit ? 'SAVE CHANGES' : 'CREATE ITEM'),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _unitRadioTile({
    required String label,
    required bool selected,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: selected
              ? PosTheme.accentGreen.withValues(alpha: 0.22)
              : PosTheme.tileDark,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(
            color: selected ? PosTheme.borderGreen : PosTheme.borderDark,
            width: selected ? 1.8 : 1.0,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: selected ? PosTheme.textWhite : PosTheme.textMuted,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PosProvider>();
    var items = _showInactive ? provider.allItems : provider.activeItems;
    final q = _searchController.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      items = items
          .where(
            (i) =>
                i.name.toLowerCase().contains(q) ||
                (i.category ?? '').toLowerCase().contains(q),
          )
          .toList();
    }

    return Column(
      children: [
        // Toolbar
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: const BoxDecoration(
            color: PosTheme.headerDark,
            border: Border(
              bottom: BorderSide(color: PosTheme.borderDark, width: 1),
            ),
          ),
          child: Wrap(
            spacing: 12,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              SizedBox(
                width: 280,
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Search catalog...',
                    prefixIcon: const Icon(Icons.search, size: 19),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear, size: 17),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          )
                        : null,
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  FilterChip(
                    label: const Text('Show Deactivated'),
                    selected: _showInactive,
                    onSelected: (v) => setState(() => _showInactive = v),
                  ),
                  const SizedBox(width: 12),
                  ElevatedButton.icon(
                    onPressed: () => _guardedOpenItemForm(),
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                    ),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('ADD ITEM'),
                  ),
                  const SizedBox(width: 6),
                  PopupMenuButton<String>(
                    tooltip: 'Preset Menu Options',
                    icon: const Icon(Icons.more_vert, size: 20),
                    onSelected: (val) {
                      if (val == 'add') {
                        _confirmLoadPresets(replace: false);
                      } else if (val == 'replace') {
                        _confirmLoadPresets(replace: true);
                      }
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(
                        value: 'add',
                        child: Row(
                          children: [
                            Icon(Icons.playlist_add, size: 18),
                            SizedBox(width: 8),
                            Text('Load Preset Menu (Add Missing)'),
                          ],
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'replace',
                        child: Row(
                          children: [
                            Icon(Icons.restart_alt, size: 18, color: PosTheme.borderRed),
                            SizedBox(width: 8),
                            Text(
                              'Reset & Replace All with Presets',
                              style: TextStyle(color: PosTheme.borderRed),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),

        Expanded(
          child: items.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.inventory_2_outlined,
                          size: 48, color: PosTheme.textDim),
                      const SizedBox(height: 12),
                      const Text(
                        'No items found.',
                        style: TextStyle(color: PosTheme.textMuted, fontSize: 16),
                      ),
                      const SizedBox(height: 16),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        alignment: WrapAlignment.center,
                        children: [
                          ElevatedButton.icon(
                            onPressed: () => _guardedOpenItemForm(),
                            icon: const Icon(Icons.add, size: 18),
                            label: const Text('ADD ITEM'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () => _confirmLoadPresets(replace: false),
                            icon: const Icon(Icons.restaurant_menu, size: 18),
                            label: const Text('LOAD PRESET MENU'),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(14),
                  itemCount: items.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) => _buildItemRow(items[index]),
                ),
        ),
      ],
    );
  }

  Widget _buildItemRow(PosItem item) {
    final imgBytes = item.imageBytes;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: item.active ? PosTheme.panelDark : const Color(0xFF15161F),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: PosTheme.borderDark),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              color: PosTheme.bgDark,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: PosTheme.borderMid),
            ),
            child: imgBytes != null
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Image.memory(
                      imgBytes,
                      fit: BoxFit.contain,
                      gaplessPlayback: true,
                    ),
                  )
                : Icon(
                    item.isKg ? Icons.scale_outlined : Icons.inventory_2_outlined,
                    size: 20,
                    color: PosTheme.textDim,
                  ),
          ),
          const SizedBox(width: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: (item.isKg ? PosTheme.accentBlue : PosTheme.catMiscBorder)
                  .withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(4),
              border: Border.all(
                color: item.isKg ? PosTheme.borderBlue : PosTheme.catMiscBorder,
              ),
            ),
            child: Text(
              item.unitType.toUpperCase(),
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w900,
                color: PosTheme.textWhite,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        item.name,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: item.active
                              ? PosTheme.textWhite
                              : PosTheme.textDim,
                          decoration: item.active
                              ? null
                              : TextDecoration.lineThrough,
                        ),
                      ),
                    ),
                    if (!item.active) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: PosTheme.tileDark,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: const Text(
                          'INACTIVE',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: PosTheme.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${item.category ?? 'General'} • Stock: ${MoneyStockFormatter.formatQtyMilli(item.stockMilli, item.unitType)} • Low ≤ ${MoneyStockFormatter.formatQtyMilli(item.lowStockMilli, item.unitType)}',
                  style: const TextStyle(fontSize: 12, color: PosTheme.textMuted),
                ),
              ],
            ),
          ),
          Text(
            item.formattedPrice,
            style: const TextStyle(
              fontFamily: 'Courier',
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: PosTheme.borderGreen,
            ),
          ),
          const SizedBox(width: 14),
          OutlinedButton.icon(
            onPressed: () => _guardedOpenItemForm(existing: item),
            style: OutlinedButton.styleFrom(
              foregroundColor: PosTheme.textLight,
              side: const BorderSide(color: PosTheme.borderMid),
            ),
            icon: const Icon(Icons.edit_outlined, size: 16),
            label: const Text('Edit'),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => _guardedToggleActive(item),
            style: OutlinedButton.styleFrom(
              foregroundColor:
                  item.active ? PosTheme.borderRed : PosTheme.borderGreen,
              side: BorderSide(
                color: item.active ? PosTheme.borderRed : PosTheme.borderGreen,
              ),
            ),
            child: Text(item.active ? 'Deactivate' : 'Activate'),
          ),
        ],
      ),
    );
  }
}
