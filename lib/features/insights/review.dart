import '../../shared/widgets/fin_feedback.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/session.dart';
import '../../finance/domain/centre.dart';
import '../../finance/domain/profile.dart';
import '../../finance/domain/work.dart';
import '../../finance/domain/money.dart';
import '../../finance/state/centre.dart';
import '../business/print_stub.dart'
    if (dart.library.js_interop) '../business/print_web.dart';
import 'centre.dart';

String _iso(DateTime d) => d.toIso8601String().substring(0, 10);

class ReviewBoard extends ConsumerStatefulWidget {
  const ReviewBoard(this.profile, {super.key});
  final ProfileType profile;
  @override
  ConsumerState<ReviewBoard> createState() => _Board();
}

class _Board extends ConsumerState<ReviewBoard> {
  ProfileType get p => widget.profile;
  BoardLayout get layout => ref.read(boardProvider(p));
  DateTimeRange? period;
  bool masked = false, dark = false, presenting = false;
  String? group;
  String cash(int v) => masked ? '••••' : workMoney(v);
  Widget loading() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const LinearProgressIndicator(semanticsLabel: 'Preparing your review'),
      for (final h in [130, 220, 160])
        Card(child: SizedBox(height: h.toDouble())),
    ],
  );
  Widget retry(VoidCallback action) => Center(
    child: TextButton.icon(
      onPressed: action,
      icon: const Icon(Icons.refresh),
      label: const Text('Check the connection and dates · Retry'),
    ),
  );
  @override
  Widget build(BuildContext context) {
    final view = ref.watch(centreProvider(p));
    ref.watch(boardProvider(p));
    return Theme(
      data: dark
          ? ThemeData(
              colorScheme: ColorScheme.fromSeed(
                seedColor: Colors.teal,
                brightness: Brightness.dark,
              ),
            )
          : Theme.of(context),
      child: Builder(
        builder: (context) => Scaffold(
          appBar: AppBar(
            title: Text('${p.title} review'),
            actions: [
              if (ref.watch(sessionProvider).value?['simulation'] == true)
                IconButton(
                  tooltip: presenting ? 'End presentation' : 'Present review',
                  onPressed: () => setState(() => presenting = !presenting),
                  icon: Icon(
                    presenting ? Icons.close_fullscreen : Icons.slideshow,
                  ),
                ),
              IconButton(
                tooltip: 'Review theme',
                onPressed: () => setState(() => dark = !dark),
                icon: Icon(
                  dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                ),
              ),
              IconButton(
                tooltip: masked ? 'Reveal figures' : 'Mask figures',
                onPressed: () => setState(() => masked = !masked),
                icon: Icon(
                  masked ? Icons.visibility_off : Icons.visibility_outlined,
                ),
              ),
              IconButton(
                tooltip: 'Refresh review',
                onPressed: () {
                  ref.invalidate(centreProvider(p));
                  ref.invalidate(reviewProvider);
                },
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 780),
              child: view.when(
                loading: loading,
                error: (_, _) => retry(() => ref.invalidate(centreProvider(p))),
                data: (v) {
                  final today = DateTime.parse(v.today);
                  final range =
                      period ??
                      DateTimeRange(
                        start: DateTime(today.year, today.month),
                        end: today,
                      );
                  final q = (
                    profile: p,
                    start: _iso(range.start),
                    end: _iso(range.end),
                  );
                  return ref
                      .watch(reviewProvider(q))
                      .when(
                        loading: loading,
                        error: (_, _) => retry(() {
                          setState(() => period = null);
                          ref.invalidate(reviewProvider(q));
                        }),
                        data: (r) => board(v, r, q, today),
                      );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  void go(CentrePage page) {
    setState(() => layout.visit(page.name));
    openCentre(context, p, page);
  }

  Widget board(CentreOverview v, Review r, ReviewQuery q, DateTime today) {
    final user = ref.watch(sessionProvider).value;
    final demo = user?['simulation'] == true;
    final year = today.year - (today.month < 4 ? 1 : 0);
    final pages = [...CentrePage.values]
      ..sort((a, b) => score(b).compareTo(score(a)));
    final day = r.days[v.today];
    final heading = '${q.start} – ${q.end}';
    return ReorderableListView.builder(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 44),
      buildDefaultDragHandles: false,
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (presenting)
            Text(
              '${p.title}  /  Demonstration',
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 22),
            )
          else
            Text(
              'Hello, ${user?["name"] ?? "there"}',
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
            ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: const LinearGradient(
                colors: [Color(0xff063c33), Color(0xff087450)],
                end: Alignment.bottomRight,
              ),
            ),
            child: DefaultTextStyle(
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14,
                height: 1.45,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('NET CASH FLOW   ·   $heading'),
                  TweenAnimationBuilder<int>(
                    key: ValueKey((q, masked)),
                    tween: IntTween(begin: 0, end: r.net),
                    duration: MediaQuery.disableAnimationsOf(context)
                        ? Duration.zero
                        : const Duration(milliseconds: 420),
                    builder: (_, n, _) => Text(
                      cash(n),
                      style: const TextStyle(
                        fontSize: 29,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text('${cash(r.change)} change vs period from ${r.previous}'),
                  if (q.end == v.today)
                    Text(
                      'Today  ·  ${day?.count ?? 0} movements  ·  ${cash((day?.incoming ?? 0) - (day?.outgoing ?? 0))}',
                    ),
                ],
              ),
            ),
          ),
          if (!presenting) ...[
            const SizedBox(height: 8),
            Wrap(
              runSpacing: 6,
              spacing: 6,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.date_range, size: 18),
                  label: const Text('Dates'),
                  onPressed: () async {
                    final chosen = await showDateRangePicker(
                      context: context,
                      firstDate: DateTime(2000),
                      lastDate: today,
                      initialDateRange: period,
                    );
                    if (!mounted || chosen == null) return;
                    if (chosen.duration.inDays > 365) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Choose up to 366 days.')),
                      );
                      return;
                    }
                    setState(() {
                      period = chosen;
                      group = null;
                    });
                  },
                ),
                ActionChip(
                  label: const Text('Month'),
                  onPressed: () => setState(() => period = null),
                ),
                for (final y in [year, year - 1])
                  ActionChip(
                    label: Text('FY $y'),
                    onPressed: () => setState(
                      () => period = DateTimeRange(
                        start: DateTime(y, 4),
                        end: y == year ? today : DateTime(y + 1, 3, 31),
                      ),
                    ),
                  ),
                if (canPrint && !masked)
                  ActionChip(
                    label: const Text('Preview PDF'),
                    onPressed: () => preview(r, heading, demo),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final page in pages)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: InputChip(
                        label: Text(page.label),
                        avatar: Icon(page.icon, size: 16),
                        onPressed: () => go(page),
                        deleteButtonTooltipMessage: 'Pin or unpin',
                        deleteIcon: Icon(
                          layout.pinned.contains(page.name)
                              ? Icons.star
                              : Icons.star_border,
                        ),
                        onDeleted: () => setState(() {
                          if (!layout.pinned.add(page.name)) {
                            layout.pinned.remove(page.name);
                          }
                        }),
                      ),
                    ),
                ],
              ),
            ),
            Text(
              'Star favourites • recent tools move forward • drag cards to reorder',
              style: const TextStyle(fontSize: 12),
            ),
          ],
          if (r.days.isEmpty)
            const ListTile(
              leading: Icon(Icons.spa_outlined),
              title: Text(
                'No posted movements in these dates. Try a wider range.',
              ),
            ),
        ],
      ),
      itemCount: layout.sections.length,
      onReorderItem: (i, j) {
        final before = layout.sections.toList();
        setState(() => layout.move(i, j));
        ScaffoldMessenger.of(context)
          ..removeCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: const Text('Review updated'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () {
                  if (mounted) {
                    setState(() {
                      layout.sections
                        ..clear()
                        ..addAll(before);
                    });
                  }
                },
              ),
            ),
          );
      },
      itemBuilder: (_, i) {
        final title = layout.sections[i];
        void collapse() {
          setState(() {
            if (!layout.collapsed.add(title)) {
              layout.collapsed.remove(title);
            }
          });
        }

        return GestureDetector(
          key: ValueKey(title),
          onHorizontalDragEnd: presenting
              ? null
              : (details) {
                  if ((details.primaryVelocity ?? 0).abs() > 300) {
                    collapse();
                  }
                },
          child: Card(
            margin: const EdgeInsets.symmetric(vertical: 7),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      if (!presenting)
                        IconButton(
                          tooltip: layout.collapsed.contains(title)
                              ? 'Expand card'
                              : 'Collapse card',
                          onPressed: collapse,
                          icon: Icon(
                            layout.collapsed.contains(title)
                                ? Icons.expand_more
                                : Icons.expand_less,
                          ),
                        ),
                      if (!presenting)
                        ReorderableDragStartListener(
                          index: i,
                          child: const Padding(
                            padding: EdgeInsets.all(10),
                            child: Icon(Icons.drag_handle),
                          ),
                        ),
                    ],
                  ),
                  if (layout.collapsed.contains(title) && !presenting)
                    const SizedBox.shrink()
                  else if (presenting && title == 'What if?')
                    const Text('End presentation to edit scenarios.')
                  else
                    ...section(title, v, r, q),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  int score(CentrePage page) =>
      (layout.pinned.contains(page.name) ? 100 : 0) +
      (layout.recent.contains(page.name)
          ? 10 - layout.recent.indexOf(page.name)
          : 0);
  Future<void> preview(Review r, String heading, bool demo) async {
    final title = '${demo ? "DEMO · " : ""}${p.title} cash statement';
    final lines = [
      heading,
      'Inflow   ${cash(r.incoming)}',
      'Outflow   ${cash(r.outgoing)}',
      'Net   ${cash(r.net)}',
      'Comparison from ${r.previous}   ${cash(r.priorIn - r.priorOut)}',
      for (final e in r.groups.entries) '${e.key}   ${cash(e.value)}',
      'Posted cash only · INR · India time · unaudited',
    ];
    await showDialog<void>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(title),
        content: Text(lines.join('\n\n')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Close'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              printSheet(title, lines);
            },
            child: const Text('Print or save PDF'),
          ),
        ],
      ),
    );
  }

  List<Widget> section(
    String title,
    CentreOverview v,
    Review r,
    ReviewQuery q,
  ) {
    final max = [
      r.incoming.abs(),
      r.outgoing.abs(),
      r.net.abs(),
      1,
    ].reduce(math.max);
    final entries = r.groups.entries.where((e) => e.value > 0).toList();
    final days = r.days.keys.toList()..sort();
    final a = layout.drafts['amount'] ?? '';
    final hours = int.tryParse(layout.drafts['hours'] ?? '') ?? 0;
    final n = parseAmount(a)?.minor;
    switch (title) {
      case 'Cash flow':
        return [
          if (!masked && r.net > 0 && r.priorIn <= r.priorOut && r.priorOut > 0)
            const ListTile(
              leading: Icon(Icons.celebration_outlined),
              title: Text('Back to positive cash flow'),
            ),
          if (!masked && r.net < 0)
            Text(
              'Outflows exceed inflows by ${cash(-r.net)}. Review Spending below.',
            ),

          if (!masked && r.days.isNotEmpty) ...[
            SizedBox(
              height: 100,
              child: CustomPaint(painter: _Waterfall(r.incoming, r.net)),
            ),
            const Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: [Text('Inflow'), Text('Outflow'), Text('Net')],
            ),
            const SizedBox(height: 16),
          ],
          const Text('Selected period  /  previous period'),
          for (final row in [
            ('In', r.incoming, r.priorIn),
            ('Out', r.outgoing, r.priorOut),
            ('Net', r.net, r.priorIn - r.priorOut),
          ]) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text('${row.$1}   ${cash(row.$2)}   /   ${cash(row.$3)}'),
            ),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: row.$2.abs() / max),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 350),
              builder: (_, x, _) => FinMeter(
                value: x,
                color: row.$1 == 'Out' || row.$2 < 0
                    ? Colors.deepOrange
                    : Colors.teal,
                minHeight: 7,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
          ],
        ];
      case 'Evaluation':
        final closed = v.report.months.skip(1).toList();
        final score = consistency(closed);
        return [
          const Text(
            'Completed months • three-month baseline against actual net cash flow. Gaps are skipped.',
          ),
          if (score != null && p == ProfileType.freelancer)
            Text(
              'Income consistency · $score/100 (100 = equal monthly receipts)',
            ),
          if (rollingChecks(closed).isEmpty)
            const Text('Four consecutive active months needed.')
          else
            for (final item in rollingChecks(closed))
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(item.month),
                subtitle: Text(
                  'Estimate ${cash(item.estimate)}  /  Actual ${cash(item.actual)}',
                ),
              ),
          const Text(
            'Limited evidence • at most two tests from the six-month view.',
          ),
        ];
      case 'Spotlight':
        return [
          const Text('Current position & history • independent of date filter'),
          if (masked)
            const Text('Figures hidden')
          else ...[
            for (final f in r.facts.take(6))
              Padding(padding: const EdgeInsets.only(top: 10), child: Text(f)),
            if (r.facts.length > 6)
              ExpansionTile(
                title: const Text('More details'),
                children: [
                  for (final f in r.facts.skip(6)) ListTile(title: Text(f)),
                ],
              ),
            if (r.facts.isEmpty)
              const Text('Add records to build your profile insights.'),
            for (final f in r.repeats.take(5))
              Text('$f • selected and previous periods'),
          ],
        ];
      case 'Calendar':
        return [
          for (final e in v.calendar.take(4))
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(masked ? e.kind : e.title),
              subtitle: Text(e.day),
              onTap: () => go(CentrePage.calendar),
            ),
          TextButton(
            onPressed: () => go(CentrePage.calendar),
            child: const Text('Open full timeline'),
          ),
        ];
      case 'Spending':
        return [
          if (entries.isNotEmpty && !masked)
            Center(
              child: CustomPaint(
                painter: _Ring(entries.map((e) => e.value).toList()),
                size: const Size.square(112),
              ),
            ),
          for (final e in r.groups.entries.take(8))
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                Icons.circle,
                size: 14,
                color: entries.indexWhere((x) => x.key == e.key) < 0
                    ? Colors.grey
                    : _Ring.color(entries.indexWhere((x) => x.key == e.key)),
              ),
              title: Text(masked ? "Category" : e.key),
              subtitle: Text(cash(e.value)),
              onTap: () =>
                  setState(() => group = group == e.key ? null : e.key),
              selected: group == e.key,
            ),
          if (group != null &&
              r.groups.containsKey(group) &&
              r.outgoing > 0 &&
              !masked)
            Text(
              '$group · ${100 * r.groups[group]! ~/ r.outgoing}% of net outflows',
            ),
          const Text(
            'Ring shows positive category totals. Credits reduce net spending.',
          ),
        ];
      case 'Activity':
        return [
          const Text(
            'Active days • darker tiles mean more movements. Tap for details.',
          ),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              for (final d in days)
                InkWell(
                  onTap: () => showDialog<void>(
                    context: context,
                    animationStyle: finModalMotion(context),
                    builder: (ctx) => AlertDialog(
                      title: Text(d),
                      content: Text(
                        '${r.days[d]!.count} movements\nIn  ${cash(r.days[d]!.incoming)}\nOut  ${cash(r.days[d]!.outgoing)}',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(ctx),
                          child: const Text('Done'),
                        ),
                      ],
                    ),
                  ),
                  child: Container(
                    width: 46,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9),
                      color: Colors.teal.withValues(
                        alpha: math.min(.5, .08 * r.days[d]!.count),
                      ),
                    ),
                    child: Text(
                      d.substring(5),
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
            ],
          ),
          if (p == ProfileType.merchant)
            ExpansionTile(
              title: const Text('Sales by weekday and hour'),
              children: [
                for (final e in r.weekdays.entries)
                  Text(
                    '${["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"][e.key - 1]} · ${cash(e.value)}',
                  ),
                if (r.hours.isEmpty)
                  const Text(
                    'No timed sales. Day-only records excluded from hours.',
                  ),
                for (final e in r.hours.entries)
                  Text('${e.key} · ${cash(e.value)}'),
              ],
            ),
        ];
      case 'What if?':
        if (masked) {
          return [const Text('Reveal figures to edit this scenario.')];
        }
        return [
          if (p == ProfileType.business) ...[
            if (r.gap != null) ...[
              TextFormField(
                initialValue: layout.drafts['inventoryDays'],
                decoration: const InputDecoration(
                  labelText: 'Average days in inventory',
                ),
                keyboardType: TextInputType.number,
                onChanged: (v) =>
                    setState(() => layout.drafts['inventoryDays'] = v),
              ),
              if (int.tryParse(layout.drafts['inventoryDays'] ?? '')
                  case final int stock when stock >= 0 && stock <= 3650)
                Text(
                  'Estimated cash cycle · ${stock + r.gap!} days including historical settlement gap',
                ),
            ],
            if (r.departments.isNotEmpty)
              ExpansionTile(
                title: const Text('Department scenarios'),
                subtitle: const Text(
                  'Enter all-time revenue by department. Contribution excludes unallocated costs.',
                ),
                children: [
                  for (final e in r.departments.entries) ...[
                    TextFormField(
                      initialValue: layout.drafts['dept ${e.key}'],
                      decoration: InputDecoration(
                        labelText: '${e.key} revenue (INR)',
                      ),
                      onChanged: (v) =>
                          setState(() => layout.drafts['dept ${e.key}'] = v),
                    ),
                    if (parseAmount(layout.drafts['dept ${e.key}'] ?? '')?.minor
                        case final int amount)
                      Text('Less approved costs · ${cash(amount - e.value)}'),
                  ],
                ],
              ),
          ],
          TextFormField(
            initialValue: a,
            decoration: InputDecoration(
              labelText: p == ProfileType.freelancer
                  ? 'Hourly rate (INR)'
                  : 'Additional outflow (INR)',
              errorText: a.isNotEmpty && n == null
                  ? 'Enter a positive amount with up to two decimals'
                  : null,
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (v) => setState(() => layout.drafts['amount'] = v),
          ),
          if (p == ProfileType.freelancer)
            TextFormField(
              initialValue: layout.drafts['hours'],
              decoration: const InputDecoration(
                labelText: 'Available hours (1–500)',
              ),
              keyboardType: TextInputType.number,
              onChanged: (v) => setState(() => layout.drafts['hours'] = v),
            ),
          if (n != null && p != ProfileType.freelancer)
            Text('Net after purchase · ${cash(r.net - n)}'),
          if (n != null &&
              p == ProfileType.freelancer &&
              hours > 0 &&
              hours <= 500)
            Text('Potential fees · ${cash(n * hours)}'),
          const Text(
            'Scenario only • draft kept in this profile for this session.',
          ),
        ];
      default:
        return [
          if (!masked && v.report.months.isNotEmpty)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('${v.report.months.first.month} · month to date'),
              subtitle: Text(
                '${cash(v.report.months.first.net)} net from ${cash(v.report.months.first.incoming)} in and ${cash(v.report.months.first.outgoing)} out. ${v.alerts.where((e) => !e.read).length} unread alerts.',
              ),
            ),
          if (!masked)
            for (final a in v.coach.take(2))
              ExpansionTile(
                title: Text(a.question),
                children: [
                  Text(a.answer),
                  for (final e in a.evidence) ListTile(title: Text(e)),
                ],
              ),
          TextButton(
            onPressed: () => go(CentrePage.coach),
            child: const Text('Ask Coach'),
          ),
        ];
    }
  }
}

class _Ring extends CustomPainter {
  _Ring(this.parts);
  final List<int> parts;
  static Color color(int i) => [
    Colors.teal,
    Colors.orange,
    Colors.indigo,
    Colors.pink,
    Colors.lightGreen,
    Colors.blueGrey,
  ][i % 6];
  @override
  void paint(Canvas canvas, Size size) {
    final total = parts.fold<int>(0, (a, b) => a + b);
    var angle = -math.pi / 2;
    for (var i = 0; i < parts.length; i++) {
      final sweep = 2 * math.pi * parts[i] / total;
      canvas.drawArc(
        (Offset.zero & size).deflate(10),
        angle,
        sweep,
        false,
        Paint()
          ..color = color(i)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 18,
      );
      angle += sweep;
    }
  }

  @override
  bool shouldRepaint(_Ring old) => true;
}

class _Waterfall extends CustomPainter {
  const _Waterfall(this.incoming, this.net);
  final int incoming, net;
  @override
  void paint(Canvas canvas, Size size) {
    final high = math.max(1, math.max(incoming, net));
    final low = math.min(0, net);
    double y(int n) => 8 + (size.height - 16) * (high - n) / (high - low);
    final w = size.width / 3;
    final line = Paint()..color = Colors.grey;
    canvas.drawLine(Offset(0, y(0)), Offset(size.width, y(0)), line);
    for (final row in [(0, 0, incoming), (1, incoming, net), (2, 0, net)]) {
      final x = row.$1 * w;
      final top = y(math.max(row.$2, row.$3));
      final bottom = y(math.min(row.$2, row.$3));
      if (row.$1 < 2) {
        canvas.drawLine(
          Offset(x + .8 * w, y(row.$3)),
          Offset(x + 1.2 * w, y(row.$3)),
          line,
        );
      }
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTRB(x + .2 * w, top, x + .8 * w, bottom),
          const Radius.circular(5),
        ),
        Paint()..color = row.$3 < row.$2 ? Colors.deepOrange : Colors.teal,
      );
    }
  }

  @override
  bool shouldRepaint(_Waterfall old) =>
      old.incoming != incoming || old.net != net;
}
