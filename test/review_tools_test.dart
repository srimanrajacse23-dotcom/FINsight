import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:finsight/auth/api_client.dart';
import 'package:finsight/auth/session.dart';
import 'package:finsight/features/insights/review_tools.dart';
import 'package:finsight/finance/domain/profile.dart';

class _Api extends Fake implements ApiClient {
  @override
  Json get user => {'id': 'demo'};
  Json? saved;
  @override
  Future<Json> call(
    String path, {
    String method = 'GET',
    Json? body,
    List<Json>? bodyList,
  }) async {
    if (path.endsWith('/contracts')) {
      if (body != null) saved = body;
      return {
        'id': 'demo',
        'own': [],
        'incoming': [
          {
            'owner': 'other',
            'id': 'one',
            'member': 'demo',
            'sender': 'Client',
            'version': 1,
            'status': 'pending',
            'terms': ['Design', '2026-01-01', '2026-06-01', 10000, 0],
          },
        ],
      };
    }
    if (path.contains('/extract/')) {
      return {'merchant': 'Store', 'amount': 1234, 'expiry': '2027-11-01'};
    }
    if (body != null) saved = body;
    return {'expiry': saved?['expiry']};
  }
}

void main() {
  testWidgets('warranty extraction requires explicit save', (tester) async {
    final api = _Api();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiProvider.overrideWithValue(api)],
        child: const MaterialApp(
          home: ReviewTools(ProfileType.merchant, document: 'one'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Extract details'));
    await tester.pumpAndSettle();
    expect(api.saved, isNull);
    expect(find.text('2027-11-01'), findsOneWidget);
    await tester.ensureVisible(find.text('Save to calendar'));
    await tester.tap(find.text('Save to calendar'));
    await tester.pumpAndSettle();
    expect(api.saved, {'previous': null, 'expiry': '2027-11-01'});
  });
  testWidgets('acceptance is explicit and versioned', (tester) async {
    final api = _Api();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [apiProvider.overrideWithValue(api)],
        child: const MaterialApp(home: ReviewTools(ProfileType.freelancer)),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Accept & sign'));
    await tester.tap(find.text('Accept & sign'));
    await tester.pumpAndSettle();
    expect(api.saved, isNull);
    await tester.enterText(find.byType(TextField), 'Casey');
    await tester.tap(find.text('Accept & sign').last);
    await tester.pumpAndSettle();
    expect(api.saved, {
      'action': 'sign',
      'name': 'Casey',
      'owner': 'other',
      'id': 'one',
      'version': 1,
    });
  });
}
