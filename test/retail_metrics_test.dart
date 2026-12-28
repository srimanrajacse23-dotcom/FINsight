import 'package:finsight/finance/domain/retail_metrics.dart';
import 'package:finsight/finance/domain/studio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final first = StudioRow({
    'id': 'tea',
    'units': 2,
    'stored': 3,
    'minimum': 5,
    'paid': 100,
    'expenses': 30,
  });
  final second = StudioRow({
    'id': 'coffee',
    'units': 10,
    'paid': 200,
    'expenses': 100,
  });
  test('Reorder counts only unreceived units and excludes cancelled stock', () {
    final partial = StudioBook({
      'today': '2026-03-01',
      'items': {'tea': first.data},
      'docs': {},
      'history': [],
      'orders': {
        'inbound': {'parent': 'tea', 'units': 10, 'remaining': 3},
        'cancelled': {
          'parent': 'tea',
          'units': 4,
          'cancelled': 4,
          'received': true,
        },
      },
    });
    expect(RetailMetrics(partial).onOrder(first), 3);
  });
  final book = StudioBook({
    'today': '2026-03-01',
    'items': {'tea': first.data, 'coffee': second.data},
    'orders': {
      'shipped': {'parent': 'tea', 'units': 3},
      'received': {'parent': 'tea', 'units': 4, 'received': true},
    },
    'history': [
      {'kind': 'product', 'id': 'tea', 'posted': '2025-09-01', 'units': 101},
      {'kind': 'product', 'id': 'coffee', 'posted': '2025-09-01', 'units': 11},
      {'kind': 'sale', 'posted': '2026-01-30', 'parent': 'tea', 'units': 90},
      {'kind': 'sale', 'posted': '2026-01-31', 'parent': 'tea', 'units': 11},
      {'kind': 'restock', 'parent': 'tea', 'posted': '2026-02-07', 'units': 3},
      {'kind': 'restock', 'parent': 'tea', 'posted': '2026-02-28', 'units': 4},
      {
        'kind': 'payment',
        'posted': '2026-03-01',
        'method': 'QR',
        'amount': 209,
      },
      {'kind': 'return', 'posted': '2026-03-01', 'parent': 'refund'},
    ],
    'docs': {
      'receipt': {
        'created': '2026-03-01',
        'discount': 10,
        'lines': [
          {'product': 'tea', 'units': 1, 'price': 100},
          {'product': 'coffee', 'units': 1, 'price': 200},
        ],
      },
      'refund': {
        'created': '2026-03-01',
        'returned': true,
        'lines': [
          {'product': 'tea', 'units': 3, 'price': 100},
        ],
        'payments': [
          {'method': 'Cash', 'amount': 50},
          {'method': 'QR', 'amount': 250},
        ],
      },
    },
  });
  final metrics = RetailMetrics(book);
  test('FIFO age uses latest inflows covering shelf and stored stock', () {
    expect(metrics.oldest(first), 22);
    expect(metrics.oldest(second), 181);
  });
  test('Month boundary demand excludes reversed orders and earlier sales', () {
    expect(metrics.recent(first), 12);
    expect(metrics.daysLeft(first), 5);
    expect(metrics.pace(first), 'Fast-moving');
    expect(metrics.onOrder(first), 3);
    expect(metrics.reorder(first), 9);
    expect(metrics.reorder(second), 0);
  });
  test('Allocated discounts reconcile including the final paise', () {
    expect(metrics.grossProfit(first), 67);
    expect(metrics.grossProfit(second), 93);
    expect(
      metrics.grossProfit(first) + metrics.grossProfit(second),
      300 - 130 - 10,
    );
  });
  test('Closing attributes refunds to the original payment channels', () {
    expect(metrics.channels, {'Cash': -50, 'QR': -41});
    expect(metrics.linkedNet, -91);
  });
}
