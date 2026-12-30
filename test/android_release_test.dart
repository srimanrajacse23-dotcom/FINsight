import 'package:finsight/app/private_cache.dart';
import 'package:finsight/auth/device_lock.dart';
import 'package:finsight/finance/domain/tools.dart';
import 'package:finsight/app/preferences.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));
  test('Gold cost basis rounds paise and guards zero weight', () {
    expect(averageGoldCost(12345, 2000), 6173);
    expect(() => averageGoldCost(0, 0), throwsArgumentError);
  });
  test('Queued cache writes stay scoped through simulation cleanup', () async {
    final a = PrivateCache('owner', 'drafts');
    final b = PrivateCache('simulation', 'drafts');
    await Future.wait([
      a.save({'v': 1}),
      b.save({'v': 4}),
      a.save({'v': 2}),
    ]);
    await PrivateCache.purge('simulation');
    expect(await a.read(), {'v': 2});
    expect(await b.read(), isNull);
  });
  testWidgets('Device check suppresses the private view on launch', (
    tester,
  ) async {
    await PrivateCache('locked', 'device').save({'enabled': true});
    await tester.pumpWidget(
      const ProviderScope(
        child: DeviceLock(owner: 'locked', child: Text('private')),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Unlock with device'), findsOneWidget);
    expect(find.text('private', skipOffstage: false), findsNothing);
  });
  testWidgets('Home customisation is restored only for its owner', (
    tester,
  ) async {
    final prefs = Preferences('alice');
    await tester.pump();
    prefs.change(() => prefs.dark = true);
    prefs.setTarget(4500, true);
    prefs.move(ProfileType.merchant, 0, 1);
    await tester.pump();
    final other = Preferences('bob');
    final restored = Preferences('alice');
    await tester.pumpAndSettle();
    expect(restored.dark, isTrue);
    expect(restored.target, 4500);
    expect(
      restored.order(ProfileType.merchant),
      prefs.order(ProfileType.merchant),
    );
    expect(other.dark, isFalse);
    expect(other.target, isNull);
    for (final p in [prefs, other, restored]) {
      p.dispose();
    }
  });
}
