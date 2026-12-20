import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/connection_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_scope.dart';
import '../widgets/common.dart';
import '../widgets/glass_card.dart';

class ImportScreen extends StatefulWidget {
  const ImportScreen({
    super.key,
    required this.onImported,
    this.showHeader = true,
  });

  final VoidCallback onImported;
  final bool showHeader;

  @override
  State<ImportScreen> createState() => _ImportScreenState();
}

class _ImportScreenState extends State<ImportScreen> {
  final TextEditingController _linksController = TextEditingController();
  final TextEditingController _subscriptionController = TextEditingController();

  bool _importing = false;
  bool _loadingSubscription = false;
  ImportResult? _result;
  bool _subscriptionSuccess = false;
  List<String> _subscriptionErrors = const [];
  int _subscriptionAdded = 0;
  bool _prefilledSubscription = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_prefilledSubscription) {
      final url = AppScope.of(context).subscription?.url;
      if (url != null && url.isNotEmpty) {
        _subscriptionController.text = url;
      }
      _prefilledSubscription = true;
    }
  }

  @override
  void dispose() {
    _linksController.dispose();
    _subscriptionController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        20,
        widget.showHeader ? 10 : 4,
        20,
        widget.showHeader ? 120 : 24,
      ),
      children: [
        if (widget.showHeader) ...[
          const ScreenHeader(
            title: 'Импорт',
            subtitle: 'Ссылки, несколько конфигов или подписка',
          ),
          const SizedBox(height: 18),
        ],
        GlassCard(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _CardTitle(
                icon: Icons.link_rounded,
                title: 'Ссылка на конфиг',
                subtitle: 'VLESS · VMess · Trojan · Shadowsocks · SOCKS5',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _linksController,
                minLines: 4,
                maxLines: 8,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 12,
                  height: 1.45,
                ),
                decoration: const InputDecoration(
                  hintText:
                      'vless://uuid@server:443?security=reality&...\n\n'
                      'Можно вставить несколько ссылок — по одной на строку.',
                ),
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _importing ? null : _pasteFromClipboard,
                  icon: const Icon(Icons.content_paste_rounded, size: 16),
                  label: const Text('Вставить из буфера'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.cyanSoft,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              GradientButton(
                label: 'Импортировать',
                icon: Icons.download_rounded,
                loading: _importing,
                onPressed: _importing ? null : _importLinks,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        GlassCard(
          padding: const EdgeInsets.fromLTRB(16, 15, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const _CardTitle(
                icon: Icons.rss_feed_rounded,
                title: 'Подписка',
                subtitle: 'Ссылка http(s) на список конфигов',
              ),
              const SizedBox(height: 14),
              TextField(
                controller: _subscriptionController,
                keyboardType: TextInputType.url,
                style: const TextStyle(fontSize: 13),
                decoration: const InputDecoration(
                  hintText: 'https://panel.example.com/sub/...',
                  prefixIcon: Icon(
                    Icons.public_rounded,
                    size: 18,
                    color: AppColors.faint,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              GradientButton(
                label: 'Загрузить подписку',
                icon: Icons.cloud_download_rounded,
                loading: _loadingSubscription,
                onPressed: _loadingSubscription ? null : _loadSubscription,
              ),
              if (_subscriptionSuccess || _subscriptionErrors.isNotEmpty) ...[
                const SizedBox(height: 12),
                _InlineResult(
                  success: _subscriptionSuccess,
                  added: _subscriptionAdded,
                  errors: _subscriptionErrors,
                ),
              ],
              const SizedBox(height: 8),
              const Text(
                'Поддерживаются v2rayTun / Happ / v2rayN: base64-список, '
                'обычный список ссылок и JSON-массив конфигов. Данные '
                'подписки хранятся только на устройстве.',
                style: TextStyle(
                  color: AppColors.faint,
                  fontSize: 10.5,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
        if (_result != null) ...[
          const SizedBox(height: 14),
          _ImportResultCard(result: _result!, onOpen: widget.onImported),
        ],
        const SizedBox(height: 20),
        const _SupportedProtocols(),
      ],
    );
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    if (text.isEmpty) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('Буфер обмена пуст')));
      return;
    }
    _linksController.text = text;
    _linksController.selection = TextSelection.collapsed(
      offset: _linksController.text.length,
    );
  }

  Future<void> _importLinks() async {
    final text = _linksController.text.trim();
    if (text.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Вставьте ссылку на конфиг')),
      );
      return;
    }
    setState(() {
      _importing = true;
      _result = null;
      _subscriptionSuccess = false;
      _subscriptionErrors = const [];
    });
    final controller = AppScope.of(context);
    try {
      final result = await controller.importLinks(text);
      if (!mounted) return;
      setState(() => _result = result);
      if (result.profiles.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              result.errors.isEmpty
                  ? 'Не удалось добавить профили'
                  : result.errors.first,
            ),
          ),
        );
      } else {
        _linksController.clear();
        final duplicateNote = result.duplicates > 0
            ? ' · дубликатов: ${result.duplicates}'
            : '';
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Добавлено: ${result.profiles.length}$duplicateNote'),
          ),
        );
        if (result.errors.isEmpty) {
          await Future<void>.delayed(const Duration(milliseconds: 450));
          if (mounted) widget.onImported();
        }
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка импорта: $e')));
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  Future<void> _loadSubscription() async {
    final url = _subscriptionController.text.trim();
    if (url.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Вставьте ссылку на подписку')),
      );
      return;
    }
    setState(() {
      _loadingSubscription = true;
      _subscriptionSuccess = false;
      _subscriptionErrors = const [];
      _subscriptionAdded = 0;
    });
    final controller = AppScope.of(context);
    try {
      final result = await controller.importSubscription(url);
      if (!mounted) return;
      setState(() {
        _subscriptionAdded = result.profiles.length;
        _subscriptionErrors = result.errors;
        _subscriptionSuccess = result.profiles.isNotEmpty;
      });
      if (result.profiles.isNotEmpty && result.errors.isEmpty) {
        await Future<void>.delayed(const Duration(milliseconds: 450));
        if (mounted) widget.onImported();
      } else if (result.profiles.isEmpty && result.errors.isNotEmpty) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(result.errors.first)));
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _subscriptionSuccess = false;
        _subscriptionErrors = ['$e'];
      });
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Ошибка подписки: $e')));
    } finally {
      if (mounted) setState(() => _loadingSubscription = false);
    }
  }
}

class _CardTitle extends StatelessWidget {
  const _CardTitle({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: AppColors.cyan.withValues(alpha: 0.10),
            border: Border.all(color: AppColors.cyan.withValues(alpha: 0.20)),
          ),
          child: Icon(icon, size: 17, color: AppColors.cyanSoft),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: const TextStyle(color: AppColors.faint, fontSize: 10.5),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _InlineResult extends StatelessWidget {
  const _InlineResult({
    required this.success,
    required this.added,
    required this.errors,
  });

  final bool success;
  final int added;
  final List<String> errors;

  @override
  Widget build(BuildContext context) {
    final color = success ? AppColors.teal : AppColors.rose;
    return Container(
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.20)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            success
                ? Icons.check_circle_outline_rounded
                : Icons.error_outline_rounded,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              success
                  ? 'Добавлено профилей: $added${errors.isEmpty ? '' : ' · ошибок: ${errors.length}'}'
                  : (errors.isEmpty ? 'Ничего не добавлено' : errors.first),
              style: TextStyle(
                color: color.withValues(alpha: 0.95),
                fontSize: 11,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ImportResultCard extends StatelessWidget {
  const _ImportResultCard({required this.result, required this.onOpen});

  final ImportResult result;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final success = result.profiles.isNotEmpty;
    final color = success ? AppColors.teal : AppColors.rose;
    return GlassCard(
      borderColor: color.withValues(alpha: 0.30),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                success
                    ? Icons.check_circle_rounded
                    : Icons.error_outline_rounded,
                color: color,
                size: 20,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  success
                      ? 'Готово: ${result.profiles.length} новых профилей'
                      : 'Не удалось добавить профили',
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (result.duplicates > 0)
                Text(
                  'дубли: ${result.duplicates}',
                  style: const TextStyle(color: AppColors.faint, fontSize: 10),
                ),
            ],
          ),
          if (result.errors.isNotEmpty) ...[
            const SizedBox(height: 10),
            ...result.errors
                .take(4)
                .map(
                  (error) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.only(top: 4),
                          child: Icon(
                            Icons.circle,
                            size: 4,
                            color: AppColors.rose,
                          ),
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            error,
                            style: const TextStyle(
                              color: Color(0xFFFFB9C6),
                              fontSize: 10.5,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            if (result.errors.length > 4)
              Text(
                'и ещё ${result.errors.length - 4}…',
                style: const TextStyle(color: AppColors.faint, fontSize: 10),
              ),
          ],
          if (success) ...[
            const SizedBox(height: 12),
            GradientButton(
              label: 'Открыть конфиги',
              icon: Icons.arrow_forward_rounded,
              onPressed: onOpen,
            ),
          ],
        ],
      ),
    );
  }
}

class _SupportedProtocols extends StatelessWidget {
  const _SupportedProtocols();

  @override
  Widget build(BuildContext context) {
    return GlassCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 17,
                color: AppColors.indigo,
              ),
              SizedBox(width: 8),
              Text(
                'Что поддерживается',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 7,
            runSpacing: 7,
            children: const [
              FeatureChip(icon: Icons.bolt_rounded, label: 'VLESS + Reality'),
              FeatureChip(icon: Icons.cloud_rounded, label: 'VMess'),
              FeatureChip(icon: Icons.security_rounded, label: 'Trojan'),
              FeatureChip(icon: Icons.lock_rounded, label: 'Shadowsocks'),
              FeatureChip(icon: Icons.lan_rounded, label: 'SOCKS5'),
              FeatureChip(
                icon: Icons.swap_horiz_rounded,
                label: 'WS / gRPC / XHTTP',
              ),
              FeatureChip(icon: Icons.data_object_rounded, label: 'Happ JSON'),
            ],
          ),
          const SizedBox(height: 12),
          const Text(
            'Hysteria2, TUIC и WireGuard не входят в Xray-core и будут '
            'отклонены при импорте. Для них нужен sing-box-клиент.',
            style: TextStyle(
              color: AppColors.faint,
              fontSize: 10.5,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
