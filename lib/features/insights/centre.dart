import '../../app/preferences.dart';
import '../../auth/api_client.dart';
import '../../shared/widgets/fin_motion.dart';
import 'work_coach.dart';
import 'household.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_typography.dart';
import '../../finance/domain/centre.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import '../../finance/state/centre.dart';
import '../../shared/components/finsight_backdrop.dart';
import '../../shared/widgets/finsight_section_card.dart';
import 'reports.dart';
import 'vault.dart';

enum CentrePage {
  calendar('Calendar', Icons.calendar_month_outlined),
  alerts('Alerts', Icons.notifications_none_rounded),
  search('Search', Icons.search),
  reports('Reports', Icons.bar_chart_rounded),
  coach('Coach', Icons.auto_awesome_outlined),
  vault('Vault', Icons.folder_outlined);

  const CentrePage(this.label, this.icon);
  final String label;
  final IconData icon;
}

void openCentre(
  BuildContext context,
  ProfileType profile, [
  CentrePage section = CentrePage.calendar,
]) {
  Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => MoneyCentre(profile, initial: section),
    ),
  );
}

class MoneyCentre extends ConsumerStatefulWidget {
  const MoneyCentre(
    this.profile, {
    this.initial = CentrePage.calendar,
    super.key,
  });
  final ProfileType profile;
  final CentrePage initial;

  @override
  ConsumerState<MoneyCentre> createState() => _CentreState();
}

class _CentreState extends ConsumerState<MoneyCentre> {
  late CentrePage section = widget.initial;
  final controller = ScrollController();
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final provider = centreProvider(profile);
    final overview = ref.watch(provider);
    final unread = overview.value?.alerts.where((n) => !n.read).length ?? 0;
    return Scaffold(
      appBar: AppBar(
        title: Text(
          '${profile.title} · Money centre',
          style: AppTypography.title.onSurface(context),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh centre',
            icon: const Icon(Icons.refresh),
            onPressed: () {
              ref.invalidate(provider);
              ref.invalidate(vaultProvider(profile));
              ref.invalidate(searchProvider);
            },
          ),
        ],
      ),
      body: FinsightBackdrop(
        showBottomWaves: false,
        child: SafeArea(
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 760),
              child: FinReveal(
                destination: section,
                distance: 6,
                child: ListView(
                  controller: controller,
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final item in CentrePage.values)
                          ChoiceChip(
                            showCheckmark: false,
                            selectedColor: Theme.of(context)
                                .colorScheme
                                .primary,
                            avatar: Badge(
                              isLabelVisible:
                                  item == CentrePage.alerts && unread > 0,
                              child: Icon(
                                item.icon,
                                size: 18,
                                color: item == section
                                    ? Theme.of(context).colorScheme.onPrimary
                                    : Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            label: Text(
                              labelFor(context, item.label),
                              style: TextStyle(
                                color: item == section
                                    ? Theme.of(context).colorScheme.onPrimary
                                    : Theme.of(context).colorScheme.primary,
                              ),
                            ),
                            selected: section == item,
                            onSelected: (_) {
                              controller.jumpTo(0);
                              setState(() => section = item);
                            },
                          ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    if (section == CentrePage.search)
                      _Search(profile)
                    else if (section == CentrePage.vault)
                      VaultPanel(profile)
                    else
                      overview.when(
                        skipLoadingOnRefresh: false,
                        loading: () => const LinearProgressIndicator(),
                        error: (e, _) => Column(
                          children: [
                            TextButton(
                              onPressed: () => ref.invalidate(provider),
                              child: const Text(
                                'Could not load this profile · Retry',
                              ),
                            ),
                            if (e is ConnectionFailure)
                              FutureBuilder(
                                future: ref
                                    .read(centreRepository)
                                    .cached(profile),
                                builder: (context, s) {
                                  final snapshot = s.data;
                                  if (snapshot == null) {
                                    return const SizedBox.shrink();
                                  }
                                  return Column(
                                    children: [
                                      Text(
                                        'Offline · Read only · Saved ${snapshot.saved}',
                                      ),
                                      for (final group in [
                                        ('Alerts', snapshot.alerts),
                                        ('Calendar', snapshot.calendar),
                                      ])
                                        if (group.$2.isNotEmpty)
                                          ExpansionTile(
                                            title: Text(
                                              '${group.$1} · ${group.$2.length} saved',
                                            ),
                                            children: [
                                              for (final n in group.$2)
                                                ListTile(
                                                  title: Text(n.title),
                                                  subtitle: Text(
                                                    '${n.day} · ${n.detail}${n.amount == null ? "" : " · ${workMoney(n.amount!)}"}',
                                                  ),
                                                ),
                                            ],
                                          ),
                                      if (snapshot.coach.isNotEmpty)
                                        ExpansionTile(
                                          title: const Text(
                                            'Saved coach insights',
                                          ),
                                          children: [
                                            for (final a in snapshot.coach)
                                              ListTile(
                                                title: Text(a.question),
                                                subtitle: Text(a.answer),
                                              ),
                                          ],
                                        ),
                                      ScenarioExplorer(
                                        snapshot.report,
                                        key: ValueKey(profile),
                                      ),
                                      for (final m
                                          in snapshot.report.months.reversed)
                                        Card(
                                          child: ListTile(
                                            title: Text(m.month),
                                            subtitle: Text(
                                              'Income ${workMoney(m.incoming)}\nExpenses ${workMoney(m.outgoing)}\nNet ${workMoney(m.net)}',
                                            ),
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                          ],
                        ),
                        data: (data) => switch (section) {
                          CentrePage.calendar => _Agenda(data),
                          CentrePage.alerts => _Alerts(profile, data.alerts),
                          CentrePage.reports => ReportsPanel(data.report),
                          CentrePage.coach => _Coach(profile, data.coach),
                          _ => const SizedBox.shrink(),
                        },
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Coach extends StatelessWidget {
  const _Coach(this.profile, this.answers);
  final ProfileType profile;
  final List<Answer> answers;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 12,
    children: [
      Text('Financial Coach', style: AppTypography.headline.onSurface(context)),
      FilledButton.tonalIcon(
        icon: const Icon(Icons.insights),
        label: const Text('Coach scenarios'),
        onPressed: () => Navigator.of(context)
            .push(MaterialPageRoute<void>(builder: (_) => CoachLab(profile))),
      ),
      if (profile != ProfileType.personal)
        FilledButton.icon(
          icon: const Icon(Icons.forum_outlined),
          label: const Text('Ask Coach & explore scenarios'),
          onPressed: () => Navigator.of(
            context,
          ).push(MaterialPageRoute<void>(builder: (_) => WorkCoach(profile))),
        ),
      Text(
        'Calculated from ${profile.title} records only. No data is sent to an external model.',
      ),
      for (final a in answers)
        FinsightSectionCard(
          title: a.question,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(a.answer, style: AppTypography.subtitle.onSurface(context)),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                title: const Text('How this was calculated'),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final line in a.evidence)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(line),
                    ),
                ],
              ),
            ],
          ),
        ),
    ],
  );
}

class _Entry extends StatelessWidget {
  const _Entry(this.item, {this.action, this.showDay = true});
  final Notice item;
  final Widget? action;
  final bool showDay;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        if (showDay)
          Text(item.day, style: Theme.of(context).textTheme.bodySmall),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 4,
          children: [
            Text(item.title, style: AppTypography.subtitle.onSurface(context)),
            if (item.amount case final amount?)
              Text(
                workMoney(amount),
                style: AppTypography.subtitle
                    .onSurface(context)
                    .copyWith(color: AppColors.forest),
              ),
          ],
        ),
        Text(item.detail),
        ?action,
      ],
    ),
  );
}

class _Agenda extends StatefulWidget {
  const _Agenda(this.data);
  final CentreOverview data;
  @override
  State<_Agenda> createState() => _AgendaState();
}

class _AgendaState extends State<_Agenda> {
  String filter = 'All dates';
  int limit = 20;
  @override
  Widget build(BuildContext context) {
    final rows = widget.data.calendar;
    final months = {for (final e in rows) e.day.substring(0, 7)};
    if (!months.contains(filter)) filter = "All dates";
    final visible = rows
        .where((e) => filter == 'All dates' || e.day.startsWith(filter))
        .toList();
    final today = widget.data.today;
    return FinsightSectionCard(
      title: 'Financial calendar',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Today · $today · India time'),
          if (rows.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 16),
              child: Text('No open commitments in this profile.'),
            )
          else ...[
            DropdownButton<String>(
              isExpanded: true,
              value: filter,
              items: [
                for (final month in ['All dates', ...months])
                  DropdownMenuItem(value: month, child: Text(month)),
              ],
              onChanged: (m) => setState(() {
                filter = m!;
                limit = 20;
              }),
            ),
            for (int i = 0; i < visible.length && i < limit; i++) ...[
              if (i == 0 || visible[i].day != visible[i - 1].day)
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                    visible[i].day == today
                        ? 'Today'
                        : '${MaterialLocalizations.of(context).formatMediumDate(DateTime.parse(visible[i].day))} · ${visible[i].day.substring(0, 4)}',
                    style: AppTypography.title
                        .onSurface(context)
                        .copyWith(
                          color: visible[i].day.compareTo(today) < 0
                              ? AppColors.warningText
                              : Theme.of(context).colorScheme.primary,
                        ),
                  ),
                ),
              _Entry(visible[i], showDay: false),
              const Divider(height: 1),
            ],
            if (limit < visible.length)
              TextButton(
                onPressed: () => setState(() => limit += 20),
                child: const Text('Show more dates'),
              ),
          ],
        ],
      ),
    );
  }
}

class _Alerts extends ConsumerStatefulWidget {
  const _Alerts(this.profile, this.items);
  final ProfileType profile;
  final List<Notice> items;
  @override
  ConsumerState<_Alerts> createState() => _AlertsState();
}

class _AlertsState extends ConsumerState<_Alerts> {
  bool busy = false;
  bool onlyUnread = true;
  int limit = 20;
  Future<void> mark(String id) async {
    setState(() => busy = true);
    try {
      await ref.read(centreRepository).markRead(widget.profile, id);
      if (mounted) ref.invalidate(centreProvider(widget.profile));
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not mark this alert. Refresh and retry.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final alerts = widget.items.where((e) => !onlyUnread || !e.read).toList();
    return FinsightSectionCard(
      title: 'Notifications',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Unread only'),
            value: onlyUnread,
            onChanged: (v) => setState(() {
              onlyUnread = v;
              limit = 20;
            }),
          ),
          if (alerts.isEmpty)
            Text(onlyUnread ? 'You’re all caught up.' : 'No active alerts.'),
          for (final item in alerts.take(limit)) ...[
            _Entry(
              item,
              action: item.read
                  ? const Text('Read')
                  : TextButton.icon(
                      onPressed: busy ? null : () => mark(item.id),
                      icon: const Icon(Icons.done),
                      label: const Text('Mark as read'),
                    ),
            ),
            const Divider(height: 1),
          ],
          if (limit < alerts.length)
            TextButton(
              onPressed: () => setState(() => limit += 20),
              child: const Text('Show more alerts'),
            ),
        ],
      ),
    );
  }
}

class _Search extends ConsumerStatefulWidget {
  const _Search(this.profile);
  final ProfileType profile;
  @override
  ConsumerState<_Search> createState() => _SearchState();
}

class _SearchState extends ConsumerState<_Search> {
  final input = TextEditingController();
  String term = '';
  int page = 0;
  bool audit = false, allProfiles = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  void submit() {
    FocusScope.of(context).unfocus();
    setState(() {
      term = input.text.trim();
      page = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final provider = searchProvider((
      profile: widget.profile,
      term: term,
      page: page,
      audit: audit,
    ));
    return FinsightSectionCard(
      title: 'Search ${widget.profile.title}',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          TextField(
            controller: input,
            maxLength: 100,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              labelText: 'Name, category or reference',
              helperText: 'Try “show transactions last month”',
              counterText: '',
              prefixIcon: ValueListenableBuilder<TextEditingValue>(
                valueListenable: input,
                builder: (_, value, _) => value.text.isEmpty
                    ? const Icon(Icons.manage_search_rounded)
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          input.clear();
                          submit();
                        },
                        icon: const Icon(Icons.close_rounded),
                      ),
              ),
              suffixIcon: IconButton(
                tooltip: 'Find records',
                onPressed: submit,
                icon: const Icon(Icons.search),
              ),
            ),
            onSubmitted: (_) => submit(),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Audit history'),
            subtitle: Text(
              audit
                  ? 'Latest changes and recorded events by update date.'
                  : 'Results by transaction or scheduled date.',
            ),
            value: audit,
            onChanged: (v) {
              audit = v;
              submit();
            },
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Include my other profiles'),
            subtitle: const Text(
              'Shows up to 20 matches per other profile for this search.',
            ),
            value: allProfiles,
            onChanged: (v) => setState(() {
              allProfiles = v;
              page = 0;
            }),
          ),
          if (allProfiles && term.isNotEmpty)
            for (final p in ProfileType.values.where(
              (p) => p != widget.profile,
            ))
              _OtherResults((profile: p, term: term, page: 0, audit: audit)),
          if (allProfiles)
            Text(
              widget.profile.title,
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ref
              .watch(provider)
              .when(
                loading: () => const LinearProgressIndicator(),
                error: (_, _) => TextButton(
                  onPressed: () => ref.invalidate(provider),
                  child: const Text('Search failed · Retry'),
                ),
                data: (result) => Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (term.isNotEmpty) Text('Results for “$term”'),
                    if (result.items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        child: Text(
                          term.isEmpty ? 'No records yet.' : 'No matching records. Try a shorter name or a different date.',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    if (result.more || page > 0)
                      Row(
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
                            onPressed: result.more
                                ? () => setState(() => page++)
                                : null,
                            icon: const Icon(Icons.chevron_right),
                          ),
                        ],
                      ),
                    for (final item in result.items) ...[
                      _Entry(item),
                      const Divider(height: 1),
                    ],
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

class _OtherResults extends ConsumerWidget {
  const _OtherResults(this.query);
  final Lookup query;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = searchProvider(query);
    return ref
        .watch(provider)
        .when(
          loading: () => const LinearProgressIndicator(),
          error: (_, _) => TextButton(
            onPressed: () => ref.invalidate(provider),
            child: Text('Retry ${query.profile.title}'),
          ),
          data: (result) => ExpansionTile(
            title: Text(
              '${query.profile.title} · ${result.items.length}${result.more ? "+" : ""}',
            ),
            children: [
              for (final n in result.items) _Entry(n),
              if (result.more)
                const Text('Switch to this profile to browse all pages.'),
            ],
          ),
        );
  }
}
