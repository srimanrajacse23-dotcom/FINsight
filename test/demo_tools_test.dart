import 'package:finsight/auth/simulation_ui.dart';

import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'package:finsight/auth/api_client.dart';
import 'package:finsight/auth/session.dart';
import 'package:finsight/auth/settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('Four profile summary and controls fit a narrow phone', (
    t,
  ) async {
    t.view.physicalSize = const Size(320, 640);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.resetPhysicalSize);
    addTearDown(t.view.resetDevicePixelRatio);
    await t.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                SimulationOptions((_, _, _) {}),
                const SimulationSummary({
                  'personal': 251,
                  'business': 54,
                  'freelancer': 62,
                  'merchant': 152,
                }, 'January – June'),
              ],
            ),
          ),
        ),
      ),
    );
    for (final label in ['Personal', 'Business', 'Freelancer', 'Merchant']) {
      expect(find.text(label), findsOneWidget);
    }
    expect(t.takeException(), isNull);
  });

  testWidgets('Walkthrough can compare months and conceal figures', (t) async {
    const months = [
      (month: 'May', incoming: 40000, outgoing: 10000, net: 30000),
      (month: 'April', incoming: 0, outgoing: 0, net: 0),
    ];
    Widget view(bool hidden) =>
        MaterialApp(home: Scaffold(body: DemoFlowCard(months, hidden)));
    await t.pumpWidget(view(true));
    expect(find.text('Totals hidden'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await t.pumpWidget(view(false));
    expect(
      t
          .widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator))
          .value,
      .8,
    );
    await t.tap(find.text('April'));
    await t.pumpAndSettle();
    expect(find.byType(LinearProgressIndicator), findsNothing);
    await t.pumpWidget(view(true));
    expect(find.textContaining('Net '), findsNothing);
  });

  for (final admin in [false, true]) {
    testWidgets(
      'Demo permission, cancellation and scoped requests · admin $admin',
      (t) async {
        FlutterSecureStorage.setMockInitialValues({});
        int starts = 0;
        bool active = false;
        final api = ApiClient(
          'http://localhost',
          client: MockClient((r) async {
            final end = r.url.pathSegments.last;
            Json reply = {};
            if (end == 'refresh') {
              reply = {
                'user': {
                  'id': 'owner',
                  'email': 'example@example.com',
                  'name': 'Owner',
                },
                'access': 'fixture',
                if (admin) 'demo': {if (active) 'generation': 'fictional'},
              };
            } else if (end == 'sessions' || end == 'sign-ins') {
              reply = {'items': []};
            } else {
              expect(r.headers['X-Finsight-Demo'], active ? 'fictional' : null);
              if (end == 'start') {
                expect(jsonDecode(r.body)['months'], 12);
                starts++;
                active = true;
                reply = {'generation': 'fictional'};
              }
              if (end == 'clear') {
                active = false;
              }
            }
            return http.Response(jsonEncode(reply), 200);
          }),
        );
        final container = ProviderContainer(
          overrides: [apiProvider.overrideWithValue(api)],
        );
        addTearDown(container.dispose);
        await container.read(sessionProvider.future);
        Future<void> open() async {
          await t.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: Consumer(
                builder: (context, ref, _) => MaterialApp(
                  key: ValueKey(ref.watch(sessionProvider).value?['id']),
                  home: const AccountSettings(),
                ),
              ),
            ),
          );
          await t.pumpAndSettle();
        }

        await open();
        final tools = find.text('Advanced Demo Tools');
        if (!admin) {
          expect(tools, findsNothing);
          expect(api.switchDemo(true), throwsStateError);
          return;
        }
        await t.scrollUntilVisible(
          tools,
          240,
          scrollable: find.byType(Scrollable).first,
        );
        await t.tap(tools);
        await t.pumpAndSettle();
        await t.tap(find.text('Cancel'));
        await t.pumpAndSettle();
        expect(starts, 0);
        await t.tap(tools);
        await t.pumpAndSettle();
        await t.tap(find.text('12'));
        await t.pumpAndSettle();
        expect(find.textContaining('Over 12 months'), findsOneWidget);
        await t.tap(find.text('Generate demo'));
        await t.pumpAndSettle();
        expect(starts, 1);
        expect(api.user!['id'], 'fictional');
        await api.call('snapshot');
        await t.pumpWidget(const SizedBox());
        await open();
        expect(find.text('Delete account…'), findsNothing);
        await t.tap(tools);
        await t.pumpAndSettle();
        await t.tap(find.text('Clear demo'));
        await t.pumpAndSettle();
        expect(api.user!['id'], 'owner');
        await api.call('snapshot');
      },
    );
  }
}
