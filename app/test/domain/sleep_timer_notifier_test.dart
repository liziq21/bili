import 'package:app/domain/sleep_timer_notifier.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('sleep timer notification ids', () {
    test('the default id stays the documented constant', () {
      expect(defaultSleepTimerNotificationId, 1);
    });

    test('every allocation returns a fresh id above the default', () {
      final first = allocateSleepTimerNotificationId();
      final second = allocateSleepTimerNotificationId();

      expect(first, greaterThan(defaultSleepTimerNotificationId));
      expect(second, greaterThan(first));
    });
  });
}
