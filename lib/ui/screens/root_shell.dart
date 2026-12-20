import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';
import '../widgets/aurora_background.dart';
import '../widgets/common.dart';
import 'add_proxy_sheet.dart';
import 'home_screen.dart';
import 'logs_screen.dart';
import 'profiles_screen.dart';
import 'settings_screen.dart';

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell> {
  int _index = 0;

  void _go(int index) {
    if (_index == index) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _index = index);
  }

  void _openLogs() {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => const LogsScreen()));
  }

  Future<void> _openAddSheet() async {
    await showAddProxySheet(context, onImported: () => _go(1));
  }

  @override
  Widget build(BuildContext context) {
    final pages = [
      HomeScreen(
        onAdd: _openAddSheet,
        onOpenProfiles: () => _go(1),
        onOpenSettings: () => _go(2),
        onOpenLogs: _openLogs,
      ),
      ProfilesScreen(onAdd: _openAddSheet),
      SettingsScreen(onOpenLogs: _openLogs),
    ];

    final wide = MediaQuery.sizeOf(context).width >= 900;
    return Scaffold(
      extendBody: !wide,
      backgroundColor: AppColors.bg,
      body: AuroraBackground(
        child: SafeArea(
          bottom: !wide,
          child: wide
              ? Row(
                  children: [
                    _SideRail(
                      index: _index,
                      onChanged: _go,
                      onOpenLogs: _openLogs,
                    ),
                    Expanded(
                      child: Align(
                        alignment: Alignment.topCenter,
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 980),
                          child: IndexedStack(index: _index, children: pages),
                        ),
                      ),
                    ),
                  ],
                )
              : IndexedStack(index: _index, children: pages),
        ),
      ),
      bottomNavigationBar: wide
          ? null
          : _BottomNav(index: _index, onChanged: _go),
    );
  }
}

class _SideRail extends StatelessWidget {
  const _SideRail({
    required this.index,
    required this.onChanged,
    required this.onOpenLogs,
  });

  final int index;
  final ValueChanged<int> onChanged;
  final VoidCallback onOpenLogs;

  static const _items = [
    (Icons.home_rounded, 'Главная'),
    (Icons.dns_rounded, 'Конфиги'),
    (Icons.tune_rounded, 'Настройки'),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 104,
      decoration: BoxDecoration(
        color: AppColors.surface.withValues(alpha: 0.55),
        border: Border(
          right: BorderSide(color: Colors.white.withValues(alpha: 0.07)),
        ),
      ),
      child: Column(
        children: [
          const SizedBox(height: 18),
          const AppLogo(size: 44),
          const SizedBox(height: 22),
          for (var i = 0; i < _items.length; i++)
            _RailItem(
              icon: _items[i].$1,
              label: _items[i].$2,
              selected: i == index,
              onTap: () => onChanged(i),
            ),
          const Spacer(),
          _RailItem(
            icon: Icons.receipt_long_rounded,
            label: 'Логи',
            selected: false,
            onTap: onOpenLogs,
          ),
          const SizedBox(height: 18),
        ],
      ),
    );
  }
}

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.icon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: Material(
        color: selected
            ? AppColors.cyan.withValues(alpha: 0.13)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          focusColor: AppColors.cyan.withValues(alpha: 0.22),
          child: SizedBox(
            height: 62,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icon,
                  size: 22,
                  color: selected ? AppColors.cyanSoft : AppColors.faint,
                ),
                const SizedBox(height: 4),
                Text(
                  label,
                  style: TextStyle(
                    color: selected ? AppColors.cyanSoft : AppColors.faint,
                    fontSize: 10,
                    fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({required this.index, required this.onChanged});

  final int index;
  final ValueChanged<int> onChanged;

  static const _items = [
    (Icons.home_rounded, 'Главная'),
    (Icons.dns_rounded, 'Конфиги'),
    (Icons.tune_rounded, 'Настройки'),
  ];

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(14, 0, 14, 10),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            height: 66,
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.82),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.35),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Row(
              children: List.generate(_items.length, (i) {
                final selected = i == index;
                final item = _items[i];
                return Expanded(
                  child: InkWell(
                    onTap: () => onChanged(i),
                    borderRadius: BorderRadius.circular(18),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: selected
                                ? AppColors.cyan.withValues(alpha: 0.12)
                                : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Icon(
                            item.$1,
                            size: 21,
                            color: selected
                                ? AppColors.cyanSoft
                                : AppColors.faint,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          item.$2,
                          style: TextStyle(
                            color: selected
                                ? AppColors.cyanSoft
                                : AppColors.faint,
                            fontSize: 9.5,
                            fontWeight: selected
                                ? FontWeight.w600
                                : FontWeight.w400,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
