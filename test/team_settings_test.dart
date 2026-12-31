import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finsight/auth/api_client.dart';
import 'package:finsight/auth/factor.dart';
import 'package:finsight/auth/session.dart';
import 'package:finsight/features/insights/team.dart';
import 'package:finsight/finance/domain/profile.dart';

class _Api extends Fake implements ApiClient {
  @override
  Json get user => {'id': 'owner', 'email': 'tester@example.com'};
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
      return body?['action'] == 'begin' ? {'key': 'A' * 32} : {'ok': true};
    }
    if (path == 'auth/factor') return {'enabled': false};
    return {
      'member': 'owner',
      'assignments': [],
      'events': [],
      'rewards': <String, dynamic>{},
      'grants': [],
      'choices': [],
      'role': path.split('/').last,
    };
  }
}

void main() {
  late _Api api;
  setUp(() {
    api = _Api();
  });
  Future<void> open(WidgetTester t, Widget child) async {
    t.view.physicalSize = const Size(340, 680);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      ProviderScope(
        overrides: [apiProvider.overrideWithValue(api)],
        child: MaterialApp(home: Scaffold(body: child)),
      ),
    );
    await t.pumpAndSettle();
  }

  for (final p in [
    ProfileType.merchant,
    ProfileType.business,
    ProfileType.freelancer,
  ]) {
    testWidgets('Team access for ${p.name}', (t) async {
      await open(t, TeamLink(p));
      await t.tap(find.text('Team access'));
      await t.pumpAndSettle();
      expect(find.text('Assign ${p.name}'), findsOneWidget);
      expect(api.submitted, isNull);
    });
  }
  testWidgets('Setup requires second confirmation after QR', (t) async {
    await open(t, const FactorDialog(false));
    await t.enterText(find.byType(TextField), 'example password');
    await t.tap(find.text('Set up'));
    await t.pumpAndSettle();
    expect(api.submitted?['action'], 'begin');
    await t.enterText(find.byType(TextField).last, '123456');
    await t.tap(find.text('Enable'));
    await t.pumpAndSettle();
    expect(api.submitted?['code'], '123456');
    expect(find.textContaining('Authenticator enabled'), findsOneWidget);
  });
}
