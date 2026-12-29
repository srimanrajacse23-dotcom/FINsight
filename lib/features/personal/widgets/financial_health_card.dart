import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../shared/widgets/finsight_section_card.dart';

class HealthScoreData {
  const HealthScoreData(this.score, this.status, this.explanation);
  final int score;
  final String status, explanation;
}

class FinancialHealthCard extends StatelessWidget {
  const FinancialHealthCard({super.key, required this.health});

  final HealthScoreData health;

  Color _scoreColor(int score) {
    if (score >= 70) return AppColors.positive;
    if (score >= 40) return AppColors.gold;
    return AppColors.expense;
  }

  @override
  Widget build(BuildContext context) {
    final score = health.score.clamp(0, 100);
    final scoreColor = _scoreColor(score);

    return FinsightSectionCard(
      title: 'Financial health',
      child: Row(
        children: [
          SizedBox(
            width: 104,
            height: 104,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: 1,
                    strokeWidth: 9,
                    color: AppColors.mint,
                    backgroundColor: Colors.transparent,
                  ),
                ),
                SizedBox.expand(
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(
                      begin: MediaQuery.disableAnimationsOf(context)
                          ? score / 100
                          : 0,
                      end: score / 100,
                    ),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 820),
                    curve: Curves.easeOutCubic,
                    builder: (_, value, _) => CircularProgressIndicator(
                      value: value,
                      strokeWidth: 9,
                      strokeCap: StrokeCap.round,
                      color: scoreColor,
                      backgroundColor: Colors.transparent,
                    ),
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '$score',
                      style: AppTypography.headline
                          .onSurface(context)
                          .copyWith(
                            fontSize: 27,
                            color: Theme.of(context).colorScheme.onSurface,
                          ),
                    ),
                    Text(
                      'out of 100',
                      style: AppTypography.caption
                          .onSurface(context)
                          .copyWith(fontSize: 9),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.lg),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.xs,
                  ),
                  decoration: BoxDecoration(
                    color: scoreColor.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    health.status,
                    style: AppTypography.caption
                        .onSurface(context)
                        .copyWith(
                          color: scoreColor,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  health.explanation,
                  style: AppTypography.body
                      .onSurface(context)
                      .copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        fontSize: 12,
                        height: 1.5,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
