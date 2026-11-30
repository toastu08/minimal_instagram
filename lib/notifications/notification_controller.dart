// Dart side of the notification interception feature.
//
// The interception runs in a native NotificationListenerService that is alive
// even when the Flutter engine is not. This controller is the app's window onto
// that native side: it reads and writes the two persisted knobs (the enable flag
// and the content mode), exposes the opt-in / permission flows, and forwards a
// tapped notification's "open the inbox" event. It holds the UI state in
// ValueNotifiers so the settings sheet can react without a state package.

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'notification_content_mode.dart';

/// Bridges the settings sheet and the native notification interception.
///
/// Every native call degrades gracefully: if the platform side is missing (for
/// example in a widget test), the in-memory state still updates and no call
/// throws. This mirrors the feature's "best effort" status in `SPEC.md` §12.
class NotificationController {
  /// Creates a controller on the real channel (or an injected one for tests).
  NotificationController({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel(_channelName) {
    _channel.setMethodCallHandler(_handleNativeCall);
  }

  static const String _channelName = 'com.example.minimal_instagram/notifications';

  final MethodChannel _channel;

  /// Whether the feature is enabled (persisted on the Android side).
  final ValueNotifier<bool> enabled = ValueNotifier<bool>(false);

  /// The content mode (persisted on the Android side).
  final ValueNotifier<NotificationContentMode> contentMode =
      ValueNotifier<NotificationContentMode>(NotificationContentMode.senderPreview);

  /// Whether the OS has granted our listener "Notification access". Null means
  /// the answer is not known yet (the first [refresh] has not returned).
  final ValueNotifier<bool?> listenerEnabled = ValueNotifier<bool?>(null);

  /// Whether Instagram's own notifications are cancelled after we re-post, so
  /// only ours is shown. Default true.
  final ValueNotifier<bool> hideInstagram = ValueNotifier<bool>(true);

  /// Invoked when the user taps a re-posted notification while the app is
  /// already running. The owner (the browser screen) navigates to the inbox.
  void Function()? onOpenInbox;

  Future<dynamic> _handleNativeCall(MethodCall call) async {
    if (call.method == 'onOpenInbox') {
      onOpenInbox?.call();
    }
  }

  /// Reads the persisted state and the listener-access grant from the native
  /// side. Call once after the engine is ready.
  Future<void> refresh() async {
    final Map<Object?, Object?>? raw = await _invoke<Map<Object?, Object?>>('getState');
    if (raw != null) {
      enabled.value = raw['enabled'] == true;
      contentMode.value =
          NotificationContentMode.fromWireName(raw['contentMode'] as String?);
      hideInstagram.value = raw['hideInstagram'] != false;
    }
    await refreshAccess();
  }

  /// Re-reads only the listener-access grant.
  Future<void> refreshAccess() async {
    final bool? granted = await _invoke<bool>('isListenerEnabled');
    if (granted != null) listenerEnabled.value = granted;
  }

  /// Persists the enable flag and updates the notifier immediately.
  Future<void> setEnabled(bool value) async {
    enabled.value = value;
    await _invoke<void>('setEnabled', <String, dynamic>{'enabled': value});
  }

  /// Persists the content mode and updates the notifier immediately.
  Future<void> setContentMode(NotificationContentMode value) async {
    contentMode.value = value;
    await _invoke<void>('setContentMode', <String, dynamic>{'mode': value.wireName});
  }

  /// Persists whether Instagram's own notifications are cancelled and updates
  /// the notifier immediately.
  Future<void> setHideInstagram(bool value) async {
    hideInstagram.value = value;
    await _invoke<void>('setHideInstagram', <String, dynamic>{'hide': value});
  }

  /// Opens the system screen where the user grants "Notification access".
  Future<void> openListenerSettings() => _invoke<void>('openListenerSettings');

  /// Requests POST_NOTIFICATIONS on Android 13+. Returns true when notifications
  /// may be posted (always true below API 33).
  Future<bool> requestPostNotifications() async =>
      await _invoke<bool>('requestPostNotifications') ?? true;

  /// Opens this app's own notification settings (channel on/off).
  Future<void> openAppNotificationSettings() =>
      _invoke<void>('openAppNotificationSettings');

  void dispose() {
    enabled.dispose();
    contentMode.dispose();
    listenerEnabled.dispose();
    hideInstagram.dispose();
  }

  Future<T?> _invoke<T>(String method, [Map<String, dynamic>? args]) async {
    try {
      return await _channel.invokeMethod<T>(method, args);
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
