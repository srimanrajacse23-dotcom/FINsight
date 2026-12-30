import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:finsight/auth/api_client.dart';
import 'package:finsight/auth/session.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/features/insights/desk.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('Worksheet decimal fields preserve minor units without rounding', () {
    expect(deskInput('money', ' 120.05 '), 12005);
    expect(deskInput('money', '81.9'), 8190);
    expect(deskInput('percent', '100'), 10000);
    expect(deskInput('count', '12'), 12);
    expect(deskInput('text', '  Client A '), 'Client A');
    for (final bad in ['-1', '1e2', '1.123', '', 'NaN']) {
      expect(deskInput('money', bad), isNull);
    }
    expect(deskInput('percent', '100.01'), isNull);
    expect(deskInput('count', '1.5'), isNull);
  });

  for (final profile in ProfileType.values) {
    testWidgets('Open and save a ${profile.name} worksheet', (tester) async {
      tester.view.physicalSize = const Size(360, 780);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final api = _Api();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [apiProvider.overrideWithValue(api)],
          child: MaterialApp(home: Scaffold(body: DeskLink(profile))),
        ),
      );
      await tester.tap(find.byType(ListTile));
      await tester.pumpAndSettle();
      expect(api.path, 'desk/${profile.name}');
      await tester.tap(find.text('Add record'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).first, 'Vendor');
      await tester.enterText(find.byType(TextFormField).last, '9.09');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(api.saved?['values'], ['Vendor', 909]);
      expect(api.saved?['version'], 3);
    });
  }
}

class _Api extends Fake implements ApiClient {
  @override
  Json get user => {'id': 'test'};
  String? path;
  Json? saved;
  @override
  Future<Json> call(
    String url, {
    String method = 'GET',
    Json? body,
    List<Json>? bodyList,
  }) async {
    path = url;
    if (method == 'POST') saved = body;
    return {
      'version': 3,
      'forms': {
        'Example': [
          {'label': 'Name', 'type': 'text'},
          {'label': 'Cost', 'type': 'amount'},
        ],
      },
      'rows': [],
    };
  }
}
