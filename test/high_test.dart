import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finsight/auth/api_client.dart';
import 'package:finsight/auth/session.dart';
import 'package:finsight/features/insights/household.dart';
import 'package:finsight/finance/data/remote_repository.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/state/continuity.dart';

class _Api extends Fake implements ApiClient {
  String id = 'test';
  @override
  Json get user => {'id': id};
  final calls = <String>[];
  Json? last;
  @override
  Future<Json> call(
    String path, {
    String method = 'GET',
    Json? body,
    List<Json>? bodyList,
  }) async {
    calls.add('$method $path');
    if (method == 'POST') last = body;
    if (path == 'continuity/drafts' && body?['id'] == 'conflict') {
      throw DraftConflict('Draft changed');
    }
    if (path == 'continuity') return {'renew': false, 'drafts': []};
    if (path == 'household/commitments') {
      return {
        'totals': [100, 200, 500],
        'items': [],
        'cases': [
          {
            'id': 'x',
            'version': 1,
            'status': 'Flagged',
            'note': 'Tea',
            'date': '2026-11-01',
          },
        ],
      };
    }
    if (path.startsWith('household/coach/')) {
      return {
        'answer': 'Next month',
        'evidence': ['Three months'],
        'action': 'Review',
        'estimate': {'baseline': 500, 'net': 200, 'income': 1000, 'costs': 500},
      };
    }
    return {
      'id': 'sample',
      'month': '2026-12',
      'plans': [
        {
          'revision': 3,
          'owner': 'sample',
          'name': 'My household',
          'active': true,
          'mine': true,
          'members': [],
          'entries': [],
          'spent': 0,
          'limit': 10000,
        },
      ],
    };
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Api api;
  setUp(() {
    api = _Api();
    FlutterSecureStorage.setMockInitialValues({});
  });
  Widget screen(Widget child) => ProviderScope(
    overrides: [apiProvider.overrideWithValue(api)],
    child: MaterialApp(home: child),
  );
  test(
    'A rejected draft never blocks a later draft or deletes a remote copy',
    () async {
      final sync = Continuity(RemoteRepository(api));
      addTearDown(sync.dispose);
      sync.pending.addAll({
        'conflict': {'id': 'conflict'},
        'next': {'id': 'next'},
      });
      await sync.refresh();
      expect(sync.conflicts['conflict'], 'Draft changed');
      expect(sync.pending.keys, ['conflict']);
      expect(sync.retry, isNull);
      await sync.refresh(remove: 'conflict');
      expect(api.calls.any((v) => v.startsWith('DELETE')), isFalse);
      expect(sync.pending, isEmpty);
      api.id = 'other';
      final count = api.calls.length;
      await sync.refresh();
      expect(api.calls.length, count);
    },
  );
  testWidgets('Budget entry uses the selected month and revision', (t) async {
    await t.pumpWidget(screen(const HouseholdPage()));
    await t.pumpAndSettle();
    await t.tap(find.text('Add expense'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextFormField).first, 'Tea');
    await t.enterText(find.byType(TextFormField).last, '12.50');
    await t.tap(find.text('Confirm'));
    await t.pumpAndSettle();
    expect(api.last, {
      'action': 'expense',
      'owner': 'sample',
      'month': '2026-12',
      'revision': 3,
      'label': 'Tea',
      'amount': 1250,
    });
    await t.pumpWidget(const SizedBox.shrink());
  });
  testWidgets('Issue review needs a note and explicit confirmation', (t) async {
    await t.pumpWidget(screen(const HouseholdPage(calendar: true)));
    await t.pumpAndSettle();
    final button = find.text('Investigate');
    await t.ensureVisible(button);
    await t.pumpAndSettle();
    await t.tap(button);
    await t.pumpAndSettle();
    await t.tap(find.text('Confirm'));
    await t.pumpAndSettle();
    expect(api.last, isNull);
    await t.enterText(find.byType(TextFormField), 'Check receipt');
    await t.tap(find.text('Confirm'));
    await t.pumpAndSettle();
    expect(api.last?['action'], 'review');
  });
  for (final profile in ProfileType.values) {
    testWidgets('Coach assumptions and evidence · ${profile.name}', (t) async {
      await t.pumpWidget(screen(CoachLab(profile)));
      await t.pumpAndSettle();
      await t.enterText(find.byType(TextField).last, '21.09');
      await t.tap(find.text('Ask Coach'));
      await t.pumpAndSettle();
      expect(api.last?['extra'], 2109);
      expect(api.calls.single, 'POST household/coach/${profile.name}');
      expect(find.text('Three months'), findsOneWidget);
    });
  }
}
