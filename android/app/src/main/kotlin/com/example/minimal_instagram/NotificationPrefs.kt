package com.example.minimal_instagram

import android.content.Context
import android.content.SharedPreferences

// Persisted notification state, owned by the native side.
//
// The interception service runs in the background — the Flutter engine is not
// alive when the system posts a notification — so the two knobs the service
// needs (the enable flag and the content mode) must live somewhere Kotlin can
// read without Dart. They are stored in a small private SharedPreferences file;
// Dart reads and writes them through NotificationContract.CHANNEL.

object NotificationPrefs {
    private const val FILE = "mi_notifications"
    private const val KEY_ENABLED = "enabled"
    private const val KEY_CONTENT_MODE = "content_mode"
    private const val KEY_HIDE_INSTAGRAM = "hide_instagram"

    // Wire names must stay in sync with NotificationContentMode.wireName in Dart.
    const val MODE_SENDER_PREVIEW = "sender_preview"
    const val MODE_SENDER_ONLY = "sender_only"
    const val MODE_GENERIC = "generic"
    const val DEFAULT_MODE = MODE_SENDER_PREVIEW

    private fun prefs(context: Context): SharedPreferences =
        context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)

    fun isEnabled(context: Context): Boolean =
        prefs(context).getBoolean(KEY_ENABLED, false)

    fun setEnabled(context: Context, enabled: Boolean) {
        prefs(context).edit().putBoolean(KEY_ENABLED, enabled).apply()
    }

    fun getContentMode(context: Context): String =
        prefs(context).getString(KEY_CONTENT_MODE, DEFAULT_MODE) ?: DEFAULT_MODE

    fun setContentMode(context: Context, mode: String) {
        prefs(context).edit().putString(KEY_CONTENT_MODE, mode).apply()
    }

    /** Whether Instagram's own notifications are cancelled after we re-post.
     *  Default true: only our notification is shown. */
    fun shouldBlockInstagram(context: Context): Boolean =
        prefs(context).getBoolean(KEY_HIDE_INSTAGRAM, true)

    fun setBlockInstagram(context: Context, block: Boolean) {
        prefs(context).edit().putBoolean(KEY_HIDE_INSTAGRAM, block).apply()
    }
}
