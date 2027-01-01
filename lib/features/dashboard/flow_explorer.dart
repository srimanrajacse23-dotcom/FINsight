import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_motion.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/centre.dart';
import '../../shared/widgets/fin_feedback.dart';
import '../../shared/widgets/workspace_tools.dart';

class TrendsButton extends StatelessWidget {
  const TrendsButton(this.profile, {super.key});
  final ProfileType profile;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(
      foregroundColor: Colors.white,
      backgroundColor: Colors.white12,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: 14),
    ),
    icon: const Icon(Icons.show_chart_rounded, size: 19),
    label: const Text('Trends'),
    onPressed: () => showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: finModalMotion(context),
      constraints: const BoxConstraints(maxWidth: 620),
      builder: (context) => SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      '${profile.title} cash flow',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                  const CloseButton(),
                ],
              ),
              Consumer(
                builder: (_, ref, _) {
                  final provider = centreProvider(profile);
                  return ref
                      .watch(provider)
                      .when(
                        loading: () =>
                            const WorkspaceStatus('monthly cash flow'),
                        error: (_, _) => WorkspaceStatus(
                          'monthly cash flow',
                          retry: () => ref.invalidate(provider),
                        ),
                        data: (overview) =>
                            FlowExplorer(overview.report.months, profile),
                      );
                },
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

enum _Metric {
  net,
  incoming,
  outgoing;

  int read(MonthFlow flow) => switch (this) {
    _Metric.net => flow.net,
    _Metric.incoming => flow.incoming,
    _Metric.outgoing => flow.outgoing,
  };
}

class FlowExplorer extends StatefulWidget {
  const FlowExplorer(this.months, this.profile, {super.key});

  /// The report API returns the current month first.
  final List<MonthFlow> months;
  final ProfileType profile;
  @override
  State<FlowExplorer> createState() => _FlowExplorerState();
}

class _FlowExplorerState extends State<FlowExplorer> {
  _Metric metric = _Metric.net;
  String? selection;

  void select(String month) {
    if (selection == month) return;
    HapticFeedback.selectionClick();
    setState(() => selection = month);
  }

  @override
  Widget build(BuildContext context) {
    final rows = widget.months.take(6).toList().reversed.toList();
    if (rows.isEmpty) return const Text('No monthly records yet.');
    final selected = rows.indexWhere((r) => r.month == selection);
    final index = selected < 0 ? rows.length - 1 : selected;
    final values = rows.map(metric.read).toList();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final tone = metric == _Metric.outgoing
        ? (theme.brightness == Brightness.dark
              ? const Color(0xffffca87)
              : const Color(0xff945000))
        : colors.primary;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : AppMotion.medium;
    final current = rows[index];
    final previous = index > 0 ? rows[index - 1] : null;
    final last = index == rows.length - 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final (item, label) in const [
              (_Metric.net, 'Net'),
              (_Metric.incoming, 'Money in'),
              (_Metric.outgoing, 'Money out'),
            ])
              ChoiceChip(
                label: Text(label),
                showCheckmark: false,
                selected: metric == item,
                selectedColor: colors.primary,
                labelStyle: TextStyle(
                  color: metric == item ? colors.onPrimary : colors.onSurface,
                ),
                onSelected: (_) => setState(() => metric = item),
              ),
          ],
        ),
        const SizedBox(height: 12),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  '${monthLabel(current.month, year: true)}${last ? " · Month to date" : ""}',
                  style: theme.textTheme.labelLarge,
                ),
                Semantics(
                  liveRegion: true,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      workMoney(values[index]),
                      style: theme.textTheme.headlineLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                Text(
                  previous == null
                      ? 'First month shown'
                      : '${monthLabel(previous.month, year: true)}  ·  ${workMoney(values[index - 1])}',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                LayoutBuilder(
                  builder: (context, box) {
                    void scrub(double x) {
                      final i = (x / box.maxWidth * rows.length).floor().clamp(
                        0,
                        rows.length - 1,
                      );
                      if (i != index) select(rows[i].month);
                    }

                    return GestureDetector(
                      excludeFromSemantics: true,
                      behavior: HitTestBehavior.opaque,
                      onTapUp: (d) => scrub(d.localPosition.dx),
                      onHorizontalDragUpdate: (d) => scrub(d.localPosition.dx),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(end: index.toDouble()),
                        duration: duration,
                        curve: AppMotion.standard,
                        builder: (_, position, _) =>
                            TweenAnimationBuilder<double>(
                              key: ValueKey(metric),
                              tween: Tween(
                                begin: duration == Duration.zero ? 1 : 0,
                                end: 1,
                              ),
                              duration: duration == Duration.zero
                                  ? Duration.zero
                                  : AppMotion.slow,
                              curve: AppMotion.standard,
                              builder: (_, reveal, _) => CustomPaint(
                                size: Size(box.maxWidth, 144),
                                painter: _FlowPlot(
                                  values,
                                  position,
                                  tone,
                                  colors.outlineVariant,
                                  colors.surface,
                                  reveal,
                                ),
                              ),
                            ),
                      ),
                    );
                  },
                ),
                Row(
                  children: [
                    for (final (i, row) in rows.indexed)
                      Expanded(
                        child: Semantics(
                          selected: i == index,
                          button: true,
                          label:
                              '${monthLabel(row.month, year: true)}, ${workMoney(values[i])}',
                          excludeSemantics: true,
                          onTap: () => select(row.month),
                          child: TextButton(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 48),
                              foregroundColor: i == index
                                  ? colors.onPrimary
                                  : colors.onSurface,
                              backgroundColor: i == index
                                  ? colors.primary
                                  : Colors.transparent,
                            ),
                            onPressed: () => select(row.month),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(monthLabel(row.month)),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Drag across the line or tap a month to compare it with the previous one.',
          style: theme.textTheme.bodySmall,
        ),
        if (widget.profile == ProfileType.merchant)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Money out includes refunds and operating costs. The sales card only deducts refunds.',
            ),
          ),
        const Divider(height: 26),
        for (final (label, value, icon) in [
          ('Money in', current.incoming, Icons.south_west_rounded),
          ('Money out', current.outgoing, Icons.north_east_rounded),
          ('Net', current.net, Icons.balance_rounded),
        ])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: [
                Icon(icon, color: colors.primary, size: 18),
                const SizedBox(width: 8),
                Expanded(child: Text(label)),
                Flexible(
                  flex: 2,
                  child: Text(
                    workMoney(value),
                    textAlign: TextAlign.end,
                    style: theme.textTheme.titleSmall,
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}

class _FlowPlot extends CustomPainter {
  const _FlowPlot(
    this.values,
    this.position,
    this.tone,
    this.grid,
    this.surface,
    this.reveal,
  );
  final List<int> values;
  final double position, reveal;
  final Color tone, grid, surface;

  @override
  void paint(Canvas canvas, Size size) {
    final low = values.fold<int>(0, math.min);
    final high = values.fold<int>(0, math.max);
    final step = size.width / values.length;
    double y(int amount) => high == low
        ? size.height / 2
        : 10 + (size.height - 20) * (high - amount) / (high - low);
    final points = [
      for (final (i, v) in values.indexed) Offset((i + .5) * step, y(v)),
    ];
    final line = Path()..addPolygon(points, false);
    final zero = y(0);
    canvas.drawLine(
      Offset(0, zero),
      Offset(size.width, zero),
      Paint()
        ..color = grid
        ..strokeWidth = 1.5,
    );
    final rule = Paint()
      ..color = grid.withValues(alpha: .55)
      ..strokeWidth = 1;
    for (final fraction in [.25, .5, .75]) {
      final row = size.height * fraction;
      if ((row - zero).abs() < 5) continue;
      for (double x = 0; x < size.width; x += 7) {
        canvas.drawLine(Offset(x, row), Offset(x + 2, row), rule);
      }
    }
    canvas.save();
    canvas.clipRect(Rect.fromLTWH(0, 0, size.width * reveal, size.height));
    final area = Path.from(line)
      ..lineTo(points.last.dx, zero)
      ..lineTo(points.first.dx, zero)
      ..close();
    canvas.drawPath(
      area,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [tone.withValues(alpha: .23), tone.withValues(alpha: .035)],
        ).createShader(Offset.zero & size),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = tone
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..strokeJoin = StrokeJoin.round,
    );
    for (final point in points) {
      canvas.drawCircle(point, 4, Paint()..color = tone);
      canvas.drawCircle(point, 2, Paint()..color = surface);
    }
    canvas.restore();
    final cursor = position.clamp(0.0, points.length - 1.0);
    final dot = Offset.lerp(
      points[cursor.floor()],
      points[cursor.ceil()],
      cursor - cursor.floor(),
    )!;
    if (dot.dx > size.width * reveal) return;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(dot.dx - step * .36, 0, step * .72, size.height),
        const Radius.circular(12),
      ),
      Paint()..color = tone.withValues(alpha: .065),
    );
    canvas.drawLine(
      Offset(dot.dx, 0),
      Offset(dot.dx, size.height),
      Paint()..color = tone.withValues(alpha: .35),
    );
    canvas.drawCircle(dot, 10, Paint()..color = tone.withValues(alpha: .18));
    canvas.drawCircle(dot, 6, Paint()..color = tone);
    canvas.drawCircle(dot, 3, Paint()..color = surface);
  }

  @override
  bool shouldRepaint(_FlowPlot old) =>
      old.reveal != reveal ||
      old.position != position ||
      old.values != values ||
      old.tone != tone ||
      old.grid != grid ||
      old.surface != surface;
}

String monthLabel(String key, {bool year = false}) {
  final d = DateTime.tryParse('$key-01');
  if (d == null) return key;
  const names = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  return '${names[d.month - 1]}${year ? " ${d.year}" : ""}';
}
