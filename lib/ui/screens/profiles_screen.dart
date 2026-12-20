import 'package:flutter/material.dart';

import '../../core/models/connection_state.dart';
import '../../core/models/proxy_profile.dart';
import '../../core/services/app_controller.dart';
import '../../core/utils/formatters.dart';
import '../theme/app_theme.dart';
import '../widgets/app_scope.dart';
import '../widgets/common.dart';
import '../widgets/glass_card.dart';

class ProfilesScreen extends StatefulWidget {
  const ProfilesScreen({super.key, required this.onAdd});

  final VoidCallback onAdd;

  @override
  State<ProfilesScreen> createState() => _ProfilesScreenState();
}

class _ProfileGroup {
  const _ProfileGroup({required this.title, required this.profiles, this.info});

  final String title;
  final List<ProxyProfile> profiles;
  final SubscriptionInfo? info;

  String? get url => info?.url;
}

class _ProfilesScreenState extends State<ProfilesScreen> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _pinging = {};
  String _search = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      AppScope.of(context).pingAllProfiles();
    });
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<_ProfileGroup> _groups(AppController controller) {
    final groups = <_ProfileGroup>[];
    final knownUrls = <String>{};

    for (final info in controller.subscriptions) {
      final profiles = controller.profiles
          .where((profile) => profile.subscriptionUrl == info.url)
          .toList();
      groups.add(
        _ProfileGroup(
          title: _subscriptionTitle(info),
          profiles: profiles,
          info: info,
        ),
      );
      knownUrls.add(info.url);
    }

    // Profiles restored from older versions / unknown sources.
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
      if (profiles.isNotEmpty) {
        groups.add(_ProfileGroup(title: _hostTitle(url), profiles: profiles));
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
      groups.add(_ProfileGroup(title: 'Вручную', profiles: manual));
    }
    return groups;
  }

  static String _subscriptionTitle(SubscriptionInfo info) {
    final title = info.title?.trim() ?? '';
    return title.isEmpty ? _hostTitle(info.url) : title;
  }

  static String _hostTitle(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    return host.isEmpty ? 'Подписка' : host;
  }

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final search = _search.trim().toLowerCase();
    final filtered = search.isEmpty
        ? controller.profiles
        : controller.profiles.where((profile) {
            return _matches(profile, search);
          }).toList();
    final groups = _groups(controller);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ScreenHeader(
          title: 'Конфиги',
          subtitle: controller.hasProfiles
              ? '${controller.profiles.length} сервер(ов) · '
                    '${controller.subscriptions.length} подписок'
              : 'Пока пусто — добавьте первую ссылку',
          actions: [
            RoundIconButton(
              icon: Icons.add_rounded,
              onTap: widget.onAdd,
              tooltip: 'Добавить конфиг',
            ),
            const SizedBox(width: 8),
            RoundIconButton(
              icon: Icons.network_ping_rounded,
              onTap: controller.isPingingAll
                  ? () {}
                  : () => controller.pingAllProfiles(),
              tooltip: 'Проверить пинг всех серверов',
            ),
          ],
        ),
        Expanded(
          child: ListView(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 120),
            children: [
              if (controller.hasProfiles)
                TextField(
                  controller: _searchController,
                  onChanged: (value) => setState(() => _search = value),
                  decoration: InputDecoration(
                    hintText: 'Поиск по имени, адресу или протоколу',
                    prefixIcon: const Icon(
                      Icons.search_rounded,
                      color: AppColors.faint,
                      size: 20,
                    ),
                    suffixIcon: _search.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _search = '');
                            },
                            icon: const Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: AppColors.faint,
                            ),
                          ),
                  ),
                ),
              if (controller.hasProfiles) const SizedBox(height: 14),
              if (!controller.hasProfiles)
                EmptyState(
                  title: 'Здесь живут ваши серверы',
                  subtitle:
                      'Вставьте ссылку из панели или подписку — TitaVpnCL '
                      'разберёт её и создаст профиль автоматически.',
                  actionLabel: 'Добавить конфиг',
                  onAction: widget.onAdd,
                )
              else if (filtered.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 50),
                  child: Center(
                    child: Text(
                      'Ничего не найдено',
                      style: TextStyle(color: AppColors.faint),
                    ),
                  ),
                )
              else if (search.isNotEmpty)
                ...filtered.map(
                  (profile) => Padding(
                    padding: const EdgeInsets.only(bottom: 9),
                    child: _profileTile(controller, profile),
                  ),
                )
              else
                ..._buildGroupedList(controller, groups),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildGroupedList(
    AppController controller,
    List<_ProfileGroup> groups,
  ) {
    final children = <Widget>[];
    for (final group in groups) {
      final key = group.url ?? 'manual';
      final collapsed = controller.isGroupCollapsed(key);
      children.add(
        Padding(
          padding: const EdgeInsets.only(top: 4, bottom: 8),
          child: _GroupHeader(
            group: group,
            controller: controller,
            collapsed: collapsed,
            onToggle: () => controller.toggleGroupCollapsed(key),
            onRefresh: group.url == null
                ? null
                : () => _refreshSubscription(controller, group.info!),
            onDelete: group.url == null
                ? null
                : () => _deleteSubscription(controller, group.info!),
          ),
        ),
      );
      if (!collapsed) {
        for (final profile in group.profiles) {
          children.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: _profileTile(controller, profile),
            ),
          );
        }
      }
      children.add(const SizedBox(height: 6));
    }
    return children;
  }

  Widget _profileTile(AppController controller, ProxyProfile profile) {
    return _ProfileTile(
      profile: profile,
      active: profile.id == controller.activeId,
      ping: controller.pingFor(profile),
      pinging: _pinging.contains(profile.id),
      onSelect: () => _select(controller, profile),
      onPing: () => _ping(controller, profile),
      onRename: () => _rename(controller, profile),
      onDelete: () => _delete(controller, profile),
    );
  }

  bool _matches(ProxyProfile profile, String query) {
    return profile.name.toLowerCase().contains(query) ||
        profile.host.toLowerCase().contains(query) ||
        profile.type.label.toLowerCase().contains(query);
  }

  Future<void> _refreshSubscription(
    AppController controller,
    SubscriptionInfo info,
  ) async {
    try {
      final count = await controller.refreshSubscription(info.url);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            count == 0
                ? 'Подписка обновлена, новых профилей нет'
                : 'Обновлено профилей: $count',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка обновления: $e')));
    }
  }

  Future<void> _deleteSubscription(
    AppController controller,
    SubscriptionInfo info,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удалить подписку?'),
        content: Text(
          '«${_subscriptionTitle(info)}» и все её профили будут удалены '
          'с этого устройства.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.rose),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.deleteSubscription(info.url);
    }
  }

  Future<void> _select(AppController controller, ProxyProfile profile) async {
    await controller.selectProfile(profile.id);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Выбран «${profile.name}»'),
        duration: const Duration(milliseconds: 1300),
      ),
    );
  }

  Future<void> _ping(AppController controller, ProxyProfile profile) async {
    setState(() => _pinging.add(profile.id));
    final result = await controller.pingProfile(profile);
    if (!mounted) return;
    setState(() => _pinging.remove(profile.id));
    if (result < 0) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Сервер не ответил по TCP')));
    }
  }

  Future<void> _rename(AppController controller, ProxyProfile profile) async {
    final textController = TextEditingController(text: profile.name);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Название профиля'),
        content: TextField(
          controller: textController,
          autofocus: true,
          decoration: const InputDecoration(hintText: 'Например, «Германия»'),
          textInputAction: TextInputAction.done,
          onSubmitted: (value) => Navigator.of(dialogContext).pop(value),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(textController.text),
            child: const Text('Сохранить'),
          ),
        ],
      ),
    );
    textController.dispose();
    if (result != null && result.trim().isNotEmpty) {
      await controller.renameProfile(profile.id, result);
    }
  }

  Future<void> _delete(AppController controller, ProxyProfile profile) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Удалить профиль?'),
        content: Text(
          '«${profile.name}» будет удалён с этого устройства. '
          'Ссылку можно импортировать снова.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: TextButton.styleFrom(foregroundColor: AppColors.rose),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.deleteProfile(profile.id);
    }
  }
}

class _GroupHeader extends StatelessWidget {
  const _GroupHeader({
    required this.group,
    required this.controller,
    required this.collapsed,
    required this.onToggle,
    this.onRefresh,
    this.onDelete,
  });

  final _ProfileGroup group;
  final AppController controller;
  final bool collapsed;
  final VoidCallback onToggle;
  final Future<void> Function()? onRefresh;
  final Future<void> Function()? onDelete;

  @override
  Widget build(BuildContext context) {
    final info = group.info;
    final hasQuota = info != null && info.total > 0;
    final progress = hasQuota ? (info.used / info.total).clamp(0.0, 1.0) : 0.0;

    return GlassCard(
      padding: const EdgeInsets.fromLTRB(15, 12, 10, 12),
      onTap: onToggle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: AppColors.indigo.withValues(alpha: 0.12),
                  border: Border.all(
                    color: AppColors.indigo.withValues(alpha: 0.25),
                  ),
                ),
                child: Icon(
                  info == null ? Icons.tune_rounded : Icons.rss_feed_rounded,
                  size: 17,
                  color: AppColors.indigo,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      group.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      info == null
                          ? '${group.profiles.length} профилей'
                          : '${group.profiles.length} профилей · '
                                '${_host(group.url!)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: AppColors.faint,
                        fontSize: 10.5,
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                collapsed
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.keyboard_arrow_up_rounded,
                color: AppColors.faint,
                size: 20,
              ),
              if (onRefresh != null)
                IconButton(
                  onPressed: controller.subscriptionLoading
                      ? null
                      : () => onRefresh!(),
                  tooltip: 'Обновить подписку',
                  icon: controller.subscriptionLoading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(
                          Icons.refresh_rounded,
                          size: 19,
                          color: AppColors.cyanSoft,
                        ),
                ),
              if (onDelete != null)
                PopupMenuButton<String>(
                  padding: EdgeInsets.zero,
                  icon: const Icon(
                    Icons.more_vert_rounded,
                    size: 18,
                    color: AppColors.faint,
                  ),
                  onSelected: (value) {
                    if (value == 'delete') onDelete!();
                  },
                  itemBuilder: (context) => const [
                    PopupMenuItem(
                      value: 'delete',
                      child: Text('Удалить подписку'),
                    ),
                  ],
                ),
            ],
          ),
          if (hasQuota) ...[
            const SizedBox(height: 9),
            Row(
              children: [
                Text(
                  '${Formatters.bytes(info.used)} / ${Formatters.bytes(info.total)}',
                  style: const TextStyle(
                    color: AppColors.muted,
                    fontSize: 10.5,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
                const Spacer(),
                Text(
                  '${(progress * 100).toStringAsFixed(0)}%',
                  style: const TextStyle(
                    color: AppColors.cyanSoft,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                backgroundColor: Colors.white.withValues(alpha: 0.07),
                valueColor: const AlwaysStoppedAnimation(AppColors.cyan),
              ),
            ),
          ],
          if (info?.expireAt != null) ...[
            const SizedBox(height: 7),
            Text(
              'До ${Formatters.date(info!.expireAt)}',
              style: const TextStyle(color: AppColors.faint, fontSize: 10),
            ),
          ],
        ],
      ),
    );
  }

  static String _host(String url) {
    final host = Uri.tryParse(url)?.host ?? '';
    return host.isEmpty ? 'подписка' : host;
  }
}

class _ProfileTile extends StatelessWidget {
  const _ProfileTile({
    required this.profile,
    required this.active,
    required this.ping,
    required this.pinging,
    required this.onSelect,
    required this.onPing,
    required this.onRename,
    required this.onDelete,
  });

  final ProxyProfile profile;
  final bool active;
  final int? ping;
  final bool pinging;
  final VoidCallback onSelect;
  final VoidCallback onPing;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      selected: active,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onSelect,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: Colors.white.withValues(alpha: 0.045),
              border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
            ),
            child: Icon(
              active ? Icons.radio_button_checked_rounded : Icons.dns_rounded,
              size: 18,
              color: active ? AppColors.cyan : AppColors.muted,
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
                    const SizedBox(width: 7),
                    ProtocolBadge(type: profile.type, compact: true),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  profile.displayAddress,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: AppColors.faint,
                    fontSize: 11,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          InkWell(
            onTap: pinging ? null : onPing,
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 6),
              child: pinging
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 1.8),
                    )
                  : Text(
                      Formatters.ping(ping),
                      style: TextStyle(
                        color: ping == null
                            ? AppColors.faint
                            : ping! < 0
                            ? AppColors.rose
                            : AppColors.teal,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
            ),
          ),
          PopupMenuButton<String>(
            padding: EdgeInsets.zero,
            icon: const Icon(
              Icons.more_vert_rounded,
              size: 18,
              color: AppColors.faint,
            ),
            onSelected: (value) {
              if (value == 'rename') onRename();
              if (value == 'delete') onDelete();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'rename', child: Text('Переименовать')),
              PopupMenuItem(value: 'delete', child: Text('Удалить')),
            ],
          ),
        ],
      ),
    );
  }
}
