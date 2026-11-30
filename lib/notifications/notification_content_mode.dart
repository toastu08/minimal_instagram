// The three ways a re-posted message notification can present itself.
//
// Pure data, no Flutter imports. The value is also persisted on the Android side
// (where the interception service reads it while the engine is not running), so
// the wire names must stay in sync with `NotificationPrefs.kt`.

/// How much a re-posted message notification reveals.
enum NotificationContentMode {
  /// Sender name plus the message preview. The default.
  senderPreview('sender_preview'),

  /// Sender name and "New message", no preview.
  senderOnly('sender_only'),

  /// "New message" with no sender and no preview.
  generic('generic');

  const NotificationContentMode(this.wireName);

  /// The stable string stored on the Android side.
  final String wireName;

  /// Reconstructs a mode from [wireName], defaulting to [senderPreview] when the
  /// stored value is unknown (for example after a downgrade).
  static NotificationContentMode fromWireName(String? name) {
    for (final NotificationContentMode mode in values) {
      if (mode.wireName == name) return mode;
    }
    return senderPreview;
  }

  /// A short label for the settings list.
  String get label => switch (this) {
        senderPreview => 'Sender + preview',
        senderOnly => 'Sender only',
        generic => 'Generic',
      };

  /// A one-line explanation for the settings list.
  String get description => switch (this) {
        senderPreview => 'Show who sent it and what they wrote.',
        senderOnly => 'Show who sent it, not the message.',
        generic => 'Show only that a message arrived.',
      };
}
