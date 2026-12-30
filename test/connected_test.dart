import 'dart:convert';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:finsight/auth/api_client.dart';
import 'package:finsight/auth/session.dart';
import 'package:finsight/auth/gate.dart';
import 'package:finsight/finance/data/remote_repository.dart';
import 'package:finsight/finance/domain/money.dart';
import 'package:finsight/finance/domain/transactions.dart';
import 'package:finsight/finance/domain/ledger.dart';
import 'package:finsight/finance/domain/insights.dart';
import 'package:finsight/features/personal/account_setup.dart';
import 'package:finsight/features/personal/own_transfer.dart';
import 'package:finsight/features/personal/widgets/history_page.dart';
import 'package:finsight/finance/state/finance.dart';
import 'package:finsight/features/personal/widgets/payment_history.dart';
import 'package:finsight/features/personal/pay_screen.dart';
import 'package:finsight/finance/domain/planning.dart';

class MemoryCredentials implements Credentials {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> save(String? v) async {
    value = v;
  }
}

http.Response json(Json value) => http.Response(jsonEncode(value), 200);
http.Response tokens(String access, [String id = 'u']) => json({
  'access': access,
  'refresh': 'r$access',
  'user': {'id': id, 'name': 'Sample'},
});
Json snapshot() => {
  'uid': 'u',
  'start': '2026-01-01T00:00:00Z',
  'end': '2026-02-01T00:00:00Z',
  'accounts': [
    {
      'id': 'a',
      'name': 'Bank',
      'opening': 2000,
      'balance': 1400,
      'kind': 'bank',
    },
  ],
  'transactions': [
    {
      'id': 't',
      'account': 'a',
      'kind': 'expense',
      'amount': 600,
      'date': '2026-01-04T00:00:00Z',
      'category': 'Other',
      'description': 'Example',
      'merchant': '',
      'revision': 0,
      'source': 'manual',
      'status': 'posted',
    },
  ],
  'goals': [],
  'policies': [],
  'bills': [],
  'budgets': [],
  'payments': [],
  'images': {},
};

void main() {
  testWidgets('Transfer only posts after explicit review and returns receipt', (
    tester,
  ) async {
    int writes = 0;
    final api = ApiClient(
      'https://example.test',
      client: MockClient((r) async {
        if (r.url.path.endsWith('login')) return tokens('test');
        if (r.method == 'POST') {
          writes++;
          final body = jsonDecode(r.body);
          expect(body['account'], 'a');
          expect(body['destination'], 'b');
          expect(body['amount'], 125);
          return json({'id': body['id'], 'status': 'posted'});
        }
        final data = snapshot();
        data['accounts'] = [
          ...data['accounts'],
          {
            'id': 'b',
            'name': 'Reserve',
            'opening': 0,
            'balance': 0,
            'kind': 'cash',
          },
        ];
        return json(data);
      }),
    );
    await api.login('user@example.test', 'ignored');
    final repo = RemoteRepository(api);
    final data = await repo.snapshot();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [financeRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(home: Scaffold(body: TransferBar(data))),
      ),
    );
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    await tap('Transfer between accounts');
    await tester.enterText(find.byType(TextFormField).first, '1.25');
    await tap('Review transfer');
    expect(writes, 0);
    await tap('Confirm simulation');
    expect(writes, 1);
    expect(find.text('Transfer receipt'), findsOneWidget);
  });

  testWidgets(
    'First steps can be skipped and resumed at 200 percent text size',
    (tester) async {
      tester.view.physicalSize = const Size(320, 840);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = ApiClient(
        'https://example.test',
        client: MockClient((r) async {
          if (r.url.path.endsWith('login')) return tokens('test');
          final empty = snapshot();
          empty['accounts'][0]['balance'] = 2000;
          empty['transactions'] = [];
          return json(empty);
        }),
      );
      await api.login('user@example.test', 'ignored');
      final data = await RemoteRepository(api).snapshot();
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: SingleChildScrollView(child: FirstSteps(data)),
            ),
          ),
        ),
      );
      expect(find.text('Record your first transaction'), findsOneWidget);
      await tester.ensureVisible(find.text('Skip for now'));
      await tester.tap(find.text('Skip for now'));
      await tester.pumpAndSettle();
      expect(find.text('Your first steps'), findsNothing);
      await tester.tap(find.text('Resume setup'));
      await tester.pumpAndSettle();
      expect(find.text('Your first steps'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  test(
    'Missing acknowledgement checks the committed transaction before a retry',
    () async {
      int writes = 0;
      late Json saved;
      final api = ApiClient(
        'https://example.test',
        client: MockClient((r) async {
          if (r.url.path.endsWith('login')) return tokens('test');
          if (r.url.path.endsWith('snapshot')) return json(snapshot());
          if (r.method == 'POST') {
            writes++;
            saved = jsonDecode(r.body) as Json;
            throw http.ClientException('Interrupted');
          }
          expect(r.url.path, endsWith('/transactions/once'));
          return json({
            ...saved,
            'uid': 'u',
            'source': 'manual',
            'status': 'posted',
          });
        }),
      );
      await api.login('user@example.test', 'ignored');
      final repo = RemoteRepository(api);
      await repo.snapshot();
      await repo.create(
        TransactionDraft(
          type: TransactionType.expense,
          amount: MonetaryAmount(30),
          accountId: 'Bank',
          category: 'Travel',
          date: DateTime.utc(2026),
          description: 'Bus',
        ),
        requestId: 'once',
      );
      expect(writes, 1);
    },
  );

  for (final paged in [true, false]) {
    testWidgets(
      'server paging $paged active pages reserve every bill and load a pending review only on tap',
      (tester) async {
        var reads = 0;
        final api = ApiClient(
          'https://example.test',
          client: MockClient((r) async {
            if (r.url.path.endsWith('login')) return tokens('ok');
            final next = r.url.path.endsWith('history/schedules');
            if (next || r.url.path.endsWith('snapshot')) {
              if (next) {
                expect(r.url.queryParameters, {
                  'version': 'v1',
                  'offset': '10',
                });
              } else {
                expect(r.url.queryParameters['schedules'], 'true');
              }
              return json({
                ...snapshot(),
                if (paged)
                  'schedule': {'version': 'v1', 'total': 11, 'reserved': 1100},
                'bills': [
                  for (
                    var i = next ? 11 : 1;
                    i <= (paged && !next ? 10 : 11);
                    i++
                  )
                    {
                      'id': 'b$i',
                      'name': 'Service $i',
                      'frequency': 'once',
                      'amount': 100,
                      'due': DateTime.utc(2026, 1, i).toIso8601String(),
                      if (i == 11) 'pending_id': 'p11',
                    },
                ],
              });
            }
            expect(r.method, 'GET');
            expect(r.url.path, endsWith('payments/p11/review'));
            reads++;
            return json({
              'id': 'p11',
              'uid': 'u',
              'bill': 'b11',
              'account': 'a',
              'amount': 100,
              'recipient': 'Utility',
              'description': 'Review 11',
              'created': '2026-01-01T00:00:00Z',
              'status': 'pending',
            });
          }),
        );
        await api.login('user@example.test', 'ignored');
        final repo = RemoteRepository(api);
        final data = await repo.snapshot();
        expect(data.reserved.minor, 1100);
        expect(data.safeToSpend.minor, 300);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [financeRepositoryProvider.overrideWithValue(repo)],
            child: MaterialApp(
              home: Scaffold(
                body: SingleChildScrollView(child: ActiveBills(data)),
              ),
            ),
          ),
        );
        expect(find.text('Pay'), findsNWidgets(10));
        await tester.tap(find.byTooltip('Next bills'));
        await tester.pumpAndSettle();
        expect(reads, 0);
        await tester.tap(find.text('Review'));
        await tester.pumpAndSettle();
        expect(find.text('Review simulation'), findsOneWidget);
        expect(reads, 1);
        await tester.tapAt(const Offset(4, 4));
        await tester.pumpAndSettle();
        expect(reads, 1);
      },
    );
  }
  test(
    'a reopened cycle does not project an already settled successor',
    () async {
      final api = ApiClient(
        'https://example.test',
        client: MockClient((r) async {
          if (r.url.path.endsWith('login')) return tokens('ok');
          expect(r.url.queryParameters['paged'], 'true');
          return json({
            ...snapshot(),
            'payment_version': 'v1',
            'bills': [
              {
                'id': 'rent',
                'name': 'Rent',
                'amount': 300,
                'due': '2025-12-05T00:00:00Z',
                'frequency': 'monthly',
                'anchor': 5,
                'has_successor': true,
              },
              {
                'id': 'rent++',
                'name': 'Rent',
                'amount': 300,
                'due': '2026-02-05T00:00:00Z',
                'frequency': 'monthly',
                'anchor': 5,
              },
            ],
          });
        }),
      );
      await api.login('user@example.test', 'ignored');
      final data = await RemoteRepository(api).snapshot();
      expect(data.upcoming.length, 2);
      expect(data.reserved.minor, 300);
      expect(data.safeToSpend.minor, 1100);
    },
  );

  testWidgets(
    'payment history reads a second page and refreshes on version change',
    (tester) async {
      final offsets = <int>[];
      final api = ApiClient(
        'https://example.test',
        client: MockClient((r) async {
          if (r.url.path.endsWith('login')) return tokens('ok');
          if (r.url.path.endsWith('snapshot')) {
            return json({...snapshot(), 'payment_version': 'v1'});
          }
          final q = r.url.queryParameters;
          expect(q['bills_only'], 'true');
          final offset = int.parse(q['offset']!);
          offsets.add(offset);
          return json({
            'total': 21,
            'payments': [
              for (var i = offset; i < offset + 20 && i < 21; i++)
                {
                  'uid': 'u',
                  'id': 'p$i',
                  'account': 'a',
                  'amount': 100,
                  'description': 'Bill $i',
                  'recipient': 'Utility',
                  'created': '2026-01-01T00:00:00Z',
                  'status': 'successful',
                  'bill': 'b$i',
                  'due': '2026-01-02T00:00:00Z',
                  'frequency': 'monthly',
                },
            ],
          });
        }),
      );
      await api.login('user@example.test', 'ignored');
      final repo = RemoteRepository(api);
      final data = await repo.snapshot();
      expect(data.plan.payments, isEmpty);
      Widget view(PlanRecords plan) => ProviderScope(
        overrides: [financeRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: PaymentHistory(
                plan: plan,
                billsOnly: true,
                tile: (p) => Text('${p.description} ${p.frequency!.name}'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpWidget(view(data.plan));
      await tester.pumpAndSettle();
      expect(find.text('1–20 of 21'), findsOneWidget);
      await tester.tap(find.byTooltip('Next payments'));
      await tester.pumpAndSettle();
      expect(find.text('Bill 20 monthly'), findsOneWidget);
      expect(find.text('Bill 0 monthly'), findsNothing);
      await tester.pumpWidget(view(const PlanRecords(paymentVersion: 'v2')));
      await tester.pumpAndSettle();
      expect(offsets, [0, 20, 0]);
    },
  );

  testWidgets(
    'compact ledger uses full totals and requests only the selected page',
    (tester) async {
      final offsets = <int>[];
      final data = snapshot();
      data['accounts'][0]['balance'] = 1200;
      final api = ApiClient(
        'https://example.test',
        client: MockClient((r) async {
          if (r.url.path.endsWith('login')) return tokens('ok');
          if (r.url.path.endsWith('snapshot')) {
            expect(r.url.queryParameters['compact'], 'true');
            return json({
              ...data,
              'version': 'revision',
              'summary': {
                'income': 500,
                'balances': {'a': 1200},
                'months': [
                  {},
                  {},
                  {'Other': 300},
                  {'Other': 1300},
                ],
                'paid': ['gas'],
                'categories': ['Other'],
                'unusual': 'Lunch',
              },
            });
          }
          expect(r.url.path.endsWith('history/search'), isTrue);
          final body = jsonDecode(r.body);
          expect(body['version'], 'revision');
          expect(body['account'], 'a');
          expect(body['term'], 'Tea');
          offsets.add(body['offset']);
          return json({
            'transactions': [
              for (var i = 0; i < 20; i++)
                {
                  ...data['transactions'][0] as Json,
                  'id': 't$i',
                  'description': 'Tea ${offsets.last + i}',
                },
            ],
            'more': offsets.last < 4980,
            'total': 5000,
          });
        }),
      );
      await api.login('user@example.test', 'ignored');
      final repo = RemoteRepository(api);
      final result = await repo.snapshot();
      expect(result.paid('gas'), isTrue);
      expect(result.totalBalance.minor, 1200);
      expect(result.cashflow.expenses.minor, 1300);
      expect(result.cashflow.income.minor, 500);
      expect(Insights(result).monthly[2]?.minor, 300);
      expect(Insights(result).insights.join(), contains('Lunch'));
      await tester.pumpWidget(
        ProviderScope(
          overrides: [financeRepositoryProvider.overrideWithValue(repo)],
          child: MaterialApp(
            home: Scaffold(
              body: SingleChildScrollView(
                child: HistoryPage(
                  summary: result.summary!,
                  query: const TransactionQuery(
                    search: 'Tea',
                    accountId: 'Bank',
                  ),
                  onTap: (_) {},
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('History · 1–20 of 5000'), findsOneWidget);
      await tester.tap(find.byTooltip('Next page'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('History · 21–40 of 5000'), findsOneWidget);
      await tester.tap(find.byTooltip('Last page'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(find.text('Page 250 of 250'), findsOneWidget);
      await tester.tap(find.byTooltip('First page'));
      await tester.pump(const Duration(milliseconds: 350));
      await tester.pumpAndSettle();
      expect(offsets, [0, 20, 4980, 0]);
    },
  );

  test('multiple pages reconcile, share immutable posted history and reject foreign rows', () async {
    var owner = 'u';
    final api = ApiClient(
      'https://example.test',
      client: MockClient((r) async {
        if (r.url.path.endsWith('login')) return tokens('ok');
        final data = snapshot();
        if (r.url.path.endsWith('snapshot')) {
          data['accounts'][0]['balance'] = 200;
          return json({...data, 'more': true, 'version': 'v'});
        }
        final offset = int.parse(r.url.queryParameters['offset']!);
        expect(offset, inInclusiveRange(1, 2));
        return json({
          'transactions': [
            {
              ...data['transactions'][0] as Json,
              'id': 't$offset',
              'uid': owner,
            },
          ],
          'more': offset == 1,
          'version': 'v',
        });
      }),
    );
    await api.login('user@example.test', 'ignored');
    final repo = RemoteRepository(api);
    final result = await repo.snapshot();
    expect(result.totalBalance.minor, 200);
    expect(result.history, hasLength(3));
    expect(identical(result.history, result.recentTransactions), isTrue);
    expect(result.history.clear, throwsUnsupportedError);
    owner = 'other';
    await expectLater(repo.snapshot(), throwsStateError);
  });

  test('history version changes reject partial reconciliation', () async {
    var version = 'same';
    final api = ApiClient(
      'https://example.test',
      client: MockClient((r) async {
        if (r.url.path.endsWith('login')) return tokens('ok');
        if (r.url.path.endsWith('snapshot')) {
          return json({
            ...snapshot(),
            'more': true,
            'version': 'same',
            'transactions': [],
          });
        }
        expect(r.url.queryParameters['offset'], '0');
        return json({
          'transactions': snapshot()['transactions'],
          'version': version,
          'more': false,
        });
      }),
    );
    await api.login('user@example.test', 'ignored');
    final repo = RemoteRepository(api);
    expect((await repo.snapshot()).totalBalance.minor, 1400);
    version = 'changed';
    await expectLater(repo.snapshot(), throwsStateError);
  });
  test('erasure clears native credentials after acknowledgement', () async {
    final vault = MemoryCredentials();
    final api = ApiClient(
      'https://example.test',
      credentials: vault,
      client: MockClient((r) async {
        if (r.url.path.endsWith('login')) return tokens('ok');
        expect(jsonDecode(r.body)['confirmation'], 'DELETE');
        return json({'ok': true});
      }),
    );
    await api.login('user@example.test', 'ignored');
    await api.erase('synthetic');
    expect(api.user, isNull);
    expect(vault.value, isNull);
  });

  test('session restores, refreshes concurrent requests once and clears credentials', () async {
    final storage = MemoryCredentials()..value = 'old';
    var count = 0;
    final api = ApiClient(
      'https://example.test',
      credentials: storage,
      client: MockClient((r) async {
        if (r.url.path.endsWith('refresh')) {
          count++;
          await Future<void>.delayed(const Duration(milliseconds: 4));
          return tokens('$count');
        }
        return r.headers['Authorization'] == 'Bearer 1'
            ? http.Response('', 401)
            : json({});
      }),
    );
    final container = ProviderContainer(
      overrides: [apiProvider.overrideWithValue(api)],
    );
    addTearDown(container.dispose);
    expect((await container.read(sessionProvider.future))!['id'], 'u');
    await Future.wait([api.call('snapshot'), api.call('snapshot')]);
    expect(count, 2);
    expect(storage.value, 'r2');
    await container.read(sessionProvider.notifier).logout();
    expect(storage.value, isNull);
    expect(container.read(sessionProvider).value, isNull);
    await expectLater(api.call('snapshot'), throwsStateError);
  });
  test('different user after refresh cannot replay an old write', () async {
    int writes = 0;
    final api = ApiClient(
      'https://example.test',
      client: MockClient((r) async {
        if (r.url.path.endsWith('login')) return tokens('first');
        if (r.url.path.endsWith('refresh')) return tokens('next', 'v');
        writes++;
        return http.Response('', 401);
      }),
    );
    await api.login('user@example.com', 'ignored');
    await expectLater(api.call('payments', method: 'POST'), throwsStateError);
    expect(writes, 1);
    expect(api.user, isNull);
  });
  test('remote repository reconciles balances and sends exact paise', () async {
    final data = snapshot();
    final api = ApiClient(
      'https://example.test',
      client: MockClient((r) async {
        if (r.url.path.endsWith('login')) return tokens('first');
        if (r.url.path.endsWith('snapshot')) return json(data);
        final body = jsonDecode(r.body);
        expect(body['amount'], 99);
        expect(body['account'], 'a');
        expect(body.containsKey('uid'), false);
        return json({});
      }),
    );
    await api.login('user@example.com', 'ignored');
    final repo = RemoteRepository(api);
    expect((await repo.snapshot()).totalBalance.minor, 1400);
    await repo.create(
      TransactionDraft(
        type: TransactionType.expense,
        amount: MonetaryAmount(99),
        accountId: 'Bank',
        category: 'Other',
        date: DateTime.now(),
        description: 'Test',
      ),
      requestId: 'unique',
    );
    data['accounts'][0]['balance'] = 1000;
    await expectLater(repo.snapshot(), throwsStateError);
  });
  test('network and validation failures never create a session', () async {
    for (final status in [0, 422]) {
      final api = ApiClient(
        'https://example.test',
        client: MockClient((r) async {
          if (status == 0) throw http.ClientException('offline');
          return http.Response('', status);
        }),
      );
      await expectLater(api.login('test', 'ignored'), throwsStateError);
      expect(api.user, isNull);
    }
  });
  test('Android sign-up registers and signs in using native storage', () async {
    final vault = MemoryCredentials();
    final requests = <String>[];
    final api = ApiClient(
      'https://example.test',
      credentials: vault,
      client: MockClient((r) async {
        requests.add(r.url.path);
        expect(r.headers['X-Client'], 'native');
        final body = jsonDecode(r.body);
        expect(body['email'], 'new@example.com');
        if (r.url.path.endsWith('/register')) {
          expect(body['name'], 'New user');
          return http.Response('{}', 201);
        }
        return tokens('new-session');
      }),
    );
    await api.login(
      ' new@example.com ',
      'test-fixture-only',
      name: ' New user ',
    );
    expect(requests, ['/api/v1/auth/register', '/api/v1/auth/login']);
    expect(vault.value, 'rnew-session');
  });
  if (!const bool.fromEnvironment('CLOSED_BETA')) {
    testWidgets('Sign up rejects mismatched passwords locally', (tester) async {
      final api = ApiClient(
        'https://example.test',
        credentials: MemoryCredentials(),
        client: MockClient((_) async => fail('Unexpected network call')),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiProvider.overrideWithValue(api)],
          child: const AuthGate(),
        ),
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Create an account'));
      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(2), 'test-fixture-only');
      await tester.ensureVisible(find.text('Sign up'));
      await tester.tap(find.text('Sign up'));
      await tester.pumpAndSettle();
      expect(find.text('Passwords do not match.'), findsOneWidget);
    });
  }
  testWidgets(
    'loading and unauthenticated users cannot see financial navigation',
    (tester) async {
      final response = Completer<http.Response>();
      final api = ApiClient(
        'https://example.test',
        client: MockClient((_) => response.future),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiProvider.overrideWithValue(api)],
          child: const AuthGate(),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      response.complete(http.Response('', 204));
      await tester.pumpAndSettle();
      expect(find.text('Log in'), findsOneWidget);
      const beta = bool.fromEnvironment('CLOSED_BETA');
      expect(
        find.text('Create an account'),
        beta ? findsNothing : findsOneWidget,
      );
      expect(
        find.textContaining('Private beta'),
        beta ? findsOneWidget : findsNothing,
      );
      await tester.tap(find.text('Log in'));
      await tester.pump();
      expect(
        find.byWidgetPredicate(
          (widget) =>
              widget is Semantics && widget.properties.liveRegion == true,
        ),
        findsWidgets,
      );
      expect(find.text('Track'), findsNothing);
    },
  );
}
