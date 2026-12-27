import 'dart:convert';

import 'package:finsight/auth/api_client.dart';
import 'package:finsight/features/payments/hub.dart';
import 'package:finsight/finance/data/wallet_repository.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  testWidgets(
    'Pay shortcuts fit phones and desktop without starting a payment',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final width in [320.0, 390.0, 1200.0]) {
        tester.view.physicalSize = Size(width, 840);
        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(1.5)),
                child: PaymentHub((_) async => fail('Unexpected review')),
              ),
            ),
          ),
        );
        expect(find.text('Scan QR'), findsOneWidget);
        expect(find.text('Bills & recharge'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
    },
  );
  test(
    'QR lookup rejects unrelated input locally and only requests verification',
    () async {
      var hits = 0;
      const handle = 'fin-0123456789abcdef';
      const code = 'FIN1:INR:$handle:0123456789abcdef0123456789abcdef';
      final api = ApiClient(
        'https://example.test',
        client: MockClient((r) async {
          if (r.url.path.endsWith('login')) {
            return http.Response(
              jsonEncode({
                'user': {'id': 'a'},
                'access': 'test',
                'refresh': 'test',
              }),
              200,
            );
          }
          expect(r.url.path, endsWith('/wallet/lookup'));
          expect(jsonDecode(r.body), {'code': code});
          hits++;
          return http.Response(
            jsonEncode({
              'name': 'Merchant',
              'profile': 'merchant',
              'handle': handle,
              'amount': 5050,
            }),
            200,
          );
        }),
      );
      await api.login('user@example.test', 'ignored');
      final wallet = WalletRepository(api);
      for (final bad in [
        'upi://pay',
        'https://example.com',
        code.replaceFirst('INR', 'USD'),
        '',
      ]) {
        await expectLater(wallet.lookup(bad), throwsStateError);
      }
      expect(hits, 0);
      expect((await wallet.lookup(code)).amount, 5050);
      expect(hits, 1);
    },
  );
}
