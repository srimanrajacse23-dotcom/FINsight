part of 'workspace.dart';

extension _RetailPanels on _StudioState {
  List<Widget> retailPanels(String tab) {
    final items = b.all('items');
    final metrics = RetailMetrics(b);
    final low = items.where((i) => i.n('units') <= i.n('minimum')).toList();
    final expired = items.where(_expired).toList();
    final orders = b.all('orders').reversed.toList();
    final people = b.all('people');
    switch (tab) {
      case 'People':
        final results = people.where(
          (p) => matches('${p.name} ${p.kind} ${p.text("contact")}'),
        );
        return [
          actions([
            button('Add customer', () => form('customer')),
            button('Add supplier', () => form('supplier')),
          ]),
          if (results.isEmpty) const Text('No customers or suppliers found.'),
          for (final p in results) _retailPerson(p, orders, items),
        ];
      case 'Products':
        final products = items.where(_productMatch);
        return [
          actions([
            button('New product', () => form('product')),
            button('View stock', () => go('Stock')),
          ]),
          if (products.isEmpty)
            const Text(
              'No products found. Create a product, then add a SKU and selling price.',
            ),
          for (final i in products) _product(i),
        ];
      case 'Stock':
        final results = items.where(_productMatch).toList();
        final counts = b.history.where(
          (h) =>
              h.kind == 'count' &&
              _productMatch(b.find('items', h.text('parent'))!),
        );
        final filteredOrders = orders.where(
          (o) => _productMatch(b.find('items', o.text('parent'))!),
        );
        return [
          card('Inventory', [
            metric('At cost · all locations', b.n('stock')),
            const Text(
              'Age assumes oldest stock sells first. Restocked returns start a new batch.',
            ),
            Text(
              '${items.sum("units")} on shelf · ${items.sum("stored")} in storage',
            ),
            Text(
              '${low.length} low stock · ${expired.length} expired · ${orders.where((o) => !o.yes("received")).length} orders open',
            ),
            actions([
              button('New product', () => form('product')),
              button('Suppliers', () => go('People', 'supplier')),
            ]),
          ]),
          if (filteredOrders.isNotEmpty)
            card('Purchase orders', [
              for (final o in filteredOrders) _purchase(o),
            ]),
          if (counts.isNotEmpty)
            ExpansionTile(
              title: const Text('Shelf count history'),
              children: [
                for (final c in counts)
                  ListTile(
                    title: Text(
                      '${b.find("items", c.text("parent"))!.name} · ${c.n("expectedUnits")} → ${c.n("counted")}',
                    ),
                    subtitle: Text(
                      '${c.text("posted")} · ${c.name} · Variance ${c.n("delta")}',
                    ),
                  ),
              ],
            ),
          if (results.isEmpty) const Text('No products found.'),
          for (final i in results) _inventory(i, metrics),
        ];
      case 'Closing':
        final opening = b.history
            .where((h) => h.kind == 'open' && h.text('posted') == b.today)
            .firstOrNull;
        final closes = b.history.where((h) => h.kind == 'close');
        return [
          card('Daily reconciliation · ${b.today}', [
            if (opening != null)
              metric('Opening float · excluded from net', opening.n('counted'))
            else if (!closes.any((c) => c.text('posted') == b.today))
              button('Record opening', () => form('open')),
            metric('Payments', b.n('todaySales')),
            metric('Refunds', b.n('todayRefunds')),
            const Divider(),
            for (final c in metrics.channels.entries)
              metric('Linked · ${c.key}', c.value),
            metric('Standalone net', b.n('daily') - metrics.linkedNet),
            metric('All channels · net', b.n('daily')),
            const Text(
              'Enter the combined total after refunds, including card, bank and QR payments. Each close saves a snapshot.',
            ),
            button('Record closing', () => form('close')),
          ]),
          if (closes.isEmpty) const Text('No closings recorded.'),
          for (final c in closes)
            card(
              '${c.text("posted")} · ${c.n("difference") == 0 ? "Balanced" : "Review difference"}',
              [
                metric('Expected', c.n('expected')),
                metric('Counted', c.n('counted')),
                metric('Difference', c.n('difference')),
              ],
            ),
        ];
      case 'Insights':
        final ranked = [...items]
          ..sort((x, y) => metrics.recent(y).compareTo(metrics.recent(x)));
        final current = DateTime.parse(b.today);
        return [
          card('Monthly net sales', [
            for (final (j, total) in b.months.indexed)
              metric(
                DateTime.utc(
                  current.year,
                  current.month - j,
                ).toIso8601String().substring(0, 7),
                total,
              ),
            const Divider(),
            metric('Next month estimate', b.forecast),
            const Text(
              'Average of the last three closed months, including months with no sales.',
            ),
          ]),
          card('Demand · past 30 days', [
            const Text(
              'Assumes sales continue at the same pace. Ten units or more marks fast movement. Orders cover one month plus minimum stock, after storage and pending deliveries.',
            ),
            if (ranked.isEmpty)
              const Text('Create your first product to see stock forecasts.'),
          ]),
          for (final i in ranked)
            card(i.name, [
              Text(
                '${metrics.pace(i)} · ${metrics.recent(i)} units sold in 30 days',
              ),
              Text(_stockGuidance(i, metrics)),
              metric(
                'Profit after discounts · all time',
                metrics.grossProfit(i),
              ),
              button('Manage stock', () => go('Stock', _skuOrName(i))),
            ]),
        ];
      default:
        final gross = b.n('revenue') - b.n('costs');
        final expenses = b.history.where((h) => h.kind == 'cost');
        return [
          card('Sales · ${b.today}', [
            metric('Today · net', b.n('daily')),
            metric('This month · net', b.months.first),
            if (b.n('target') > 0) ...[
              metric('Monthly target', b.n('target')),
              LinearProgressIndicator(
                value: (b.months.first / b.n('target')).clamp(0.0, 1.0),
              ),
            ],
            actions([
              button('New sale', () => form('bill')),
              button('Sales target', () => form('target')),
              button('Daily closing', () => go('Closing')),
            ]),
          ]),
          card('Store performance · all time', [
            metric('All payments', b.n('received')),
            metric('Refunds', b.n('refunds')),
            metric('Outstanding', b.dueTotal),
            const Divider(),
            metric('Product revenue', b.n('revenue')),
            metric('Costs, damage & write-offs', b.n('costs')),
            metric('Gross profit', gross),
            metric('Expenses', b.n('expenses')),
            metric('Net profit', gross - b.n('expenses')),
            const Text(
              'All payments include standalone entries. Product revenue uses itemised sales after discounts and returns, excluding tax.',
            ),
            actions([
              button('Add expense', () => form('cost')),
              button('Sales trends', () => go('Insights')),
            ]),
            if (expenses.isNotEmpty)
              ExpansionTile(
                title: const Text('Expense history'),
                children: [for (final e in expenses) historyTile(e)],
              ),
          ]),
          card('Stock watch', [
            metric('Inventory value', b.n('stock')),
            Text(
              '${items.length} products · ${low.length} low stock · ${expired.length} expired',
            ),
            for (final i in {...expired, ...low}.take(5))
              Text(
                '${i.name} · ${_expired(i) ? "Expired" : "${i.n("units")} on shelf"}',
              ),
            actions([
              button('Products', () => go('Products')),
              button('Manage inventory', () => go('Stock')),
            ]),
          ]),
        ];
    }
  }

  String _skuOrName(StudioRow i) =>
      i.text('sku').isEmpty ? i.name : i.text('sku');
  bool _expired(StudioRow i) =>
      i.text('day').isNotEmpty && i.text('day').compareTo(b.today) < 0;
  bool _productMatch(StudioRow i) => matches(
    [
      i.name,
      i.text('sku'),
      i.text('barcode'),
      i.text('category'),
      i.text('variant'),
      b.find('people', i.text('party'))?.name ?? '',
    ].join(' '),
  );

  Widget _retailPerson(
    StudioRow p,
    List<StudioRow> orders,
    List<StudioRow> items,
  ) {
    final purchases = b.invoices.where((d) => d.text('party') == p.id);
    final active = purchases.where((d) => !d.yes('returned'));
    final supply = orders.where((o) => o.text('party') == p.id);
    return card(p.name, [
      Text([p.kind, p.text('contact')].where((s) => s.isNotEmpty).join(' · ')),
      if (p.kind == 'customer') ...[
        Text(
          '${active.length} purchases${active.length > 1 ? " · Repeat customer" : ""}',
        ),
        metric('Paid', active.sum('paid')),
        metric('Outstanding', active.sum('amount') - active.sum('paid')),
        if (purchases.isNotEmpty)
          ExpansionTile(
            title: const Text('Purchase history'),
            children: [
              for (final d in purchases)
                ListTile(
                  title: Text('${d.text("number")} · ${d.text("created")}'),
                  subtitle: Text(
                    d.yes('returned')
                        ? 'Returned'
                        : '${workMoney(d.n("amount"))} · ${workMoney(d.due)} due',
                  ),
                  onTap: () => go('Sales', d.text('number')),
                ),
            ],
          ),
      ] else ...[
        Text(
          '${items.where((i) => i.text("party") == p.id).length} linked products · ${supply.where((o) => !o.yes("received")).length} open orders',
        ),
        if (supply.isNotEmpty)
          ExpansionTile(
            title: const Text('Purchase orders'),
            children: [for (final o in supply) _purchase(o)],
          ),
      ],
      actions([
        button('Edit contact', () => form('edit', parent: p)),
        if (p.kind == 'customer')
          button('New sale', () => form('bill', party: p))
        else
          button('Products', () => go('Products', p.name)),
      ]),
    ]);
  }

  Widget _purchase(StudioRow o) {
    final item = b.find('items', o.text('parent'))!;
    final supplier = b.find('people', o.text('party'))!;
    return Column(
      children: [
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            '${item.name} · ${o.n("units") - o.n("remaining") - o.n("cancelled")} of ${o.n("units")} received',
          ),
          subtitle: Text(
            '${supplier.name} · ${o.n('cancelled') > 0
                ? "${o.n('cancelled')} cancelled · ${o.text('reason')}"
                : o.yes('received')
                ? "Received"
                : "${o.n('remaining')} outstanding"}',
          ),
          onTap: o.yes('received') ? null : () => form('receive', parent: o),
          trailing: o.yes('received')
              ? const Icon(Icons.check_circle_outline)
              : const Text('Receive'),
        ),
        if (!o.yes('received'))
          TextButton(
            onPressed: () => form('cancel_order', parent: o),
            child: const Text('Cancel outstanding units'),
          ),
      ],
    );
  }

  Widget _product(StudioRow i) {
    final labels = [
      i.text('category'),
      i.text('variant'),
      i.text('barcode'),
    ].where((s) => s.isNotEmpty);
    final supplier = b.find('people', i.text('party'));
    return card(i.name, [
      if (i.text('image').isNotEmpty)
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.memory(
            base64Decode(i.text('image')),
            semanticLabel: i.name,
            width: 80,
            height: 80,
            fit: BoxFit.cover,
          ),
        ),
      if (labels.isNotEmpty) Text(labels.join(' · ')),
      if (supplier != null) Text('Supplier · ${supplier.name}'),
      metric('Unit cost', i.n('cost')),
      if (i.text('sku').isNotEmpty) ...[
        Text('SKU · ${i.text("sku")}'),
        metric('Selling price', i.n('amount')),
        Text(
          'List margin · ${((i.n("amount") - i.n("cost")) * 100 / i.n("amount")).toStringAsFixed(1)}%',
        ),
      ] else
        const Text('Set the SKU and price to include this product in a sale.'),
      Text('${i.n('units')} on shelf · ${i.n('stored')} in storage'),
      actions([
        button(
          i.text('sku').isEmpty ? 'Set SKU & price' : 'Edit details',
          () => form('catalog', parent: i),
        ),
        button('Manage stock', () => go('Stock', _skuOrName(i))),
      ]),
    ]);
  }

  String _stockGuidance(StudioRow i, RetailMetrics m) {
    if (_expired(i)) {
      return 'Expired · remove from sale and review remaining units.';
    }
    final days = m.daysLeft(i);
    final order = m.reorder(i);
    return [
      if (days != null) 'About $days days of shelf stock',
      if (i.n('units') <= i.n('minimum') && i.n('stored') > 0)
        'Replenish from storage',
      order > 0 ? 'Order $order units' : 'No reorder suggested',
    ].join(' · ');
  }

  Widget _inventory(StudioRow i, RetailMetrics m) {
    final shelf = i.n('units'), stored = i.n('stored');
    return card(i.name, [
      Text('$shelf on shelf · $stored in storage · ${m.onOrder(i)} on order'),
      Text(
        'Minimum ${i.n("minimum")}${shelf <= i.n("minimum") ? " · Low stock" : ""}',
      ),
      Text(
        'Listed ${i.n('age')} days ago${i.text('day').isEmpty ? "" : " · Expiry ${i.text('day')}"}',
      ),
      if (m.oldest(i) != null)
        Text('Oldest stock · ${m.oldest(i)} days (FIFO estimate)'),
      metric('Value at cost', (shelf + stored) * i.n('cost')),
      Text(_stockGuidance(i, m)),
      actions([
        button('Count shelf', () => form('count', parent: i)),
        button('Restock', () => form('restock', parent: i)),
        button('Add adjustment', () => form('adjust', parent: i)),
        if (shelf > 0) ...[
          button('Damaged', () => form('damage', parent: i)),
          button('To storage', () => form('transfer', parent: i)),
        ],
        if (stored > 0) button('To shelf', () => form('restore', parent: i)),
        if (i.text('party').isNotEmpty)
          button('Purchase order', () => form('order', parent: i))
        else
          button('Set supplier', () => form('catalog', parent: i)),
      ]),
    ]);
  }
}
