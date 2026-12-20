import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../core/models/app_settings.dart';
import '../../core/models/connection_state.dart';
import '../../core/models/proxy_profile.dart';
import '../../core/services/app_controller.dart';
import '../../core/utils/formatters.dart';
import '../theme/app_theme.dart';
import '../widgets/app_scope.dart';
import '../widgets/common.dart';
import '../widgets/dancing_penguin_button.dart';
import '../widgets/glass_card.dart';
import '../widgets/status_pill.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({
    super.key,
    required this.onAdd,
    required this.onOpenProfiles,
    required this.onOpenSettings,
    required this.onOpenLogs,
  });

  final VoidCallback onAdd;
  final VoidCallback onOpenProfiles;
  final VoidCallback onOpenSettings;
  final VoidCallback onOpenLogs;

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final profile = controller.activeProfile;
    final phase = controller.phase;
    final size = MediaQuery.sizeOf(context);
    final penguinSize = math.min(300.0, math.max(232.0, size.width * 0.72));

    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 118),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(0, constraints.maxHeight - 126),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              _Header(
                subtitle: controller.settings.core == VpnCore.singbox
                    ? 'SING-BOX · TUNNEL'
                    : 'XRAY · TUNNEL',
                onAdd: onAdd,
                onSettings: onOpenSettings,
                onLogs: onOpenLogs,
                onLogo: onOpenProfiles,
              ),
              const SizedBox(height: 16),
              StatusPill(
                phase: phase,
                trailing: phase == ConnectionPhase.connected
                    ? controller.connectedDuration
                    : null,
              ),
              const SizedBox(height: 12),
              Text(
                _headline(phase),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.displaySmall,
              ),
              const SizedBox(height: 7),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  _subtitle(controller, phase),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    fontSize: 13,
                    color: phase == ConnectionPhase.error
                        ? AppColors.rose.withValues(alpha: 0.9)
                        : AppColors.muted,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              DancingPenguinButton(
                phase: phase,
                size: penguinSize,
                onTap: () async {
                  if (controller.activeProfile == null) {
                    onAdd();
                    return;
                  }
                  final ok = await controller.toggleConnection();
                  if (!context.mounted) return;
                  if (!ok &&
                      controller.phase == ConnectionPhase.error &&
                      controller.error != null) {
                    ScaffoldMessenger.of(
                      context,
                    ).showSnackBar(SnackBar(content: Text(controller.error!)));
                  }
                },
              ),
              const SizedBox(height: 2),
              Text(
                phase == ConnectionPhase.connected
                    ? 'Нажмите, чтобы отключиться'
                    : phase == ConnectionPhase.connecting
                    ? 'Устанавливаем туннель…'
                    : 'Нажмите на пингвина',
                style: const TextStyle(
                  color: AppColors.faint,
                  fontSize: 11.5,
                  letterSpacing: 0.2,
                ),
              ),
              if (phase == ConnectionPhase.error &&
                  controller.error != null) ...[
                const SizedBox(height: 14),
                _ErrorCard(
                  message: controller.error!,
                  onLogs: onOpenLogs,
                  onRetry: () => controller.connect(),
                ),
              ],
              const SizedBox(height: 18),
              if (profile == null)
                _NoProfileCard(onImport: onAdd)
              else
                _ActiveProfileCard(
                  profile: profile,
                  onTap: () =>
                      _showProfilePicker(context, controller, onOpenProfiles),
                ),
              const SizedBox(height: 12),
              _StatsCard(controller: controller, profile: profile),
              const SizedBox(height: 14),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 8,
                runSpacing: 8,
                children: [
                  FeatureChip(
                    icon: controller.settings.routingMode == RoutingMode.smart
                        ? Icons.alt_route_rounded
                        : Icons.public_rounded,
                    label: controller.settings.routingMode == RoutingMode.smart
                        ? 'Умная маршрутизация'
                        : 'Глобальный прокси',
                  ),
                  const FeatureChip(
                    icon: Icons.enhanced_encryption_rounded,
                    label: 'DoH + TLS',
                  ),
                  FeatureChip(
                    icon: Icons.visibility_off_rounded,
                    label: controller.settings.fragmentMode == FragmentMode.off
                        ? 'Анти-DPI выкл.'
                        : 'Анти-DPI',
                  ),
                  if (controller.settings.muxEnabled)
                    const FeatureChip(
                      icon: Icons.call_split_rounded,
                      label: 'Mux',
                    ),
                  if (controller.isDesktop &&
                      controller.settings.systemProxy)
                    FeatureChip(
                      icon: Icons.lan_rounded,
                      label:
                          '127.0.0.1:${controller.desktopProxyPort ?? 2080}',
                    ),
                ],
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.shield_outlined,
                    size: 13,
                    color: AppColors.faint,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    controller.settings.core == VpnCore.singbox
                        ? 'sing-box'
                        : controller.coreVersion ?? 'Xray-core',
                    style: const TextStyle(
                      color: AppColors.faint,
                      fontSize: 10.5,
                      letterSpacing: 0.2,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 3,
                    height: 3,
                    decoration: const BoxDecoration(
                      color: AppColors.faint,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'без логов и аналитики',
                    style: TextStyle(color: AppColors.faint, fontSize: 10.5),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _headline(ConnectionPhase phase) => switch (phase) {
    ConnectionPhase.connected => 'Ты в безопасности',
    ConnectionPhase.connecting => 'Прячем следы…',
    ConnectionPhase.disconnecting => 'Сворачиваемся…',
    ConnectionPhase.error => 'Не получилось',
    ConnectionPhase.disconnected => 'Пингвин готов',
  };

  String _subtitle(AppController controller, ConnectionPhase phase) {
    switch (phase) {
      case ConnectionPhase.connected:
        return 'Трафик зашифрован и замаскирован под обычный TLS';
      case ConnectionPhase.connecting:
        return 'Устанавливаем зашифрованный канал с сервером';
      case ConnectionPhase.disconnecting:
        return 'Закрываем соединение и отпускаем сервер';
      case ConnectionPhase.error:
        return controller.error ?? 'Проверьте конфигурацию и попробуйте снова';
      case ConnectionPhase.disconnected:
        return controller.hasProfiles
            ? 'Нажмите на пингвина, чтобы включить VPN'
            : 'Добавьте первую ссылку — и пингвин выйдет на дежурство';
    }
  }

  static void _showProfilePicker(
    BuildContext context,
    AppController controller,
    VoidCallback onManage,
  ) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        final height = MediaQuery.sizeOf(sheetContext).height;
        return Container(
          constraints: BoxConstraints(maxHeight: height * 0.72),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(top: BorderSide(color: Color(0x22FFFFFF))),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 14, 8),
                  child: Row(
                    children: [
                      Text(
                        'Выбор сервера',
                        style: Theme.of(sheetContext).textTheme.titleLarge,
                      ),
                      const Spacer(),
                      Text(
                        '${controller.profiles.length}',
                        style: const TextStyle(
                          color: AppColors.faint,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: AnimatedBuilder(
                    animation: controller,
                    builder: (context, _) => ListView(
                      shrinkWrap: true,
                      padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                      children: _pickerWidgets(sheetContext, controller),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                  child: GradientButton(
                    label: 'Управление конфигами',
                    icon: Icons.tune_rounded,
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      onManage();
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  static List<Widget> _pickerWidgets(
    BuildContext sheetContext,
    AppController controller,
  ) {
    final widgets = <Widget>[];
    final knownUrls = <String>{};

    for (final info in controller.subscriptions) {
      final profiles = controller.profiles
          .where((profile) => profile.subscriptionUrl == info.url)
          .toList();
      if (profiles.isEmpty) continue;
      widgets.add(
        _PickerGroupHeader(
          title: _subscriptionTitle(info),
          subtitle: '${profiles.length} профилей · ${_host(info.url)}',
          loading: controller.subscriptionLoading,
          onRefresh: () =>
              _refreshPickerSubscription(sheetContext, controller, info),
        ),
      );
      for (final profile in profiles) {
        widgets.add(_pickerProfileTile(sheetContext, controller, profile));
      }
      knownUrls.add(info.url);
    }

    final unknownSources = <String>{};
    for (final profile in controller.profiles) {
      final url = profile.subscriptionUrl;
      if (url != null && url.isNotEmpty && !knownUrls.contains(url)) {
        unknownSources.add(url);
      }
    }
    for (final url in unknownSources) {
      final profiles = controller.profiles
          .where((profile) => profile.subscriptionUrl == url)
          .toList();
      if (profiles.isEmpty) continue;
      widgets.add(
        _PickerGroupHeader(
          title: _host(url),
          subtitle: '${profiles.length} профилей',
        ),
      );
      for (final profile in profiles) {
        widgets.add(_pickerProfileTile(sheetContext, controller, profile));
      }
    }

    final manual = controller.profiles
        .where(
          (profile) =>
              profile.subscriptionUrl == null ||
              profile.subscriptionUrl!.isEmpty,
        )
        .toList();
    if (manual.isNotEmpty) {
      widgets.add(
        _PickerGroupHeader(
          title: 'Вручную',
          subtitle: '${manual.length} профилей',
        ),
      );
      for (final profile in manual) {
        widgets.add(_pickerProfileTile(sheetContext, controller, profile));
      }
    }
    return widgets;
  }

  static Widget _pickerProfileTile(
    BuildContext sheetContext,
    AppController controller,
    ProxyProfile profile,
  ) {
    final selected = profile.id == controller.activeId;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: GlassCard(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        selected: selected,
        onTap: () {
          Navigator.of(sheetContext).pop();
          controller.selectProfile(profile.id);
        },
        child: Row(
          children: [
            ProtocolBadge(type: profile.type, compact: true),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    profile.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    profile.displayAddress,
                    style: const TextStyle(
                      color: AppColors.faint,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
            ),
            if (selected)
              const Icon(
                Icons.check_circle_rounded,
                color: AppColors.cyan,
                size: 20,
              ),
          ],
        ),
      ),
    );
  }

  static Future<void> _refreshPickerSubscription(
    BuildContext sheetContext,
    AppController controller,
    SubscriptionInfo info,
  ) async {
    try {
      final count = await controller.refreshSubscription(info.url);
      if (!sheetContext.mounted) return;
      ScaffoldMessenger.of(sheetContext)
          .showSnackBar(SnackBar(content: Text('Обновлено профилей: $count')));
    } catch (e) {
      if (!sheetContext.mounted) return;
      ScaffoldMessenger.of(sheetContext)
          .showSnackBar(SnackBar(content: Text('Ошибка обновления: $e')));
    }
  }

  static String _subscriptionTitle(SubscriptionInfo info) {
    final title = info.title?.trim() ?? '';
    return title.isEmpty ? _host(info.url) : title;
  }

  static String _host(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    return host.isEmpty ? 'Подписка' : host;
  }
}

class _PickerGroupHeader extends StatelessWidget {
  const _PickerGroupHeader({
    required this.title,
    required this.subtitle,
    this.loading = false,
    this.onRefresh,
  });

  final String title;
  final String subtitle;
  final bool loading;
  final VoidCallback? onRefresh;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 12, 0, 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.cyanSoft,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.7,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.faint, fontSize: 9.5),
                ),
              ],
            ),
          ),
          if (onRefresh != null)
            IconButton(
              onPressed: loading ? null : onRefresh,
              visualDensity: VisualDensity.compact,
              icon: loading
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(
                      Icons.refresh_rounded,
                      size: 17,
                      color: AppColors.cyanSoft,
                    ),
              tooltip: 'Обновить подписку',
            ),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({
    required this.subtitle,
    required this.onAdd,
    required this.onSettings,
    required this.onLogs,
    required this.onLogo,
  });

  final String subtitle;
  final VoidCallback onAdd;
  final VoidCallback onSettings;
  final VoidCallback onLogs;
  final VoidCallback onLogo;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        GestureDetector(onTap: onLogo, child: const AppLogo(size: 40)),
        const SizedBox(width: 11),
        Expanded(
          child: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: AppColors.faint,
              fontSize: 9,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.6,
            ),
          ),
        ),
        Material(
          color: AppColors.cyan.withValues(alpha: 0.13),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(13),
            side: BorderSide(color: AppColors.cyan.withValues(alpha: 0.30)),
          ),
          child: InkWell(
            onTap: onAdd,
            borderRadius: BorderRadius.circular(13),
            child: const SizedBox(
              width: 42,
              height: 42,
              child: Icon(
                Icons.add_rounded,
                size: 24,
                color: AppColors.cyanSoft,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        RoundIconButton(
          icon: Icons.receipt_long_rounded,
          onTap: onLogs,
          tooltip: 'Логи',
        ),
        const SizedBox(width: 8),
        RoundIconButton(
          icon: Icons.tune_rounded,
          onTap: onSettings,
          tooltip: 'Настройки',
        ),
      ],
    );
  }
}

class _ActiveProfileCard extends StatelessWidget {
  const _ActiveProfileCard({required this.profile, required this.onTap});

  final ProxyProfile profile;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [
                  AppColors.cyan.withValues(alpha: 0.20),
                  AppColors.indigo.withValues(alpha: 0.12),
                ],
              ),
              border: Border.all(color: AppColors.cyan.withValues(alpha: 0.25)),
            ),
            child: const Icon(
              Icons.public_rounded,
              size: 19,
              color: AppColors.cyanSoft,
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
                        profile.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ProtocolBadge(type: profile.type, compact: true),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  profile.displayAddress,
                  style: const TextStyle(
                    color: AppColors.faint,
                    fontSize: 11.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          const Icon(
            Icons.unfold_more_rounded,
            color: AppColors.faint,
            size: 19,
          ),
        ],
      ),
    );
  }
}

class _StatsCard extends StatelessWidget {
  const _StatsCard({required this.controller, required this.profile});

  final AppController controller;
  final ProxyProfile? profile;

  @override
  Widget build(BuildContext context) {
    final connected = controller.phase == ConnectionPhase.connected;
    final ping = profile == null ? null : controller.pingFor(profile!);
    return GlassCard(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 14),
      child: Row(
        children: [
          Expanded(
            child: _StatColumn(
              icon: Icons.arrow_downward_rounded,
              color: AppColors.teal,
              value: connected ? Formatters.speed(controller.rxSpeed) : '—',
              label: 'Скачано',
              extra: connected ? Formatters.bytes(controller.rxTotal) : null,
            ),
          ),
          const _StatDivider(),
          Expanded(
            child: _StatColumn(
              icon: Icons.arrow_upward_rounded,
              color: AppColors.indigo,
              value: connected ? Formatters.speed(controller.txSpeed) : '—',
              label: 'Отдано',
              extra: connected ? Formatters.bytes(controller.txTotal) : null,
            ),
          ),
          const _StatDivider(),
          Expanded(
            child: _StatColumn(
              icon: Icons.bolt_rounded,
              color: AppColors.amber,
              value: Formatters.ping(ping),
              label: 'Пинг',
              extra: profile == null ? 'нет сервера' : 'TCP',
            ),
          ),
        ],
      ),
    );
  }
}

class _StatColumn extends StatelessWidget {
  const _StatColumn({
    required this.icon,
    required this.color,
    required this.value,
    required this.label,
    this.extra,
  });

  final IconData icon;
  final Color color;
  final String value;
  final String label;
  final String? extra;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(height: 6),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            color: AppColors.faint,
            fontSize: 10,
            letterSpacing: 0.3,
          ),
        ),
        if (extra != null) ...[
          const SizedBox(height: 2),
          Text(
            extra!,
            style: TextStyle(
              color: color.withValues(alpha: 0.75),
              fontSize: 9,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
  }
}

class _StatDivider extends StatelessWidget {
  const _StatDivider();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 1,
      height: 38,
      color: Colors.white.withValues(alpha: 0.07),
    );
  }
}

class _NoProfileCard extends StatelessWidget {
  const _NoProfileCard({required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      selected: true,
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Row(
        children: [
          const Icon(Icons.add_link_rounded, color: AppColors.cyan, size: 26),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text(
                  'Добавьте конфиг',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 3),
                Text(
                  'Вставьте ссылку VLESS, VMess, Trojan или Shadowsocks',
                  style: TextStyle(
                    color: AppColors.faint,
                    fontSize: 11.5,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          IconButton(
            onPressed: onImport,
            icon: const Icon(
              Icons.arrow_forward_rounded,
              color: AppColors.cyan,
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  const _ErrorCard({
    required this.message,
    required this.onLogs,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onLogs;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(15, 13, 12, 13),
      decoration: BoxDecoration(
        color: AppColors.rose.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.rose.withValues(alpha: 0.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            color: AppColors.rose,
            size: 20,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFFFFC6D0),
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ),
          TextButton(
            onPressed: onLogs,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.rose,
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Логи', style: TextStyle(fontSize: 11.5)),
          ),
          TextButton(
            onPressed: onRetry,
            style: TextButton.styleFrom(
              foregroundColor: AppColors.cyanSoft,
              minimumSize: const Size(0, 30),
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: const Text('Повтор', style: TextStyle(fontSize: 11.5)),
          ),
        ],
      ),
    );
  }
}
