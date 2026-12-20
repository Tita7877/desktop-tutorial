import 'package:flutter/material.dart';

import '../../core/models/connection_state.dart';
import '../theme/app_theme.dart';

class StatusPill extends StatelessWidget {
  const StatusPill({super.key, required this.phase, this.trailing});

  final ConnectionPhase phase;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final color = switch (phase) {
      ConnectionPhase.connected => AppColors.teal,
      ConnectionPhase.connecting => AppColors.cyan,
      ConnectionPhase.disconnecting => AppColors.amber,
      ConnectionPhase.error => AppColors.rose,
      ConnectionPhase.disconnected => AppColors.muted,
    };
    final label = switch (phase) {
      ConnectionPhase.connected => 'ЗАЩИЩЕНО',
      ConnectionPhase.connecting => 'ПОДКЛЮЧЕНИЕ',
      ConnectionPhase.disconnecting => 'ОТКЛЮЧЕНИЕ',
      ConnectionPhase.error => 'ОШИБКА',
      ConnectionPhase.disconnected => 'НЕ ПОДКЛЮЧЕНО',
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.65),
                  blurRadius: 8,
                  spreadRadius: 1,
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              letterSpacing: 1.2,
            ),
          ),
          if (trailing != null) ...[
            Container(
              width: 1,
              height: 11,
              margin: const EdgeInsets.symmetric(horizontal: 9),
              color: Colors.white.withValues(alpha: 0.12),
            ),
            Text(
              trailing!,
              style: const TextStyle(
                color: AppColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w500,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
