import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/constants/app_spacing.dart';

class DashboardHeader extends StatelessWidget {
  const DashboardHeader({
    super.key,
    this.now,
    this.name,
    this.onNotificationTap,
    this.hasUnreadNotifications = false,
  });

  final String? name;
  final DateTime? now;
  final VoidCallback? onNotificationTap;
  final bool hasUnreadNotifications;

  String _greeting(DateTime dateTime) {
    final hour = dateTime.hour;

    if (hour >= 5 && hour < 12) {
      return 'Good morning';
    }

    if (hour >= 12 && hour < 17) {
      return 'Good afternoon';
    }

    return 'Good evening';
  }

  String _formattedDate(DateTime dateTime) {
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];

    const months = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];

    return '${weekdays[dateTime.weekday - 1]}, '
        '${dateTime.day} ${months[dateTime.month - 1]}';
  }

  @override
  Widget build(BuildContext context) {
    final currentTime = now ?? DateTime.now();

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name == null || name!.trim().isEmpty
                    ? _greeting(currentTime)
                    : '${_greeting(currentTime)}, ${name!.trim().split(" ").first}',
                style: AppTypography.headline
                    .onSurface(context)
                    .copyWith(
                      fontSize: 23,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                _formattedDate(currentTime),
                style: AppTypography.caption
                    .onSurface(context)
                    .copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
        if (onNotificationTap != null)
          _NotificationButton(
            onPressed: onNotificationTap!,
            hasUnreadNotifications: hasUnreadNotifications,
          ),
      ],
    );
  }
}

class _NotificationButton extends StatelessWidget {
  const _NotificationButton({
    required this.onPressed,
    required this.hasUnreadNotifications,
  });

  final VoidCallback onPressed;
  final bool hasUnreadNotifications;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: const BorderSide(color: AppColors.border),
      ),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: SizedBox(
          width: 46,
          height: 46,
          child: Stack(
            alignment: Alignment.center,
            children: [
              const Icon(
                Icons.notifications_none_rounded,
                color: AppColors.forest,
                size: 23,
              ),
              if (hasUnreadNotifications)
                Positioned(
                  top: 10,
                  right: 11,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: AppColors.expense,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.surface, width: 1.5),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
