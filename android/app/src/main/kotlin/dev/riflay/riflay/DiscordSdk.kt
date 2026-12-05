package dev.riflay.riflay

import android.app.Activity
import android.content.Context
import android.content.SharedPreferences
import android.os.Handler
import android.os.Looper
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyProperties
import android.util.Base64
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.security.KeyStore
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec

// Discord Rich Presence on the phone through Discord's official Social SDK (lib/services/discord_mobile.dart).
// The SDK is C++ only, so discord_bridge.cpp (libriflay_discord.so) drives discordpp::Client and calls back
// onStatus / onTokens. That library is only built when android/app/libs/discord_partner_sdk.aar is present
// (it comes from the Discord Developer Portal and may not be redistributed in the repository); without it
// every call answers "unavailable".
// The account link is Discord's own OAuth2 screen with PKCE (public client: no secret ships). The access and
// refresh tokens are kept encrypted with an Android Keystore key, never in plain SharedPreferences and never in Dart.
object DiscordSdk : MethodChannel.MethodCallHandler {
    private val loaded = runCatching { System.loadLibrary("riflay_discord") }.isSuccess
    private val main = Handler(Looper.getMainLooper())
    private var channel: MethodChannel? = null
    private var prefs: SharedPreferences? = null
    private var started = false
    private var state = "disconnected"

    // The SDK only delivers its callbacks from RunCallbacks; 4 times a second is plenty for presence.
    private val pump = object : Runnable {
        override fun run() {
            nativeRunCallbacks()
            main.postDelayed(this, 250)
        }
    }

    // A dropped connection with a saved link is retried every half minute.
    private val retry = Runnable { tokens()?.let { useSaved(it) } }

    fun attach(activity: Activity, messenger: BinaryMessenger) {
        prefs = activity.applicationContext.getSharedPreferences("discord_sdk", Context.MODE_PRIVATE)
        channel = MethodChannel(messenger, "riflay/discord_sdk").also { it.setMethodCallHandler(this) }
        if (!loaded) return
        // The SDK opens its sign-in screen (Discord, or a Custom Tab without Discord) from this activity.
        runCatching {
            Class.forName("com.discord.socialsdk.DiscordSocialSdkInit")
                .getMethod("setEngineActivity", Activity::class.java)
                .invoke(null, activity)
        }
    }

    override fun onMethodCall(call: io.flutter.plugin.common.MethodCall, result: MethodChannel.Result) {
        if (!loaded) return result.success(if (call.method == "start") "unavailable" else null)
        when (call.method) {
            "start" -> {
                if (!started) {
                    started = true
                    nativeInit((call.arguments as String).toLong())
                    main.post(pump)
                    tokens()?.let { useSaved(it) }
                }
                result.success(state)
            }
            "connect" -> {
                status("connecting")
                nativeAuthorize()
                result.success(null)
            }
            "disconnect" -> {
                main.removeCallbacks(retry)
                nativeDisconnect(tokens()?.optString("access") ?: "")
                prefs?.edit()?.remove("tokens")?.apply()
                status("disconnected")
                result.success(null)
            }
            "setActivity" -> {
                val a = call.arguments as Map<*, *>?
                if (a == null) nativeClear() else nativeSetActivity(
                    (a["type"] as Number).toInt(),
                    (a["statusDisplayType"] as Number).toInt(),
                    a.text("details"), a.text("detailsUrl"), a.text("state"), a.text("stateUrl"),
                    (a["start"] as Number?)?.toLong() ?: 0L, (a["end"] as Number?)?.toLong() ?: 0L,
                    a.text("largeImage"), a.text("largeText"), a.text("largeUrl"),
                    a.text("smallImage"), a.text("smallText"),
                    (a["buttonLabels"] as List<*>).map { it as String }.toTypedArray(),
                    (a["buttonUrls"] as List<*>).map { it as String }.toTypedArray(),
                )
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun Map<*, *>.text(key: String) = this[key] as String? ?: ""

    private fun useSaved(t: JSONObject) {
        // Refreshed a day before Discord's 7-day expiry, so a phone left alone for a while still links.
        if (t.optLong("expiresAt") - System.currentTimeMillis() < 24 * 3600 * 1000L) {
            nativeRefresh(t.optString("refresh"))
        } else {
            nativeConnect(t.optString("access"))
        }
    }

    // From discord_bridge.cpp (inside RunCallbacks, so on the main thread).
    @Suppress("unused")
    fun onTokens(access: String, refresh: String, expiresIn: Int) {
        val t = JSONObject()
            .put("access", access)
            .put("refresh", refresh)
            .put("expiresAt", System.currentTimeMillis() + expiresIn * 1000L)
        runCatching { prefs?.edit()?.putString("tokens", encrypt(t.toString()))?.apply() }
    }

    @Suppress("unused")
    fun onStatus(next: String) {
        main.removeCallbacks(retry)
        when (next) {
            // Access was taken back in Discord, or the refresh token no longer works: forget it.
            "revoked" -> prefs?.edit()?.remove("tokens")?.apply()
            "offline" -> if (tokens() != null) main.postDelayed(retry, 30_000)
        }
        status(next)
    }

    private fun status(next: String) {
        state = next
        channel?.invokeMethod("status", next)
    }

    private fun tokens(): JSONObject? =
        prefs?.getString("tokens", null)?.let { runCatching { JSONObject(decrypt(it)) }.getOrNull() }

    // AES-GCM with a key that never leaves the Android Keystore. A backup restored to another phone can't be
    // decrypted there, which just means linking again.
    private fun key(): SecretKey {
        val store = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }
        (store.getKey("discord_tokens", null) as SecretKey?)?.let { return it }
        return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply {
            init(
                KeyGenParameterSpec.Builder("discord_tokens", KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
                    .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
                    .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
                    .build()
            )
        }.generateKey()
    }

    private fun encrypt(plain: String): String {
        val cipher = Cipher.getInstance("AES/GCM/NoPadding").apply { init(Cipher.ENCRYPT_MODE, key()) }
        return Base64.encodeToString(cipher.iv + cipher.doFinal(plain.toByteArray()), Base64.NO_WRAP)
    }

    private fun decrypt(stored: String): String {
        val bytes = Base64.decode(stored, Base64.NO_WRAP)
        val cipher = Cipher.getInstance("AES/GCM/NoPadding")
        cipher.init(Cipher.DECRYPT_MODE, key(), GCMParameterSpec(128, bytes, 0, 12))
        return String(cipher.doFinal(bytes, 12, bytes.size - 12))
    }

    private external fun nativeInit(appId: Long)
    private external fun nativeRunCallbacks()
    private external fun nativeAuthorize()
    private external fun nativeConnect(access: String)
    private external fun nativeRefresh(refresh: String)
    private external fun nativeDisconnect(access: String)
    private external fun nativeClear()
    private external fun nativeSetActivity(
        type: Int, statusDisplayType: Int,
        details: String, detailsUrl: String, state: String, stateUrl: String,
        start: Long, end: Long,
        largeImage: String, largeText: String, largeUrl: String, smallImage: String, smallText: String,
        buttonLabels: Array<String>, buttonUrls: Array<String>,
    )
}
