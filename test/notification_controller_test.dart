// Unit tests for the notification controller.
//
// The controller is a thin bridge to Kotlin: it must translate the native
// state into notifiers, write changes back, and degrade gracefully when the
// native side is absent (the default in these tests, because the mock channel
// is only registered for the calls each test expects).

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:minimal_instagram/notifications/notification_controller.dart';
import 'package:minimal_instagram/notifications/notification_content_mode.dart';

const MethodChannel _channel =
    MethodChannel('com.example.minimal_instagram/notifications');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
  });

  test('refresh reads enabled and content mode from the native side', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (MethodCall call) async {
          if (call.method == 'getState') {
            return <String, dynamic>{
              'enabled': true,
              'contentMode': 'sender_only',
              'hideInstagram': false,
            };
          }
          if (call.method == 'isListenerEnabled') return true;
          return null;
        });

    final NotificationController controller = NotificationController(
      channel: _channel,
    );
    await controller.refresh();

    expect(controller.enabled.value, isTrue);
    expect(controller.contentMode.value, NotificationContentMode.senderOnly);
    expect(controller.listenerEnabled.value, isTrue);
    expect(controller.hideInstagram.value, isFalse);

    controller.dispose();
  });

  test('unknown content mode falls back to sender + preview', () async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (MethodCall call) async {
          if (call.method == 'getState') {
            return <String, dynamic>{'enabled': false, 'contentMode': '???'};
          }
          if (call.method == 'isListenerEnabled') return false;
          return null;
        });

    final NotificationController controller = NotificationController(
      channel: _channel,
    );
    await controller.refresh();

    expect(controller.enabled.value, isFalse);
    expect(
      controller.contentMode.value,
      NotificationContentMode.senderPreview,
    );

    controller.dispose();
  });

  test('setEnabled and setContentMode write and update the notifiers', () async {
    final List<MethodCall> calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (MethodCall call) async {
          calls.add(call);
          return null;
        });

    final NotificationController controller = NotificationController(
      channel: _channel,
    );
    await controller.setEnabled(true);
    await controller.setContentMode(NotificationContentMode.generic);

    expect(controller.enabled.value, isTrue);
    expect(controller.contentMode.value, NotificationContentMode.generic);

    final MethodCall enabledCall = calls.singleWhere(
      (MethodCall c) => c.method == 'setEnabled',
    );
    expect(enabledCall.arguments, <String, dynamic>{'enabled': true});

    final MethodCall modeCall = calls.singleWhere(
      (MethodCall c) => c.method == 'setContentMode',
    );
    expect(modeCall.arguments, <String, dynamic>{'mode': 'generic'});

    controller.dispose();
  });

  test('setHideInstagram writes and updates the notifier', () async {
    final List<MethodCall> calls = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (MethodCall call) async {
          calls.add(call);
          return null;
        });

    final NotificationController controller = NotificationController(
      channel: _channel,
    );
    expect(controller.hideInstagram.value, isTrue, reason: 'default is on');
    await controller.setHideInstagram(false);

    expect(controller.hideInstagram.value, isFalse);
    final MethodCall call = calls.singleWhere(
      (MethodCall c) => c.method == 'setHideInstagram',
    );
    expect(call.arguments, <String, dynamic>{'hide': false});

    controller.dispose();
  });

  test('degrades to defaults when the native side is missing', () async {
    // No mock handler is registered, so every invokeMethod throws
    // MissingPluginException, which the controller absorbs.
    final NotificationController controller = NotificationController(
      channel: _channel,
    );
    await controller.refresh();
    await controller.setEnabled(true);
    await controller.setContentMode(NotificationContentMode.senderOnly);
    await controller.requestPostNotifications();

    // In-memory state still updated even though nothing was persisted.
    expect(controller.enabled.value, isTrue);
    expect(controller.contentMode.value, NotificationContentMode.senderOnly);

    controller.dispose();
  });
}
