import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/models/connection_state.dart';
import '../theme/app_theme.dart';

/// The main connect button: a penguin that breathes when idle, waddles while
/// connecting and dances when the tunnel is up.
class DancingPenguinButton extends StatefulWidget {
  const DancingPenguinButton({
    super.key,
    required this.phase,
    required this.onTap,
    this.size = 280,
  });

  final ConnectionPhase phase;
  final VoidCallback onTap;
  final double size;

  @override
  State<DancingPenguinButton> createState() => _DancingPenguinButtonState();
}

class _DancingPenguinButtonState extends State<DancingPenguinButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat();

  bool _pressed = false;
  bool _focused = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = switch (widget.phase) {
      ConnectionPhase.connected => 'Отключить VPN',
      ConnectionPhase.connecting => 'Идёт подключение',
      ConnectionPhase.disconnecting => 'Идёт отключение',
      _ => 'Подключить VPN',
    };

    return Semantics(
      button: true,
      label: label,
      child: FocusableActionDetector(
        autofocus: true,
        onShowFocusHighlight: (value) => setState(() => _focused = value),
        shortcuts: const <ShortcutActivator, Intent>{
          SingleActivator(LogicalKeyboardKey.select): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: <Type, Action<Intent>>{
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapDown: (_) => setState(() => _pressed = true),
          onTapUp: (_) => setState(() => _pressed = false),
          onTapCancel: () => setState(() => _pressed = false),
          onTap: widget.onTap,
          child: AnimatedScale(
            scale: _pressed ? 0.965 : 1,
            duration: const Duration(milliseconds: 130),
            curve: Curves.easeOut,
            child: SizedBox(
              width: widget.size,
              height: widget.size,
              child: Stack(
                children: [
                  RepaintBoundary(
                    child: AnimatedBuilder(
                      animation: _controller,
                      builder: (context, _) => CustomPaint(
                        size: Size.square(widget.size),
                        painter: _PenguinPainter(
                          t: _controller.value,
                          phase: widget.phase,
                          pressed: _pressed,
                        ),
                      ),
                    ),
                  ),
                  if (_focused)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.cyanSoft,
                              width: 2.5,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PenguinPainter extends CustomPainter {
  _PenguinPainter({
    required this.t,
    required this.phase,
    required this.pressed,
  });

  final double t;
  final ConnectionPhase phase;
  final bool pressed;

  static const _penguinH = 102.0;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2;
    final a = t * math.pi * 2;
    final active = phase == ConnectionPhase.connected;
    final connecting = phase == ConnectionPhase.connecting;
    final disconnecting = phase == ConnectionPhase.disconnecting;
    final error = phase == ConnectionPhase.error;

    final accent = error
        ? AppColors.rose
        : active
        ? AppColors.teal
        : AppColors.cyan;

    // Outer glow.
    final glow = Paint()
      ..color = accent.withValues(alpha: active ? 0.16 : 0.10)
      ..maskFilter = ui.MaskFilter.blur(
        ui.BlurStyle.normal,
        size.width * 0.045,
      );
    canvas.drawCircle(center, radius * 0.76, glow);

    // Dashed outer ring.
    final dashPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = Colors.white.withValues(alpha: 0.10);
    final dashCount = 56;
    final rotation = active ? a * 0.12 : (connecting ? a * 0.35 : 0);
    for (var i = 0; i < dashCount; i++) {
      final angle = rotation + (i / dashCount) * math.pi * 2;
      final start =
          center + Offset(math.cos(angle), math.sin(angle)) * (radius * 0.94);
      final end =
          center +
          Offset(math.cos(angle + 0.045), math.sin(angle + 0.045)) *
              (radius * 0.94);
      canvas.drawLine(start, end, dashPaint);
    }

    // Ring.
    final ringRect = Rect.fromCircle(center: center, radius: radius * 0.90);
    final ringPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = active || connecting ? 2.6 : 1.8
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: error
            ? [AppColors.rose, AppColors.amber, AppColors.rose]
            : [
                AppColors.cyan,
                AppColors.teal,
                AppColors.indigo,
                AppColors.cyan,
              ],
        stops: const [0.0, 0.35, 0.72, 1.0],
      ).createShader(ringRect);
    canvas.drawArc(ringRect, -math.pi / 2, math.pi * 2, false, ringPaint);

    if (connecting || disconnecting) {
      final arcPaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4.2
        ..strokeCap = StrokeCap.round
        ..shader = const SweepGradient(
          colors: [
            Color(0x0022D3EE),
            AppColors.cyanSoft,
            AppColors.teal,
            Color(0x0022D3EE),
          ],
        ).createShader(ringRect);
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(a * 1.7);
      canvas.translate(-center.dx, -center.dy);
      canvas.drawArc(ringRect, -math.pi / 2, math.pi * 0.75, false, arcPaint);
      canvas.restore();
    }

    // Orbiting satellite when connected.
    if (active) {
      final angle = a * 0.9 - math.pi / 2;
      final point =
          center + Offset(math.cos(angle), math.sin(angle)) * (radius * 0.90);
      final dot = Paint()
        ..color = AppColors.cyanSoft
        ..maskFilter = ui.MaskFilter.blur(ui.BlurStyle.solid, 4);
      canvas.drawCircle(point, 4.2, dot);
      canvas.drawCircle(point, 2.0, Paint()..color = Colors.white);
    }

    // Inner disc.
    final discRect = Rect.fromCircle(center: center, radius: radius * 0.78);
    final disc = Paint()
      ..shader = const RadialGradient(
        colors: [Color(0xFF152B45), Color(0xFF091323), Color(0xFF060D19)],
        stops: [0.0, 0.62, 1.0],
        center: Alignment(0.0, -0.25),
        radius: 0.95,
      ).createShader(discRect);
    canvas.drawCircle(center, radius * 0.78, disc);

    final discRing = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2
      ..color = Colors.white.withValues(alpha: 0.08);
    canvas.drawCircle(center, radius * 0.78, discRing);

    // State-driven motion.
    double bounce;
    double sway;
    double wing;
    double step;
    double blink;

    switch (phase) {
      case ConnectionPhase.disconnected:
        bounce = math.sin(a) * 1.6;
        sway = math.sin(a * 0.55) * 0.018;
        wing = math.sin(a * 0.7) * 0.045;
        step = 0;
        blink = _blink(t * 1.4);
        break;
      case ConnectionPhase.connecting:
        bounce = math.sin(a * 2) * 2.6;
        sway = math.sin(a * 3) * 0.045;
        wing = math.sin(a * 8) * 0.50;
        step = math.sin(a * 8) * 2.6;
        blink = 1;
        break;
      case ConnectionPhase.disconnecting:
        bounce = math.sin(a * 1.5) * 1.5;
        sway = math.sin(a * 2) * 0.03;
        wing = math.sin(a * 4) * 0.16;
        step = 0;
        blink = 1;
        break;
      case ConnectionPhase.connected:
        bounce = -math.sin(a * 2).abs() * 5.4;
        sway = math.sin(a * 2) * 0.085;
        wing = 0.16 + math.sin(a * 4) * 0.34;
        step = math.sin(a * 4) * 3.2;
        blink = _blink(t * 2.1);
        break;
      case ConnectionPhase.error:
        bounce = 0;
        sway = 0.10;
        wing = 0;
        step = 0;
        blink = 1;
        break;
    }

    final scale = (size.width / 300) * 1.02 * (pressed ? 0.96 : 1.0);
    canvas.save();
    canvas.translate(center.dx, center.dy + bounce + 4);
    canvas.rotate(sway);
    canvas.scale(scale);

    _drawFeet(canvas, step, active);
    _drawWings(canvas, wing, active);
    _drawBody(canvas, active);
    _drawFace(canvas, blink, active);
    _drawScarf(canvas, active);
    canvas.restore();

    // Small sparkles around the disc.
    final sparklePaint = Paint();
    for (var i = 0; i < 6; i++) {
      final angle = a * 0.4 + i * math.pi / 3;
      final dist = radius * (0.84 + 0.015 * math.sin(a * 2 + i));
      final p = center + Offset(math.cos(angle), math.sin(angle)) * dist;
      sparklePaint.color = Colors.white.withValues(
        alpha: 0.10 + 0.10 * math.sin(a * 2 + i).abs(),
      );
      canvas.drawCircle(p, i.isEven ? 1.4 : 0.9, sparklePaint);
    }
  }

  double _blink(double value) {
    final phase = value % 1.0;
    if (phase > 0.955 && phase < 0.985) return 0.08;
    return 1.0;
  }

  void _drawFeet(Canvas canvas, double step, bool active) {
    final paint = Paint()..color = AppColors.amber;

    final left = Rect.fromCenter(
      center: Offset(-13 + step * 0.4, 48 + step * 0.15),
      width: 22,
      height: 9,
    );
    final right = Rect.fromCenter(
      center: Offset(13 - step * 0.4, 48 - step * 0.15),
      width: 22,
      height: 9,
    );
    canvas.drawOval(left, paint);
    canvas.drawOval(right, paint);
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(left.center.dx - 4, left.center.dy - 1.2),
        width: 7,
        height: 2,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.30),
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(right.center.dx - 4, right.center.dy - 1.2),
        width: 7,
        height: 2,
      ),
      Paint()..color = Colors.white.withValues(alpha: 0.30),
    );
    if (!active) {
      canvas.drawLine(
        Offset(-20, 51),
        Offset(20, 51),
        Paint()
          ..color = const Color(0xFFD98232).withValues(alpha: 0.25)
          ..strokeWidth = 1,
      );
    }
  }

  void _drawWings(Canvas canvas, double wing, bool active) {
    for (final side in [-1.0, 1.0]) {
      canvas.save();
      canvas.translate(side * 25, -6);
      canvas.rotate(side * wing);
      final path = Path()
        ..moveTo(0, 0)
        ..quadraticBezierTo(side * 15, 6, side * 17, 24)
        ..quadraticBezierTo(side * 14, 38, side * 6, 40)
        ..quadraticBezierTo(side * 1, 25, 0, 12)
        ..close();
      canvas.drawPath(
        path,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF182A44), Color(0xFF0D1929)],
          ).createShader(Rect.fromLTWH(-20, 0, 40, 44)),
      );
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.1
          ..color = Colors.white.withValues(alpha: 0.07),
      );
      canvas.restore();
    }
  }

  void _drawBody(Canvas canvas, bool active) {
    final bodyRect = Rect.fromCenter(
      center: const Offset(0, 0),
      width: 70,
      height: _penguinH,
    );
    final body = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF1B2C48), Color(0xFF0B1626)],
      ).createShader(bodyRect);
    canvas.drawOval(bodyRect, body);

    // Belly / face mask.
    final belly = Paint()
      ..shader =
          const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFF4FCFF), Color(0xFFDDF2FC)],
          ).createShader(
            Rect.fromCenter(center: const Offset(0, 0), width: 48, height: 92),
          );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 7), width: 48, height: 78),
      belly,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, -26), width: 48, height: 50),
      belly,
    );

    // Rim light.
    final rim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..color = (active ? AppColors.teal : AppColors.cyan).withValues(
        alpha: 0.22,
      );
    canvas.drawOval(bodyRect, rim);
  }

  void _drawFace(Canvas canvas, double blink, bool active) {
    // Eyes.
    for (final side in [-1.0, 1.0]) {
      final eye = Offset(side * 11.5, -29);
      canvas.save();
      canvas.translate(eye.dx, eye.dy);
      canvas.scale(1, blink);
      canvas.drawOval(
        Rect.fromCenter(center: Offset.zero, width: 14, height: 14),
        Paint()..color = Colors.white,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: const Offset(0.8, 0.6),
          width: 7.4,
          height: 7.4,
        ),
        Paint()..color = const Color(0xFF101B2C),
      );
      canvas.drawCircle(
        const Offset(-1.1, -1.4),
        1.8,
        Paint()..color = Colors.white,
      );
      canvas.restore();
    }

    // Cheeks.
    final cheek = Paint()
      ..color = const Color(0xFFFF9EAA).withValues(alpha: 0.45);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(-18.5, -18), width: 10, height: 6),
      cheek,
    );
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(18.5, -18), width: 10, height: 6),
      cheek,
    );

    // Beak.
    final beak = Path()
      ..moveTo(-9, -21)
      ..quadraticBezierTo(0, -24.5, 9, -21)
      ..quadraticBezierTo(6, -13.5, 0, -10.5)
      ..quadraticBezierTo(-6, -13.5, -9, -21)
      ..close();
    canvas.drawPath(
      beak,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFFFC06A), Color(0xFFF29A3D)],
        ).createShader(Rect.fromLTWH(-9, -24, 18, 14)),
    );
    canvas.drawLine(
      const Offset(-4.2, -15.8),
      const Offset(4.2, -15.8),
      Paint()
        ..color = const Color(0xFFD57A24).withValues(alpha: 0.8)
        ..strokeWidth = 0.9,
    );

    if (active) {
      // Smile-ish highlight under the beak.
      canvas.drawArc(
        Rect.fromCenter(center: const Offset(0, -6), width: 9, height: 4),
        0.2,
        math.pi - 0.4,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xFFB7D7E6),
      );
    }
  }

  void _drawScarf(Canvas canvas, bool active) {
    final scarfRect = Rect.fromCenter(
      center: const Offset(0, 20),
      width: 47,
      height: 8,
    );
    final scarf = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0xFF2DD4BF), Color(0xFF22D3EE)],
      ).createShader(scarfRect);
    canvas.drawRRect(
      RRect.fromRectAndRadius(scarfRect, const Radius.circular(4)),
      scarf,
    );

    final tail = Path()
      ..moveTo(15, 22)
      ..lineTo(24, 22)
      ..quadraticBezierTo(23, 31, 19, 34)
      ..quadraticBezierTo(17, 28, 15, 22)
      ..close();
    canvas.drawPath(tail, scarf);

    // Shield pendant.
    final shield = Path()
      ..moveTo(0, 27)
      ..lineTo(7, 30)
      ..lineTo(5.5, 37)
      ..lineTo(0, 40)
      ..lineTo(-5.5, 37)
      ..lineTo(-7, 30)
      ..close();
    canvas.drawPath(shield, Paint()..color = const Color(0xFF0A4A66));
    canvas.drawPath(
      shield,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = AppColors.cyanSoft.withValues(alpha: 0.85),
    );
    canvas.drawCircle(
      const Offset(0, 33.5),
      1.4,
      Paint()..color = AppColors.cyanSoft,
    );
  }

  @override
  bool shouldRepaint(covariant _PenguinPainter oldDelegate) =>
      oldDelegate.t != t ||
      oldDelegate.phase != phase ||
      oldDelegate.pressed != pressed;
}
