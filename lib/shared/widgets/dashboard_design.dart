import 'fin_feedback.dart';
import 'engraved_surface.dart';
import 'fin_motion.dart';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../app/routes.dart';
import '../../auth/session.dart';
import '../../app/theme/app_colors.dart';
import '../../app/theme/app_shadows.dart';
import '../../app/theme/app_typography.dart';

class BrandHeader extends StatelessWidget {
  const BrandHeader(
    this.alerts, {
    this.onReview,
    this.hasReviews = false,
    super.key,
  });
  final VoidCallback? onReview;
  final bool hasReviews;
  final List<String> alerts;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          'FINsight',
          style: AppTypography.headline
              .onSurface(context)
              .copyWith(
                color: Theme.of(context).colorScheme.primary,
                fontSize: 26,
                letterSpacing: -1,
              ),
        ),
      ),
      IconButton(
        tooltip: 'Things to review',
        icon: Badge(
          isLabelVisible: hasReviews,
          child: const Icon(Icons.notifications_none_rounded),
        ),
        onPressed:
            onReview ??
            () => showModalBottomSheet<void>(
              context: context,
              sheetAnimationStyle: finModalMotion(context),
              showDragHandle: true,
              useSafeArea: true,
              builder: (context) => ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    'Things to review',
                    style: AppTypography.title.onSurface(context),
                  ),
                  if (alerts.isEmpty) const Text('All caught up.'),
                  for (final alert in alerts)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(Icons.info_outline),
                      title: Text(alert),
                    ),
                ],
              ),
            ),
      ),
      if (!backendMode)
        IconButton.filledTonal(
          tooltip: 'Choose profile',
          style: IconButton.styleFrom(
            backgroundColor: AppColors.mint,
            foregroundColor: AppColors.forest,
          ),
          icon: const Icon(Icons.person),
          onPressed: () => context.go(AppRoutes.profileSelection),
        ),
    ],
  );
}

class DashboardBanner extends StatelessWidget {
  const DashboardBanner(this.title, this.detail, {this.art, super.key});
  final String title, detail;
  final Widget? art;
  @override
  Widget build(BuildContext context) => EngravedSurface(
    child: Row(
      children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(
                  title,
                  style: AppTypography.title
                      .onSurface(context)
                      .copyWith(
                        fontSize: 21,
                        color: Colors.white,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                ),
                Text(
                  detail,
                  style: const TextStyle(
                    color: AppColors.textOnDarkMuted,
                    height: 1.4,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
        ?art,
      ],
    ),
  );
}

typedef DashboardAction = (IconData, String, VoidCallback);

class ActionTiles extends StatelessWidget {
  const ActionTiles(this.actions, {super.key, this.mint = false});
  final bool mint;
  final List<DashboardAction> actions;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final columns =
          box.maxWidth < MediaQuery.textScalerOf(context).scale(12) * 26
          ? 2
          : 4;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final (icon, label, run) in actions)
            FinPress(
              child: Container(
                constraints: BoxConstraints(
                  minHeight:
                      57 + MediaQuery.textScalerOf(context).scale(12) * 2.5,
                ),
                width: (box.maxWidth - 8 * (columns - 1)) / columns,
                decoration: BoxDecoration(boxShadow: AppShadows.card),
                child: Material(
                  color: mint
                      ? Theme.of(context).colorScheme.secondaryContainer
                      : Theme.of(context).colorScheme.surface,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: run,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 3,
                        vertical: 12,
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        spacing: 7,
                        children: [
                          DecoratedBox(
                            decoration: BoxDecoration(
                              color: mint ? Colors.white : AppColors.mint,
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(8),
                              child: Icon(
                                icon,
                                color: AppColors.forest,
                                size: 22,
                              ),
                            ),
                          ),
                          Text(
                            label,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              height: 1.25,
                              color: Theme.of(context).colorScheme.onSurface,
                              fontWeight: FontWeight.w600,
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
      );
    },
  );
}
