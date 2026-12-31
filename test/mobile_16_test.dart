import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:finsight/auth/api_client.dart';
import 'package:finsight/auth/session.dart';
import 'package:finsight/auth/presentation.dart';
import 'package:finsight/features/insights/desk.dart';
import 'package:finsight/finance/data/desk_repository.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/domain/work.dart';

class _Session extends Session {
  @override
  Future<Json?> build() async => ref.read(apiProvider).user;
}

class _Api extends Fake implements ApiClient {
  String owner = 'a';
  bool offline = false, simulation = true;
  @override
  Json get user => {'id': owner, 'simulation': simulation};
  @override
  Future<Json> call(
    String path, {
    String method = 'GET',
    Json? body,
    List<Json>? bodyList,
  }) async {
    if (offline) throw ConnectionFailure('Offline');
    if (path.startsWith('desk/')) return {'version': 1, 'rows': []};
    return {
      'today': '2026-01-01',
      'profile': path.split('/').last,
      'months': [
        {'month': '2026-01', 'income': 10000, 'expenses': 5000, 'net': 5000},
      ],
      'totals': {},
      'alerts': [],
      'coach': [],
      'calendar': [],
    };
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test(
    'offline draft stays scoped and cannot overwrite a pending record',
    () async {
      final api = _Api();
      final r = DeskRepository(api, ProfileType.business);
      await r.read();
      api.offline = true;
      await r.draft('Break even', ['Sample', 100, 2, 1, 50], 1);
      expect((await r.read())['draft']['version'], 1);
      await expectLater(r.draft('Second', [], 1), throwsStateError);
      await r.draft('Cash runway', ['Project', 200, 4, 6, 2, 3], 1);
      final pending = await r.read();
      expect(pending['queued'], 2);
      expect(pending['draft']['kind'], 'Break even');
      await r.discard(pending['draft']['key']);
      expect((await r.read())['draft']['kind'], 'Cash runway');
      api.owner = 'b';
      await expectLater(r.read(), throwsStateError);
      expect(
        await DeskRepository(api, ProfileType.business).pending.read(),
        isNull,
      );
      expect(display('Client share %', 412), '4.12%');
    },
  );
  for (final demo in [true, false]) {
    testWidgets('Presentation gated and initially masked · $demo', (t) async {
      final api = _Api()..simulation = demo;
      await t.pumpWidget(
        ProviderScope(
          overrides: [
            apiProvider.overrideWithValue(api),
            sessionProvider.overrideWith(_Session.new),
          ],
          child: const MaterialApp(home: DemoPresentation()),
        ),
      );
      await t.pumpAndSettle();
      if (!demo) {
        expect(find.textContaining('Simulation ended'), findsOneWidget);
        return;
      }
      for (final p in ProfileType.values) {
        expect(find.text(p.title), findsOneWidget);
        expect(find.text('Totals hidden'), findsOneWidget);
        if (p != ProfileType.merchant) {
          final next = find.text('Next profile');
          await t.scrollUntilVisible(
            next,
            160,
            scrollable: find.byType(Scrollable).first,
          );
          await t.pumpAndSettle();
          await t.tap(next);
          await t.pumpAndSettle();
        }
      }
    });
  }
}
