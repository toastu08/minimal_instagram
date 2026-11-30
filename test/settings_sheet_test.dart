// Widget tests for the settings sheet.
//
// The destructive action is the point of these tests: clearing the session must
// never happen on a single tap, and cancelling must call nothing. The reels
// preference is also checked here. The sheet is tested on its own (no WebView,
// no platform channel) because the deletion itself belongs to the browser
// screen, which is verified on-device.
//
// `shared_preferences` is not involved: the sheet only reports the user's
// choice, the browser screen persists it.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimal_instagram/navigation/url_policy.dart';
import 'package:minimal_instagram/notifications/notification_content_mode.dart';
import 'package:minimal_instagram/ui/settings/settings_sheet.dart';

void main() {
  Future<void> openSheet(
    WidgetTester tester, {
    required ValueNotifier<ReelPolicy> policy,
    ValueChanged<ReelPolicy>? onPolicyChanged,
    ValueNotifier<bool>? animations,
    ValueChanged<bool>? onAnimationsChanged,
    ValueNotifier<bool>? notifications,
    ValueChanged<bool>? onNotificationsChanged,
    ValueNotifier<NotificationContentMode>? contentMode,
    ValueChanged<NotificationContentMode>? onContentModeChanged,
    ValueNotifier<bool?>? listenerEnabled,
    VoidCallback? onOpenListenerSettings,
    ValueNotifier<bool>? hideInstagram,
    ValueChanged<bool>? onHideInstagramChanged,
    VoidCallback? onClear,
  }) async {
    final ValueNotifier<bool> animationsNotifier =
        animations ?? ValueNotifier<bool>(true);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (BuildContext context) => Center(
              child: ElevatedButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (BuildContext context) => SettingsSheet(
                    reelPolicy: policy,
                    onReelPolicyChanged: onPolicyChanged ?? (ReelPolicy _) {},
                    animationsEnabled: animationsNotifier,
                    onAnimationsChanged: onAnimationsChanged ?? (bool _) {},
                    notificationsEnabled:
                        notifications ?? ValueNotifier<bool>(false),
                    onNotificationsChanged:
                        onNotificationsChanged ?? (bool _) {},
                    notificationContentMode:
                        contentMode ??
                        ValueNotifier<NotificationContentMode>(
                          NotificationContentMode.senderPreview,
                        ),
                    onNotificationContentModeChanged:
                        onContentModeChanged ?? (NotificationContentMode _) {},
                    listenerEnabled: listenerEnabled ?? ValueNotifier<bool?>(true),
                    onOpenListenerSettings: onOpenListenerSettings ?? () {},
                    hideInstagram: hideInstagram ?? ValueNotifier<bool>(true),
                    onHideInstagramChanged: onHideInstagramChanged ?? (bool _) {},
                    onClearSession: () async => onClear?.call(),
                    version: '9.9.9',
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('shows the settings, the version and the disclaimer', (
    WidgetTester tester,
  ) async {
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
    );

    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Clear session'), findsOneWidget);
    expect(find.text('Minimal Instagram 9.9.9'), findsOneWidget);
    expect(find.textContaining('unofficial'), findsOneWidget);
    expect(find.text('Single reel'), findsOneWidget);
    expect(find.text('Block reels'), findsOneWidget);
  });

  testWidgets('reports a reels preference change', (WidgetTester tester) async {
    final List<ReelPolicy> changes = <ReelPolicy>[];
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
      onPolicyChanged: changes.add,
    );

    await tester.tap(find.text('Block reels'));
    await tester.pumpAndSettle();

    expect(changes, <ReelPolicy>[ReelPolicy.block]);
  });

  testWidgets('follows the notifier when the preference changes elsewhere', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<ReelPolicy> policy = ValueNotifier<ReelPolicy>(
      ReelPolicy.allow,
    );
    addTearDown(policy.dispose);
    await openSheet(tester, policy: policy);

    policy.value = ReelPolicy.block;
    await tester.pumpAndSettle();

    final SegmentedButton<ReelPolicy> control = tester.widget(
      find.byType(SegmentedButton<ReelPolicy>),
    );
    expect(control.selected, <ReelPolicy>{ReelPolicy.block});
  });

  testWidgets('shows the motion control, on by default', (
    WidgetTester tester,
  ) async {
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
    );

    expect(find.text('Motion'), findsOneWidget);
    expect(find.text('Slide transitions'), findsOneWidget);

    final SwitchListTile control = tester.widget(
      find.widgetWithText(SwitchListTile, 'Slide transitions'),
    );
    expect(control.value, isTrue);
  });

  testWidgets('reports a motion preference change', (
    WidgetTester tester,
  ) async {
    final List<bool> changes = <bool>[];
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
      onAnimationsChanged: changes.add,
    );

    await tester.tap(find.text('Slide transitions'));
    await tester.pumpAndSettle();

    expect(changes, <bool>[false]);
  });

  testWidgets('the motion control follows its notifier', (
    WidgetTester tester,
  ) async {
    final ValueNotifier<bool> animations = ValueNotifier<bool>(true);
    addTearDown(animations.dispose);
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
      animations: animations,
    );

    animations.value = false;
    await tester.pumpAndSettle();

    final SwitchListTile control = tester.widget(
      find.widgetWithText(SwitchListTile, 'Slide transitions'),
    );
    expect(control.value, isFalse);
  });

  testWidgets('clearing asks for confirmation and can be cancelled', (
    WidgetTester tester,
  ) async {
    int calls = 0;
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
      onClear: () => calls++,
    );

    await tester.ensureVisible(find.text('Clear session'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear session'));
    await tester.pumpAndSettle();

    expect(find.text('Clear session?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(calls, 0, reason: 'cancelling must not delete anything');
    expect(find.text('Clear session'), findsOneWidget, reason: 'sheet stays');
  });

  testWidgets('confirming calls the callback once and closes the sheet', (
    WidgetTester tester,
  ) async {
    int calls = 0;
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
      onClear: () => calls++,
    );

    await tester.ensureVisible(find.text('Clear session'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear session'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Clear'));
    await tester.pumpAndSettle();

    expect(calls, 1);
    expect(find.text('Settings'), findsNothing);
  });

  testWidgets('shows the notifications toggle, off by default', (
    WidgetTester tester,
  ) async {
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
    );

    expect(find.text('Notifications'), findsOneWidget);
    final SwitchListTile control = tester.widget(
      find.widgetWithText(SwitchListTile, 'Message notifications'),
    );
    expect(control.value, isFalse);
  });

  testWidgets('reports a notification enable change', (
    WidgetTester tester,
  ) async {
    final List<bool> changes = <bool>[];
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
      onNotificationsChanged: changes.add,
    );

    await tester.ensureVisible(find.text('Message notifications'));
    await tester.tap(find.text('Message notifications'));
    await tester.pumpAndSettle();

    expect(changes, <bool>[true]);
  });

  testWidgets('shows the notification access prompt when access is missing', (
    WidgetTester tester,
  ) async {
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
      listenerEnabled: ValueNotifier<bool?>(false),
    );

    expect(find.text('Notification access'), findsOneWidget);
    expect(find.textContaining('Not granted'), findsOneWidget);
  });

  testWidgets('shows the content mode, defaulting to sender + preview', (
    WidgetTester tester,
  ) async {
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
    );

    expect(find.text('Content'), findsOneWidget);
    expect(find.text('Sender + preview'), findsOneWidget);
  });

  testWidgets('shows the hide-Instagram switch, on by default', (
    WidgetTester tester,
  ) async {
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
    );

    final SwitchListTile control = tester.widget(
      find.widgetWithText(SwitchListTile, 'Hide Instagram\'s notifications'),
    );
    expect(control.value, isTrue);
  });

  testWidgets('reports a hide-Instagram change', (WidgetTester tester) async {
    final List<bool> changes = <bool>[];
    await openSheet(
      tester,
      policy: ValueNotifier<ReelPolicy>(ReelPolicy.allow),
      onHideInstagramChanged: changes.add,
    );

    await tester.ensureVisible(find.text('Hide Instagram\'s notifications'));
    await tester.tap(find.text('Hide Instagram\'s notifications'));
    await tester.pumpAndSettle();

    expect(changes, <bool>[false]);
  });
}
