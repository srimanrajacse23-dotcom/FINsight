part of 'workspace.dart';

String _hours(int minutes) => '${minutes ~/ 60}h ${minutes % 60}m';

extension _FreelancePanels on _StudioState {
  List<Widget> freelancePanels(String tab) {
    final clients = b.all('people');
    final projects = b.all('items');
    final docs = b.invoices;
    final late =
        docs
            .where((d) => d.due > 0 && d.text('day').compareTo(b.today) < 0)
            .toList()
          ..sort((a, b) => a.text('day').compareTo(b.text('day')));
    final timer = b.data['timer'] == null ? null : StudioRow(b.data['timer']);
    switch (tab) {
      case 'Clients':
        final visibleClients = clients.reversed.where(
          (c) => matches('${c.name} ${c.text("contact")}'),
        );
        return [
          actions([button('Add client', () => form('client'))]),
          if (clients.isEmpty)
            const Text('Add a client to link projects and invoices.'),
          if (clients.isNotEmpty && visibleClients.isEmpty)
            const Text('No matching clients.'),
          for (final c in visibleClients)
            _clientCard(
              c,
              projects.where((p) => p.text('party') == c.id).toList(),
              docs.where((d) => d.text('party') == c.id).toList(),
            ),
        ];
      case 'Projects':
        final visibleProjects = projects.reversed.where(
          (p) => matches('${p.name} ${_clientName(p)}'),
        );
        return [
          actions([
            button('New project', () => form('project')),
            button('Add client', () => form('client')),
          ]),
          if (projects.isEmpty)
            const Text(
              'Create a project with an agreed budget, estimated hours and due date.',
            ),
          if (projects.isNotEmpty && visibleProjects.isEmpty)
            const Text('No matching projects.'),
          for (final p in visibleProjects) _projectCard(p, timer),
        ];
      case 'Time':
        final entries = b.all('times');
        return [
          if (timer != null) _timerCard(timer),
          card('Time tracking', [
            if (projects.isEmpty)
              button('Create project', () => form('project')),
            for (final p in projects.reversed) ...[
              Text('${p.name} · ${_clientName(p)}'),
              actions([
                if (timer == null)
                  button('Start timer', () => form('start', parent: p)),
                button('Log time', () => form('time', parent: p)),
              ]),
            ],
            if (projects.isNotEmpty)
              const Text(
                'Timed sessions round up to the next minute and use the start date in India.',
              ),
          ]),
          for (final weekly in [true, false]) _sheets(entries, weekly),
        ];
      case 'Insights':
        return _insights();
      default:
        final target = b.n('target');
        final monthly = b.months.first;
        final rate = realizedHourlyRate(projects.sum('paid'), b.workMinutes);
        return [
          if (timer != null) _timerCard(timer),
          card('Income · ${b.today.substring(0, 7)}', [
            metric('This month', monthly),
            if (target > 0) ...[
              LinearProgressIndicator(
                value: min(1.0, monthly / target),
                semanticsLabel: 'Monthly target progress',
              ),
              metric('Monthly target', target),
              Text(
                monthly >= target
                    ? 'Target reached'
                    : '${workMoney(target - monthly)} left to target',
              ),
            ],
            metric('Year to date', b.n('annual')),
            actions([
              button(
                target == 0 ? 'Set target' : 'Edit target',
                () => form('target'),
              ),
              button('Add client', () => form('client')),
              button('New project', () => form('project')),
            ]),
          ]),
          card('Cash flow · all time', [
            metric('Receipts', b.n('received')),
            metric('Expenses', b.n('expenses')),
            metric('Net income', b.n('received') - b.n('expenses')),
            metric('Unpaid invoices', b.dueTotal),
            if (rate != null) metric('Per tracked hour', rate),
            Text(
              'Project time · ${_hours(b.workMinutes)}   Unbilled · ${_hours(b.unbilledMinutes)}',
            ),
            button('View timesheets', () => go('Time')),
          ]),
          card('Payment watch · ${late.length} overdue', [
            if (late.isEmpty) const Text('No overdue invoices.'),
            for (final d in late.take(5)) _invoiceLink(d),
            button('All invoices', () => go('Invoices')),
          ]),
          if (projects.isNotEmpty)
            card('Project profit · cash basis', [
              for (final p in projects)
                metric(p.name, p.n('paid') - p.n('expenses')),
              button('Manage projects', () => go('Projects')),
            ]),
        ];
    }
  }

  String _clientName(StudioRow p) =>
      b.find('people', p.text('party'))?.name ?? 'Unassigned';

  Widget _invoiceLink(StudioRow d) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text('${d.text('number')} · ${d.name}'),
    subtitle: Text('Due ${d.text('day')} · ${workMoney(d.due)} outstanding'),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => go('Invoices', d.text('number')),
  );

  Widget _clientCard(
    StudioRow c,
    List<StudioRow> projects,
    List<StudioRow> invoices,
  ) {
    final received = projects.sum('paid');
    final projectIds = projects.map((p) => p.id).toSet();
    return card(c.name, [
      if (c.text('contact').isNotEmpty) SelectableText(c.text('contact')),
      actions([
        button('Edit client', () => form('edit', parent: c)),
        button('New project', () => form('project', party: c)),
      ]),
      metric('Received', received),
      metric('Outstanding', projects.sum('reserved')),
      metric('Profit after expenses', received - projects.sum('expenses')),
      for (final p in projects)
        TextButton(
          onPressed: () => go('Projects', p.name),
          child: Text('${p.name} · ${workMoney(p.n('paid'))} received'),
        ),
      for (final d in invoices) _invoiceLink(d),
      if (received > 0)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Payment history'),
          children: [
            for (final d in invoices)
              for (final payment in d.rows('payments'))
                ListTile(
                  title: Text(
                    '${d.text('number')} · ${workMoney(payment.n('amount'))}',
                  ),
                  subtitle: Text(
                    '${payment.text('day')} · ${payment.text('method')} ${payment.text('reference')}',
                  ),
                ),
            for (final h in b.history)
              if (h.kind == 'collect' && projectIds.contains(h.text('parent')))
                historyTile(h),
          ],
        ),
    ]);
  }

  Widget _projectCard(StudioRow p, StudioRow? timer) {
    final tasks = b
        .all('tasks')
        .where((t) => t.text('parent') == p.id)
        .toList();
    final documents = b.invoices.where((d) => d.text('parent') == p.id);
    final linked = p.text('party').isNotEmpty;
    final due = p.text('due');
    final status = p.n('paid') == p.n('amount')
        ? 'Paid in full'
        : due.compareTo(b.today) < 0
        ? 'Past deadline'
        : p.n('available') == 0
        ? 'Awaiting payment'
        : 'In progress';
    final rate = realizedHourlyRate(p.n('paid'), p.n('minutes'));
    return card(p.name, [
      Text('${_clientName(p)} · $status · Due $due'),
      metric('Budget', p.n('amount')),
      metric('Received', p.n('paid')),
      metric('Outstanding', p.n('reserved')),
      metric('Available to invoice', p.n('available')),
      metric('Expenses', p.n('expenses')),
      metric('Profit to date', p.n('paid') - p.n('expenses')),
      Text(
        '${_hours(p.n('minutes'))} logged · ${p.n('hours')}h estimated · ${_hours(p.n('unbilled'))} billable and unbilled',
      ),
      if (rate != null) metric('Receipts per hour', rate),
      actions([
        if (!linked)
          if (b.all('people').isEmpty)
            button('Add client', () => form('client'))
          else
            button('Link client', () => form('assign', parent: p)),
        if (timer == null)
          button('Start timer', () => form('start', parent: p)),
        if (timer?.text('parent') == p.id)
          button('Stop timer', () => form('stop', parent: timer)),
        button('Log time', () => form('time', parent: p)),
        button('Add expense', () => form('expense', parent: p)),
        button('Add task', () => form('task', parent: p)),
        button('Add milestone', () => form('milestone', parent: p)),
        if (linked && p.n('available') > 0) ...[
          button('Fixed invoice', () => form('fixed', parent: p)),
          if (p.n('unbilled') > 0)
            button('Hourly invoice', () => form('hourly', parent: p)),
        ],
      ]),
      if (!linked) const Text('Link a client to issue invoices.'),
      for (final t in tasks) ...[
        const Divider(),
        Text(
          '${t.yes("done")
              ? "Completed"
              : t.kind == "milestone"
              ? "Milestone"
              : "Task"} · ${t.name} · ${t.text("day")}',
        ),
        if (t.kind == 'milestone')
          metric(
            t.yes('billed') ? 'Invoiced' : 'Milestone amount',
            t.n('amount'),
          ),
        if (!t.yes('done'))
          button('Mark complete', () => form('done', parent: t))
        else if (linked && t.kind == 'milestone' && !t.yes('billed'))
          button('Invoice milestone', () => form('stage', parent: t)),
      ],
      for (final d in documents) _invoiceLink(d),
      if (p.n('expenses') > 0)
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Expenses'),
          children: [
            for (final h in b.history)
              if (h.kind == 'expense' && h.text('parent') == p.id)
                historyTile(h),
          ],
        ),
    ]);
  }

  Widget _timerCard(StudioRow timer) {
    final started = DateTime.parse(timer.text('started'));
    return card('Timer · ${b.find('items', timer.text('parent'))?.name}', [
      StreamBuilder<int>(
        stream: Stream.periodic(const Duration(seconds: 1), (i) => i),
        builder: (_, snapshot) {
          final seconds = max(0, DateTime.now().difference(started).inSeconds);
          return Text(
            '${_hours(seconds ~/ 60)} ${seconds % 60}s · ${timer.yes("billable") ? "Billable" : "Non-billable"}',
          );
        },
      ),
      if (timer.name.isNotEmpty) Text(timer.name),
      button('Stop timer', () => form('stop', parent: timer)),
    ]);
  }

  Widget _sheets(List<StudioRow> entries, bool weekly) {
    final groups = freelanceSheets(entries, weekly: weekly);
    final current = freelancePeriod(b.today, weekly: weekly);
    final keys = groups.keys.toList()..sort((a, b) => b.compareTo(a));
    return card(weekly ? 'Weekly timesheets' : 'Monthly timesheets', [
      if (!groups.containsKey(current))
        Text(weekly ? 'No entries this week.' : 'No entries this month.'),
      for (final k in keys)
        ExpansionTile(
          key: ValueKey((weekly, k)),
          tilePadding: EdgeInsets.zero,
          initiallyExpanded: k == current,
          title: Text(
            '${weekly ? "Week of " : ""}$k · ${_hours(groups[k]!.sum("minutes"))}',
          ),
          subtitle: Text(
            'Billable · ${_hours(groups[k]!.where((t) => t.yes("billable")).sum("minutes"))}',
          ),
          children: [for (final t in groups[k]!) _timeEntry(t)],
        ),
    ]);
  }

  Widget _timeEntry(StudioRow t) {
    final p = b.find('items', t.text('parent'))!;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text('${p.name} · ${_hours(t.n("minutes"))}'),
      subtitle: Text(
        [
          _clientName(p),
          t.text('day'),
          t.yes('billed')
              ? 'Invoiced'
              : t.yes('billable')
              ? 'Billable'
              : 'Non-billable',
          if (t.name.isNotEmpty) t.name,
        ].join(' · '),
      ),
    );
  }

  List<Widget> _insights() {
    final closed = b.months.skip(1);
    final mix = clientMix(b);
    final rate = realizedHourlyRate(b.all('items').sum('paid'), b.workMinutes);
    return [
      card('Income outlook', [
        metric('Next month estimate', b.forecast),
        const Text(
          'Mean receipts for three closed months, including months without payments.',
        ),
        metric('Six-month low', closed.reduce(min)),
        metric('Six-month high', closed.reduce(max)),
        Text(
          '${closed.where((n) => n == 0).length} of six months without recorded receipts.',
        ),
        if (rate != null) metric('Effective hourly rate', rate),
        const Text(
          'Project receipts divided by all tracked hours, including non-billable time.',
        ),
      ]),
      card('Client mix', [
        if (mix.isEmpty)
          const Text('Record a payment on a linked project to compare clients.')
        else ...[
          if (mix.first.received >
              mix.fold<int>(0, (total, c) => total + c.received) ~/ 2)
            Text(
              '${mix.first.client.name} supplies over half of linked income. A payment delay could affect cash flow.',
            ),
          for (final row in mix)
            metric('${row.client.name} · ${row.percentage}%', row.received),
          const Text('Shares use all receipts linked to clients.'),
        ],
      ]),
      const _FreelanceCalculator(),
    ];
  }
}

class _FreelanceCalculator extends StatefulWidget {
  const _FreelanceCalculator();
  @override
  State<_FreelanceCalculator> createState() => _CalculatorState();
}

class _CalculatorState extends State<_FreelanceCalculator> {
  final values = <String, String>{};
  FreelancePlan? result;
  String? error;
  Widget field(String label, {String initial = ''}) => TextFormField(
    initialValue: values.putIfAbsent(label, () => initial),
    decoration: InputDecoration(labelText: label),
    keyboardType: const TextInputType.numberWithOptions(decimal: true),
    onChanged: (v) => setState(() {
      values[label] = v.trim();
      result = null;
      error = null;
    }),
  );
  void calculate() {
    try {
      final output = freelancePlan(
        minutes: whole(values['Estimated minutes']!),
        hourly: zeroAmount(values['Hourly rate (INR)']!),
        costs: zeroAmount(values['Project costs (INR)']!),
        percent: whole(values['Tax reserve (%)']!, zero: true),
        essential: zeroAmount(values['Monthly essentials (INR)']!),
        months: whole(values['Reserve months']!),
      );
      setState(() => result = output);
    } on ArgumentError catch (e) {
      setState(() => error = e.message.toString());
    }
  }

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            'Pricing and reserves',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const Text(
            'Estimate a quote from time and costs. Choose your own reserve percentage on the amount after costs. This calculation does not move money.',
          ),
          field('Estimated minutes'),
          field('Hourly rate (INR)'),
          field('Project costs (INR)', initial: '0'),
          field('Tax reserve (%)', initial: '0'),
          field('Monthly essentials (INR)', initial: '0'),
          field('Reserve months', initial: '3'),
          FilledButton(onPressed: calculate, child: const Text('Calculate')),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (result case final output?) ...[
            Text('Project quote · ${workMoney(output.quote)}'),
            Text('Tax reserve · ${workMoney(output.tax)}'),
            Text('Emergency reserve · ${workMoney(output.reserve)}'),
          ],
        ],
      ),
    ),
  );
}
