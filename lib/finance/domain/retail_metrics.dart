import 'dart:math';

import 'studio.dart';

/// Item demand counts net units from sales in the 30 days through today.
/// Revenue excludes sales tax and apportions line discounts in integer paise.
class RetailMetrics {
  RetailMetrics(StudioBook book) {
    final cutoff = DateTime.parse('${book.today}T00:00:00Z')
        .subtract(const Duration(days: 29))
        .toIso8601String()
        .substring(0, 10);
    for (final order in book.all('orders')) {
      if (!order.yes('received')) {
        _add(
          _onOrder,
          order.text('parent'),
          order.n('remaining') > 0 ? order.n('remaining') : order.n('units'),
        );
      }
    }
    // FIFO estimate: the most recent inflows account for the unsold units.
    // Transfers leave combined shelf and storage quantities unchanged.
    final remaining = {
      for (final i in book.all('items')) i.id: i.n('units') + i.n('stored'),
    };
    final today = DateTime.parse('${book.today}T00:00:00Z');
    for (final h in book.history) {
      void inflow(String product, int units) {
        final n = remaining[product] ?? 0;
        if (n <= 0 || units <= 0) return;
        remaining[product] = n - units;
        _oldest[product] = today
            .difference(DateTime.parse('${h.text("posted")}T00:00:00Z'))
            .inDays;
      }

      if (h.kind == 'product') inflow(h.id, h.n('units'));
      if (h.kind == 'restock' || h.kind == 'adjust') {
        inflow(h.text('parent'), h.n('units'));
      }
      if (h.kind == 'count') inflow(h.text('parent'), h.n('delta'));
      if (h.kind == 'receive') {
        final order = book.find('orders', h.text('parent'))!;
        inflow(
          order.text('parent'),
          h.n('units') > 0 ? h.n('units') : order.n('units'),
        );
      }
      if (h.kind == 'return' && h.yes('restock')) {
        for (final line in book.find('docs', h.text('parent'))!.rows('lines')) {
          inflow(line.text('product'), line.n('units'));
        }
      }
      if (h.kind == 'sale' && h.text('posted').compareTo(cutoff) >= 0) {
        _add(_recent, h.text('parent'), h.n('units'));
      }
      if (h.text('posted') != book.today) continue;
      if (h.kind == 'payment') _add(channels, h.text('method'), h.n('amount'));
      if (h.kind == 'return') {
        for (final payment
            in book.find('docs', h.text('parent'))!.rows('payments')) {
          _add(channels, payment.text('method'), -payment.n('amount'));
        }
      }
    }
    for (final doc in book.invoices) {
      if (doc.yes('returned')) continue;
      final lines = doc.rows('lines');
      final subtotal = lines.fold<int>(
        0,
        (n, l) => n + l.n('price') * l.n('units'),
      );
      if (subtotal == 0) continue;
      int running = 0, allocated = 0;
      for (final l in lines) {
        final id = l.text('product');
        if (doc.text('created').compareTo(cutoff) >= 0) {
          _add(_recent, id, l.n('units'));
        }
        running += l.n('units') * l.n('price');
        final share =
            (BigInt.from(running) *
                    BigInt.from(doc.n('discount')) ~/
                    BigInt.from(subtotal))
                .toInt();
        _add(_discounts, id, share - allocated);
        allocated = share;
      }
    }
  }

  final Map<String, int> _recent = {},
      _oldest = {},
      _onOrder = {},
      _discounts = {},
      channels = {};
  void _add(Map<String, int> map, String key, int value) =>
      map[key] = (map[key] ?? 0) + value;

  int? oldest(StudioRow item) => _oldest[item.id];
  int recent(StudioRow item) => _recent[item.id] ?? 0;
  int onOrder(StudioRow item) => _onOrder[item.id] ?? 0;
  int grossProfit(StudioRow item) =>
      item.n('paid') - item.n('expenses') - (_discounts[item.id] ?? 0);
  int get linkedNet => channels.values.fold(0, (n, v) => n + v);

  int reorder(StudioRow item) => max(
    0,
    recent(item) +
        item.n('minimum') -
        item.n('units') -
        item.n('stored') -
        onOrder(item),
  );
  int? daysLeft(StudioRow item) =>
      recent(item) == 0 ? null : item.n('units') * 30 ~/ recent(item);

  String pace(StudioRow item) {
    final units = recent(item);
    if (units >= 10) return 'Fast-moving';
    if (units > 0) return 'Slow-moving';
    if (item.n('units') + item.n('stored') == 0) return 'Out of stock';
    return (oldest(item) ?? item.n('age')) >= 30 ? 'No movement' : 'New stock';
  }
}
