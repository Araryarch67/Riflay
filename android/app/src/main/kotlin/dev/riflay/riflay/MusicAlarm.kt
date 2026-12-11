package dev.riflay.riflay

import android.app.Activity
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.WindowManager
import java.lang.ref.WeakReference
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * The Music Alarm's Android side (lib/services/music_alarm.dart): an alarm-clock alarm the system keeps through Doze,
 * a closed app and a reboot, and the alarm notification with Stop and Snooze that rings it. The music itself is
 * Riflay's player in Dart: told through riflay/alarm while its engine runs (the app in the background with its
 * playback service), or started with the app (its full-screen intent, or straight away when Riflay may draw over
 * other apps) and handed the "fire" when Dart asks ([pendingLaunch]).
 */
object MusicAlarmHost {
    const val ACTION_FIRE = "dev.riflay.riflay.alarm.FIRE"
    const val ACTION_STOP = "dev.riflay.riflay.alarm.STOP"
    const val ACTION_SNOOZE = "dev.riflay.riflay.alarm.SNOOZE"
    private const val CHANNEL_ID = "music_alarm"
    private const val NOTIFICATION_ID = 7301
    private const val REQUEST_ALARM = 7301
    private const val REQUEST_SNOOZE = 7302
    private const val PREFS = "music_alarm"

    // Not cleared with the activity: the engine (shared with the playback service) runs on, and the process ends with
    // it (EngineEnd.kt).
    private var channel: MethodChannel? = null
    private val main = Handler(Looper.getMainLooper())

    /** A ring that came while Dart wasn't there, for it to take when it starts. */
    private var pendingLaunch: String? = null

    /** The app's window, for the wake screen to show over the lock screen and turn the screen on. */
    private var activity = WeakReference<Activity>(null)

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        this.activity = WeakReference(activity)
        val app = activity.applicationContext
        channel = MethodChannel(messenger, "riflay/alarm").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "schedule" -> {
                        prefs(app).edit()
                            .putLong("at", call.argument<Number>("at")!!.toLong())
                            .putString("title", call.argument<String>("title"))
                            .putString("body", call.argument<String>("body"))
                            .putString("stop", call.argument<String>("stop"))
                            .putString("snooze", call.argument<String>("snooze"))
                            .putInt("snoozeMinutes", call.argument<Int>("snoozeMinutes") ?: 9)
                            .apply()
                        arm(app)
                        result.success(null)
                    }
                    "cancel" -> {
                        prefs(app).edit().remove("at").apply()
                        alarms(app).cancel(firing(app, REQUEST_ALARM))
                        result.success(null)
                    }
                    // Stopped or snoozed in the app: the notification goes.
                    "dismiss" -> {
                        dismiss(app)
                        result.success(null)
                    }
                    "snooze" -> {
                        snooze(app)
                        result.success(null)
                    }
                    "overLock" -> {
                        overLock(call.argument<Boolean>("on") == true)
                        result.success(null)
                    }
                    "launchAction" -> {
                        result.success(pendingLaunch)
                        pendingLaunch = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    private fun overLock(on: Boolean) {
        val a = activity.get() ?: return
        if (Build.VERSION.SDK_INT >= 27) {
            a.setShowWhenLocked(on)
            a.setTurnScreenOn(on)
        } else {
            @Suppress("DEPRECATION")
            val flags = WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON
            if (on) a.window.addFlags(flags) else a.window.clearFlags(flags)
        }
    }

    private fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    private fun alarms(context: Context) = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager

    private fun firing(context: Context, request: Int) = PendingIntent.getBroadcast(
        context,
        request,
        Intent(context, MusicAlarmReceiver::class.java).setAction(ACTION_FIRE),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun opening(context: Context) = PendingIntent.getActivity(
        context,
        REQUEST_ALARM,
        Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** The saved time, if still ahead (after a reboot too). */
    fun arm(context: Context) {
        val at = prefs(context).getLong("at", 0)
        if (at <= System.currentTimeMillis()) return
        set(context, at, REQUEST_ALARM)
    }

    private fun set(context: Context, at: Long, request: Int) {
        val am = alarms(context)
        // The alarm clock kind: exact, through Doze, and shown in the status bar. Without the exact-alarm permission
        // (Android 12-13 with it revoked) the closest the system allows instead.
        if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) {
            am.setAlarmClock(AlarmManager.AlarmClockInfo(at, opening(context)), firing(context, request))
        } else {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, firing(context, request))
        }
    }

    fun snooze(context: Context) {
        dismiss(context)
        val minutes = prefs(context).getInt("snoozeMinutes", 9)
        set(context, System.currentTimeMillis() + minutes * 60_000L, REQUEST_SNOOZE)
    }

    fun dismiss(context: Context) {
        (context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancel(NOTIFICATION_ID)
    }

    /** Tells Dart, or keeps a ring for it when its engine isn't running. */
    fun deliver(action: String) {
        val ch = channel
        if (ch != null) {
            main.post { ch.invokeMethod(action, null) }
        } else if (action == "fire") {
            pendingLaunch = action
        }
    }

    fun ring(context: Context) {
        notify(context)
        if (channel == null && Build.VERSION.SDK_INT >= 23 && Settings.canDrawOverlays(context)) {
            // Allowed to start from the background: the app (and its player) comes up and plays at once.
            context.startActivity(Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
        }
        deliver("fire")
    }

    private fun notify(context: Context) {
        val nm = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, prefs(context).getString("title", null) ?: "Music alarm",
                    NotificationManager.IMPORTANCE_HIGH).apply {
                    // Silent: the music is the sound.
                    setSound(null, null)
                    enableVibration(true)
                    lockscreenVisibility = Notification.VISIBILITY_PUBLIC
                },
            )
        }
        val p = prefs(context)
        fun action(name: String, request: Int, label: String?) = Notification.Action.Builder(
            null,
            label ?: name,
            PendingIntent.getBroadcast(
                context,
                request,
                Intent(context, MusicAlarmReceiver::class.java).setAction(name),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            ),
        ).build()
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, CHANNEL_ID)
        else @Suppress("DEPRECATION") Notification.Builder(context).setPriority(Notification.PRIORITY_MAX)
        val note = builder
            .setSmallIcon(R.drawable.ic_stat_alarm)
            .setContentTitle(p.getString("title", null) ?: "Music alarm")
            .setContentText(p.getString("body", null))
            .setCategory(Notification.CATEGORY_ALARM)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setOngoing(true)
            .setAutoCancel(false)
            .setContentIntent(opening(context))
            .setFullScreenIntent(opening(context), true)
            .addAction(action(ACTION_SNOOZE, 7303, p.getString("snooze", null)))
            .addAction(action(ACTION_STOP, 7304, p.getString("stop", null)))
            .build()
        nm.notify(NOTIFICATION_ID, note)
    }
}

/** The alarm going off, its notification's Stop and Snooze, and a reboot (which forgets alarms). */
class MusicAlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        when (intent.action) {
            MusicAlarmHost.ACTION_FIRE -> MusicAlarmHost.ring(app)
            MusicAlarmHost.ACTION_STOP -> {
                MusicAlarmHost.dismiss(app)
                MusicAlarmHost.deliver("stop")
            }
            MusicAlarmHost.ACTION_SNOOZE -> {
                MusicAlarmHost.snooze(app)
                MusicAlarmHost.deliver("snooze")
            }
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> MusicAlarmHost.arm(app)
        }
    }
}
