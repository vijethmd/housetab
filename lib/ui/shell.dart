import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'expense_sheet.dart';
import 'home_screen.dart';
import 'house_screen.dart';
import 'profile_screen.dart';
import 'reports_screen.dart';
import 'theme.dart';
import 'widgets.dart';

enum AppTab {
  expenses('Expenses', Icons.receipt_long_outlined, Icons.receipt_long),
  reports('Reports', Icons.bar_chart_outlined, Icons.bar_chart),
  house('House', Icons.cottage_outlined, Icons.cottage),
  you('You', Icons.person_outline, Icons.person);

  const AppTab(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  AppTab _tab = AppTab.expenses;

  // Screens load the first time they are opened and then stay put.
  final _opened = {AppTab.expenses};

  void _go(AppTab tab) => setState(() {
    _tab = tab;
    _opened.add(tab);
  });

  Widget _screen(AppTab tab) => switch (tab) {
    AppTab.expenses => HomeScreen(onSetUpHouse: () => _go(AppTab.house)),
    AppTab.reports => const ReportsScreen(),
    AppTab.house => const HouseScreen(),
    AppTab.you => const ProfileScreen(),
  };

  @override
  Widget build(BuildContext context) {
    final onNight = _tab == AppTab.expenses || _tab == AppTab.house;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return PopScope(
      canPop: _tab == AppTab.expenses,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _go(AppTab.expenses);
      },
      child: AnnotatedRegion(
        value: onNight || dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark,
        child: Scaffold(
          body: IndexedStack(
            index: _tab.index,
            children: [
              for (final tab in AppTab.values) _opened.contains(tab) ? _screen(tab) : const SizedBox.shrink(),
            ],
          ),
          bottomNavigationBar: _BottomBar(
            selected: _tab,
            onSelect: _go,
            onAdd: () => showExpenseSheet(context),
          ),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({required this.selected, required this.onSelect, required this.onAdd});

  final AppTab selected;
  final ValueChanged<AppTab> onSelect;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    Widget item(AppTab tab) {
      final on = tab == selected;
      return Expanded(
        child: Semantics(
          button: true,
          selected: on,
          child: InkResponse(
            onTap: () => onSelect(tab),
            radius: 40,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(on ? tab.selectedIcon : tab.icon, size: 24, color: on ? c.accent : c.muted),
                const SizedBox(height: 4),
                Text(
                  tab.label,
                  maxLines: 1,
                  textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.2),
                  style: context.text.bodySmall?.copyWith(
                    fontSize: 12,
                    height: 1.2,
                    fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                    color: on ? c.accent : c.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Material(
      color: c.card,
      child: DecoratedBox(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: c.line)),
        ),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: 68,
            child: Row(
              children: [
                item(AppTab.expenses),
                item(AppTab.reports),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: PressScale(
                    child: SizedBox.square(
                      dimension: 52,
                      child: IconButton.filled(
                        tooltip: 'Add expense',
                        onPressed: onAdd,
                        style: IconButton.styleFrom(
                          backgroundColor: c.button,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        icon: const Icon(Icons.add, size: 28, color: Colors.white),
                      ),
                    ),
                  ),
                ),
                item(AppTab.house),
                item(AppTab.you),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
