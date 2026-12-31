import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:finsight/auth/api_client.dart';
import 'package:finsight/auth/recovery.dart';
import 'package:finsight/auth/session.dart';
import 'package:finsight/features/insights/desk.dart';
import 'package:finsight/features/insights/notebook.dart';
import 'package:finsight/finance/data/centre_repository.dart';
import 'package:finsight/finance/domain/profile.dart';

class _Api extends Fake implements ApiClient {
  String uid = 'deviceA';
  @override
  Json get user => {'id': uid};
  Json? submitted;
  @override
  Future<Json> call(
    String path, {
    String method = 'GET',
    Json? body,
    List<Json>? bodyList,
  }) async {
    if (method == 'POST') {
      submitted = body;
      return {'code': 'a' * 40};
    }
    if (path.startsWith('insights/')) {
      return {
        'today': '2026-10-02',
        'profile': path.split('/').last,
        'months': [
          {'month': '2026-10', 'income': 1400, 'expenses': 900, 'net': 500},
        ],
        'totals': {},
        'alerts': [],
        'calendar': [],
        'coach': [],
      };
    }
    return {
      'version': 9,
      'forms': {
        'Subscriptions': [
          {'type': 'text', 'label': 'Service'},
          {'type': 'amount', 'label': 'Monthly cost'},
          {'type': 'date', 'label': 'Renewal date'},
        ],
      },
      'rows': [
        {
          'id': 'x',
          'kind': 'Subscriptions',
          'status': 'Saved',
          'values': ['Radio', 15000, '2027-01-01'],
          'metrics': {'Annual cost': 180000},
        },
      ],
    };
  }
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  late _Api api;
  setUp(() {
    api = _Api();
  });
  Widget screen(Widget child) => ProviderScope(
    overrides: [apiProvider.overrideWithValue(api)],
    child: MaterialApp(home: Scaffold(body: child)),
  );
  void phone(WidgetTester t) {
    t.view.physicalSize = const Size(360, 780);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
  }

  testWidgets(
    'One-time code requires password and is displayed only on success',
    (t) async {
      phone(t);
      await t.pumpWidget(screen(const RecoveryDialog()));
      await t.tap(find.text('Generate code'));
      await t.pumpAndSettle();
      expect(api.submitted, isNull);
      await t.enterText(find.byType(TextField).first, 'test-password-for-qa');
      await t.tap(find.text('Generate code'));
      await t.pumpAndSettle();
      expect(find.byType(SelectableText), findsOneWidget);
      expect(api.submitted?['password'], 'test-password-for-qa');
    },
  );
  testWidgets('Monthly bill needs confirmation and sends source version', (
    t,
  ) async {
    phone(t);
    await t.pumpWidget(screen(const DeskLink(ProfileType.personal)));
    Future<void> tap(String label) async {
      final target = label == 'Cancel'
          ? find.descendant(
              of: find.byType(AlertDialog),
              matching: find.text(label),
            )
          : find.text(label);
      await t.ensureVisible(target);
      await t.pumpAndSettle();
      await t.tap(target);
      await t.pumpAndSettle();
    }

    await t.tap(find.byType(ListTile));
    await t.pumpAndSettle();
    await tap('Radio');
    await tap('Create monthly bill');
    await tap('Cancel');
    expect(api.submitted, isNull);
    await tap('Create monthly bill');
    await tap('Confirm');
    expect(api.submitted?['version'], 9);
    expect(api.submitted?['action'], 'link');
  });
  testWidgets('Coach history saves only after opt in', (t) async {
    phone(t);
    await t.pumpWidget(
      screen(const CoachNotebook(ProfileType.personal, null, null)),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('Saved replies · 0'));
    await t.pumpAndSettle();
    await t.tap(find.byType(Switch));
    await t.pumpAndSettle();
    await t.pumpWidget(
      screen(
        const CoachNotebook(ProfileType.personal, 'Income?', 'Current income'),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('Saved replies · 1'), findsOneWidget);
  });
  testWidgets('Cached summaries follow owner and profile', (t) async {
    final repo = CentreRepository(api);
    for (final p in ProfileType.values) {
      expect(await repo.cached(p), isNull);
      await repo.overview(p);
      expect((await repo.cached(p))?.report.months.single.net, 500);
      api.uid = 'deviceB';
      expect(await repo.cached(p), isNull);
      api.uid = 'deviceA';
    }
  });
}
