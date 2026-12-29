import 'package:finsight/app/preferences.dart';
import 'package:finsight/finance/domain/profile.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const a = ProfileType.personal, b = ProfileType.business;
  final now = DateTime.utc(2026, 1, 1);
  late Preferences settings;
  setUp(() => settings = Preferences());
  tearDown(() => settings.dispose());
  test('Moving a shortcut only changes the selected workspace', () {
    settings.move(a, 0, 1);
    expect(settings.order(a), [1, 0, 2, 3]);
    expect(settings.order(b), [0, 1, 2, 3]);
    expect(settings.visible, {a});
  });
  test('Reminder cancellation and snooze clear pending messages', () {
    settings.schedule(a, now);
    settings.schedule(b, now);
    settings.schedule(b, null);
    settings.tick(now);
    expect(settings.fired, {a});
    settings.schedule(a, now.add(const Duration(minutes: 10)));
    settings.tick(now);
    expect(settings.fired, isEmpty);
    settings.tick(now.add(const Duration(minutes: 11)));
    expect(settings.fired, {a});
  });
  test('Only fresh quotes can trigger alerts, once per threshold', () {
    settings.setTarget(100, true);
    settings.observe((price: 110, asOf: now, stale: true));
    settings.observe((price: 99, asOf: now, stale: false));
    expect(settings.hit, isNull);
    settings.observe((price: 100, asOf: now, stale: false));
    settings.observe((price: 120, asOf: now, stale: false));
    expect(settings.hit, 100);
    settings.setTarget(99, false);
    expect(settings.hit, isNull);
    settings.observe((price: 95, asOf: now, stale: false));
    expect(settings.hit, 95);
  });
}
