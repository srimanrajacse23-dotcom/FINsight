import '../planner/register.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/preferences.dart';
import '../../app/routes.dart';
import '../../auth/session.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/planner.dart';
import '../insights/centre.dart';

const _tours = {
  ProfileType.personal: [
    (
      'Pay',
      'Review a simulated transfer before confirming it.',
      'Semak pindahan simulasi sebelum mengesahkan.',
    ),
    (
      'Track',
      'Record income and expenses. Find and reverse a posted entry.',
      'Catat pendapatan dan perbelanjaan. Semak transaksi.',
    ),
    (
      'Plan',
      'Set a monthly limit, build a reserve and explore virtual gold.',
      'Tetapkan bajet, bina simpanan dan terokai emas maya.',
    ),
  ],
  ProfileType.merchant: [
    (
      'POS',
      'Create a sale and review payment status.',
      'Cipta jualan dan semak status bayaran.',
    ),
    (
      'Inventory',
      'Check low stock, deliveries and product margins.',
      'Semak stok, penghantaran dan margin produk.',
    ),
    (
      'Finance',
      'Reconcile your till with recorded takings.',
      'Padankan wang tunai dengan rekod jualan.',
    ),
  ],
  ProfileType.business: [
    (
      'Payments',
      'Link clients and suppliers to invoices.',
      'Pautkan pelanggan dan pembekal kepada invois.',
    ),
    (
      'Books',
      'Check your journal and reconcile statements.',
      'Semak jurnal dan padankan penyata.',
    ),
    (
      'Planning',
      'Review budgets and balances across accounts.',
      'Semak bajet dan baki semua akaun.',
    ),
  ],
  ProfileType.freelancer: [
    (
      'Clients',
      'Organise clients, retainers and proposals.',
      'Urus pelanggan, fi tetap dan cadangan.',
    ),
    (
      'Projects',
      'Log time and compare project fees with expenses.',
      'Catat masa dan bandingkan yuran dengan kos.',
    ),
    (
      'Finance',
      'Keep a reserve and reconcile client receipts.',
      'Sediakan rizab dan semak bayaran pelanggan.',
    ),
  ],
};

class Personalise extends StatelessWidget {
  const Personalise(this.profile, {super.key});
  final ProfileType profile;
  static void open(BuildContext context, ProfileType p) =>
      Navigator.of(context)
          .push(MaterialPageRoute<void>(builder: (_) => Personalise(p)));
  @override
  Widget build(BuildContext context) {
    final prefs = PrefScope.of(context)!;
    final tr = prefs.tr;
    final items = prefs.order(profile);
    final alarm = prefs.alarms[profile];
    return Scaffold(
      appBar: AppBar(title: Text(tr('Personalise'))),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  tr(profile.title),
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                Text(
                  prefs.bahasa
                      ? 'Pilihan untuk sesi ini'
                      : 'Preferences last until you sign out or reload.',
                ),
                SwitchListTile(
                  title: Text(tr('Dark appearance')),
                  value: prefs.dark,
                  onChanged: (v) => prefs.change(() => prefs.dark = v),
                ),
                SwitchListTile(
                  title: const Text('Bahasa Melayu'),
                  subtitle: const Text(
                    'Navigation, shortcuts and tour · Navigasi, pintasan dan lawatan',
                  ),
                  value: prefs.bahasa,
                  onChanged: (v) => prefs.change(() => prefs.bahasa = v),
                ),
                Card(
                  child: Column(
                    children: [
                      SwitchListTile(
                        title: Text(tr('Show shortcuts on Home')),
                        value: prefs.visible.contains(profile),
                        onChanged: (v) => prefs.change(() {
                          if (v) {
                            prefs.visible.add(profile);
                          } else {
                            prefs.visible.remove(profile);
                          }
                        }),
                      ),
                      for (final (i, index) in items.indexed)
                        ListTile(
                          leading: Icon(CentrePage.values[index].icon),
                          title: Text(tr(CentrePage.values[index].label)),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                tooltip: 'Move up',
                                onPressed: i == 0
                                    ? null
                                    : () => prefs.move(profile, i, i - 1),
                                icon: const Icon(Icons.arrow_upward_rounded),
                              ),
                              IconButton(
                                tooltip: 'Move down',
                                onPressed: i == items.length - 1
                                    ? null
                                    : () => prefs.move(profile, i, i + 1),
                                icon: const Icon(Icons.arrow_downward_rounded),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  tr('Reminders'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const Text(
                  'Reminders run while this session is open. System banners depend on browser support. No amounts appear in banners.',
                ),
                SwitchListTile(
                  title: const Text('Browser notifications'),
                  value: prefs.notifications,
                  onChanged: (v) async {
                    final enabled = v && await enableNotices();
                    if (!context.mounted) return;
                    prefs.change(() => prefs.notifications = enabled);
                    if (v && !enabled) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                            'Notifications unavailable. In-app reminders still work.',
                          ),
                        ),
                      );
                    }
                  },
                ),
                if (alarm != null)
                  Text(
                    'Review at ${TimeOfDay.fromDateTime(alarm).format(context)} · ${alarm.day}/${alarm.month}',
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.alarm),
                      label: const Text('Schedule review'),
                      onPressed: () async {
                        final time = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay.now(),
                        );
                        if (time == null || !context.mounted) return;
                        final now = DateTime.now();
                        var date = DateTime(
                          now.year,
                          now.month,
                          now.day,
                          time.hour,
                          time.minute,
                        );
                        if (!date.isAfter(now)) {
                          date = DateTime(
                            now.year,
                            now.month,
                            now.day + 1,
                            time.hour,
                            time.minute,
                          );
                        }
                        prefs.schedule(profile, date);
                      },
                    ),
                    if (alarm != null)
                      TextButton(
                        onPressed: () => prefs.schedule(profile, null),
                        child: Text(tr('Cancel')),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  tr('Quick tour'),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                for (final (i, step) in _tours[profile]!.indexed)
                  ListTile(
                    leading: CircleAvatar(child: Text('${i + 1}')),
                    title: Text(tr(step.$1)),
                    subtitle: Text(prefs.bahasa ? step.$3 : step.$2),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () {
                      final router = GoRouter.of(context);
                      Navigator.of(context).popUntil((r) => r.isFirst);
                      router.go(
                        AppRoutes.profileTab(
                          profile.name,
                          ['pay', 'track', 'plan'][i],
                        ),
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
}

class HomeShelf extends StatelessWidget {
  const HomeShelf(this.profile, {super.key});
  final ProfileType profile;
  @override
  Widget build(BuildContext context) {
    final prefs = PrefScope.of(context);
    if (prefs == null || !prefs.visible.contains(profile)) {
      return const SizedBox.shrink();
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final index in prefs.order(profile))
            ActionChip(
              avatar: Icon(CentrePage.values[index].icon),
              label: Text(prefs.tr(CentrePage.values[index].label)),
              onPressed: () =>
                  openCentre(context, profile, CentrePage.values[index]),
            ),
        ],
      ),
    );
  }
}

class SessionAlerts extends ConsumerWidget {
  const SessionAlerts(this.profile, {super.key});
  final ProfileType profile;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final prefs = PrefScope.of(context);
    if (prefs == null) return const SizedBox.shrink();
    final personal = profile == ProfileType.personal;
    if (backendMode && personal && prefs.target != null && prefs.hit == null) {
      final quote = ref.watch(marketProvider).value;
      if (quote != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (context.mounted) prefs.observe(quote);
        });
      }
    }
    final due = prefs.fired.contains(profile);
    final gold = personal && prefs.hit != null;
    if (!due && !gold) return const SizedBox.shrink();
    return Material(
      color: Theme.of(context).colorScheme.secondaryContainer,
      child: SafeArea(
        bottom: false,
        top: false,
        child: ListTile(
          leading: const Icon(Icons.notifications_active_outlined),
          title: Text(
            due
                ? 'Time for your ${profile.title} review'
                : 'Your gold price alert was reached',
          ),
          onTap: () => due
              ? openCentre(context, profile, CentrePage.reports)
              : openGold(context),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (due)
                IconButton(
                  tooltip: 'Snooze 10 minutes',
                  onPressed: () => prefs.schedule(
                    profile,
                    DateTime.now().add(const Duration(minutes: 10)),
                  ),
                  icon: const Icon(Icons.snooze),
                ),
              IconButton(
                tooltip: 'Dismiss',
                onPressed: () => due
                    ? prefs.schedule(profile, null)
                    : prefs.setTarget(null, true),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
