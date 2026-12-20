import 'dart:ui';

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

class GlassCard extends StatelessWidget {
  const GlassCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.margin = EdgeInsets.zero,
    this.radius = 22,
    this.onTap,
    this.selected = false,
    this.borderColor,
    this.gradientColors,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry margin;
  final double radius;
  final VoidCallback? onTap;
  final bool selected;
  final Color? borderColor;
  final List<Color>? gradientColors;

  @override
  Widget build(BuildContext context) {
    final border =
        borderColor ??
        (selected
            ? AppColors.cyan.withValues(alpha: 0.55)
            : Colors.white.withValues(alpha: 0.085));

    final content = Container(
      margin: margin,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors:
              gradientColors ??
              [
                Colors.white.withValues(alpha: 0.065),
                Colors.white.withValues(alpha: 0.022),
              ],
        ),
        border: Border.all(color: border),
        boxShadow: [
          if (selected)
            BoxShadow(
              color: AppColors.cyan.withValues(alpha: 0.10),
              blurRadius: 26,
              spreadRadius: 1,
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: Padding(padding: padding, child: child),
        ),
      ),
    );

    if (onTap == null) return content;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(radius),
        child: content,
      ),
    );
  }
}
