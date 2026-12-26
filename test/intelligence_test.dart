import 'dart:convert';

import 'package:finsight/auth/api_client.dart';
import 'package:finsight/features/personal/report_history.dart';
import 'package:finsight/features/personal/reports.dart';
import 'package:finsight/finance/data/intelligence.dart';
import 'package:finsight/finance/domain/money.dart';
import 'package:finsight/finance/state/intelligence.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Json sample() => {
  'start': '2026-02-01',
  'end': '2026-02-15',
  'prior': '2026-01-01',
  'summary': {
    'count': 2,
    'income': 10000,
    'expenses': 2500,
    'net': 7500,
    'savings_rate': 7500,
  },
  'previous': {'income': 0, 'expenses': 0, 'net': 0},
  'comparisons': {
    for (final k in ['income', 'expenses', 'net'])
      k: {'direction': 'up', 'change': 100},
  },
  'categories': [
    {'label': 'Cafe', 'value': 2500, 'share': 10000},
  ],
  'merchants': [
    {'label': 'Baker', 'value': 2500, 'count': 1, 'average': 2500},
  ],
  'months': [],
  'calendar': [],
  'largest': [],
  'averages': <String, dynamic>{},
  'classification': <String, dynamic>{},
  'commitments': [],
  'forecast': {
    'estimates': {
      'Monthly expenses': {'low': 3000, 'value': 4000, 'high': 5000},
    },
    'categories': <String, dynamic>{},
    'history': [],
    'confidence': 'limited',
    'explanation': 'Synthetic evidence',
    'through': '2026-02-28',
  },
  'health': {'score': 72, 'factors': [], 'method': 'Available factors'},
  'insights': [
    {
      'id': 'x',
      'level': 'warning',
      'title': 'Review budget',
      'description': 'Forecast above limit',
      'action': 'Review next bill',
      'confidence': 'limited',
      'saved': false,
    },
  ],
};

void main() {
  testWidgets('monthly evidence and cancellation keep snapshots intact', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reportPageProvider.overrideWith(
            (ref, key) async => ReportPage({
              'cutoff': '2025-02-01',
              'more': false,
              'items': [],
              'performance': {
                'months': [
                  {
                    'day': '2026-01-10',
                    'forecast': 200,
                    'actual': 150,
                    'error': 50,
                    'inside': true,
                  },
                ],
                'mae': 50,
                'rmse': 50,
                'bias': 50,
                'coverage': 10000,
              },
            }, true),
          ),
        ],
        child: const MaterialApp(home: ReportHistory()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('1 of 12 closed months'), findsOneWidget);
    await tester.tap(find.text('Monthly errors'));
    await tester.pumpAndSettle();
    expect(find.textContaining('2026-01-10'), findsOneWidget);
    await tester.tap(find.text('Monthly errors'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Manage saved history'));
    await tester.pumpAndSettle();
    final button = find.text('Delete snapshots before 2025-02-01');
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(button, findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  test('range comparison includes mean misses', () {
    final result = Backtest({
      'paired': 0,
      'skipped': 0,
      'conclusion': '',
      'metrics': [],
      'folds': [],
      'ranges': [
        {'name': 'Trend', 'coverage': 5000, 'width': 10000, 'miss': 250},
      ],
    });
    expect(result.ranges.single, contains('Mean miss ₹2.50'));
  });

  testWidgets('narrow history shows original estimate and later error', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 760));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reportPageProvider.overrideWith(
            (ref, key) async => ReportPage({
              'more': false,
              'items': [
                {
                  'day': '2026-01-01',
                  'score': 76,
                  'estimate': {'low': 100, 'value': 200, 'high': 300},
                  'actual': 250,
                  'inside': true,
                  'error': -50,
                  'spent': 100,
                  'bills': 50,
                },
              ],
            }, true),
          ),
        ],
        child: const MaterialApp(home: ReportHistory()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('76/100'), findsOneWidget);
    expect(find.textContaining('Inside range'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('entries page and category filters', (tester) async {
    final keys = <PageRequest>[];
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reportPageProvider.overrideWith((ref, key) async {
            keys.add(key);
            return ReportPage({
              'more': key.index == 0,
              'items': [
                {
                  'kind': 'expense',
                  'amount': 200,
                  'day': '2026-02-01',
                  'category': 'Cafe',
                },
              ],
            }, false);
          }),
        ],
        child: MaterialApp(
          home: ReportHistory(report: Report.decode(sample())),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next page'));
    await tester.pumpAndSettle();
    expect(keys.last.index, 1);
    await tester.tap(find.text('All categories'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cafe').last);
    await tester.pumpAndSettle();
    expect(keys.last.category, 'Cafe');
    expect(keys.last.index, 0);
  });
  test(
    'report mapping supports signed paise, missing baselines and estimates',
    () {
      final report = Report.decode(sample());
      expect(report.estimate, '₹40.00');
      expect(report.distribution.single.value.minor, 2500);
      expect(report.series['Merchants']!.single.label, 'Baker');
      expect(
        report.series['Income vs expenses']!.first.detail,
        contains('no positive baseline'),
      );
      expect(percent(-1234), '−12.34%');
      expect(rupees(-2500), '-₹25.00');
    },
  );
  test('report and coach requests use authenticated session without owner payloads', () async {
    final api = ApiClient(
      'https://example.test',
      client: MockClient((r) async {
        if (r.url.path.endsWith('login')) {
          return http.Response(
            jsonEncode({
              'access': 'access',
              'user': {'id': 'u'},
            }),
            200,
          );
        }
        expect(r.headers['Authorization'], 'Bearer access');
        if (r.method == 'GET') {
          expect(r.url.queryParameters['period'], 'week');
          return http.Response(jsonEncode(sample()), 200);
        }
        if (r.url.path.endsWith('query')) {
          if (jsonDecode(r.body)['local_ai'] == true) {
            expect(jsonDecode(r.body)['previous'], 'budget');
            return http.Response(
              jsonEncode({
                'answer': 'Calculated',
                'source': 'Local Ollama',
                'topic': 'budget',
                'follow_up': 'Bills?',
              }),
              200,
            );
          }
          expect(jsonDecode(r.body), {'question': 'Where did it go?'});
          return http.Response(jsonEncode({'answer': 'Baker'}), 200);
        }
        expect(jsonDecode(r.body), {'amount': 1099, 'kind': 'savings'});
        return http.Response(
          jsonEncode({
            'verdict': 'Affordable',
            'reason': 'Available',
            'values': {'Cash': 2000},
          }),
          200,
        );
      }),
    );
    await api.login('user@example.com', 'test');
    final repo = IntelligenceRepository(api);
    expect((await repo.overview('week')).net, '₹75.00');
    final local = await repo.askLocal('Why?', 'budget');
    expect(local.answer, contains('Local Ollama'));
    expect(local.followUp, 'Bills?');
    expect(await repo.ask('Where did it go?'), 'Baker');
    expect(
      (await repo.simulate('savings', MonetaryAmount(1099))).values['Cash'],
      '₹20.00',
    );
  });
  for (final width in [320.0, 1200.0]) {
    testWidgets('accuracy at $width', (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            backtestProvider.overrideWith(
              (ref) async => Backtest({
                'paired': 1,
                'skipped': 3,
                'coverage': 5000,
                'conclusion': 'Preliminary results',
                'metrics': [
                  {
                    'name': 'Nearest neighbours',
                    'mae': 100,
                    'bias': -50,
                    'rmse': 150,
                    'wape': null,
                  },
                ],
                'folds': [],
              }),
            ),
          ],
          child: const MaterialApp(home: AccuracyScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Nearest neighbours'), findsOneWidget);
      expect(find.textContaining('50.00%'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
    testWidgets('reports at $width show forecast, insights and switch filter', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(Size(width, 740));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final filters = <String>[];
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            reportProvider.overrideWith((ref, key) async {
              filters.add(key);
              await Future<void>.delayed(const Duration(milliseconds: 30));
              return Report.decode(sample());
            }),
          ],
          child: const MaterialApp(home: ReportsScreen()),
        ),
      );
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.pumpAndSettle();
      expect(find.text('Review next bill'), findsOneWidget);
      expect(find.textContaining('₹40.00'), findsOneWidget);
      await tester.tap(find.text('Week'));
      await tester.pumpAndSettle();
      expect(filters, ['month', 'week']);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('failed report exposes retry without a synthetic fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          reportProvider.overrideWith(
            (ref, key) async => throw StateError('offline'),
          ),
        ],
        child: const MaterialApp(home: ReportsScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pump();
    expect(find.text('Report unavailable · Retry'), findsOneWidget);
  });
}
