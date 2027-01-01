import 'package:flutter/material.dart';

import '../finance/domain/profile.dart';
import '../finance/domain/work.dart';

class SimulationOptions extends StatefulWidget {
  const SimulationOptions(this.onChanged, {super.key});
  final void Function(int, String, String) onChanged;
  @override
  State<SimulationOptions> createState() => _SimulationOptionsState();
}

class _SimulationOptionsState extends State<SimulationOptions> {
  int months = 6;
  String pace = 'Balanced', trend = 'Seasonal';

  void update(VoidCallback change) {
    setState(change);
    widget.onChanged(months, pace, trend);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget menu(
      String label,
      IconData icon,
      String value,
      List<String> values,
      ValueChanged<String> select,
    ) => DropdownButtonFormField<String>(
      isExpanded: true,
      decoration: InputDecoration(labelText: label, prefixIcon: Icon(icon)),
      initialValue: value,
      items: [
        for (final v in values)
          DropdownMenuItem(
            value: v,
            child: Text(v, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (v) {
        if (v != null) update(() => select(v));
      },
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('History in months', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            for (final n in [3, 6, 12])
              ButtonSegment(value: n, label: Text('$n'), tooltip: '$n months'),
          ],
          selected: {months},
          onSelectionChanged: (v) => update(() => months = v.first),
        ),
        const SizedBox(height: 18),
        menu('Personal spending', Icons.shopping_bag_outlined, pace, [
          'Conservative',
          'Balanced',
          'High spending',
        ], (v) => pace = v),
        const SizedBox(height: 16),
        menu('Income & demand', Icons.insights, trend, [
          'Growth',
          'Seasonal',
          'Declining',
        ], (v) => trend = v),
        Container(
          margin: const EdgeInsets.symmetric(vertical: 16),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: theme.colorScheme.secondaryContainer,
            borderRadius: BorderRadius.circular(18),
          ),
          child: Text(
            switch (trend) {
              'Seasonal' =>
                'Over $months months, income and customer demand vary with the calendar.',
              'Growth' =>
                'Over $months months, income and demand tend to rise, with quieter weeks along the way.',
              _ =>
                'Over $months months, income and demand taper off while fixed bills continue.',
            },
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSecondaryContainer,
            ),
          ),
        ),
      ],
    );
  }
}

class SimulationSummary extends StatelessWidget {
  const SimulationSummary(this.counts, this.period, {super.key});
  final Map<String, int> counts;
  final String period;

  @override
  Widget build(BuildContext context) {
    final ready = ProfileType.values.every((p) => (counts[p.name] ?? 0) > 0);
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xff073d34), Color(0xff09624b)],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Personal history · $period',
            style: theme.textTheme.labelLarge?.copyWith(color: Colors.white70),
          ),
          const SizedBox(height: 8),
          Text(
            ready
                ? 'Activity present in all four demo profiles'
                : 'Some profiles have no activity',
            style: theme.textTheme.titleMedium?.copyWith(color: Colors.white),
          ),
          const SizedBox(height: 12),
          for (final p in ProfileType.values)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Icon(
                    switch (p) {
                      ProfileType.personal => Icons.person_outline,
                      ProfileType.business => Icons.business_outlined,
                      ProfileType.freelancer => Icons.draw_outlined,
                      ProfileType.merchant => Icons.storefront_outlined,
                    },
                    color: const Color(0xffaaf1ce),
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      p.title,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                  ),
                  Flexible(
                    child: Text(
                      '${counts[p.name] ?? 0} records',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: Colors.white,
                      ),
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

class DemoFlowCard extends StatefulWidget {
  const DemoFlowCard(this.months, this.hide, {super.key});
  final List<MonthFlow> months;
  final bool hide;
  @override
  State<DemoFlowCard> createState() => _DemoFlowCardState();
}

class _DemoFlowCardState extends State<DemoFlowCard> {
  String? selection;
  @override
  Widget build(BuildContext context) {
    final m = widget.months.firstWhere(
      (v) => v.month == selection,
      orElse: () => widget.months.first,
    );
    final theme = Theme.of(context);
    final total = m.incoming + m.outgoing;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Monthly cash flow', style: theme.textTheme.titleMedium),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final v in widget.months)
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: ChoiceChip(
                        label: Text(v.month),
                        selected: m.month == v.month,
                        onSelected: (_) => setState(() => selection = v.month),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              widget.hide ? 'Totals hidden' : 'Net ${workMoney(m.net)}',
              style: theme.textTheme.headlineSmall,
            ),
            if (!widget.hide) ...[
              if (total > 0)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: LinearProgressIndicator(
                    semanticsLabel: 'Incoming share of cash flow',
                    value: (m.incoming / total).clamp(0, 1),
                    minHeight: 9,
                    borderRadius: BorderRadius.circular(8),
                    color: theme.colorScheme.primary,
                    backgroundColor: theme.colorScheme.tertiary,
                  ),
                ),
              for (final item in [
                ('In', m.incoming, theme.colorScheme.primary),
                ('Out', m.outgoing, theme.colorScheme.tertiary),
              ])
                Row(
                  children: [
                    Icon(Icons.circle, size: 10, color: item.$3),
                    const SizedBox(width: 6),
                    Text(item.$1),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(workMoney(item.$2), textAlign: TextAlign.end),
                    ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}
