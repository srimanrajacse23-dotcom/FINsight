part of 'workspace.dart';

const _titles = {
  'client': 'Add client',
  'customer': 'Add customer',
  'supplier': 'Add supplier',
  'edit': 'Edit contact',
  'assign': 'Link client',
  'target': 'Monthly target',
  'project': 'New project',
  'task': 'Add task',
  'milestone': 'Add milestone',
  'done': 'Mark complete',
  'time': 'Log time',
  'start': 'Start timer',
  'stop': 'Stop timer',
  'fixed': 'Fixed invoice',
  'stage': 'Invoice milestone',
  'hourly': 'Hourly invoice',
  'expense': 'Project expense',
  'product': 'New product',
  'catalog': 'Product details',
  'order': 'Purchase order',
  'cancel_order': 'Cancel outstanding units',
  'count': 'Count shelf stock',
  'receive': 'Receive stock',
  'transfer': 'Move to storage',
  'restore': 'Move to shelf',
  'adjust': 'Add stock adjustment',
  'damage': 'Record damaged goods',
  'restock': 'Restock',
  'cost': 'Shop expense',
  'bill': 'New sale',
  'payment': 'Record payment',
  'return': 'Return sale',
  'open': 'Record opening',
  'close': 'Record closing',
};

extension _StudioForms on _StudioState {
  Future<void> openForm(
    String kind, {
    StudioRow? parent,
    StudioRow? party,
  }) async {
    final random = Random.secure();
    final id = List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
    final title = _titles[kind]!;
    final date = DateTime.parse(b.today);
    final sessions = kind == 'hourly'
        ? b
              .all('times')
              .where(
                (t) =>
                    t.text('parent') == parent!.id &&
                    t.yes('billable') &&
                    !t.yes('billed'),
              )
              .toList()
        : <StudioRow>[];
    final selected = {for (final t in sessions) t.id};
    int minutes() =>
        sessions.where((t) => selected.contains(t.id)).sum('minutes');
    final isInvoice = ['stage', 'fixed', 'hourly'].contains(kind);
    final isTime = ['time', 'start'].contains(kind);
    final isContact = ['client', 'customer', 'supplier', 'edit'].contains(kind);
    final stock = [
      'order',
      'adjust',
      'transfer',
      'restore',
      'damage',
      'restock',
    ].contains(kind);
    final isCatalog = kind == 'catalog';
    final partyKind = retail ? (isCatalog ? 'supplier' : 'customer') : 'client';
    final contacts = b.all('people').where((p) => p.kind == partyKind).toList();
    final hasParty = ['project', 'assign', 'catalog', 'bill'].contains(kind);
    String? person = party?.id ?? (isCatalog ? parent?.text('party') : null);
    if (person == '') person = null;
    final products = b
        .all('items')
        .where(
          (i) =>
              i.n('units') > 0 &&
              i.text('sku').isNotEmpty &&
              (i.text('day').isEmpty || i.text('day').compareTo(b.today) >= 0),
        )
        .toList();
    if (kind == 'bill' && products.isEmpty) {
      go('Products');
      notify(
        'Add stock and set a SKU and selling price before creating a sale.',
      );
      return;
    }
    bool expiry = isCatalog && parent!.text('day').isNotEmpty;
    final cart = <String, int>{};
    final repo = ref.read(studioRepository(profile));
    final work = ref.read(workRepositoryProvider);
    final saved = await editRecord(
      context,
      title,
      (f) => [
        if (parent != null && parent.name.isNotEmpty && kind != 'edit')
          Text(
            [
              parent.text('number'),
              parent.name,
            ].where((s) => s.isNotEmpty).join(' · '),
          ),
        if (hasParty && contacts.isNotEmpty)
          DropdownButtonFormField<String>(
            initialValue: person ?? '',
            isExpanded: true,
            decoration: InputDecoration(labelText: accountLabel(partyKind)),
            items: [
              DropdownMenuItem(
                value: '',
                child: Text(kind == 'bill' ? 'Walk-in customer' : 'Unassigned'),
              ),
              for (final c in contacts)
                DropdownMenuItem(
                  value: c.id,
                  child: Text(
                    [
                      c.name,
                      c.text('contact'),
                    ].where((v) => v.isNotEmpty).join(' · '),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => person = v == '' ? null : v,
          ),
        if (isContact) ...[
          f.text('Name', initial: parent?.name ?? ''),
          f.text(
            'Contact',
            optional: true,
            initial: parent?.text('contact') ?? '',
          ),
        ],
        if (kind == 'target')
          f.amount(
            'Target',
            b.n('target') > 0 ? MonetaryAmount(b.n('target')) : null,
          ),
        if (kind == 'project') ...[
          f.text('Project name'),
          f.amount('Budget'),
          f.text('Planned hours'),
          f.date('Deadline', date),
        ],
        if (kind == 'product') ...[
          f.text('Product name'),
          f.amount('Unit cost'),
          f.text('Opening units'),
          const Text(
            'Set SKU, price, supplier and image in Product details after saving.',
          ),
        ],
        if (kind == 'expense') f.amount('Expense'),
        if (kind == 'cost') ...[f.text('Description'), f.amount('Expense')],
        if (['task', 'milestone'].contains(kind)) ...[
          f.text('Description'),
          if (kind == 'milestone') f.amount('Amount'),
          f.date('Deadline', date),
        ],
        if (isTime) ...[
          f.text('Work description', optional: true),
          f.choice('Type', ['Billable', 'Non-billable']),
          if (kind == 'time') ...[f.text('Minutes'), f.date('Work date', date)],
        ],
        if (kind == 'stop')
          const Text(
            'Save elapsed time on the start date, rounded up to a whole minute.',
          ),
        if (isInvoice) ...[
          if (kind == 'hourly')
            StatefulBuilder(
              builder: (_, change) => Column(
                children: [
                  Text('${minutes()} billable minutes selected'),
                  for (final t in sessions)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text('${t.text("day")} · ${t.n("minutes")} min'),
                      subtitle: Text(t.name),
                      value: selected.contains(t.id),
                      onChanged: (on) => change(() {
                        if (on == true) {
                          selected.add(t.id);
                        } else {
                          selected.remove(t.id);
                        }
                      }),
                    ),
                ],
              ),
            ),
          if (kind != 'stage') ...[
            f.text('Description'),
            f.amount(kind == 'hourly' ? 'Hourly rate' : 'Amount'),
          ] else
            metric('Milestone', parent!.n('amount')),
          f.date('Due date', date),
        ],
        if (isCatalog) ...[
          f.text('SKU', initial: parent!.text('sku')),
          f.amount(
            'Selling price',
            parent.n('amount') > 0 ? MonetaryAmount(parent.n('amount')) : null,
          ),
          f.text('Minimum stock', initial: parent.n('minimum').toString()),
          for (final label in ['Barcode', 'Category', 'Variant'])
            f.text(
              label,
              initial: parent.text(label.toLowerCase()),
              optional: true,
            ),
          StatefulBuilder(
            builder: (_, update) => Column(
              children: [
                SwitchListTile(
                  title: const Text('Track expiry'),
                  value: expiry,
                  onChanged: (v) => update(() => expiry = v),
                ),
                if (expiry)
                  f.date(
                    'Expiry',
                    DateTime.tryParse(parent.text('day')) ?? date,
                  ),
              ],
            ),
          ),
          f.attachment(product: true),
          const Text(
            'Use an image up to 2 MB and 10 megapixels. Only a thumbnail is saved.',
          ),
        ],
        if (stock) ...[
          if (kind == 'order')
            Text('Supplier · ${b.find("people", parent!.text("party"))?.name}'),
          f.text('Units'),
          if (['adjust', 'damage'].contains(kind)) f.text('Reason'),
        ],
        if (kind == 'receive' || kind == 'cancel_order') ...[
          Text(
            '${parent!.n("remaining")} units outstanding · ${b.find("items", parent.text("parent"))?.name}',
          ),
          if (kind == 'receive')
            f.text('Units received', initial: parent.n('remaining').toString())
          else
            f.text('Reason'),
        ],
        if (kind == 'count') ...[
          Text(
            '${parent!.name} · ${parent.n("units")} on shelf. Storage is excluded. Shortages add to product costs.',
          ),
          f.text('Counted units'),
          f.text('Reason'),
        ],
        if (kind == 'bill') ...[
          _Cart(products, cart),
          f.text('Discount (INR)', initial: '0'),
          f.text('Tax (%)', initial: '0'),
          const Text(
            'Review the total before issuing. Stock leaves the shelf when the bill is issued. Record payment separately.',
          ),
        ],
        if (kind == 'payment') ...[
          f.amount('Amount', MonetaryAmount(parent!.due)),
          if (retail) f.text('Cash tendered (INR)', optional: true),
          f.choice('Method', ['Cash', 'Bank', 'Card']),
          f.text('Reference', optional: true),
          const Text('Simulated receipt. You may enter a partial amount.'),
        ],
        if (kind == 'return') ...[
          metric('Full refund', parent!.n('paid')),
          f.text('Reason'),
          f.choice('Inventory', ['Return to shelf', 'Write off']),
          const Text(
            'Records a full refund in the merchant ledger only. Reimburse the customer separately. This does not reverse QR transfers.',
          ),
        ],
        if (kind == 'open') ...[
          f.text('Opening cash (INR)'),
          const Text(
            'Record once per day. The opening float is separate from sales and closing net receipts.',
          ),
        ],
        if (kind == 'close') ...[
          metric('Expected today', b.n('daily')),
          f.text('Counted net (INR)'),
          const Text(
            'Include all payment methods less refunds. Closing saves a snapshot. You can record another if activity changes.',
          ),
        ],
      ],
      (_, f) async {
        final data = <String, dynamic>{
          if (parent != null) 'parent': parent.id,
          if (hasParty && person != null) 'party': person,
        };
        String day(String label) => localDate(f.dates[label]!);
        int amount(String label) => f.money(label).minor;
        if (kind == 'target') {
          await work.target(profile, amount('Target'));
          return;
        }
        if (kind == 'assign' && person == null) {
          throw ArgumentError('Select a client');
        }
        if (isContact) {
          data.addAll({
            'name': f['Name'],
            if (f['Contact'].isNotEmpty) 'contact': f['Contact'],
          });
        }
        if (kind == 'project') {
          data.addAll({
            'name': f['Project name'],
            'amount': amount('Budget'),
            'hours': whole(f['Planned hours']),
            'due': day('Deadline'),
          });
        }
        if (kind == 'product') {
          data.addAll({
            'name': f['Product name'],
            'cost': amount('Unit cost'),
            'units': whole(f['Opening units']),
          });
        }
        if (kind == 'expense' || kind == 'cost') {
          data['amount'] = amount('Expense');
        }
        if (['task', 'milestone', 'cost', 'fixed', 'hourly'].contains(kind)) {
          data['name'] = f['Description'];
        }
        if (['task', 'milestone'].contains(kind)) data['day'] = day('Deadline');
        if (['milestone', 'fixed', 'payment'].contains(kind)) {
          data['amount'] = amount('Amount');
        }
        if (isTime) {
          data.addAll({
            'billable': f['Type'] == 'Billable',
            if (f['Work description'].isNotEmpty) 'name': f['Work description'],
          });
        }
        if (kind == 'time') {
          data.addAll({
            'day': day('Work date'),
            'minutes': whole(f['Minutes']),
          });
        }
        if (isInvoice) data['day'] = day('Due date');
        if (kind == 'hourly') {
          final rate = amount('Hourly rate');
          final total = hourlyPrice(minutes(), rate);
          if (total <= 0 || total > parent!.n('available')) {
            throw ArgumentError(
              'Check unbilled time and remaining project budget.',
            );
          }
          data.addAll({
            'amount': rate,
            'expected': total,
            'entries': selected.toList(),
          });
          await _review('Issue invoice', [
            '${minutes()} minutes · ${workMoney(rate)}/hour',
          ], total);
        }
        if (isCatalog) {
          if ((f.image?.length ?? 0) > 2000000) {
            throw ArgumentError('Select a product image up to 2 MB');
          }
          data.addAll({
            'sku': f['SKU'],
            'amount': amount('Selling price'),
            'minimum': whole(f['Minimum stock'], zero: true),
            for (final label in ['Barcode', 'Category', 'Variant'])
              if (f[label].isNotEmpty) label.toLowerCase(): f[label],
            if (expiry) 'day': day('Expiry'),
            if (f.image != null) 'image': base64Encode(f.image!),
          });
        }
        if (kind == 'count') {
          final n = whole(f['Counted units'], zero: true);
          final old = parent!.n('units');
          data.addAll({
            'counted': n,
            'expectedUnits': old,
            'name': f['Reason'],
          });
          await _review('Save shelf count', [
            '${parent.name} · $old → $n',
            'Variance ${n - old} units · absolute value at cost',
          ], (n - old).abs() * parent.n('cost'));
        }
        if (kind == 'receive' || kind == 'cancel_order') {
          final remaining = parent!.n('remaining');
          data['expectedUnits'] = remaining;
          if (kind == 'receive') {
            final n = whole(f['Units received']);
            if (n > remaining) {
              throw ArgumentError('Delivery exceeds outstanding quantity');
            }
            data['units'] = n;
          } else {
            data['name'] = f['Reason'];
          }
        }
        if (stock) data['units'] = whole(f['Units']);
        if (['adjust', 'damage', 'return'].contains(kind)) {
          data['name'] = f['Reason'];
        }
        if (kind == 'payment') {
          if (amount('Amount') > parent!.due) {
            throw ArgumentError('Payment exceeds the balance');
          }
          if (retail && f['Cash tendered (INR)'].isNotEmpty) {
            final tender = zeroAmount(f['Cash tendered (INR)']);
            final paid = amount('Amount');
            if (f['Method'] != 'Cash' || tender < paid) {
              throw ArgumentError('Check method and cash tendered');
            }
            data['tender'] = tender;
            await _review('Record cash', [
              'Cash · ${workMoney(tender)}',
              'Give change · ${workMoney(tender - paid)}',
            ], paid);
          }
          data.addAll({
            'method': f['Method'],
            if (f['Reference'].isNotEmpty) 'reference': f['Reference'],
          });
        }
        if (kind == 'bill') {
          if (cart.isEmpty) throw ArgumentError('Choose at least one product');
          final lines = <Map<String, Object>>[];
          final review = <String>[];
          int subtotal = 0;
          for (final p in products) {
            final qty = cart[p.id] ?? 0;
            if (qty == 0) continue;
            if (qty > p.n('units') || qty > 999999999999 ~/ p.n('amount')) {
              throw ArgumentError('Check quantity for ${p.name}');
            }
            subtotal += qty * p.n('amount');
            if (subtotal > 999999999999) {
              throw ArgumentError('Order exceeds the amount limit');
            }
            lines.add({'product': p.id, 'units': qty, 'price': p.n('amount')});
            review.add(
              '${p.productLabel} · $qty × ${workMoney(p.n("amount"))}',
            );
          }
          final discount = zeroAmount(f['Discount (INR)']);
          final tax = zeroAmount(f['Tax (%)']);
          final total = retailTotal(subtotal, discount, tax);
          if (total > 999999999999) throw ArgumentError('Check the total');
          data.addAll({
            'tax': tax,
            'discount': discount,
            'lines': lines,
            'expected': total,
          });
          await _review('Issue sale', [
            ...review,
            'Discount ${workMoney(discount)}',
            'Tax ${workMoney(total - subtotal + discount)}',
          ], total);
        }
        if (kind == 'return') {
          data['restock'] = f['Inventory'] == 'Return to shelf';
        }
        if (kind == 'open') {
          data['counted'] = zeroAmount(f['Opening cash (INR)']);
        }
        if (kind == 'close') {
          final value = f['Counted net (INR)'];
          data['counted'] = value.startsWith('-')
              ? -zeroAmount(value.substring(1))
              : zeroAmount(value);
        }
        await repo.save(id, kind, data);
      },
      action: kind == 'bill' || kind == 'hourly' ? 'Review' : 'Confirm',
      success: '$title · Saved',
    );
    if (saved && mounted) {
      refresh();
      if (isInvoice) go('Invoices');
      if (kind == 'bill') go('Sales');
      if (kind == 'project') go('Projects');
      if (kind == 'client') go('Clients');
      if (kind == 'customer' || kind == 'supplier') go('People');
      if (kind == 'product') go('Products');
      if (kind == 'start' || kind == 'stop' || kind == 'time') go('Time');
    }
  }

  String accountLabel(String type) => type[0].toUpperCase() + type.substring(1);
  Future<void> _review(String action, List<String> lines, int total) async {
    final ok = await showDialog<bool>(
      context: context,
      animationStyle: finModalMotion(context),
      builder: (ctx) => AlertDialog(
        title: Text(action),
        scrollable: true,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 10,
          children: [
            for (final label in lines) Text(label),
            Text(
              'Total · ${workMoney(total)}',
              style: Theme.of(ctx).textTheme.titleLarge,
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Back'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    if (ok != true) {
      throw ArgumentError(
        'Review cancelled. You can still change the details.',
      );
    }
  }
}

class _Cart extends StatefulWidget {
  const _Cart(this.products, this.quantities);
  final List<StudioRow> products;
  final Map<String, int> quantities;
  @override
  State<_Cart> createState() => _CartState();
}

class _CartState extends State<_Cart> {
  String query = '';
  final filter = TextEditingController();
  @override
  void dispose() {
    filter.dispose();
    super.dispose();
  }

  Future<void> scan() async {
    final value = await Navigator.push<String>(
      context,
      MaterialPageRoute(builder: (_) => const PaymentScanner(product: true)),
    );
    if (!mounted || value == null) return;
    setState(() {
      filter.text = value.trim();
      query = filter.text.toLowerCase();
      if (query.isEmpty) return;
      final matches = widget.products.where(
        (p) => [
          p.text('sku'),
          p.text('barcode'),
        ].any((v) => v.trim().toLowerCase() == query),
      );
      String message = 'Check scan and select an item manually';
      if (matches.length == 1) {
        final item = matches.single;
        final cart = widget.quantities;
        final count = cart[item.id] ?? 0;
        if (count < item.n('units') && (count > 0 || cart.length < 50)) {
          cart[item.id] = count + 1;
          message = 'Added ${item.name} · ${count + 1} in cart';
        } else {
          message = 'Stock or cart limit reached';
        }
      }
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    });
  }

  @override
  Widget build(BuildContext context) {
    final chosen = widget.quantities;
    final products = widget.products.where(
      (p) => [
        p.name,
        p.text('variant'),
        p.text('sku'),
        p.text('barcode'),
      ].join(' ').toLowerCase().contains(query),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: filter,
          decoration: InputDecoration(
            suffixIcon: IconButton(
              tooltip: 'Scan product barcode',
              icon: const Icon(Icons.qr_code_scanner),
              onPressed: scan,
            ),
            labelText: 'Product, SKU or barcode',
          ),
          onChanged: (v) => setState(() => query = v.toLowerCase()),
        ),
        Text('${chosen.length} products selected'),
        if (products.isEmpty) const Text('No matching stock'),
        for (final p in products.take(20))
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Divider(),
              Text(p.productLabel),
              Text('${workMoney(p.n("amount"))} · ${p.n("units")} available'),
              Row(
                children: [
                  IconButton(
                    tooltip: 'Remove ${p.name}',
                    onPressed: chosen.containsKey(p.id)
                        ? () => setState(() {
                            if (chosen[p.id] == 1) {
                              chosen.remove(p.id);
                            } else {
                              chosen[p.id] = chosen[p.id]! - 1;
                            }
                          })
                        : null,
                    icon: const Icon(Icons.remove_circle_outline),
                  ),
                  Text('${chosen[p.id] ?? 0}'),
                  IconButton(
                    tooltip: 'Add ${p.name}',
                    onPressed:
                        (chosen[p.id] ?? 0) < p.n('units') &&
                            (chosen.containsKey(p.id) || chosen.length < 50)
                        ? () => setState(
                            () => chosen[p.id] = (chosen[p.id] ?? 0) + 1,
                          )
                        : null,
                    icon: const Icon(Icons.add_circle_outline),
                  ),
                ],
              ),
            ],
          ),
        if (products.length > 20)
          const Text('Showing 20 matches. Search to narrow the list.'),
      ],
    );
  }
}
