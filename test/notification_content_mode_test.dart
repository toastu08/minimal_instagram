// Unit tests for the notification content mode.
//
// The mode's wire name is persisted by Kotlin (NotificationPrefs.kt) and must
// stay stable, so these tests pin the names and the round-trip behaviour.

import 'package:flutter_test/flutter_test.dart';
import 'package:minimal_instagram/notifications/notification_content_mode.dart';

void main() {
  test('wire names are stable and round-trip through fromWireName', () {
    for (final NotificationContentMode mode in NotificationContentMode.values) {
      expect(NotificationContentMode.fromWireName(mode.wireName), mode);
    }
  });

  test('unknown wire names fall back to sender + preview', () {
    expect(
      NotificationContentMode.fromWireName('not_a_real_mode'),
      NotificationContentMode.senderPreview,
    );
    expect(
      NotificationContentMode.fromWireName(null),
      NotificationContentMode.senderPreview,
    );
  });

  test('the default is sender + preview', () {
    expect(NotificationContentMode.values.first, NotificationContentMode.senderPreview);
  });

  test('labels and descriptions are distinct and non-empty', () {
    final Set<String> labels = NotificationContentMode.values
        .map((NotificationContentMode m) => m.label)
        .toSet();
    expect(labels.length, NotificationContentMode.values.length);

    for (final NotificationContentMode mode in NotificationContentMode.values) {
      expect(mode.label, isNotEmpty);
      expect(mode.description, isNotEmpty);
    }
  });
}
