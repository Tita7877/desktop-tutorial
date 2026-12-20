import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/connection_state.dart';
import '../theme/app_theme.dart';
import '../widgets/app_scope.dart';
import '../widgets/aurora_background.dart';
import '../widgets/common.dart';

class LogsScreen extends StatelessWidget {
  const LogsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = AppScope.of(context);
    final logs = [...controller.logs]..sort((a, b) => b.time.compareTo(a.time));

    return Scaffold(
      backgroundColor: AppColors.bg,
      body: AuroraBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 16, 4),
                child: Row(
                  children: [
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.arrow_back_rounded),
                    ),
                    const SizedBox(width: 2),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Логи ядра',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${logs.length} записей · не отправляются в сеть',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    RoundIconButton(
                      icon: Icons.copy_all_rounded,
                      onTap: logs.isEmpty
                          ? () {}
                          : () async {
                              final text = logs.reversed
                                  .map(
                                    (log) =>
                                        '${_time(log.time)}  ${log.message}',
                                  )
                                  .join('\n');
                              await Clipboard.setData(
                                ClipboardData(text: text),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Логи скопированы'),
                                ),
                              );
                            },
                      tooltip: 'Скопировать',
                    ),
                    const SizedBox(width: 8),
                    RoundIconButton(
                      icon: Icons.delete_sweep_rounded,
                      onTap: () => controller.clearLogs(),
                      tooltip: 'Очистить',
                    ),
                  ],
                ),
              ),
              Expanded(
                child: logs.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.receipt_long_rounded,
                              size: 38,
                              color: AppColors.faint,
                            ),
                            SizedBox(height: 12),
                            Text(
                              'Пока тихо',
                              style: TextStyle(
                                color: AppColors.muted,
                                fontSize: 14,
                              ),
                            ),
                            SizedBox(height: 5),
                            Text(
                              'Здесь появятся сообщения Xray-core',
                              style: TextStyle(
                                color: AppColors.faint,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 24),
                        itemCount: logs.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 6),
                        itemBuilder: (context, index) {
                          final log = logs[index];
                          final error = _isError(log);
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 9,
                            ),
                            decoration: BoxDecoration(
                              color: error
                                  ? AppColors.rose.withValues(alpha: 0.06)
                                  : Colors.white.withValues(alpha: 0.035),
                              borderRadius: BorderRadius.circular(11),
                              border: Border.all(
                                color: error
                                    ? AppColors.rose.withValues(alpha: 0.18)
                                    : Colors.white.withValues(alpha: 0.05),
                              ),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _time(log.time),
                                  style: const TextStyle(
                                    color: AppColors.faint,
                                    fontSize: 10,
                                    fontFeatures: [
                                      FontFeature.tabularFigures(),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: SelectableText(
                                    log.message,
                                    style: TextStyle(
                                      color: error
                                          ? const Color(0xFFFFB9C6)
                                          : AppColors.muted,
                                      fontSize: 11,
                                      height: 1.4,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(
                  'Логи хранятся только в памяти приложения и исчезают '
                  'при его закрытии.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.faint, fontSize: 9.5),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _time(DateTime time) {
    final t = time.toLocal();
    String two(int value) => value.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  static bool _isError(CoreLog log) {
    final text = log.message.toLowerCase();
    return text.contains('error') ||
        text.contains('fail') ||
        text.contains('ошибка') ||
        text.contains('failed');
  }
}
