import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/app_settings.dart';
import '../../core/models/connection_state.dart';
import '../../core/services/app_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/app_scope.dart';
import '../widgets/common.dart';
import '../widgets/glass_card.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.onOpenLogs});

  final VoidCallback onOpenLogs;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  double? _muxValue;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final settings = controller.settings;
    final muxValue = _muxValue ?? settings.muxConcurrency.toDouble();
    final connected =
        controller.phase == ConnectionPhase.connected ||
        controller.phase == ConnectionPhase.connecting;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 120),
      children: [
        const ScreenHeader(
          title: 'Настройки',
          subtitle: 'Туннель, маскировка и приватность',
        ),
        const SizedBox(height: 16),
        if (controller.restartRequired)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: AppColors.rose.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppColors.rose.withValues(alpha: 0.25)),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.restart_alt_rounded,
                  size: 18,
                  color: AppColors.rose,
                ),
                const SizedBox(width: 9),
                const Expanded(
                  child: Text(
                    'Ядро изменено. Перезапустите приложение, чтобы применить настройку.',
                    style: TextStyle(
                      color: Color(0xFFFFC6D0),
                      fontSize: 11,
                      height: 1.35,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _restartApp,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.cyanSoft,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('Перезапустить'),
                ),
              ],
            ),
          ),
        if (connected)
          Container(
            margin: const EdgeInsets.only(bottom: 4),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.amber.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: AppColors.amber.withValues(alpha: 0.22),
              ),
            ),
            child: const Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 16,
                  color: AppColors.amber,
                ),
                SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'Сетевые настройки применятся после переподключения',
                    style: TextStyle(
                      color: Color(0xFFFFD9A6),
                      fontSize: 11,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SectionTitle('Соединение'),
        GlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _ChoiceTile<VpnCore>(
                title: 'Ядро туннеля',
                subtitle: settings.core.description,
                value: settings.core,
                options: VpnCore.values,
                labelOf: (value) => value.label,
                onChanged: (value) =>
                    _save(controller, settings.copyWith(core: value)),
              ),
              const _Divider(),
              _ChoiceTile<RoutingMode>(
                title: 'Маршрутизация',
                subtitle: settings.routingMode == RoutingMode.smart
                    ? 'Локальная сеть напрямую, остальное через прокси'
                    : 'Весь трафик через прокси',
                value: settings.routingMode,
                options: RoutingMode.values,
                labelOf: (value) => value.label,
                onChanged: (value) =>
                    _save(controller, settings.copyWith(routingMode: value)),
              ),
              const _Divider(),
              _ToggleTile(
                title: 'Блокировать рекламу',
                subtitle: 'Встроенный список трекеров и рекламных доменов',
                value: settings.blockAds,
                onChanged: (value) =>
                    _save(controller, settings.copyWith(blockAds: value)),
              ),
              const _Divider(),
              _ToggleTile(
                title: 'Mux (мультиплексирование)',
                subtitle: settings.core == VpnCore.xray
                    ? 'Несколько потоков в одном соединении. '
                          'Ускорят загрузку, но не все серверы поддерживают'
                    : 'Mux настраивается самим ядром sing-box',
                value: settings.muxEnabled,
                onChanged: (value) =>
                    _save(controller, settings.copyWith(muxEnabled: value)),
              ),
              if (settings.muxEnabled) ...[
                const _Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 7, 16, 12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          const Text(
                            'Потоков одновременного Mux',
                            style: TextStyle(
                              color: AppColors.muted,
                              fontSize: 12,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '${muxValue.round()}',
                            style: const TextStyle(
                              color: AppColors.cyanSoft,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      Slider(
                        value: muxValue.clamp(2, 32),
                        min: 2,
                        max: 32,
                        divisions: 15,
                        onChanged: (value) => setState(() => _muxValue = value),
                        onChangeEnd: (value) {
                          setState(() => _muxValue = null);
                          _save(
                            controller,
                            settings.copyWith(muxConcurrency: value.round()),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
              const _Divider(),
              _ChoiceTile<DnsMode>(
                title: 'DNS',
                subtitle: 'Запросы в интернете шифруются через DNS-over-HTTPS',
                value: settings.dnsMode,
                options: DnsMode.values,
                labelOf: (value) => value.label,
                onChanged: (value) =>
                    _save(controller, settings.copyWith(dnsMode: value)),
              ),
              const _Divider(),
              _ChoiceTile<FragmentMode>(
                title: 'Анти-DPI',
                subtitle: settings.core == VpnCore.xray
                    ? 'Фрагментация TLS Hello маскирует соединение. '
                          'Если сервер не подключается — выключите'
                    : 'Фрагментация TLS Hello применяется только к ядру Xray',
                value: settings.fragmentMode,
                options: FragmentMode.values,
                labelOf: (value) => value.label,
                onChanged: (value) =>
                    _save(controller, settings.copyWith(fragmentMode: value)),
              ),
              const _Divider(),
              _ToggleTile(
                title: 'IPv6 в туннеле',
                subtitle:
                    'Проводить IPv6-трафик через прокси. '
                    'Выключено — IPv6 блокируется от утечек',
                value: settings.ipv6Enabled,
                onChanged: (value) =>
                    _save(controller, settings.copyWith(ipv6Enabled: value)),
              ),
              if (controller.isDesktop) ...[
                const _Divider(),
                _ToggleTile(
                  title: 'Системный прокси',
                  subtitle:
                      'Браузеры и приложения пойдут через '
                      '127.0.0.1:${controller.desktopProxyPort ?? 2080}',
                  value: settings.systemProxy,
                  onChanged: (value) =>
                      _save(controller, settings.copyWith(systemProxy: value)),
                ),
                if (settings.core == VpnCore.singbox) ...[
                  const _Divider(),
                  _ToggleTile(
                    title: 'TUN-режим',
                    subtitle:
                        'Весь трафик через туннель. Нужны права администратора',
                    value: settings.desktopTun,
                    onChanged: (value) =>
                        _save(controller, settings.copyWith(desktopTun: value)),
                  ),
                ],
              ],
              const _Divider(),
              _ToggleTile(
                title: 'Sniffing (определение доменов)',
                subtitle: 'Помогает маршрутизировать по SNI/HTTP Host',
                value: settings.sniffing,
                onChanged: (value) =>
                    _save(controller, settings.copyWith(sniffing: value)),
              ),
              const _Divider(),
              _ToggleTile(
                title: 'Автоподключение',
                subtitle: 'Включать последний сервер при запуске приложения',
                value: settings.autoConnect,
                onChanged: (value) =>
                    _save(controller, settings.copyWith(autoConnect: value)),
              ),
            ],
          ),
        ),
        const SectionTitle('Диагностика'),
        GlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _ActionTile(
                icon: Icons.receipt_long_rounded,
                title: 'Логи ядра',
                subtitle:
                    '${controller.logs.length} записей · только на устройстве',
                onTap: widget.onOpenLogs,
              ),
              const _Divider(),
              _ActionTile(
                icon: Icons.settings_ethernet_rounded,
                title: 'Системные настройки VPN',
                subtitle: 'Always-on VPN, исключения и разрешения',
                onTap: () => controller.openSystemVpnSettings(),
              ),
              const _Divider(),
              _ActionTile(
                icon: Icons.memory_rounded,
                title: 'Версия ядра',
                subtitle: controller.coreVersion ?? 'Xray-core',
                onTap: null,
              ),
            ],
          ),
        ),
        const SectionTitle('Приватность'),
        GlassCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Row(
                children: [
                  Icon(
                    Icons.visibility_off_rounded,
                    size: 17,
                    color: AppColors.teal,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'Ничего не логируем',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
              SizedBox(height: 10),
              Text(
                'TitaVpnCL не отправляет аналитику, не хранит историю '
                'посещений и не имеет собственного сервера. Конфиги и '
                'подписки остаются в локальном хранилище устройства. '
                'DNS-запросы шифруются, а TLS-отпечаток маскируется под Chrome.',
                style: TextStyle(
                  color: AppColors.muted,
                  fontSize: 11,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        const SectionTitle('О приложении'),
        GlassCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              _ActionTile(
                icon: Icons.info_outline_rounded,
                title: 'TitaVpnCL',
                subtitle: 'Версия 1.0.7 · ${controller.settings.core.label}',
                onTap: () => showLicensePage(
                  context: context,
                  applicationName: 'TitaVpnCL',
                  applicationVersion: '1.0.7',
                  applicationIcon: const Padding(
                    padding: EdgeInsets.all(12),
                    child: AppLogo(size: 54),
                  ),
                ),
              ),
              const _Divider(),
              _ActionTile(
                icon: Icons.warning_amber_rounded,
                title: 'Сбросить всё',
                subtitle: 'Удалить профили, подписку и настройки',
                destructive: true,
                onTap: () => _confirmReset(controller),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'VPN-клиент для личного использования. Соблюдайте законы '
          'страны, в которой вы находитесь, и правила серверов, '
          'к которым подключаетесь.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.faint, fontSize: 10, height: 1.45),
        ),
      ],
    );
  }

  Future<void> _save(AppController controller, AppSettings settings) async {
    await controller.updateSettings(settings);
  }

  void _restartApp() {
    if (Platform.isAndroid) {
      exit(0);
    } else {
      SystemNavigator.pop();
    }
  }

  Future<void> _confirmReset(AppController controller) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Сбросить всё?'),
        content: const Text(
          'Все профили, подписка и настройки будут удалены с этого '
          'устройства. Это действие нельзя отменить.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.rose),
            child: const Text('Сбросить'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.resetEverything();
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Все данные удалены')));
    }
  }
}

class _ToggleTile extends StatelessWidget {
  const _ToggleTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 10, 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.faint,
                      fontSize: 10.5,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            Switch(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

class _ChoiceTile<T> extends StatelessWidget {
  const _ChoiceTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.options,
    required this.labelOf,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final T value;
  final List<T> options;
  final String Function(T) labelOf;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 3),
          Text(
            subtitle,
            style: const TextStyle(
              color: AppColors.faint,
              fontSize: 10.5,
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
            ),
            child: Wrap(
              spacing: 3,
              runSpacing: 3,
              children: options.map((option) {
                final selected = option == value;
                return InkWell(
                  onTap: () => onChanged(option),
                  borderRadius: BorderRadius.circular(9),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: selected
                          ? AppColors.cyan.withValues(alpha: 0.16)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(
                        color: selected
                            ? AppColors.cyan.withValues(alpha: 0.35)
                            : Colors.transparent,
                      ),
                    ),
                    child: Text(
                      labelOf(option),
                      style: TextStyle(
                        color: selected ? AppColors.cyanSoft : AppColors.muted,
                        fontSize: 10.5,
                        fontWeight: selected
                            ? FontWeight.w600
                            : FontWeight.w400,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.destructive = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final color = destructive ? AppColors.rose : AppColors.cyanSoft;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: destructive ? AppColors.rose : AppColors.text,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: AppColors.faint,
                      fontSize: 10.5,
                    ),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              const Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: AppColors.faint,
              ),
          ],
        ),
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      margin: const EdgeInsets.only(left: 16),
      color: Colors.white.withValues(alpha: 0.055),
    );
  }
}
