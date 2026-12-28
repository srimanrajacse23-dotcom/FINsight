import '../../features/insights/review.dart';
import '../../features/insights/centre.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/session.dart';
import '../../auth/settings.dart';
import '../../finance/domain/work.dart';

import '../../app/routes.dart';
import '../../core/models/finsight_profile.dart';
import '../../core/responsive/finsight_layout.dart';
import '../../mock_data/mock_profiles.dart';
import '../components/finsight_backdrop.dart';
import '../components/finsight_wordmark.dart';
import 'dashboard_tab.dart';

/// Shared responsive frame for every dashboard tab.
class DashboardShell extends StatelessWidget {
  const DashboardShell({
    super.key,
    required this.navigationShell,
    required this.profile,
  });

  static const Key profileLabelKey = Key('dashboard-profile-label');
  static const Key switchProfileKey = Key('dashboard-switch-profile');

  static const double _compactRailWidth = 80;
  static const double _extendedRailWidth = 248;

  final StatefulNavigationShell navigationShell;
  final ProfileType profile;

  (String, IconData) destination(DashboardTab t) {
    if (!backendMode || profile == ProfileType.personal) {
      return (t.label, t.icon);
    }
    return switch ((profile, t)) {
      (ProfileType.business, DashboardTab.pay) => (
        'Payments',
        Icons.payments_outlined,
      ),
      (ProfileType.business, DashboardTab.track) => (
        'Books',
        Icons.menu_book_outlined,
      ),
      (ProfileType.freelancer, DashboardTab.pay) => (
        'Clients',
        Icons.people_outline,
      ),
      (ProfileType.freelancer, DashboardTab.track) => (
        'Projects',
        Icons.work_outline,
      ),
      (ProfileType.merchant, DashboardTab.pay) => ('POS', Icons.point_of_sale),
      (ProfileType.merchant, DashboardTab.track) => (
        'Inventory',
        Icons.inventory_2_outlined,
      ),
      (_, DashboardTab.plan) => (
        profile == ProfileType.business ? 'Planning' : 'Finance',
        Icons.account_balance_outlined,
      ),
      _ => (t.label, t.icon),
    };
  }

  int get _selectedIndex => navigationShell.currentIndex;

  String get _profileLabel => MockProfiles.byType(profile).title;

  void _onDestinationSelected(int index) {
    navigationShell.goBranch(index, initialLocation: index == _selectedIndex);
  }

  void _switchProfile(BuildContext context) {
    context.go(AppRoutes.profileSelection);
  }

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        if (backendMode) ...{
          const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
              openCentre(context, profile, CentrePage.search),
          const SingleActivator(LogicalKeyboardKey.keyR, alt: true): () =>
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => ReviewBoard(profile)),
              ),
        },
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final formFactor = FinLayout.of(constraints.maxWidth);
            final isMobile = formFactor == FinFormFactor.mobile;

            return Scaffold(
              appBar: backendMode
                  ? AppBar(
                      title: Consumer(
                        builder: (context, ref, _) {
                          final notice = ref
                              .read(sessionProvider.notifier)
                              .takeNotice();
                          if (notice != null) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(
                                  context,
                                ).showSnackBar(SnackBar(content: Text(notice)));
                              }
                            });
                          }
                          return Text(
                            '${profile.title} · ${ref.watch(sessionProvider).value?['name'] ?? ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 16),
                          );
                        },
                      ),
                      actions: [
                        IconButton(
                          tooltip: 'Financial review',
                          icon: const Icon(Icons.insights),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => ReviewBoard(profile),
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Money centre · Calendar, alerts and search',
                          icon: const Icon(Icons.calendar_month_outlined),
                          onPressed: () => openCentre(context, profile),
                        ),
                        IconButton(
                          tooltip: 'Account settings',
                          icon: const Icon(Icons.manage_accounts_outlined),
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => const AccountSettings(),
                            ),
                          ),
                        ),
                        PopupMenuButton<ProfileType>(
                          tooltip: 'Switch profile',
                          icon: const Icon(Icons.swap_horiz_rounded),
                          onSelected: (p) => context.go(
                            AppRoutes.profileTab(p.name, AppRoutes.tabHome),
                          ),
                          itemBuilder: (_) => [
                            for (final p in ProfileType.values)
                              CheckedPopupMenuItem(
                                value: p,
                                checked: p == profile,
                                child: Text(p.title),
                              ),
                          ],
                        ),
                        Consumer(
                          builder: (context, ref, _) => TextButton.icon(
                            icon: Icon(
                              Icons.logout,
                              semanticLabel: isMobile ? 'Log out' : null,
                            ),
                            label: isMobile
                                ? const SizedBox.shrink()
                                : const Text('Log out'),
                            onPressed: () async {
                              try {
                                await ref
                                    .read(sessionProvider.notifier)
                                    .logout();
                              } catch (_) {
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Could not log out. Reconnect and retry.',
                                      ),
                                    ),
                                  );
                                }
                              }
                            },
                          ),
                        ),
                      ],
                    )
                  : null,
              body: FinsightBackdrop(
                showBottomWaves: false,
                child: SafeArea(
                  bottom: !isMobile,
                  child: switch (formFactor) {
                    FinFormFactor.mobile => SizedBox.expand(
                      child: navigationShell,
                    ),
                    FinFormFactor.tablet => _buildRailLayout(
                      context,
                      extended: false,
                    ),
                    FinFormFactor.desktop => _buildRailLayout(
                      context,
                      extended: true,
                    ),
                  },
                ),
              ),
              bottomNavigationBar: isMobile
                  ? NavigationBar(
                      selectedIndex: _selectedIndex,
                      onDestinationSelected: _onDestinationSelected,
                      destinations: [
                        for (final tab in DashboardTab.values)
                          NavigationDestination(
                            icon: Icon(destination(tab).$2),
                            selectedIcon: Icon(
                              backendMode && profile != ProfileType.personal
                                  ? destination(tab).$2
                                  : tab.selectedIcon,
                            ),
                            label: destination(tab).$1,
                          ),
                      ],
                    )
                  : null,
            );
          },
        ),
      ),
    );
  }

  Widget _buildRailLayout(BuildContext context, {required bool extended}) {
    final theme = Theme.of(context);

    return Row(
      children: [
        SizedBox(
          width: extended ? _extendedRailWidth : _compactRailWidth,
          child: ColoredBox(
            color: theme.colorScheme.surface,
            child: Column(
              children: [
                Expanded(
                  child: NavigationRail(
                    extended: extended,
                    minWidth: _compactRailWidth,
                    minExtendedWidth: _extendedRailWidth,
                    selectedIndex: _selectedIndex,
                    onDestinationSelected: _onDestinationSelected,
                    labelType: extended
                        ? null
                        : NavigationRailLabelType.selected,
                    leading: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: extended
                          ? const FinsightWordmark(size: 22, showMark: true)
                          : Icon(
                              Icons.account_balance_wallet_rounded,
                              size: 30,
                              color: theme.colorScheme.primary,
                            ),
                    ),
                    destinations: [
                      for (final tab in DashboardTab.values)
                        NavigationRailDestination(
                          icon: Icon(destination(tab).$2),
                          selectedIcon: Icon(
                            backendMode && profile != ProfileType.personal
                                ? destination(tab).$2
                                : tab.selectedIcon,
                          ),
                          label: Text(destination(tab).$1),
                        ),
                    ],
                  ),
                ),
                if (!backendMode) _buildRailFooter(context, extended: extended),
              ],
            ),
          ),
        ),
        const VerticalDivider(width: 1, thickness: 1),
        Expanded(child: navigationShell),
      ],
    );
  }

  Widget _buildRailFooter(BuildContext context, {required bool extended}) {
    if (!extended) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: IconButton(
          key: switchProfileKey,
          tooltip: 'Switch profile',
          onPressed: () => _switchProfile(context),
          icon: const Icon(Icons.swap_horiz_rounded),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 12, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Divider(),
          const SizedBox(height: 12),
          Text(
            _profileLabel,
            key: profileLabelKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            key: switchProfileKey,
            onPressed: () => _switchProfile(context),
            icon: const Icon(Icons.swap_horiz_rounded),
            label: const Text('Switch profile'),
          ),
        ],
      ),
    );
  }
}
