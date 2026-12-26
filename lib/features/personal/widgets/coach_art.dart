import 'package:flutter/material.dart';

class CoachArt extends CustomPainter {
  const CoachArt();
  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 120, size.height / 120);
    void shell(
      double x,
      double y,
      double w,
      double h,
      double r,
      List<Color> colors,
    ) {
      final rect = Rect.fromLTWH(x, y, w, h);
      final shape = RRect.fromRectAndRadius(rect, Radius.circular(r));
      canvas.drawShadow(Path()..addRRect(shape), Colors.black54, 4, false);
      canvas.drawRRect(
        shape,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: colors,
          ).createShader(rect),
      );
    }

    const pearl = [
      Color(0xffffefba),
      Colors.white,
      Color(0xffb8e4d9),
      Color(0xff528f88),
    ];
    canvas.drawCircle(
      const Offset(73, 54),
      48,
      Paint()..color = Colors.white10,
    );
    shell(28, 86, 62, 74, 32, pearl);
    canvas.translate(54, 59);
    canvas.rotate(.09);
    shell(-50, -11, 20, 28, 12, pearl);
    shell(-45, -34, 90, 71, 32, pearl);
    shell(-40, -24, 70, 47, 21, [
      const Color(0xff235553),
      const Color(0xff001c24),
      const Color(0xff003638),
    ]);
    shell(35, -11, 16, 29, 9, pearl);
    for (final x in [-22.0, 10.0]) {
      final eye = RRect.fromRectAndRadius(
        Rect.fromLTWH(x, -10, 6, 14),
        const Radius.circular(4),
      );
      canvas.drawRRect(
        eye,
        Paint()
          ..color = Colors.tealAccent
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
      );
      canvas.drawRRect(eye, Paint()..color = const Color(0xffa2fff4));
    }
    canvas.drawArc(
      const Rect.fromLTWH(-10, 3, 14, 9),
      .4,
      2.34,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = Colors.tealAccent,
    );
  }

  @override
  bool shouldRepaint(CoachArt oldDelegate) => false;
}
