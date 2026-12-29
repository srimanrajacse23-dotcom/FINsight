import 'dart:async';

import 'package:finsight/features/payments/request_view.dart';
import 'package:finsight/finance/state/wallet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:qr_flutter/qr_flutter.dart';

void main() {
  for (final terminal in ['paid', 'expired']) {
    testWidgets('Single-use request closes when $terminal', (tester) async {
      const code = 'FIN1:INR:demo:key';
      final stream = StreamController<String>();
      addTearDown(stream.close);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [requestStatus(code).overrideWith((ref) => stream.stream)],
          child: const MaterialApp(
            home: Scaffold(
              body: AlertDialog(scrollable: true, content: RequestView(code)),
            ),
          ),
        ),
      );
      stream.add('pending');
      await tester.pumpAndSettle();
      expect(find.byType(QrImageView), findsOneWidget);
      stream.add('offline');
      await tester.pumpAndSettle();
      expect(find.textContaining('Retrying'), findsOneWidget);
      stream.add(terminal);
      await tester.pumpAndSettle();
      expect(
        find.text(terminal == 'paid' ? 'Payment received' : 'Request expired'),
        findsOneWidget,
      );
      expect(find.byType(QrImageView), findsNothing);
      expect(find.text('Copy request code'), findsNothing);
    });
  }
}
