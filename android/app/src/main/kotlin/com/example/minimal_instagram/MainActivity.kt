package com.example.minimal_instagram

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.annotation.NonNull
import androidx.core.app.ActivityCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// The app's single activity, plus the native half of the notification feature.
//
// The interception itself lives in NotificationInterceptorService (a background
// listener). This class only bridges Flutter to the native side: it exposes the
// persisted enable flag and content mode, checks the listener grant, opens the
// right system screens, requests POST_NOTIFICATIONS, and forwards a tapped
// notification's "open the inbox" event to Dart.

class MainActivity : FlutterActivity() {
    private var channel: MethodChannel? = null
    private var pendingPostNotificationResult: MethodChannel.Result? = null

    override fun configureFlutterEngine(@NonNull flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, NotificationContract.CHANNEL)
        channel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "getState" -> result.success(
                    mapOf(
                        "enabled" to NotificationPrefs.isEnabled(this),
                        "contentMode" to NotificationPrefs.getContentMode(this),
                        "hideInstagram" to NotificationPrefs.shouldBlockInstagram(this),
                    ),
                )

                "setEnabled" -> {
                    NotificationPrefs.setEnabled(this, call.argument<Boolean>("enabled") ?: false)
                    result.success(null)
                }

                "setContentMode" -> {
                    NotificationPrefs.setContentMode(
                        this,
                        call.argument<String>("mode") ?: NotificationPrefs.DEFAULT_MODE,
                    )
                    result.success(null)
                }

                "setHideInstagram" -> {
                    NotificationPrefs.setBlockInstagram(
                        this,
                        call.argument<Boolean>("hide") ?: true,
                    )
                    result.success(null)
                }

                "isListenerEnabled" -> result.success(isListenerEnabled())
                "openListenerSettings" -> {
                    startActivity(Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS))
                    result.success(null)
                }

                "requestPostNotifications" -> {
                    if (Build.VERSION.SDK_INT < 33) {
                        result.success(true)
                    } else if (checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                        PackageManager.PERMISSION_GRANTED
                    ) {
                        result.success(true)
                    } else {
                        pendingPostNotificationResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                            POST_NOTIFICATION_REQUEST,
                        )
                    }
                }

                "openAppNotificationSettings" -> {
                    openAppNotificationSettings()
                    result.success(null)
                }

                else -> result.notImplemented()
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        if (intent.action == NotificationContract.ACTION_OPEN_INBOX) {
            channel?.invokeMethod("onOpenInbox", null)
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == POST_NOTIFICATION_REQUEST) {
            val granted = grantResults.isNotEmpty() &&
                grantResults[0] == PackageManager.PERMISSION_GRANTED
            pendingPostNotificationResult?.success(granted)
            pendingPostNotificationResult = null
        }
    }

    /** True when the system has granted our listener "Notification access". */
    private fun isListenerEnabled(): Boolean {
        val flat = Settings.Secure.getString(contentResolver, "enabled_notification_listeners")
            ?: return false
        val want = "$packageName/${NotificationContract.LISTENER_COMPONENT}"
        return flat.split(":").any { it == want }
    }

    private fun openAppNotificationSettings() {
        val intent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
        } else {
            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                .setData(Uri.parse("package:$packageName"))
        }
        startActivity(intent)
    }

    companion object {
        private const val POST_NOTIFICATION_REQUEST = 4201
    }
}
