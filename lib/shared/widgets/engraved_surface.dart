import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';

/// A shallow fan of engraved curves. All geometry is decorative.
class EngravedSurface extends StatelessWidget {
  const EngravedSurface({super.key, required this.child, this.radius = 24});
  final Widget child;
  final double radius;
  @override
  Widget build(BuildContext context) {
    final off = MediaQuery.disableAnimationsOf(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(radius),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2700362D),
            offset: Offset(0, 10),
            blurRadius: 23,
            spreadRadius: -7,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: DecoratedBox(
          decoration: const BoxDecoration(gradient: AppColors.heroGradient),
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: off ? 1 : 0, end: 1),
            duration: off ? Duration.zero : const Duration(milliseconds: 1050),
            curve: Curves.easeOutQuart,
            child: child,
            builder: (_, t, body) =>
                CustomPaint(painter: _Filigree(off ? 1 : t), child: body),
          ),
        ),
      ),
    );
  }
}

class _Filigree extends CustomPainter {
  const _Filigree(this.phase);
  final double phase;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(.82, -.9),
          radius: 1.06,
          colors: [Color(0x4634D8A2), Color(0x001EA878)],
        ).createShader(rect),
    );
    final ink = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .8;
    for (var i = 0; i < 34; i++) {
      final v = i / 33;
      final sway = (1 - phase) * .26;
      final path = Path()
        ..moveTo(w * .13, h * (1.23 - v * .11))
        ..cubicTo(
          w * (.52 + v * .12),
          h * (.39 + v * .98),
          w * (.7 + v * .09),
          h * (1.45 - v * 1.34 + sway),
          w * 1.06,
          h * (-.07 + v * .84),
        );
      ink.shader = LinearGradient(
        colors: [
          const Color(0x006BEFC5),
          Color.lerp(const Color(0x6479F3C8), const Color(0x83F3D48F), v * v)!,
        ],
        stops: const [.24, 1],
      ).createShader(rect);
      canvas.drawPath(path, ink);
    }
    final fade = Paint()
      ..shader = const LinearGradient(
        colors: [Color(0x48002E28), Color(0x00002E28)],
      ).createShader(rect);
    canvas.drawRect(rect, fade);
  }

  @override
  bool shouldRepaint(_Filigree old) => old.phase != phase;
}

/// Original rising-bars mark shared by the dashboard and entry screen.
class FinMark extends StatelessWidget {
  const FinMark({super.key, this.size = 38});
  final double size;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: CustomPaint(painter: const _Mark()),
  );
}

class _Mark extends CustomPainter {
  const _Mark();
  @override
  void paint(Canvas c, Size s) {
    c.scale(s.width / 44);
    final ink = Paint()..color = const Color(0xFFFFDEA0);
    for (var i = 0; i < 3; i++) {
      c.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(6 + i * 10, 23 - i * 7, 12 + i * 10, 37 - i * 4),
          const Radius.circular(2),
        ),
        ink,
      );
    }
    c.drawPath(
      Path()
        ..moveTo(19, 38)
        ..quadraticBezierTo(24, 27, 40, 24)
        ..quadraticBezierTo(37, 37, 19, 38),
      ink..color = const Color(0xFFAEF1C8),
    );
  }

  @override
  bool shouldRepaint(_Mark old) => false;
}

/// Layered foothills behind authentication, kept out of the form's hit area.
class Horizon extends CustomPainter {
  const Horizon(this.t);
  final double t;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFFEBF6EE), Color(0xFFFCFAF4), Color(0xFFF9E9CA)],
        ).createShader(rect),
    );
    final sun = Offset(w * .83, h * (.34 - .04 * t));
    final r = math.min(w, h) * .083;
    canvas.drawCircle(
      sun,
      r * 3,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x7CFFE1A1), Color(0x00FFE7BC)],
        ).createShader(Rect.fromCircle(center: sun, radius: r * 3)),
    );
    canvas.drawCircle(sun, r, Paint()..color = const Color(0xFFF7D899));
    for (final (i, color) in const [
      0x3377A891,
      0x5869A28A,
      0x7C488778,
      0xB1297261,
      0xFF0E5548,
      0xFF073E35,
    ].indexed) {
      final y = h * (.31 + i * .122 + .04 * (1 - t));
      final ridge = Path()
        ..moveTo(0, y)
        ..cubicTo(
          w * .19,
          y - h * .11,
          w * .35,
          y + h * .34,
          w * .61,
          y + h * .12,
        )
        ..cubicTo(
          w * .8,
          y - h * .08,
          w * .89,
          y + h * (i.isEven ? .08 : -.16),
          w,
          y - h * .055,
        );
      if (i == 4) {
        canvas.drawPath(
          ridge,
          Paint()
            ..color = const Color(0xFFE3B96B)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
      }
      canvas.drawPath(
        ridge
          ..lineTo(w, h)
          ..lineTo(0, h)
          ..close(),
        Paint()..color = Color(color),
      );
    }
  }

  @override
  bool shouldRepaint(Horizon old) => old.t != t;
}
