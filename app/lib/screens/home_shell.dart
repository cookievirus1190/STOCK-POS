import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/constants/theme.dart';
import '../state/pos_provider.dart';
import '../widgets/end_of_day_dialog.dart';
import '../widgets/pin_pad.dart';
import 'first_launch_screen.dart';
import 'items_screen.dart';
import 'pos_screen.dart';
import 'receipts_list_screen.dart';
import 'reports_screen.dart';
import 'settings_screen.dart';
import 'stock_screen.dart';

enum _NavTab { pos, receipts, stock, items, reports, settings }

/// Top-level Tablet Navigation Shell.
/// Exposes strictly the allowed screens:
/// - POS (with Checkout & Receipt dialogs)
/// - Receipts
/// - Stock
/// - Items
/// - Reports
/// - Settings (PIN-gated if Settings PIN is enabled)
///
/// Never displays cloud sync status on the POS screen.
class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  _NavTab _activeTab = _NavTab.pos;
  bool _openItemsOnFirstLaunchFinish = false;

  Future<void> _selectTab(_NavTab tab) async {
    if (tab == _activeTab) return;

    if (tab == _NavTab.settings) {
      final ok = await PinGateDialog.guard(
        context,
        actionTitle: 'Open Settings',
      );
      if (!ok || !mounted) return;
    }

    setState(() => _activeTab = tab);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<PosProvider>();

    if (!provider.isInitialized) {
      return const Scaffold(
        backgroundColor: PosTheme.bgDark,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (!provider.isFirstLaunchDone) {
      return FirstLaunchScreen(
        onOpenItemsAfterSetup: () {
          setState(() {
            _openItemsOnFirstLaunchFinish = true;
            _activeTab = _NavTab.items;
          });
        },
      );
    }

    if (_openItemsOnFirstLaunchFinish) {
      _openItemsOnFirstLaunchFinish = false;
      _activeTab = _NavTab.items;
    }

    return Scaffold(
      backgroundColor: PosTheme.bgDark,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(provider),
            Expanded(child: _buildActiveScreen()),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(PosProvider provider) {
    final lowCount = provider.activeItems
        .where((i) => i.stockMilli <= i.lowStockMilli)
        .length;
    final isClosed = provider.isTodayClosed;

    return Container(
      height: 54,
      padding: const EdgeInsets.symmetric(horizontal: 14),
      decoration: const BoxDecoration(
        color: PosTheme.brandBlue,
        boxShadow: [
          BoxShadow(
            color: Color(0x1F000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          // Brand / Shop Name
          const Icon(
            Icons.storefront_rounded,
            color: Colors.white,
            size: 22,
          ),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 210),
            child: Text(
              provider.shopName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: Colors.white,
                letterSpacing: 0.2,
              ),
            ),
          ),
          const SizedBox(width: 16),

          // Navigation Tabs
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _navButton(
                    tab: _NavTab.pos,
                    icon: Icons.point_of_sale_outlined,
                    label: 'POS',
                  ),
                  const SizedBox(width: 4),
                  _navButton(
                    tab: _NavTab.receipts,
                    icon: Icons.receipt_long_outlined,
                    label: 'Receipts',
                  ),
                  const SizedBox(width: 4),
                  _navButton(
                    tab: _NavTab.stock,
                    icon: Icons.inventory_2_outlined,
                    label: 'Stock',
                    badgeCount: lowCount,
                  ),
                  const SizedBox(width: 4),
                  _navButton(
                    tab: _NavTab.items,
                    icon: Icons.list_alt_outlined,
                    label: 'Items',
                  ),
                  const SizedBox(width: 4),
                  _navButton(
                    tab: _NavTab.reports,
                    icon: Icons.bar_chart_outlined,
                    label: 'Reports',
                  ),
                  const SizedBox(width: 4),
                  _navButton(
                    tab: _NavTab.settings,
                    icon: provider.hasPin
                        ? Icons.settings_applications_outlined
                        : Icons.settings_outlined,
                    label: 'Settings',
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),

          // Direct End-of-Day Button in Top Bar
          InkWell(
            onTap: () => EndOfDayDialog.show(context),
            borderRadius: BorderRadius.circular(6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: isClosed
                    ? const Color(0xFFF59E0B)
                    : Colors.white.withValues(alpha: 0.16),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: isClosed
                      ? const Color(0xFFFDE68A)
                      : Colors.white.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isClosed ? Icons.lock : Icons.task_alt_outlined,
                    size: 15,
                    color: isClosed ? Colors.black87 : Colors.white,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    isClosed ? 'Day Locked' : 'End Day',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: isClosed ? Colors.black87 : Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _navButton({
    required _NavTab tab,
    required IconData icon,
    required String label,
    int badgeCount = 0,
  }) {
    final selected = _activeTab == tab;
    return InkWell(
      onTap: () => _selectTab(tab),
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected
              ? Colors.white
              : Colors.white.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 17,
              color: selected
                  ? PosTheme.brandBlue
                  : Colors.white.withValues(alpha: 0.90),
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                color: selected ? PosTheme.brandBlue : Colors.white,
              ),
            ),
            if (badgeCount > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                decoration: BoxDecoration(
                  color: const Color(0xFFF59E0B),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$badgeCount',
                  style: const TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w900,
                    color: Colors.black,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildActiveScreen() {
    switch (_activeTab) {
      case _NavTab.pos:
        return PosScreen(
          onNavigateToItems: () => setState(() => _activeTab = _NavTab.items),
        );
      case _NavTab.receipts:
        return const ReceiptsListScreen();
      case _NavTab.stock:
        return const StockScreen();
      case _NavTab.items:
        return const ItemsScreen();
      case _NavTab.reports:
        return const ReportsScreen();
      case _NavTab.settings:
        return const SettingsScreen();
    }
  }
}

