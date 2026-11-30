package com.example.minimal_instagram

import android.Manifest
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat

// The notification interception service.
//
// Runs in the background, outside the Flutter engine. On every posted
// notification it reads only Instagram's (checking the package name before any
// content), classifies it, and either suppresses it (engagement noise) or
// re-posts it as Minimal Instagram's own notification. For a re-post, the
// Instagram original is cancelled only after our replacement has been posted,
// so a crash or a missing POST_NOTIFICATIONS permission can never lose the
// message (SPEC.md §12.1). The feature is inert until the user enables it in
// Settings.
//
// Our re-posts are silent: Instagram's own sound still fires before a listener
// can act, so a sounding re-post would ding twice. Whether Instagram's original
// is then cancelled is the "Hide Instagram's notifications" setting, on by
// default.

class NotificationInterceptorService : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification) {
        // Read the package name first and discard every non-Instagram
        // notification without touching its content (SPEC.md §12.2).
        if (sbn.packageName != NotificationContract.INSTAGRAM_PACKAGE) return
        if (!NotificationPrefs.isEnabled(this)) return

        val n = sbn.notification
        val input = NotificationClassifier.Input(
            channelId = channelId(n),
            category = n.category,
            pushCategory = n.extras.getString(PUSH_CATEGORY),
            isGroupSummary = (n.flags and Notification.FLAG_GROUP_SUMMARY) != 0,
        )

        when (NotificationClassifier.kind(input)) {
            NotificationClassifier.Kind.DROP -> cancelInstagram(sbn)

            NotificationClassifier.Kind.CALL -> {
                // A ringing call is ongoing and a listener cannot cancel it;
                // re-posting would only duplicate it, so leave it alone.
                if (!sbn.isOngoing) {
                    postThenCancel(sbn, n, NotificationClassifier.Kind.CALL)
                }
            }

            NotificationClassifier.Kind.MESSAGE ->
                postThenCancel(sbn, n, NotificationClassifier.Kind.MESSAGE)
        }
    }

    private fun postThenCancel(
        sbn: StatusBarNotification,
        n: Notification,
        kind: NotificationClassifier.Kind,
    ) {
        val sender = n.extras.getCharSequence(Notification.EXTRA_TITLE)?.toString()
        val text = n.extras.getCharSequence(Notification.EXTRA_TEXT)?.toString()
        val threadId = extractThreadId(sbn.tag)
        val posted = postReplacement(kind, sender, text, threadId, sbn.isOngoing)
        if (posted) cancelInstagram(sbn)
    }

    /** Cancels Instagram's original, unless the user chose to leave it. */
    private fun cancelInstagram(sbn: StatusBarNotification) {
        if (NotificationPrefs.shouldBlockInstagram(this)) {
            // The (pkg, tag, id) overload is deprecated and a no-op on modern
            // Android; cancel by key instead (PROGRESS.md §20).
            cancelNotification(sbn.key)
        }
    }

    /** Posts our replacement; returns false when we could not, so the caller
     *  leaves Instagram's original in place. */
    private fun postReplacement(
        kind: NotificationClassifier.Kind,
        sender: String?,
        text: String?,
        threadId: String?,
        ongoing: Boolean,
    ): Boolean {
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            return false
        }

        val nm = NotificationManagerCompat.from(this)
        if (!nm.areNotificationsEnabled()) return false

        ensureChannels()

        val content = contentFor(kind, sender, text, ongoing)

        val contentIntent = PendingIntent.getActivity(
            this,
            0,
            Intent(this, MainActivity::class.java).apply {
                action = NotificationContract.ACTION_OPEN_INBOX
            },
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

        val notification = NotificationCompat.Builder(this, content.channelId)
            .setSmallIcon(R.mipmap.ic_launcher)
            .setContentTitle(content.title)
            .setContentText(content.body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(content.body))
            .setCategory(content.category)
            .setAutoCancel(true)
            .setContentIntent(contentIntent)
            .build()

        val id = if (kind == NotificationClassifier.Kind.MESSAGE && threadId != null) {
            threadId.hashCode()
        } else {
            CALL_NOTIFICATION_ID
        }
        nm.notify(id, notification)
        return true
    }

    private fun contentFor(
        kind: NotificationClassifier.Kind,
        sender: String?,
        text: String?,
        ongoing: Boolean,
    ): DisplayContent {
        val mode = NotificationPrefs.getContentMode(this)
        val senderName = sender?.trim()?.takeIf { it.isNotEmpty() }

        if (kind == NotificationClassifier.Kind.CALL) {
            val body = if (ongoing) "Incoming call" else "Missed call"
            return DisplayContent(
                title = if (mode == NotificationPrefs.MODE_GENERIC) APP_NAME
                    else (senderName ?: APP_NAME),
                body = body,
                channelId = NotificationContract.CALLS_CHANNEL_ID,
                category = Notification.CATEGORY_CALL,
            )
        }

        return when (mode) {
            NotificationPrefs.MODE_GENERIC -> DisplayContent(
                title = APP_NAME,
                body = "New message",
                channelId = NotificationContract.NOTIFICATION_CHANNEL_ID,
                category = Notification.CATEGORY_MESSAGE,
            )

            NotificationPrefs.MODE_SENDER_ONLY -> DisplayContent(
                title = senderName ?: APP_NAME,
                body = "New message",
                channelId = NotificationContract.NOTIFICATION_CHANNEL_ID,
                category = Notification.CATEGORY_MESSAGE,
            )

            else -> DisplayContent(
                title = senderName ?: APP_NAME,
                body = text?.trim()?.takeIf { it.isNotEmpty() } ?: "New message",
                channelId = NotificationContract.NOTIFICATION_CHANNEL_ID,
                category = Notification.CATEGORY_MESSAGE,
            )
        }
    }

    private fun ensureChannels() {
        if (Build.VERSION.SDK_INT < 26) return
        val manager = getSystemService(NotificationManager::class.java)
        // IMPORTANCE_LOW: no sound, no heads-up, still visible in the shade.
        // Instagram's own sound is the single alert; a sounding re-post would
        // ding twice. See SPEC.md §12.3.
        manager.createNotificationChannel(
            NotificationChannel(
                NotificationContract.NOTIFICATION_CHANNEL_ID,
                "Messages",
                NotificationManager.IMPORTANCE_LOW,
            ),
        )
        manager.createNotificationChannel(
            NotificationChannel(
                NotificationContract.CALLS_CHANNEL_ID,
                "Calls",
                NotificationManager.IMPORTANCE_LOW,
            ),
        )
    }

    private fun channelId(n: Notification): String? =
        if (Build.VERSION.SDK_INT >= 26) n.channelId else null

    private fun extractThreadId(tag: String?): String? {
        val value = tag ?: return null
        return THREAD_ID_REGEX.find(value)?.groupValues?.get(1)
    }

    private data class DisplayContent(
        val title: String,
        val body: String,
        val channelId: String,
        val category: String,
    )

    companion object {
        private const val PUSH_CATEGORY = "com.instagram.android.igns.logging.push_category"
        private const val APP_NAME = "Minimal Instagram"
        private const val CALL_NOTIFICATION_ID = 0x4242
        private val THREAD_ID_REGEX = Regex("thread_id:([0-9]+)")
    }
}
