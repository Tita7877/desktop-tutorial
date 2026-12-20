import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Slow-moving aurora + snow field. Purely decorative.
class AuroraBackground extends StatefulWidget {
  const AuroraBackground({super.key, this.child});

  final Widget? child;

  @override
  State<AuroraBackground> createState() => _AuroraBackgroundState();
}

class _AuroraBackgroundState extends State<AuroraBackground>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 26),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.bg,
      child: Stack(
        fit: StackFit.expand,
        children: [
          RepaintBoundary(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, _) =>
                  CustomPaint(painter: _AuroraPainter(_controller.value)),
            ),
          ),
          if (widget.child != null) widget.child!,
        ],
      ),
    );
  }
}

class _AuroraPainter extends CustomPainter {
  _AuroraPainter(this.t);

  final double t;

  static final List<Offset> _stars = _makeStars();

  static List<Offset> _makeStars() {
    final rnd = math.Random(7);
    return List.generate(48, (_) => Offset(rnd.nextDouble(), rnd.nextDouble()));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final angle = t * math.pi * 2;
    final rect = Offset.zero & size;

    final base = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: [Color(0xFF08182A), AppColors.bg, AppColors.bgDeep],
      ).createShader(rect);
    canvas.drawRect(rect, base);

    void blob(Offset center, double radius, Color color, double blur) {
      final paint = Paint()
        ..color = color
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.normal, blur);
      canvas.drawCircle(center, radius, paint);
    }

    final w = size.width;
    final h = size.height;

    blob(
      Offset(
        w * (0.18 + 0.10 * math.sin(angle)),
        h * (0.20 + 0.05 * math.cos(angle * 0.8)),
      ),
      w * 0.52,
      AppColors.cyan.withValues(alpha: 0.10),
      90,
    );
    blob(
      Offset(
        w * (0.88 + 0.07 * math.cos(angle * 0.7)),
        h * (0.32 + 0.06 * math.sin(angle * 0.9)),
      ),
      w * 0.46,
      AppColors.teal.withValues(alpha: 0.075),
      100,
    );
    blob(
      Offset(
        w * (0.55 + 0.12 * math.sin(angle * 0.6 + 1.4)),
        h * (0.82 + 0.04 * math.cos(angle * 0.5)),
      ),
      w * 0.55,
      AppColors.indigo.withValues(alpha: 0.075),
      110,
    );

    final starPaint = Paint();
    for (var i = 0; i < _stars.length; i++) {
      final star = _stars[i];
      final twinkle = 0.25 + 0.20 * math.sin(angle * 1.4 + i * 1.7).abs();
      starPaint.color = Colors.white.withValues(alpha: twinkle);
      final r = i % 7 == 0 ? 1.5 : 0.9;
      canvas.drawCircle(Offset(star.dx * w, star.dy * h * 0.75), r, starPaint);
    }

    // A faint horizon line.
    final horizon = Paint()
      ..shader = LinearGradient(
        colors: [
          Colors.transparent,
          AppColors.cyan.withValues(alpha: 0.05),
          Colors.transparent,
        ],
      ).createShader(Rect.fromLTWH(0, h * 0.78, w, h * 0.24));
    canvas.drawRect(Rect.fromLTWH(0, h * 0.78, w, h * 0.24), horizon);
  }

  @override
  bool shouldRepaint(covariant _AuroraPainter oldDelegate) =>
      oldDelegate.t != t;
}
