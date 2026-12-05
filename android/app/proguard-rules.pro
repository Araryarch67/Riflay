# shared_preferences_android 2.5 is called from Dart through JNI, by class and
# method signature, and ships no keep rules for the Kotlin types in those
# signatures. R8 renamed kotlin.coroutines.Continuation, so looking up
# SharedPreferencesApiRegistrar.getAll failed (NoSuchMethodError) and every
# release build opened to a black screen.
-keep class io.flutter.plugins.sharedpreferences.** { *; }
-keep class kotlin.coroutines.Continuation { *; }
-keep class kotlin.coroutines.intrinsics.** { *; }
-keep class kotlin.enums.EnumEntries { *; }
-keep class kotlin.jvm.internal.DefaultConstructorMarker { *; }
-keep class kotlin.Result { *; }
-keep class kotlin.Result$Failure { *; }
-keep class kotlin.Unit { *; }

# Direct USB (DirectUsb.kt): libusbdac ships no keep rules. Its native layer is found through JNI by class and
# method name, and its Room database by generated class name, so neither may be renamed.
-keep class org.ostrichbat2k.usbdac.** { *; }

# Discord Rich Presence (DiscordSdk.kt): discord_bridge.cpp calls onStatus / onTokens by name, and the Social SDK's
# own classes are found by name (DiscordSocialSdkInit through reflection, AuthenticationActivity from the manifest).
-keep class dev.riflay.riflay.DiscordSdk { *; }
-keep class com.discord.socialsdk.** { *; }
-dontwarn com.discord.socialsdk.**
