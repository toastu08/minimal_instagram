// The settings sheet.
//
// Kept as a plain widget with callbacks rather than reaching into the WebView
// itself. That keeps both the destructive action and the reels preference
// testable without a platform channel, and it keeps the "what does this button
// do" logic next to the screen that owns the WebView.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../navigation/url_policy.dart';
import '../../notifications/notification_content_mode.dart';

/// Bottom sheet listing the app's settings.
class SettingsSheet extends StatelessWidget {
  /// Creates the sheet.
  const SettingsSheet({
    super.key,
    required this.reelPolicy,
    required this.onReelPolicyChanged,
    required this.animationsEnabled,
    required this.onAnimationsChanged,
    required this.notificationsEnabled,
    required this.onNotificationsChanged,
    required this.notificationContentMode,
    required this.onNotificationContentModeChanged,
    required this.listenerEnabled,
    required this.onOpenListenerSettings,
    required this.hideInstagram,
    required this.onHideInstagramChanged,
    required this.onClearSession,
    required this.version,
  });

  /// The live reels preference. A listenable so the control updates itself when
  /// the choice changes, without turning the sheet into a stateful widget.
  final ValueListenable<ReelPolicy> reelPolicy;

  /// Applies a new reels preference. Persistence belongs to the caller.
  final ValueChanged<ReelPolicy> onReelPolicyChanged;

  /// The live motion preference, exposed the same way as [reelPolicy].
  final ValueListenable<bool> animationsEnabled;

  /// Applies a new motion preference. Persistence belongs to the caller.
  final ValueChanged<bool> onAnimationsChanged;

  /// The live notification enable flag.
  final ValueListenable<bool> notificationsEnabled;

  /// Applies a new notification enable flag. Persistence and the permission
  /// flow belong to the caller.
  final ValueChanged<bool> onNotificationsChanged;

  /// The live notification content mode.
  final ValueListenable<NotificationContentMode> notificationContentMode;

  /// Applies a new content mode. Persistence belongs to the caller.
  final ValueChanged<NotificationContentMode> onNotificationContentModeChanged;

  /// Whether "Notification access" has been granted. Null means unknown.
  final ValueListenable<bool?> listenerEnabled;

  /// Opens the system screen where the user grants "Notification access".
  final VoidCallback onOpenListenerSettings;

  /// Whether Instagram's own notifications are cancelled after we re-post, so
  /// only ours is shown.
  final ValueListenable<bool> hideInstagram;

  /// Applies the hide-Instagram choice. Persistence belongs to the caller.
  final ValueChanged<bool> onHideInstagramChanged;

  /// Deletes cookies and site data, then returns to the login page.
  ///
  /// The sheet only asks for confirmation; the caller performs the deletion,
  /// because only the browser screen has the WebView controller.
  final Future<void> Function() onClearSession;

  /// Shown in the About block.
  final String version;

  Future<void> _confirmClearSession(BuildContext context) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Clear session?'),
        content: const Text(
          'This signs you out of Instagram in this app and deletes its stored '
          'data. You will need to sign in again.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );

    if (confirmed != true || !context.mounted) return;
    // Close the sheet first: the caller is about to replace the page, and a
    // sheet floating over a login form looks like a bug.
    Navigator.of(context).pop();
    await onClearSession();
  }

  @override
  Widget build(BuildContext context) {
    final ThemeData theme = Theme.of(context);

    return SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 4),
              child: Text('Settings', style: theme.textTheme.titleMedium),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Text('Reels', style: theme.textTheme.labelLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 12),
              child: Text(
                '“Single reel” opens a shared reel on its own. “Block reels” '
                'never opens one; use it if the single-reel viewer misbehaves.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: ValueListenableBuilder<ReelPolicy>(
                valueListenable: reelPolicy,
                builder: (BuildContext context, ReelPolicy value, Widget? _) {
                  return SegmentedButton<ReelPolicy>(
                    segments: const <ButtonSegment<ReelPolicy>>[
                      ButtonSegment<ReelPolicy>(
                        value: ReelPolicy.allow,
                        label: Text('Single reel'),
                        icon: Icon(Icons.filter_none_rounded),
                      ),
                      ButtonSegment<ReelPolicy>(
                        value: ReelPolicy.block,
                        label: Text('Block reels'),
                        icon: Icon(Icons.block_rounded),
                      ),
                    ],
                    selected: <ReelPolicy>{value},
                    showSelectedIcon: false,
                    onSelectionChanged: (Set<ReelPolicy> selection) {
                      onReelPolicyChanged(selection.first);
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Text('Motion', style: theme.textTheme.labelLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 4),
              child: Text(
                'Slide the screen when opening or leaving a conversation. The '
                'phone\'s “remove animations” setting always wins.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: animationsEnabled,
              builder: (BuildContext context, bool value, Widget? _) {
                return SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  title: const Text('Slide transitions'),
                  value: value,
                  onChanged: onAnimationsChanged,
                );
              },
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Text('Notifications', style: theme.textTheme.labelLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 4),
              child: Text(
                'Get a notification when a new message arrives, even when the '
                'app is closed. Requires the Instagram app to be installed.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            ValueListenableBuilder<bool>(
              valueListenable: notificationsEnabled,
              builder: (BuildContext context, bool value, Widget? _) {
                return SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  title: const Text('Message notifications'),
                  value: value,
                  onChanged: onNotificationsChanged,
                );
              },
            ),
            ValueListenableBuilder<bool>(
              valueListenable: hideInstagram,
              builder: (BuildContext context, bool value, Widget? _) {
                return SwitchListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  title: const Text('Hide Instagram\'s notifications'),
                  subtitle: const Text(
                    'Cancel Instagram\'s own copy so only this app\'s shows.',
                  ),
                  value: value,
                  onChanged: onHideInstagramChanged,
                );
              },
            ),
            ValueListenableBuilder<bool?>(
              valueListenable: listenerEnabled,
              builder: (BuildContext context, bool? access, Widget? _) {
                if (access == true) return const SizedBox.shrink();
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  leading: const Icon(Icons.notification_add_outlined),
                  title: const Text('Notification access'),
                  subtitle: Text(
                    access == null
                        ? 'Checking…'
                        : 'Not granted. Needed to read Instagram notifications.',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: onOpenListenerSettings,
                );
              },
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 12, 24, 0),
              child: Text('Content', style: theme.textTheme.labelLarge),
            ),
            ValueListenableBuilder<NotificationContentMode>(
              valueListenable: notificationContentMode,
              builder: (
                BuildContext context,
                NotificationContentMode mode,
                Widget? _,
              ) {
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 24),
                  title: const Text('What the notification shows'),
                  subtitle: Text(mode.description),
                  trailing: DropdownButton<NotificationContentMode>(
                    value: mode,
                    underline: const SizedBox.shrink(),
                    onChanged: (NotificationContentMode? next) {
                      if (next != null) onNotificationContentModeChanged(next);
                    },
                    items: <DropdownMenuItem<NotificationContentMode>>[
                      for (final NotificationContentMode m
                          in NotificationContentMode.values)
                        DropdownMenuItem<NotificationContentMode>(
                          value: m,
                          child: Text(m.label),
                        ),
                    ],
                  ),
                );
              },
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.logout_rounded),
              title: const Text('Clear session'),
              subtitle: const Text(
                'Sign out and delete this app\'s Instagram data.',
              ),
              onTap: () => _confirmClearSession(context),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
              child: Text(
                'Minimal Instagram $version',
                style: theme.textTheme.bodyMedium,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 4, 24, 24),
              child: Text(
                'An unofficial viewer that shows only Instagram messages. It is '
                'not affiliated with Instagram or Meta.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
