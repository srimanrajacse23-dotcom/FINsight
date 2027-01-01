import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../finance/domain/profile.dart';

/// Only the illustration moves. Controls stay in a separate paint layer.
class LandscapeCard extends StatefulWidget {
  const LandscapeCard(this.profile, {required this.child, super.key});
  final ProfileType profile;
  final Widget child;
  @override
  State<LandscapeCard> createState() => _LandscapeCardState();
}

class _LandscapeCardState extends State<LandscapeCard> {
  Offset focus = Offset.zero;
  @override
  Widget build(BuildContext context) {
    final off = MediaQuery.disableAnimationsOf(context);
    const corners = BorderRadius.all(Radius.circular(26));
    void track(Offset position) {
      final size = context.size;
      if (off || size == null || size.isEmpty) return;
      final next = Offset(
        (position.dx / size.width * 2 - 1).clamp(-1, 1).toDouble(),
        (position.dy / size.height * 2 - 1).clamp(-1, 1).toDouble(),
      );
      if ((next - focus).distance > .045) setState(() => focus = next);
    }

    void reset() {
      if (focus != Offset.zero) setState(() => focus = Offset.zero);
    }

    return MouseRegion(
      onHover: (e) => track(e.localPosition),
      onExit: (_) => reset(),
      child: Listener(
        onPointerDown: (e) => track(e.localPosition),
        onPointerMove: (e) => track(e.localPosition),
        onPointerUp: (_) => reset(),
        onPointerCancel: (_) => reset(),
        child: DecoratedBox(
          decoration: const BoxDecoration(
            borderRadius: corners,
            boxShadow: [
              BoxShadow(
                color: Color(0x34002520),
                blurRadius: 24,
                spreadRadius: -8,
                offset: Offset(0, 14),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: corners,
            child: Stack(
              children: [
                Positioned.fill(
                  child: RepaintBoundary(
                    child: TweenAnimationBuilder<Offset>(
                      tween: Tween(
                        begin: Offset.zero,
                        end: off ? Offset.zero : focus,
                      ),
                      duration: off
                          ? Duration.zero
                          : Duration(
                              milliseconds: focus == Offset.zero ? 560 : 190,
                            ),
                      curve: Curves.easeOutCubic,
                      builder: (_, tilt, _) => TweenAnimationBuilder<double>(
                        tween: Tween(begin: off ? 1 : 0, end: 1),
                        duration: off
                            ? Duration.zero
                            : const Duration(milliseconds: 1250),
                        curve: Curves.easeOutQuart,
                        builder: (_, t, _) => CustomPaint(
                          painter: _Landscape(
                            widget.profile,
                            off ? 1 : t,
                            off ? Offset.zero : tilt,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                widget.child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Landscape extends CustomPainter {
  const _Landscape(this.profile, this.t, this.tilt);
  final ProfileType profile;
  final double t;
  final Offset tilt;

  @override
  void paint(Canvas c, Size size) {
    final w = size.width, h = size.height;
    final rect = Offset.zero & size;
    final city = profile == ProfileType.business;
    final night = profile == ProfileType.freelancer;
    final orchard = profile == ProfileType.merchant;
    final (base, sky, light) = switch (profile) {
      ProfileType.personal => (0xff032f2c, 0xff11785e, 0xff90dfbb),
      ProfileType.business => (0xff07263a, 0xff105269, 0xff67c8ce),
      ProfileType.freelancer => (0xff241f45, 0xff4c487f, 0xffb1a1e8),
      ProfileType.merchant => (0xff153a30, 0xff4a6c45, 0xffedc473),
    };
    final paint = Paint();
    c.drawRect(
      rect,
      paint
        ..shader = LinearGradient(
          colors: [Color(base), Color(sky)],
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
        ).createShader(rect),
    );
    final unit = math.min(w * .66, h * 1.15);
    final x = w - unit * .265 + tilt.dx * 4;
    final y =
        h * (profile == ProfileType.personal ? 0.36 : .395) +
        unit * .08 * (1 - t) +
        tilt.dy * 3;
    final sun = Offset(x, y);
    final radius = unit * .077;
    c.drawCircle(
      sun,
      unit * .57,
      paint
        ..shader = RadialGradient(
          colors: [
            Color(light),
            Color(light).withValues(alpha: .48),
            Color(light).withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: sun, radius: unit * .57)),
    );
    paint.shader = null;
    for (var i = 0; i < 22; i++) {
      final at = Offset(
        w - unit * ((i * 37 % 97) / 115),
        h * (.03 + (i * 13 % 41) / 100),
      );
      c.drawCircle(
        at,
        i % 4 == 0 ? 1 : .55,
        paint..color = Colors.white.withValues(alpha: night ? 0.68 : .3),
      );
    }
    for (final scale in [1.35, 1.78, 2.35]) {
      c.drawCircle(
        sun,
        radius * scale,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .7
          ..color = const Color(0x45fff3c4),
      );
    }
    c.drawCircle(
      sun,
      radius,
      paint..color = Color(night ? 0xfff3ecff : 0xffffe6a1),
    );
    if (night) {
      c.drawCircle(
        sun + Offset(radius * .35, -radius * .27),
        radius * .95,
        paint..color = const Color(0xff9588c5),
      );
    }
    final horizon = h * .61;
    for (var layer = 0; layer < 3; layer++) {
      final start =
          horizon -
          unit * (.18 - layer * .082) +
          unit * (1 - t) * (.04 + layer * .04) +
          tilt.dy * layer * 2;
      final path = Path()..moveTo(0, h);
      for (int i = 0; i <= 64; i++) {
        final dx = w * i / 64;
        final a = (dx - w + tilt.dx * layer * 3) / unit;
        final ridge =
            math.sin(a * 9 + layer * 2) * .044 +
            math.cos(a * 19 - layer) * .023 +
            (orchard ? 0 : math.sin(a * 61 + layer) * .009);
        path.lineTo(dx, start + unit * ridge);
      }
      path
        ..lineTo(w, h)
        ..close();
      c.drawPath(
        path,
        paint
          ..color = Color.lerp(Color(light), Color(base), .38 + layer * .24)!,
      );
    }
    if (city) {
      for (var i = 0; i < 16; i++) {
        final bx = w - unit * (i * .052 - .01) + tilt.dx * 5;
        final top =
            horizon -
            unit * (.06 + (i * 13 % 11) * .014 + (i == 3 ? 0.11 : 0)) * t;
        final bw = unit * .044;
        c.drawRect(
          Rect.fromLTRB(bx - bw, top, bx, horizon),
          paint..color = Color(i.isEven ? 0xff113748 : 0xff174e5d),
        );
        c.drawRect(
          Rect.fromLTRB(bx - bw, top, bx - bw * .82, horizon),
          paint..color = const Color(0xff41888d),
        );
        for (var j = 0; top + 6 + j * 6 < horizon; j++) {
          if ((j + i) % 3 != 0) {
            c.drawRect(
              Rect.fromLTWH(bx - bw * .64, top + j * 6 + 3, bw * .44, 1.4),
              paint..color = const Color(0xffe9c888),
            );
          }
        }
      }
    }
    c.drawRect(
      Rect.fromLTRB(0, horizon, w, h),
      paint
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(sky), Color(base)],
        ).createShader(Rect.fromLTRB(0, horizon, w, h)),
    );
    paint.shader = null;
    for (var i = 0; i < 21; i++) {
      final dx = x + math.sin(i * 21 + t * 3) * unit * .038;
      final dy = horizon + i * h * .014;
      final d = unit * (.01 + (i * 23 % 17) / 230);
      c.drawLine(
        Offset(dx - d, dy),
        Offset(dx + d, dy),
        paint
          ..color = Color(light).withValues(alpha: .63 - i * .024)
          ..strokeWidth = 1,
      );
    }
    for (int i = 0; i < 3; i++) {
      final bank = Path()
        ..moveTo(0, h * (.6 + i * .09))
        ..cubicTo(
          w * .55,
          h * .59,
          w * .74,
          h * (1.05 + i * .06),
          w,
          h * (.66 + i * .11) + tilt.dy * 6,
        )
        ..lineTo(w, h)
        ..lineTo(0, h)
        ..close();
      c.drawPath(
        bank,
        paint..color = Color.lerp(Color(sky), Color(base), .44 + i * .25)!,
      );
      c.drawPath(
        bank,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = .85
          ..color = const Color(0x72ffda87),
      );
    }
    if (!city) {
      for (var i = 0; i < 6; i++) {
        final bx = w - unit * (.015 + i * .026) + tilt.dx * 8;
        final by = h * (.78 + i * .03);
        final height = unit * (.34 - i * .041) * (.7 + .3 * t);
        paint.color = Color(base);
        c.drawLine(
          Offset(bx, by),
          Offset(bx, by - height),
          paint..strokeWidth = 2,
        );
        if (orchard) {
          c.drawOval(
            Rect.fromCenter(
              center: Offset(bx, by - height * .8),
              width: height * .26,
              height: height * .62,
            ),
            paint,
          );
        } else {
          for (int j = 0; j < 4; j++) {
            final tip = by - height + j * height * .15;
            final width = height * (.08 + j * .032);
            c.drawPath(
              Path()
                ..moveTo(bx, tip)
                ..lineTo(bx + width, tip + height * .37)
                ..lineTo(bx - width, tip + height * .37)
                ..close(),
              paint,
            );
          }
        }
      }
    }
    // Preserve text contrast on wide figures and the lower summary.
    c.drawRect(
      rect,
      paint
        ..shader = LinearGradient(
          colors: [
            Color(base),
            Color(base).withValues(alpha: .91),
            Color(base).withValues(alpha: .0),
          ],
          stops: const [0, .49, .83],
        ).createShader(rect),
    );
    c.drawRect(
      rect,
      paint
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(base).withValues(alpha: .78),
            Color(base).withValues(alpha: 0),
            Color(base).withValues(alpha: 0),
            Color(base).withValues(alpha: .66),
            Color(base).withValues(alpha: .19),
          ],
          stops: const [0, .29, .47, .59, 1],
        ).createShader(rect),
    );
    c.drawRRect(
      RRect.fromRectAndRadius(rect.deflate(.6), const Radius.circular(26)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = const Color(0x32ffffff),
    );
  }

  @override
  bool shouldRepaint(_Landscape old) =>
      old.profile != profile || old.t != t || old.tilt != tilt;
}
