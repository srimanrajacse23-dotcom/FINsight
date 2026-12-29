import 'personalise.dart';
import '../../shared/widgets/fin_feedback.dart';
import '../../finance/state/business.dart';
import '../../finance/state/studio.dart';
import '../../finance/state/centre.dart';
import '../insights/centre.dart';
import '../studio/workspace.dart';
import '../business/workspace.dart';
import '../payments/hub.dart';
import "../planner/register.dart";

import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_typography.dart';
import '../../finance/domain/money.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/work.dart';
import '../../shared/navigation/dashboard_tab.dart';
import 'work_trend.dart';
import '../../shared/widgets/finsight_section_card.dart';

class WorkScreen extends ConsumerStatefulWidget {
  const WorkScreen({
    required this.profile,
    required this.tab,
    this.highlights,
    super.key,
  });
  final Widget? highlights;
  final ProfileType profile;
  final DashboardTab tab;
  @override
  ConsumerState<WorkScreen> createState() => _WorkState();
}

class _WorkState extends ConsumerState<WorkScreen> {
  int page = 0;
  ProfileType get profile => widget.profile;
  DashboardTab get tab => widget.tab;
  @override
  Widget build(BuildContext context) {
    final provider = page == 0
        ? workProvider(profile)
        : workPageProvider((profile, page));
    return ref
        .watch(provider)
        .when(
          skipLoadingOnRefresh: false,
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(provider),
              child: const Text('Profile unavailable · Retry'),
            ),
          ),
          data: (book) {
            final sales = book.entries.where((e) => (e.remaining ?? 0) > 0);
            void open(String action, {WorkEntry? sale}) {
              showDialog<void>(
                context: context,
                animationStyle: finModalMotion(context),
                barrierDismissible: false,
                builder: (_) => _Record(book, action, sale),
              );
            }

            Widget action(String label, IconData icon, VoidCallback run) =>
                FilledButton.tonalIcon(
                  onPressed: run,
                  icon: Icon(icon),
                  label: Text(label),
                );
            Widget activity(WorkEntry e) => FinsightSectionCard(
              title: e.label,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${e.day} · ${e.kind} · ${workMoney(e.amount)}'),
                  if (e.remaining != null)
                    Text('Refundable · ${workMoney(e.remaining!)}'),
                  if ((e.remaining ?? 0) > 0)
                    TextButton(
                      onPressed: () => open('refund', sale: e),
                      child: const Text('Record refund'),
                    ),
                ],
              ),
            );
            return Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 740),
                child: ListView(
                  key: ValueKey(page),
                  padding: const EdgeInsets.all(18),
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            tab == DashboardTab.home
                                ? profile.focus
                                : '${profile.title} · ${tab.label}',
                            style: AppTypography.headline.onSurface(context),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Refresh',
                          onPressed: () => ref.invalidate(provider),
                          icon: const Icon(Icons.refresh),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (widget.highlights == null &&
                        profile == ProfileType.business) ...[
                      action(
                        'Business books · Invoices & reports',
                        Icons.menu_book_outlined,
                        () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => const BusinessWorkspace(),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (widget.highlights == null &&
                        (profile == ProfileType.freelancer ||
                            profile == ProfileType.merchant)) ...[
                      action(
                        profile == ProfileType.freelancer
                            ? 'Freelance studio · Projects & invoices'
                            : 'Retail desk · Stock & sales',
                        profile == ProfileType.freelancer
                            ? Icons.work_outline
                            : Icons.store_outlined,
                        () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ScaffoldMessenger(
                              child: StudioWorkspace(profile),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (tab == DashboardTab.home) HomeShelf(profile),
                    WorkBalance(book),
                    const SizedBox(height: 14),
                    ...<Widget>[
                      ?widget.highlights,
                      if (tab == DashboardTab.home)
                        action(
                          'Money centre · Alerts, calendar & reports',
                          Icons.calendar_month_outlined,
                          () => openCentre(context, profile),
                        ),
                      if (tab == DashboardTab.coach)
                        action(
                          'Ask about my ${profile.title} records',
                          Icons.fact_check_outlined,
                          () => openCentre(context, profile, CentrePage.coach),
                        ),
                      if (tab == DashboardTab.home ||
                          tab == DashboardTab.plan ||
                          tab == DashboardTab.coach)
                        RegisterLink(profile),
                      if (tab == DashboardTab.home ||
                          tab == DashboardTab.pay) ...[
                        if (tab == DashboardTab.pay &&
                            profile == ProfileType.merchant)
                          action(
                            'Received payments',
                            Icons.south_west,
                            () => incoming(context, true),
                          ),
                        if (tab == DashboardTab.pay &&
                            profile == ProfileType.merchant)
                          action(
                            'Receive by QR',
                            Icons.qr_code,
                            () => receiveCode(context, ref, merchant: true),
                          ),
                        action(
                          'Record ${profile.credit.toLowerCase()}',
                          Icons.add_circle_outline,
                          () => open(profile.credit.toLowerCase()),
                        ),
                        if (profile != ProfileType.merchant)
                          action(
                            'Record ${profile.debit.toLowerCase()}',
                            Icons.remove_circle_outline,
                            () => open(profile.debit.toLowerCase()),
                          ),
                        const Text('Record keeping only · No funds move.'),
                        if (profile == ProfileType.merchant)
                          Text(
                            'Today’s net sales · ${workMoney(book.daily)}',
                            style: AppTypography.title.onSurface(context),
                          ),
                        if (tab == DashboardTab.home) ...[
                          FinsightSectionCard(
                            title: 'Monthly target',
                            child: Text(book.goalStatus),
                          ),
                          Text(
                            'Latest activity',
                            style: AppTypography.title.onSurface(context),
                          ),
                          if (book.entries.isEmpty) Text(book.evidence),
                          for (final e in book.entries.take(3)) activity(e),
                        ] else if (profile == ProfileType.merchant) ...[
                          Text(
                            'Refund a sale',
                            style: AppTypography.title.onSurface(context),
                          ),
                          OutlinedButton.icon(
                            icon: const Icon(Icons.search),
                            label: const Text('Search all sales'),
                            onPressed: () async {
                              final sale = await showDialog<WorkEntry>(
                                context: context,
                                animationStyle: finModalMotion(context),
                                builder: (_) => const _SearchSales(),
                              );
                              if (sale != null && context.mounted) {
                                open('refund', sale: sale);
                              }
                            },
                          ),
                          if (sales.isEmpty)
                            const Text('No refundable sales on this page.'),
                          for (final sale in sales) activity(sale),
                        ] else
                          FinsightSectionCard(
                            title: profile == ProfileType.business
                                ? 'Cash flow'
                                : 'Client payments',
                            child: Text(book.evidence),
                          ),
                      ],
                      if (tab == DashboardTab.track) ...[
                        FinsightSectionCard(
                          title: 'Six-month history',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 10,
                            children: [
                              for (final m in book.months)
                                Text(
                                  '${m.month} · Net ${workMoney(m.net)}\n${profile.credit}s ${workMoney(m.incoming)} · ${profile.debit}s ${workMoney(m.outgoing)}',
                                ),
                            ],
                          ),
                        ),
                        Text(
                          'All activity',
                          style: AppTypography.title.onSurface(context),
                        ),
                        if (book.entries.isEmpty)
                          const Text('No activity recorded.'),
                        for (final e in book.entries) activity(e),
                      ],
                      if ((tab == DashboardTab.track ||
                              (profile == ProfileType.merchant &&
                                  tab == DashboardTab.pay)) &&
                          (book.more || page > 0))
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            IconButton(
                              tooltip: 'Previous page',
                              onPressed: page == 0
                                  ? null
                                  : () => setState(() => page--),
                              icon: const Icon(Icons.chevron_left),
                            ),
                            Text('Page ${page + 1}'),
                            IconButton(
                              tooltip: 'Next page',
                              onPressed: book.more
                                  ? () => setState(() => page++)
                                  : null,
                              icon: const Icon(Icons.chevron_right),
                            ),
                          ],
                        ),
                      if (tab == DashboardTab.plan) ...[
                        FinsightSectionCard(
                          title: '${profile.goal} target',
                          child: Text(book.goalStatus),
                        ),
                        action(
                          'Set monthly target',
                          Icons.flag_outlined,
                          () => open('target'),
                        ),
                        if (profile == ProfileType.business) ...[
                          FinsightSectionCard(
                            title: 'Business access · Owner',
                            child: Text(
                              book.viewer == null
                                  ? 'Only you can view this business.'
                                  : 'Read-only viewer · ${book.viewer}',
                            ),
                          ),
                          action(
                            book.viewer == null
                                ? 'Add viewer'
                                : 'Revoke access',
                            Icons.people_outline,
                            () =>
                                open(book.viewer == null ? 'viewer' : 'revoke'),
                          ),
                          Text(
                            'Shared with me',
                            style: AppTypography.title.onSurface(context),
                          ),
                          if (book.shared.isEmpty)
                            const Text('No shared totals.'),
                          for (final (name, net) in book.shared)
                            FinsightSectionCard(
                              title: name,
                              child: Text(
                                'Read only · Monthly net ${workMoney(net)}',
                              ),
                            ),
                        ] else
                          FinsightSectionCard(
                            title: 'Planning context',
                            child: Text(book.evidence),
                          ),
                      ],
                      if (tab == DashboardTab.coach) ...[
                        FinsightSectionCard(
                          title: profile.focus,
                          child: Text(book.evidence),
                        ),
                        FinsightSectionCard(
                          title: 'How close am I to my target?',
                          child: Text(book.goalStatus),
                        ),
                        const Text(
                          'Calculated from this profile only. Missing months count as zero recorded activity.',
                        ),
                      ],
                    ].expand((w) => [w, const SizedBox(height: 12)]),
                  ],
                ),
              ),
            );
          },
        );
  }
}

class _Record extends ConsumerStatefulWidget {
  const _Record(this.book, this.action, this.sale);
  final WorkBook book;
  final String action;
  final WorkEntry? sale;
  @override
  ConsumerState<_Record> createState() => _RecordState();
}

class _RecordState extends ConsumerState<_Record> {
  final amount = TextEditingController(), label = TextEditingController();
  late String day = widget.book.today;
  final id = List.generate(
    4,
    (_) => Random.secure().nextInt(1 << 30).toRadixString(16).padLeft(8, '0'),
  ).join();
  bool busy = false;
  String? error;
  @override
  void dispose() {
    amount.dispose();
    label.dispose();
    super.dispose();
  }

  bool get sharing => widget.action == 'viewer' || widget.action == 'revoke';
  bool get entry => !sharing && widget.action != 'target';
  Future<void> save() async {
    if (busy) return;
    final value = parseAmount(amount.text);
    final name = label.text.trim();
    if (!sharing && value == null) {
      setState(
        () => error = 'Enter a positive INR amount with up to two decimals.',
      );
      return;
    }
    if ((entry || widget.action == 'viewer') && name.isEmpty) {
      setState(() => error = 'Complete the required field.');
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final repo = ref.read(workRepositoryProvider);
      final p = widget.book.profile;
      if (sharing) {
        await repo.viewer(widget.action == 'viewer' ? name : null);
      } else if (entry) {
        await repo.post(
          p,
          id,
          widget.action,
          name,
          value!.minor,
          day,
          widget.sale?.id,
        );
      } else {
        await repo.target(p, value!.minor);
      }
      if (mounted) {
        ref.invalidate(workProvider(p));
        ref.invalidate(centreProvider(p));
        ref.invalidate(searchProvider);
        if (p == ProfileType.business) {
          ref.invalidate(businessBooksProvider);
        } else {
          ref.invalidate(studioProvider(p));
        }
        ref.invalidate(workPageProvider);
        Navigator.pop(context);
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          busy = false;
          error = e is StateError ? e.message : 'Could not save. Try again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      sharing
          ? (widget.action == 'viewer'
                ? 'Share monthly net'
                : 'Revoke viewer access?')
          : entry
          ? 'Record ${widget.action}'
          : 'Monthly target',
    ),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        if (widget.sale != null)
          Text(
            '${widget.sale!.label} · Up to ${workMoney(widget.sale!.remaining!)}',
          ),
        if (sharing)
          Text(
            widget.action == 'viewer'
                ? 'This registered user will see your name and current Business monthly net until revoked. Check the email before sharing.'
                : widget.book.viewer!,
          ),
        if (entry || widget.action == 'viewer')
          TextField(
            controller: label,
            enabled: !busy,
            maxLength: 100,
            decoration: InputDecoration(
              labelText: sharing
                  ? 'Viewer email'
                  : widget.action == 'refund'
                  ? 'Refund reason'
                  : widget.book.profile == ProfileType.freelancer &&
                        widget.action == 'receipt'
                  ? 'Client or invoice'
                  : 'Description',
            ),
          ),
        if (!sharing)
          TextField(
            controller: amount,
            enabled: !busy,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Amount (INR)'),
          ),
        if (entry)
          TextButton.icon(
            icon: const Icon(Icons.calendar_today_outlined),
            label: Text(day),
            onPressed: busy
                ? null
                : () async {
                    final date = await showDatePicker(
                      context: context,
                      initialDate: DateTime.parse(day),
                      firstDate: DateTime.parse(
                        widget.sale?.day ?? '1900-01-01',
                      ),
                      lastDate: DateTime.parse(widget.book.today),
                    );
                    if (mounted && date != null) {
                      setState(
                        () => day = date.toIso8601String().split('T').first,
                      );
                    }
                  },
          ),
        if (error != null)
          Text(
            error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: busy ? null : () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: busy ? null : save,
        child: Text(
          busy
              ? 'Saving…'
              : sharing
              ? (widget.action == 'viewer' ? 'Share' : 'Revoke')
              : 'Save',
        ),
      ),
    ],
  );
}

class _SearchSales extends ConsumerStatefulWidget {
  const _SearchSales();
  @override
  ConsumerState<_SearchSales> createState() => _SearchState();
}

class _SearchState extends ConsumerState<_SearchSales> {
  String term = '';
  bool busy = false;
  int page = 0;
  String? error;
  ({List<WorkEntry> items, bool more})? results;
  Future<void> search(int index) async {
    if (term.trim().isEmpty || busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final data = await ref
          .read(workRepositoryProvider)
          .lookup(term.trim(), index);
      if (mounted) {
        setState(() {
          results = data;
          page = index;
        });
      }
    } catch (_) {
      if (mounted) setState(() => error = 'Unable to load sales. Try again.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Find a refundable sale'),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            autofocus: true,
            maxLength: 100,
            enabled: !busy,
            onChanged: (v) => setState(() {
              term = v;
              results = null;
            }),
            onSubmitted: (_) => search(0),
            decoration: const InputDecoration(
              labelText: 'Label, reference or YYYY-MM-DD',
            ),
          ),
          if (busy) const LinearProgressIndicator(),
          if (error != null) Text(error!),
          if (results case final data?) ...[
            if (data.items.isEmpty)
              const Text('No refundable sales match this search.'),
            for (final r in data.items)
              ListTile(
                title: Text(r.label),
                subtitle: Text(
                  '${r.day} · ${workMoney(r.remaining!)} remaining\n${r.id}',
                ),
                onTap: busy ? null : () => Navigator.pop(context, r),
              ),
            Wrap(
              children: [
                if (page > 0)
                  TextButton(
                    onPressed: busy ? null : () => search(page - 1),
                    child: const Text('Previous'),
                  ),
                if (data.more)
                  TextButton(
                    onPressed: busy ? null : () => search(page + 1),
                    child: const Text('Next'),
                  ),
              ],
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
      FilledButton(
        onPressed: busy || term.trim().isEmpty ? null : () => search(0),
        child: const Text('Search'),
      ),
    ],
  );
}
