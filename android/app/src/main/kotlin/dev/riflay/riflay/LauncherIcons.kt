package dev.riflay.riflay

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Build
import android.util.Log
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

internal object LauncherIcons {
    private const val ORIGINAL = "original"
    private val names = mapOf(
        "original" to "LauncherOriginal",
        "violet" to "LauncherViolet",
        "midnight" to "LauncherMidnight",
        "jade" to "LauncherJade",
        "rose" to "LauncherRose",
        "amber" to "LauncherAmber",
        "plumPop" to "LauncherPlumPop",
        "creamMix" to "LauncherCreamMix",
    )

    fun attach(context: Context, messenger: BinaryMessenger) {
        // The alias class names use the namespace even in dev builds with another application ID.
        val aliases = names.mapValues { (_, name) -> ComponentName(context.packageName, "dev.riflay.riflay.$name") }
        val manager = context.packageManager

        MethodChannel(messenger, "riflay/app_icons").setMethodCallHandler { call, result ->
            when (call.method) {
                "current" -> {
                    val selected = aliases.entries.firstOrNull { (_, alias) ->
                        manager.getComponentEnabledSetting(alias) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                    }
                    result.success(selected?.key ?: ORIGINAL)
                }
                "set" -> {
                    val style = call.arguments as? String
                        ?: return@setMethodCallHandler result.error("app_icon", null, null)
                    val alias = aliases[style]
                        ?: return@setMethodCallHandler result.error("app_icon", null, null)
                    try {
                        switch(manager, alias, aliases.values.filter { it != alias })
                        result.success(null)
                    } catch (error: RuntimeException) {
                        Log.w("LauncherIcons", "Could not change launcher icon", error)
                        result.error("app_icon", null, null)
                    }
                }
                else -> result.notImplemented()
            }
        }
    }

    private fun switch(manager: PackageManager, show: ComponentName, hide: List<ComponentName>) {
        val enabled = PackageManager.COMPONENT_ENABLED_STATE_ENABLED
        val disabled = PackageManager.COMPONENT_ENABLED_STATE_DISABLED
        val flags = PackageManager.DONT_KILL_APP
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            manager.setComponentEnabledSettings(
                listOf(PackageManager.ComponentEnabledSetting(show, enabled, flags)) +
                    hide.map { PackageManager.ComponentEnabledSetting(it, disabled, flags) },
            )
        } else {
            // Enable the selected icon first so there is always a launcher entry.
            manager.setComponentEnabledSetting(show, enabled, flags)
            hide.forEach { manager.setComponentEnabledSetting(it, disabled, flags) }
        }
    }
}
