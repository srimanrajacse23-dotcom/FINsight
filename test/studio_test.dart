import 'dart:convert';

import 'package:finsight/auth/api_client.dart';
import 'package:finsight/features/studio/workspace.dart';
import 'package:finsight/finance/data/work_repository.dart';
import 'package:finsight/finance/domain/studio.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:finsight/finance/state/work.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('Preview totals use discount before tax and round half a paise up', () {
    expect(retailTotal(10000, 1000, 500), 9450);
    expect(retailTotal(51, 1, 100), 51);
    expect(retailTotal(999999999999, 0, 10000), 1999999999998);
    expect(hourlyPrice(90, 12050), 18075);
    expect(hourlyPrice(1, 30), 1);
    for (final text in ['1.000', '-1', '1e4', 'NaN']) {
      expect(() => zeroAmount(text), throwsArgumentError);
    }
    expect(() => retailTotal(200, 200, 0), throwsArgumentError);
    expect(() => retailTotal(200, 0, 10001), throwsArgumentError);
    expect(() => whole('0x20'), throwsArgumentError);
  });
  testWidgets(
    'Merchant phone checkout reviews prices before posting and can back out',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final posts = <Json>[];
      final api = ApiClient(
        'https://example.test',
        client: MockClient((req) async {
          if (req.url.path.endsWith('login')) {
            return http.Response(
              jsonEncode({
                'user': {'id': 'demo'},
                'access': 'demo',
                'refresh': 'demo',
              }),
              200,
            );
          }
          expect(req.url.path, endsWith('studio/merchant'));
          if (req.method == 'POST') {
            posts.add(jsonDecode(req.body));
            return http.Response('{}', 200);
          }
          return http.Response(
            jsonEncode({
              'today': '2026-04-01',
              'people': {},
              'items': {
                'p': {
                  'name': 'Pen',
                  'id': 'p',
                  'sku': 'Blue',
                  'units': 4,
                  'amount': 1205,
                  'cost': 100,
                },
              },
              'orders': {},
              'history': [],
              'docs': {},
              'months': [0, 0, 0, 0, 0, 0, 0],
            }),
            200,
          );
        }),
      );
      addTearDown(api.close);
      await api.login('demo@example.test', 'ignored');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            workRepositoryProvider.overrideWithValue(WorkRepository(api)),
          ],
          child: const MaterialApp(home: StudioWorkspace(ProfileType.merchant)),
        ),
      );
      await tester.pumpAndSettle();
      Future<void> tap(Finder f) async {
        await tester.ensureVisible(f);
        await tester.tap(f);
        await tester.pumpAndSettle();
      }

      Future<void> review() async {
        // The pending confirmation keeps the underlying editor's progress indicator animating.
        await tester.tap(find.text('Review'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 400));
      }

      final position = tester.getCenter(find.text('Closing'));
      await tap(find.text('Sales'));
      expect(tester.getCenter(find.text('Closing')), position);
      await tap(find.text('New sale'));
      await tap(find.byTooltip('Add Pen'));
      await review();
      expect(find.textContaining('Total · ₹12.05'), findsOneWidget);
      expect(posts, isEmpty);
      await tap(find.text('Back').last);
      expect(posts, isEmpty);
      await review();
      await tap(find.text('Issue sale').last);
      expect(posts.single['expected'], 1205);
      expect(posts.single['lines'], [
        {'product': 'p', 'units': 1, 'price': 1205},
      ]);
      expect(tester.takeException(), isNull);
    },
  );
}
