import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app/theme/app_motion.dart';
import '../../app/theme/app_colors.dart';

/// Calendar keys are local ledger dates, independent of the phone time zone.
class MonthBoard extends StatelessWidget {
  const MonthBoard({
    required this.month,
    required this.today,
    required this.counts,
    required this.selected,
    required this.onSelect,
    required this.onMove,
    super.key,
  });
  final DateTime month;
  final String today;
  final Map<String, int> counts;
  final String? selected;
  final ValueChanged<String?> onSelect;
  final ValueChanged<DateTime> onMove;

  @override
  Widget build(BuildContext context) {
    final local = MaterialLocalizations.of(context);
    final off = MediaQuery.disableAnimationsOf(context);
    final start = DateUtils.firstDayOffset(month.year, month.month, local);
    final days = DateUtils.getDaysInMonth(month.year, month.month);
    final duration = off ? Duration.zero : AppMotion.medium;
    final title = local.formatMonthYear(month);
    final prefix = month.toIso8601String().substring(0, 7);
    final count = counts.entries
        .where((e) => e.key.startsWith(prefix))
        .fold(0, (sum, e) => sum + e.value);
    void move(int by) {
      HapticFeedback.selectionClick();
      onMove(DateUtils.addMonthsToMonthDate(month, by));
    }

    Widget dayCell(int n) {
      if (n < 1 || n > days) return const SizedBox.shrink();
      final date = DateTime(month.year, month.month, n);
      final key = '$prefix-${n.toString().padLeft(2, "0")}';
      final events = counts[key] ?? 0;
      final active = selected == key;
      final current = today == key;
      final dot = key.compareTo(today) < 0
          ? const Color(0xffffcb7a)
          : const Color(0xff83edc1);
      void tap() {
        HapticFeedback.selectionClick();
        onSelect(active ? null : key);
      }

      return Semantics(
        selected: active,
        button: events > 0,
        excludeSemantics: true,
        label:
            '${local.formatFullDate(date)}${current ? ", today" : ""}, $events ${events == 1 ? "entry" : "entries"}',
        onTap: events > 0 ? tap : null,
        child: InkWell(
          onTap: events > 0 ? tap : null,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: duration,
            curve: AppMotion.standard,
            margin: const EdgeInsets.all(2),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: active
                  ? Colors.white
                  : events > 0
                  ? Colors.white12
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(13),
              border: Border.all(
                color: current ? const Color(0xff9df4ca) : Colors.transparent,
                width: 1.5,
              ),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$n',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: events > 0 || current
                        ? FontWeight.w800
                        : FontWeight.w400,
                    color: active
                        ? AppColors.forestDeep
                        : events > 0
                        ? Colors.white
                        : Colors.white70,
                  ),
                ),
                const SizedBox(height: 3),
                SizedBox(
                  height: 4,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (int i = 0; i < events.clamp(0, 3); i++)
                        Container(
                          width: 4,
                          margin: const EdgeInsets.symmetric(horizontal: 1),
                          decoration: BoxDecoration(
                            color: active ? AppColors.forest : dot,
                            shape: BoxShape.circle,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(23),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 14),
          child: Column(
            children: [
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous month',
                    onPressed: () => move(-1),
                    color: Colors.white,
                    icon: const Icon(Icons.chevron_left_rounded),
                  ),
                  Expanded(
                    child: Semantics(
                      header: true,
                      liveRegion: true,
                      child: Column(
                        children: [
                          Text(
                            title,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '$count ${count == 1 ? "entry" : "entries"}',
                            style: const TextStyle(
                              color: Colors.white70,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next month',
                    onPressed: () => move(1),
                    color: Colors.white,
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              GestureDetector(
                onHorizontalDragEnd: (details) {
                  final velocity = details.primaryVelocity ?? 0;
                  if (velocity.abs() > 170) move(velocity < 0 ? 1 : -1);
                },
                child: LayoutBuilder(
                  builder: (context, box) {
                    final scale = MediaQuery.textScalerOf(context).scale(14);
                    final wide = box.maxWidth / 7 >= scale * 1.55 + 8;
                    if (!wide) {
                      return Wrap(
                        alignment: WrapAlignment.center,
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (int i = 1; i <= days; i++)
                            if (counts.containsKey(
                              '$prefix-${i.toString().padLeft(2, "0")}',
                            ))
                              SizedBox(
                                width: scale * 2 + 20,
                                height: scale * 1.7 + 28,
                                child: dayCell(i),
                              ),
                        ],
                      );
                    }
                    return TweenAnimationBuilder<double>(
                      key: ValueKey(prefix),
                      tween: Tween(begin: off ? 1 : 0, end: 1),
                      duration: duration,
                      curve: AppMotion.standard,
                      builder: (_, v, child) => Transform.translate(
                        offset: Offset(0, 8 * (1 - v)),
                        child: Opacity(opacity: .55 + .45 * v, child: child),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              for (int i = 0; i < 7; i++)
                                Expanded(
                                  child: Center(
                                    child: Text(
                                      local.narrowWeekdays[(local
                                                  .firstDayOfWeekIndex +
                                              i) %
                                          7],
                                      style: const TextStyle(
                                        fontSize: 12,
                                        color: Colors.white70,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          for (
                            int row = 0;
                            row < (days + start + 6) ~/ 7;
                            row++
                          )
                            SizedBox(
                              height: scale * 1.5 + 24,
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  for (int col = 0; col < 7; col++)
                                    Expanded(
                                      child: dayCell(row * 7 + col - start + 1),
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: [
                  for (final (name, tone) in const [
                    ('Earlier', Color(0xffffcb7a)),
                    ('Today or later', Color(0xff83edc1)),
                  ])
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.circle, size: 7, color: tone),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            name,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
