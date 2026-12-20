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
import android.media.AudioManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.WindowManager
import java.lang.ref.WeakReference
import org.json.JSONArray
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
    const val ACTION_SOON = "dev.riflay.riflay.alarm.SOON"
    const val ACTION_SKIP = "dev.riflay.riflay.alarm.SKIP"
    private const val CHANNEL_ID = "music_alarm"
    private const val SOON_CHANNEL_ID = "music_alarm_soon"
    private const val NOTIFICATION_ID = 7301
    private const val SOON_NOTIFICATION_ID = 7305
    private const val REQUEST_ALARM = 7301
    private const val REQUEST_SNOOZE = 7302
    private const val REQUEST_SOON = 7305
    private const val REQUEST_SKIP = 7306
    private const val PREFS = "music_alarm"

    // Not cleared with the activity: the engine (shared with the playback service) runs on, and the process ends with
    // it (EngineEnd.kt).
    private var channel: MethodChannel? = null
    private val main = Handler(Looper.getMainLooper())

    /** A ring that came while Dart wasn't there, for it to take when it starts, and when it came. */
    private var pendingLaunch: String? = null
    private var pendingAt = 0L

    /** The app's window, for the wake screen to show over the lock screen and turn the screen on. */
    private var activity = WeakReference<Activity>(null)

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        this.activity = WeakReference(activity)
        val app = activity.applicationContext
        channel = MethodChannel(messenger, "riflay/alarm").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "schedule" -> {
                        val at = call.argument<Number>("at")!!.toLong()
                        val times = call.argument<List<Number>>("times") ?: listOf(at)
                        val bodies = call.argument<List<String>>("bodies") ?: listOf(call.argument<String>("body") ?: "")
                        prefs(app).edit()
                            .putString("times", JSONArray(times.map { it.toLong() }).toString())
                            .putString("bodies", JSONArray(bodies).toString())
                            .putString("challenges", JSONArray(call.argument<List<Boolean>>("challenges") ?: emptyList<Boolean>()).toString())
                            .putString("title", call.argument<String>("title"))
                            .putString("stop", call.argument<String>("stop"))
                            .putString("snooze", call.argument<String>("snooze"))
                            .putInt("snoozeMinutes", call.argument<Int>("snoozeMinutes") ?: 9)
                            .putString("soonTitle", call.argument<String>("soonTitle"))
                            .putString("skip", call.argument<String>("skip"))
                            .putInt("soonMinutes", call.argument<Int>("soonMinutes") ?: 10)
                            .apply()
                        arm(app)
                        result.success(null)
                    }
                    "cancel" -> {
                        prefs(app).edit().remove("at").remove("times").remove("bodies").apply()
                        alarms(app).cancel(broadcast(app, REQUEST_ALARM, ACTION_FIRE))
                        alarms(app).cancel(broadcast(app, REQUEST_SOON, ACTION_SOON))
                        notifications(app).cancel(SOON_NOTIFICATION_ID)
                        result.success(null)
                    }
                    "skipped" -> {
                        result.success(skipped(app).toList())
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
                    "alarmVolume" -> {
                        alarmVolume(app, call.argument<Boolean>("on") == true)
                        result.success(null)
                    }
                    "launchAction" -> {
                        // Only a ring of a few minutes ago: one kept since the morning (the app opened at noon, its
                        // process left running) rang at the wrong time.
                        val fresh = System.currentTimeMillis() - pendingAt < 10 * 60_000L
                        result.success(if (fresh) pendingLaunch else null)
                        pendingLaunch = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    /**
     * The alarm rings at the phone's alarm volume: mpv only plays on the media stream, so while it rings the media
     * volume takes the alarm volume's level, and goes back to what it was when the ring stops, also when the person
     * moved it meanwhile. The level it replaced is kept in prefs: the process can end mid-ring (the app closed), and
     * the next stop still puts it back.
     */
    private fun alarmVolume(context: Context, on: Boolean) {
        val audio = context.getSystemService(Context.AUDIO_SERVICE) as AudioManager
        val music = AudioManager.STREAM_MUSIC
        val prefs = context.getSharedPreferences("music_alarm", Context.MODE_PRIVATE)
        try {
            if (on) {
                val alarm = audio.getStreamVolume(AudioManager.STREAM_ALARM).toFloat() /
                    audio.getStreamMaxVolume(AudioManager.STREAM_ALARM)
                val level = Math.round(alarm * audio.getStreamMaxVolume(music))
                // A snooze's second ring keeps the level from before the first.
                if (!prefs.contains("savedMusic")) prefs.edit().putInt("savedMusic", audio.getStreamVolume(music)).apply()
                audio.setStreamVolume(music, level, 0)
            } else {
                val saved = prefs.getInt("savedMusic", -1)
                if (saved >= 0) audio.setStreamVolume(music, saved, 0)
                prefs.edit().remove("savedMusic").apply()
            }
        } catch (e: SecurityException) {
            // Some Do Not Disturb policies refuse volume changes: the ring plays at the media volume.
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

    private fun notifications(context: Context) =
        context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

    private fun broadcast(context: Context, request: Int, action: String) = PendingIntent.getBroadcast(
        context,
        request,
        Intent(context, MusicAlarmReceiver::class.java).setAction(action),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    private fun firing(context: Context, request: Int) = broadcast(context, request, ACTION_FIRE)

    /** Rings skipped from their heads-up, for a day after their time: left out when the next ring is set. */
    private fun skipped(context: Context): Set<Long> {
        val raw = prefs(context).getString("skipped", null) ?: return emptySet()
        val a = JSONArray(raw)
        val since = System.currentTimeMillis() - 86_400_000L
        return (0 until a.length()).map { a.getLong(it) }.filter { it > since }.toSet()
    }

    private fun opening(context: Context) = PendingIntent.getActivity(
        context,
        REQUEST_ALARM,
        Intent(context, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /**
     * The soonest ring still ahead and not skipped (after a reboot too, and after each ring: the app needn't be
     * opened in between), and its heads-up [soonMinutes] before.
     */
    fun arm(context: Context) {
        val p = prefs(context)
        val now = System.currentTimeMillis()
        val skip = skipped(context)
        val times = p.getString("times", null)?.let { JSONArray(it) }
        val bodies = p.getString("bodies", null)?.let { JSONArray(it) }
        val challenges = p.getString("challenges", null)?.let { JSONArray(it) }
        // Before there could be several alarms: one time, kept as "at".
        val next = if (times == null) {
            p.getLong("at", 0).takeIf { it > now }?.let { Triple(it, p.getString("body", null), false) }
        } else {
            (0 until times.length())
                .map { Triple(times.getLong(it), bodies?.optString(it), challenges?.optBoolean(it) ?: false) }
                .firstOrNull { (t, _, _) -> t > now && t !in skip }
        }
        val am = alarms(context)
        if (next == null) {
            am.cancel(broadcast(context, REQUEST_ALARM, ACTION_FIRE))
            am.cancel(broadcast(context, REQUEST_SOON, ACTION_SOON))
            return
        }
        val (at, body, challenge) = next
        p.edit().putLong("at", at).putString("body", body).putBoolean("challenge", challenge).apply()
        set(context, at, REQUEST_ALARM)
        val soon = at - p.getInt("soonMinutes", 10) * 60_000L
        if (soon > now) {
            // Not an alarm clock of its own (that would show in the status bar as the next alarm): a few minutes
            // late in Doze is fine for a heads-up.
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, soon, broadcast(context, REQUEST_SOON, ACTION_SOON))
        } else {
            am.cancel(broadcast(context, REQUEST_SOON, ACTION_SOON))
        }
    }

    /** "Alarm in 10 minutes", with Skip: awake already, that ring needn't come. */
    fun headsUp(context: Context) {
        val p = prefs(context)
        val at = p.getLong("at", 0)
        // Late past its ring (the phone deep asleep): no use any more.
        if (at <= System.currentTimeMillis()) return
        val nm = notifications(context)
        if (Build.VERSION.SDK_INT >= 26 && nm.getNotificationChannel(SOON_CHANNEL_ID) == null) {
            nm.createNotificationChannel(
                NotificationChannel(SOON_CHANNEL_ID, p.getString("soonTitle", null) ?: "Upcoming alarm",
                    NotificationManager.IMPORTANCE_DEFAULT).apply { setSound(null, null) },
            )
        }
        val builder = if (Build.VERSION.SDK_INT >= 26) Notification.Builder(context, SOON_CHANNEL_ID)
        else @Suppress("DEPRECATION") Notification.Builder(context)
        val note = builder
            .setSmallIcon(R.drawable.ic_stat_alarm)
            .setContentTitle(p.getString("soonTitle", null) ?: "Upcoming alarm")
            .setContentText(p.getString("body", null))
            .setCategory(Notification.CATEGORY_REMINDER)
            .setVisibility(Notification.VISIBILITY_PUBLIC)
            .setWhen(at)
            .setShowWhen(true)
            .setAutoCancel(true)
            .setContentIntent(opening(context))
            .addAction(
                Notification.Action.Builder(null, p.getString("skip", null) ?: "Skip",
                    broadcast(context, REQUEST_SKIP, ACTION_SKIP)).build(),
            )
            .build()
        nm.notify(SOON_NOTIFICATION_ID, note)
    }

    /** Skip from the heads-up: this ring is left out, the next one is set. */
    fun skip(context: Context) {
        val p = prefs(context)
        val at = p.getLong("at", 0)
        val list = JSONArray((skipped(context) + at).toList())
        p.edit().putString("skipped", list.toString()).apply()
        notifications(context).cancel(SOON_NOTIFICATION_ID)
        arm(context)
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
            pendingAt = System.currentTimeMillis()
        }
    }

    fun ring(context: Context) {
        notifications(context).cancel(SOON_NOTIFICATION_ID)
        notify(context)
        // The next ring now, from the list: the app may not be opened before it.
        arm(context)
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
            // An alarm with sums to stop it has no Stop here: a tap opens the wake screen.
            .apply { if (!p.getBoolean("challenge", false)) addAction(action(ACTION_STOP, 7304, p.getString("stop", null))) }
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
            MusicAlarmHost.ACTION_SOON -> MusicAlarmHost.headsUp(app)
            MusicAlarmHost.ACTION_SKIP -> {
                MusicAlarmHost.skip(app)
                MusicAlarmHost.deliver("skip")
            }
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED -> MusicAlarmHost.arm(app)
        }
    }
}
