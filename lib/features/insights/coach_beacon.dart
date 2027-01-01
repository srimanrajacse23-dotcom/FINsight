import 'dart:math' as math;

import 'package:flutter/material.dart';

/// The animation idles at a fixed pose. Only a pending answer keeps it ticking.
class CoachBeacon extends StatefulWidget {
  const CoachBeacon({super.key, this.size = 78, this.replying = false});
  final double size;
  final bool replying;
  @override
  State<CoachBeacon> createState() => _CoachBeaconState();
}

class _CoachBeaconState extends State<CoachBeacon>
    with SingleTickerProviderStateMixin {
  late final motion = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
  );
  bool? reduced;
  void sync() {
    motion.stop();
    if (reduced == true) {
      motion.value = 1;
    } else if (widget.replying) {
      motion.repeat(period: const Duration(milliseconds: 2700));
    } else {
      motion.forward(from: 0);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final next = MediaQuery.disableAnimationsOf(context);
    if (reduced != next) {
      reduced = next;
      sync();
    }
  }

  @override
  void didUpdateWidget(CoachBeacon old) {
    super.didUpdateWidget(old);
    if (old.replying != widget.replying) sync();
  }

  @override
  void dispose() {
    motion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: SizedBox.square(
      dimension: widget.size,
      child: CustomPaint(painter: _Beacon(motion, widget.replying)),
    ),
  );
}

class _Beacon extends CustomPainter {
  _Beacon(this.motion, this.replying) : super(repaint: motion);
  final Animation<double> motion;
  final bool replying;
  @override
  void paint(Canvas c, Size size) {
    final t = replying
        ? motion.value
        : Curves.easeOutQuart.transform(motion.value);
    final turn = 2 * math.pi * t;
    c.translate(size.width / 2, size.height / 2);
    c.scale(size.width / 100);
    c.drawCircle(
      Offset.zero,
      50,
      Paint()
        ..shader = const RadialGradient(
          colors: [Color(0x9f62ddac), Color(0x0062ddac)],
        ).createShader(const Rect.fromLTRB(-50, -50, 50, 50)),
    );
    c.save();
    c.rotate(turn);
    for (final (i, tone) in const [
      Color(0xff179974),
      Color(0xff68bfaa),
      Color(0xffd4a352),
    ].indexed) {
      c.rotate(math.pi * 2 / 3);
      final orbit = Rect.fromCenter(
        center: Offset.zero,
        width: 92,
        height: 58 + 6 * math.sin(turn + i),
      );
      c.drawOval(
        orbit,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.3
          ..color = tone.withValues(alpha: .76),
      );
      c.drawCircle(const Offset(46, 0), 3, Paint()..color = tone);
    }
    c.restore();
    c.scale(replying ? 1 + .045 * math.sin(turn) : .76 + .24 * t);
    const rect = Rect.fromLTRB(-31, -31, 31, 31);
    c.drawCircle(
      Offset.zero,
      31,
      Paint()
        ..shader = const RadialGradient(
          center: Alignment(-.42, -.64),
          radius: .98,
          colors: [
            Color(0xff9af5d3),
            Color(0xff138666),
            Color(0xff033d39),
            Color(0xff198267),
          ],
          stops: [0, .35, .82, 1],
        ).createShader(rect),
    );
    c.rotate(.16 * math.sin(turn));
    c.drawPath(
      Path()
        ..moveTo(0, -20)
        ..quadraticBezierTo(2, -3, 18, 0)
        ..quadraticBezierTo(2, 3, 0, 20)
        ..quadraticBezierTo(-2, 3, -18, 0)
        ..quadraticBezierTo(-2, -3, 0, -20)
        ..close(),
      Paint()..color = const Color(0xfffff5d3),
    );
  }

  @override
  bool shouldRepaint(_Beacon old) =>
      old.motion != motion || old.replying != replying;
}
