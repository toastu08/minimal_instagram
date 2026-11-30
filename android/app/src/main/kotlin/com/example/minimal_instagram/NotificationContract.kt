package com.example.minimal_instagram

// Shared constants for the notification interception feature.
//
// These names are used by MainActivity (the channel), the prefs store and the
// interception service, so they live in one place rather than being copied.

object NotificationContract {
    /** The MethodChannel Dart and Kotlin use to talk about notifications. */
    const val CHANNEL = "com.example.minimal_instagram/notifications"

    /** The intent action a tapped notification uses to open the inbox. */
    const val ACTION_OPEN_INBOX = "com.example.minimal_instagram.OPEN_INBOX"

    /** Instagram's Android package id. */
    const val INSTAGRAM_PACKAGE = "com.instagram.android"

    /** The fully-qualified listener component name (for access checks). */
    const val LISTENER_COMPONENT =
        "com.example.minimal_instagram.NotificationInterceptorService"

    /** The notification channel our re-posted messages use. */
    const val NOTIFICATION_CHANNEL_ID = "messages"

    /** The notification channel our re-posted call notices use. */
    const val CALLS_CHANNEL_ID = "calls"
}
