import 'package:app_insights/app_insights.dart';
import 'package:flutter/material.dart';

import '../screens/calc_screen.dart';
import '../screens/cat_room_screen.dart';
import '../screens/home_screen.dart';
import '../screens/range_screen.dart';
import '../theme.dart';

/// 今日・範囲・計算・猫を切り替えるフッター。設定はホームの右上、
/// 用語集は範囲、きせかえと進捗は猫の部屋から開く。
/// クイズ画面・結果画面はここに乗せず、Navigator.push で独立した画面として開く。
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  State<AppShell> createState() => _AppShellState();
}

/// 子の画面からタブを切り替えるための口。
class ShellTabs extends InheritedWidget {
  const ShellTabs({super.key, required this.onSelect, required super.child});

  final ValueChanged<int> onSelect;

  static void select(BuildContext context, int index) =>
      context.getInheritedWidgetOfExactType<ShellTabs>()?.onSelect(index);

  @override
  bool updateShouldNotify(ShellTabs oldWidget) => false;
}

class _AppShellState extends State<AppShell> {
  late int _index = widget.initialIndex;

  /// タブを切り替えるたびに作り直し、別のタブで変わった記録を読み直す。
  Widget _screen(int i) => switch (i) {
    0 => const HomeScreen(),
    1 => const RangeScreen(),
    2 => const CalcScreen(),
    _ => const CatRoomScreen(),
  };

  /// タブの切り替えは画面遷移にならないので、GA4 の画面名を自分で送る。
  static const _tabNames = ['home', 'range', 'calc', 'cat_room'];

  void _select(int index) {
    if (index == _index) return;
    setState(() => _index = index);
    AppInsights.logScreen(_tabNames[index]);
  }

  @override
  Widget build(BuildContext context) {
    return ShellTabs(
      onSelect: _select,
      child: Scaffold(
        body: KeyedSubtree(key: ValueKey(_index), child: _screen(_index)),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _index,
          onDestinationSelected: _select,
          indicatorColor: nekoOrange.withValues(alpha: 0.15),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.wb_sunny_outlined),
              selectedIcon: Icon(Icons.wb_sunny),
              label: '今日',
            ),
            NavigationDestination(
              icon: Icon(Icons.event_note_outlined),
              selectedIcon: Icon(Icons.event_note),
              label: '範囲',
            ),
            NavigationDestination(
              icon: Icon(Icons.calculate_outlined),
              selectedIcon: Icon(Icons.calculate),
              label: '計算',
            ),
            NavigationDestination(
              icon: Icon(Icons.pets),
              selectedIcon: Icon(Icons.pets),
              label: '猫',
            ),
          ],
        ),
      ),
    );
  }
}
