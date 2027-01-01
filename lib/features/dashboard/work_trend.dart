import 'flow_explorer.dart';
import '../../shared/widgets/fin_feedback.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import '../../shared/widgets/engraved_surface.dart';
import '../../shared/widgets/fin_motion.dart';

class WorkBalance extends StatefulWidget {
  const WorkBalance(this.book, {super.key});
  final WorkBook book;
  @override
  State<WorkBalance> createState() => _WorkBalanceState();
}

class _WorkBalanceState extends State<WorkBalance> {
  bool visible = true;
  WorkBook get book => widget.book;
  String display(int n) => visible ? workMoney(n) : '₹ ••••••';
  @override
  Widget build(BuildContext context) {
    final p = book.profile;
    final m = book.current;
    final goal = book.target;
    return EngravedSurface(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    p == ProfileType.merchant ? 'Sales after refunds' : p.goal,
                    style: AppTypography.subtitle
                        .onSurface(context)
                        .copyWith(color: AppColors.textOnDarkMuted),
                  ),
                ),
                IconButton(
                  tooltip: visible ? 'Hide card amounts' : 'Show card amounts',
                  color: Colors.white,
                  icon: Icon(
                    visible
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => visible = !visible),
                ),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.white12,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    child: Text(
                      monthLabel(m.month, year: true),
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    display(book.progress),
                    style: AppTypography.amount,
                  ),
                ),
                if (visible) TrendsButton(p),
              ],
            ),
            if (visible && goal != null && goal > 0) ...[
              Text(
                book.goalStatus,
                style: const TextStyle(fontSize: 13, color: Colors.white),
              ),
              FinMeter(
                value: (book.progress / goal).clamp(0.0, 1.0),
                color: const Color(0xffc2f3cc),
                backgroundColor: Colors.white24,
                minHeight: 5,
              ),
            ] else
              const Divider(color: Colors.white24),
            Wrap(
              spacing: 24,
              runSpacing: 8,
              children: [
                for (final (label, value, icon) in [
                  ('${p.credit}s', m.incoming, Icons.south_west_rounded),
                  ('${p.debit}s', m.outgoing, Icons.north_east_rounded),
                  if (p == ProfileType.freelancer)
                    ('Net', m.net, Icons.balance_rounded),
                ])
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(icon, size: 15, color: const Color(0xffffdc94)),
                          const SizedBox(width: 5),
                          Text(
                            label,
                            style: const TextStyle(
                              fontSize: 13,
                              color: AppColors.textOnDarkMuted,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        display(value),
                        style: AppTypography.subtitle
                            .onSurface(context)
                            .copyWith(color: Colors.white),
                      ),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class WorkTrend extends StatefulWidget {
  const WorkTrend(this.months, this.profile, this.openReports, {super.key});
  final List<MonthFlow> months;
  final ProfileType profile;
  final VoidCallback openReports;
  @override
  State<WorkTrend> createState() => _WorkTrendState();
}

class _WorkTrendState extends State<WorkTrend> {
  String? selected;
  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final months = widget.months;
    if (months.isEmpty) return const SizedBox.shrink();
    final active =
        months.where((m) => m.month == selected).firstOrNull ?? months.first;
    final peak = months.fold(
      1,
      (maximum, m) => math.max(maximum, math.max(m.incoming, m.outgoing)),
    );
    final off = MediaQuery.disableAnimationsOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Divider(height: 22),
        Row(
          children: [
            Expanded(
              child: Text(
                '${p.credit}s · Six months',
                style: AppTypography.subtitle.onSurface(context),
              ),
            ),
            IconButton(
              tooltip: 'Open reports',
              onPressed: widget.openReports,
              icon: const Icon(Icons.open_in_new_rounded, size: 19),
            ),
          ],
        ),
        Text(
          '${monthLabel(active.month, year: true)}   ·   Net ${workMoney(active.net)}',
          style: AppTypography.title.onSurface(context),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 16,
          runSpacing: 4,
          children: [
            for (final (name, value, tone) in [
              (
                '${p.credit}s',
                active.incoming,
                Theme.of(context).colorScheme.primary,
              ),
              ('${p.debit}s', active.outgoing, const Color(0xffab6516)),
            ])
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, color: tone, size: 9),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      '$name  ${workMoney(value)}',
                      style: AppTypography.caption.onSurface(context),
                    ),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (final (i, m) in months.reversed.indexed)
              Expanded(
                child: Semantics(
                  selected: active == m,
                  button: true,
                  label:
                      '${monthLabel(m.month, year: true)}, ${p.credit}s ${workMoney(m.incoming)}, ${p.debit}s ${workMoney(m.outgoing)}',
                  child: FinPress(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => selected = m.month),
                      child: AnimatedContainer(
                        duration: off
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: active == m
                              ? Theme.of(context).colorScheme.secondaryContainer
                              : Colors.transparent,
                        ),
                        child: Column(
                          children: [
                            SizedBox(
                              height: 72,
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  for (final (amount, tone) in [
                                    (
                                      m.incoming,
                                      Theme.of(context).colorScheme.primary,
                                    ),
                                    (m.outgoing, const Color(0xffca8a37)),
                                  ])
                                    Flexible(
                                      child: TweenAnimationBuilder<double>(
                                        duration: off
                                            ? Duration.zero
                                            : Duration(
                                                milliseconds: 440 + i * 54,
                                              ),
                                        curve: Curves.easeOutCubic,
                                        tween: Tween(
                                          begin: off ? amount / peak : 0,
                                          end: amount / peak,
                                        ),
                                        builder: (_, value, _) => Container(
                                          margin: const EdgeInsets.symmetric(
                                            horizontal: 1,
                                          ),
                                          width: 11,
                                          height: amount == 0
                                              ? 0
                                              : math.max(2, value * 72),
                                          decoration: BoxDecoration(
                                            color: tone,
                                            borderRadius: BorderRadius.circular(
                                              5,
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                monthLabel(m.month),
                                style: AppTypography.caption
                                    .onSurface(context)
                                    .copyWith(
                                      fontWeight: active == m
                                          ? FontWeight.w800
                                          : FontWeight.w500,
                                    ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }
}
