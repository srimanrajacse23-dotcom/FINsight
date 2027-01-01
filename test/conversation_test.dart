import 'dart:async';
import 'dart:convert';

import 'package:finsight/auth/api_client.dart';
import 'package:finsight/auth/session.dart';
import 'package:finsight/features/insights/conversation.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets('Chat covers the shell and returns to the originating tab', (
    t,
  ) async {
    final api = ApiClient(
      'https://fixture.invalid',
      client: MockClient((_) async => fail('Unexpected request')),
    );
    addTearDown(api.close);
    await t.pumpWidget(
      ProviderScope(
        overrides: [apiProvider.overrideWithValue(api)],
        child: MaterialApp(
          home: Scaffold(
            appBar: AppBar(title: const Text('Dashboard toolbar')),
            body: Navigator(
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (_) =>
                    const Center(child: OpenConversation(ProfileType.merchant)),
              ),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('Open Coach chat'));
    await t.pumpAndSettle();
    expect(find.text('Dashboard toolbar'), findsNothing);
    expect(find.text('Merchant'), findsOneWidget);
    await t.tap(find.byTooltip('Session privacy'));
    await t.pumpAndSettle();
    await t.tap(find.text('Close'));
    await t.pumpAndSettle();
    expect(t.widget<Switch>(find.byType(Switch)).value, false);
    await t.pageBack();
    await t.pumpAndSettle();
    expect(find.text('Dashboard toolbar'), findsOneWidget);
    expect(find.text('Open Coach chat'), findsOneWidget);
  });

  testWidgets(
    'Compact Coach keeps the composer usable with keyboard and reduced motion',
    (t) async {
      t.view.physicalSize = const Size(320, 640);
      t.view.devicePixelRatio = 1;
      t.view.viewInsets = const FakeViewPadding(bottom: 290);
      addTearDown(t.view.resetPhysicalSize);
      addTearDown(t.view.resetDevicePixelRatio);
      addTearDown(t.view.resetViewInsets);
      final api = ApiClient(
        'https://fixture.invalid',
        client: MockClient((_) async => fail('Unexpected request')),
      );
      addTearDown(api.close);
      await t.pumpWidget(
        ProviderScope(
          overrides: [apiProvider.overrideWithValue(api)],
          child: MaterialApp(
            theme: ThemeData.dark(),
            home: Builder(
              builder: (ctx) => MediaQuery(
                data: MediaQuery.of(ctx).copyWith(
                  disableAnimations: true,
                  textScaler: const TextScaler.linear(1.4),
                ),
                child: const CoachConversation(ProfileType.freelancer),
              ),
            ),
          ),
        ),
      );
      await t.pumpAndSettle();
      expect(t.widget<Switch>(find.byType(Switch)).value, false);
      await t.enterText(find.byType(TextField), 'How much did I spend?');
      await t.pumpAndSettle();
      expect(find.byTooltip('Send question').hitTestable(), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  for (final profile in ProfileType.values) {
    testWidgets('Streaming, memory, stop and clear for ${profile.name}', (
      t,
    ) async {
      final requests = <Json>[];
      final streams = <StreamController<List<int>>>[];
      final api = ApiClient(
        'https://fixture.invalid',
        client: MockClient.streaming((request, body) async {
          if (request.url.path.endsWith('/login')) {
            return http.StreamedResponse(
              Stream.value(
                utf8.encode('{"access":"example","user":{"id":"fixture"}}'),
              ),
              200,
            );
          }
          requests.add(jsonDecode(await body.bytesToString()) as Json);
          final output = StreamController<List<int>>();
          streams.add(output);
          return http.StreamedResponse(output.stream, 200);
        }),
      );
      addTearDown(api.close);
      await api.login('a@example.com', 'fixture');
      await t.pumpWidget(
        ProviderScope(
          overrides: [apiProvider.overrideWithValue(api)],
          child: MaterialApp(home: CoachConversation(profile)),
        ),
      );
      await t.tap(find.byType(Switch));
      await t.pumpAndSettle();
      Future<void> send(String text) async {
        await t.enterText(find.byType(TextField), text);
        await t.tap(find.byTooltip('Send question'));
        await t.pump();
        await t.pump(const Duration(milliseconds: 100));
      }

      await send('Help me save for a bike');
      expect(requests.single['profile'], profile.name);
      expect(requests.single['consent'], true);
      void emit(Json data) {
        for (final byte in utf8.encode('${jsonEncode(data)}\n')) {
          streams.last.add([byte]);
        }
      }

      emit({'kind': 'start', 'fact': '', 'topic': 'savings'});
      emit({'kind': 'delta', 'text': 'Here’s a plan'});
      await t.pump();
      await t.pump();
      expect(find.text('Here’s a plan'), findsOneWidget);
      expect(find.byTooltip('Stop reply'), findsOneWidget);
      emit({'kind': 'delta', 'text': ' for your bike.'});
      emit({'kind': 'done', 'source': 'Groq GPT-OSS 120B'});
      await streams.last.close();
      await t.pumpAndSettle();
      await send('What next?');
      expect(requests.last['history'], [
        {
          'question': 'Help me save for a bike',
          'reply': 'Here’s a plan for your bike.',
        },
      ]);
      await t.tap(find.byTooltip('Stop reply'));
      await streams.last.close();
      await t.pumpAndSettle();
      await send('Try again');
      expect(requests.last['history'], hasLength(1));
      emit({'kind': 'fallback', 'text': 'Check records', 'source': 'Hybrid'});
      await streams.last.close();
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('Clear chat'));
      await t.pumpAndSettle();
      expect(find.text('Check records'), findsNothing);
      expect(t.widget<Switch>(find.byType(Switch)).value, false);
    });
  }
}
