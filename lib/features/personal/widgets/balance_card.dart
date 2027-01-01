import '../../dashboard/flow_explorer.dart';
import '../../../finance/domain/profile.dart';
import '../../../shared/widgets/landscape_card.dart';

import 'package:flutter/material.dart';

import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_typography.dart';
import '../../../core/constants/app_spacing.dart';
import '../../../finance/domain/money.dart';
import '../../../shared/widgets/financial_view.dart';

class BalanceCard extends StatefulWidget {
  const BalanceCard({
    super.key,
    required this.totalBalance,
    required this.safeToSpend,
    this.initiallyVisible = true,
    this.explain,
    required this.demo,
  });

  final VoidCallback? explain;
  final MonetaryAmount totalBalance;
  final MonetaryAmount safeToSpend;
  final bool initiallyVisible, demo;

  @override
  State<BalanceCard> createState() => _BalanceCardState();
}

class _BalanceCardState extends State<BalanceCard> {
  late bool _isBalanceVisible;

  @override
  void initState() {
    super.initState();
    _isBalanceVisible = widget.initiallyVisible;
  }

  String _displayAmount(MonetaryAmount amount) {
    return _isBalanceVisible ? formatRupees(amount) : '₹ ••••••';
  }

  @override
  Widget build(BuildContext context) {
    return LandscapeCard(
      ProfileType.personal,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.account_balance_wallet_outlined,
                  color: AppColors.textOnDarkMuted,
                  size: 18,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    'Total balance',
                    style: AppTypography.body.copyWith(
                      color: AppColors.textOnDarkMuted,
                      fontSize: 13,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () {
                    setState(() {
                      _isBalanceVisible = !_isBalanceVisible;
                    });
                  },
                  tooltip: _isBalanceVisible ? 'Hide balance' : 'Show balance',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(
                    _isBalanceVisible
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: AppColors.textOnDark,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            FractionallySizedBox(
              widthFactor: .73,
              alignment: Alignment.centerLeft,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  _displayAmount(widget.totalBalance),
                  maxLines: 1,
                  style: AppTypography.display.copyWith(
                    color: AppColors.textOnDark,
                    fontSize: 36,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
            Container(
              height: 1,
              color: AppColors.textOnDark.withValues(alpha: 0.16),
            ),
            const SizedBox(height: AppSpacing.lg),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _isBalanceVisible && widget.safeToSpend.minor < 0
                            ? 'Spending shortfall'
                            : 'Safe to spend',
                        style: AppTypography.caption.copyWith(
                          color: AppColors.textOnDarkMuted,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _displayAmount(widget.safeToSpend),
                          maxLines: 1,
                          style: AppTypography.title.copyWith(
                            color: AppColors.textOnDark,
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.md,
                    vertical: AppSpacing.sm,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.textOnDark.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    widget.demo ? 'DEMO' : 'INR',
                    style: AppTypography.overline.copyWith(
                      color: AppColors.textOnDark,
                      letterSpacing: 1.2,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            if (widget.explain != null && _isBalanceVisible)
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: widget.explain,
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    icon: const Icon(Icons.info_outline, size: 18),
                    label: const Text('See calculation'),
                  ),
                  if (!widget.demo) const TrendsButton(ProfileType.personal),
                ],
              ),
            if (widget.demo || widget.explain == null)
              Text(
                widget.demo ? demoNote : 'Available after reserved bills',
                style: AppTypography.caption.copyWith(
                  color: AppColors.textOnDarkMuted,
                  fontSize: 10,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
