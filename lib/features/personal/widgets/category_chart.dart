import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../finance/domain/money.dart';

const _palette = [
  AppColors.forest,
  Color(0xff86c887),
  Color(0xfff1cf8d),
  Color(0xfff19a71),
  Color(0xff89b4c9),
  Color(0xff9988ba),
  Color(0xffbac1c4),
];

class CategoryChart extends StatelessWidget {
  const CategoryChart(this.categories, {this.open, super.key});
  final ValueChanged<String>? open;
  final List<MapEntry<String, MonetaryAmount>> categories;
  @override
  Widget build(BuildContext context) {
    if (categories.isEmpty) return const Text('No expenses this month.');
    // Refunds from earlier months can make a net category negative.
    final values = [for (final entry in categories) entry.value.minor];
    final total = values.fold<int>(0, (a, b) => a + b);
    final showRing = total > 0 && values.every((v) => v >= 0);
    final legend = Column(
      spacing: 10,
      children: [
        for (final (i, c) in categories.indexed)
          Row(
            children: [
              if (showRing)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Icon(
                    Icons.circle,
                    size: 11,
                    color: _palette[i % _palette.length],
                  ),
                ),
              Expanded(
                child: open == null
                    ? Text('${c.key} · ${formatRupees(c.value)}')
                    : TextButton(
                        onPressed: () => open!(c.key),
                        style: TextButton.styleFrom(
                          alignment: Alignment.centerLeft,
                        ),
                        child: Text('${c.key} · ${formatRupees(c.value)} ›'),
                      ),
              ),
            ],
          ),
      ],
    );
    if (!showRing) return legend;
    final ring = CustomPaint(
      painter: _Ring(values, total),
      size: const Size.square(116),
    );
    return LayoutBuilder(
      builder: (context, box) =>
          box.maxWidth >= MediaQuery.textScalerOf(context).scale(12) * 26
          ? Row(
              spacing: 20,
              children: [
                ring,
                Expanded(child: legend),
              ],
            )
          : Column(spacing: 18, children: [ring, legend]),
    );
  }
}

class _Ring extends CustomPainter {
  const _Ring(this.values, this.total);
  final List<int> values;
  final int total;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18;
    var start = -math.pi / 2;
    for (final (i, value) in values.indexed) {
      final angle = 2 * math.pi * (value / total);
      canvas.drawArc(
        (Offset.zero & size).deflate(9),
        start,
        angle,
        false,
        paint..color = _palette[i % _palette.length],
      );
      start += angle;
    }
  }

  @override
  bool shouldRepaint(_Ring oldDelegate) => oldDelegate.values != values;
}
