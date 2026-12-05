import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Where the phone's Discord link stands (Settings › Accounts & services › Discord).
enum DiscordLinkState {
  /// This build has no Discord Social SDK (android/app/libs/discord_partner_sdk.aar was absent).
  unavailable,
  disconnected,
  connecting,
  connected,

  /// Linked, but Discord can't be reached now; retried on its own.
  offline,

  /// The user removed Riflay from Discord's Authorized Apps, or the token can't be refreshed: link again.
  revoked,
}

/// Discord Rich Presence on phones through Discord's official Social SDK (native side: DiscordSdk.kt and
/// android/app/src/main/cpp/discord_bridge.cpp). The user links their account once with Discord's own OAuth2
/// screen (PKCE, public client: no secret in the app); the tokens stay encrypted by the Android Keystore on the
/// native side and never reach Dart.
class DiscordMobile extends ChangeNotifier {
  DiscordMobile({@visibleForTesting MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('riflay/discord_sdk');

  final MethodChannel _channel;
  Future<void>? _started;
  DiscordLinkState _state = DiscordLinkState.disconnected;
  DiscordLinkState get state => _state;

  void _set(String? name) {
    final next = DiscordLinkState.values.asNameMap()[name] ?? DiscordLinkState.disconnected;
    if (next == _state) return;
    _state = next;
    notifyListeners();
  }

  /// Loads the saved link (refreshing an old token) once; later calls wait for the same start.
  Future<void> start(String appId) => _started ??= () async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'status') _set(call.arguments as String?);
    });
    try {
      _set(await _channel.invokeMethod<String>('start', appId));
    } on MissingPluginException {
      _set(DiscordLinkState.unavailable.name);
    } on PlatformException catch (e) {
      debugPrint('[Discord SDK] start failed: $e');
      _set(DiscordLinkState.unavailable.name);
    }
  }();

  /// Opens Discord (or the browser when Discord isn't installed) to authorize Riflay.
  Future<void> connect() async {
    if (_state == DiscordLinkState.unavailable) return;
    _set(DiscordLinkState.connecting.name);
    try {
      await _channel.invokeMethod<void>('connect');
    } on PlatformException catch (e) {
      debugPrint('[Discord SDK] connect failed: $e');
      _set(DiscordLinkState.disconnected.name);
    }
  }

  /// Clears the presence, revokes the token with Discord and forgets it.
  Future<void> disconnect() async {
    if (_state == DiscordLinkState.unavailable) return;
    try {
      await _channel.invokeMethod<void>('disconnect');
    } on PlatformException catch (e) {
      debugPrint('[Discord SDK] disconnect failed: $e');
    }
    _set(DiscordLinkState.disconnected.name);
  }

  /// Shows the IPC-shaped [activity] (DiscordPresence.activity / idleActivity), or clears it when null.
  /// Sent unlinked too: with Social SDK 1.10+ an installed, signed-in Discord app shows it without the link.
  Future<void> setActivity(Map<String, dynamic>? activity) async {
    if (_state == DiscordLinkState.unavailable) return;
    await _channel.invokeMethod<void>('setActivity', activity == null ? null : sdkActivity(activity));
  }

  /// The IPC activity flattened to what the native bridge sets on `discordpp::Activity`: the SDK takes
  /// timestamps in seconds (IPC: milliseconds), and buttons as parallel label/url lists.
  static Map<String, Object?> sdkActivity(Map<String, dynamic> a) {
    final times = a['timestamps'] as Map?;
    final assets = (a['assets'] as Map?) ?? const {};
    final buttons = ((a['buttons'] as List?) ?? const []).cast<Map>();
    int? seconds(Object? ms) => ms == null ? null : (ms as int) ~/ 1000;
    return {
      'type': a['type'] as int? ?? 0,
      'statusDisplayType': a['status_display_type'] as int? ?? 0,
      'details': a['details'],
      'detailsUrl': a['details_url'],
      'state': a['state'],
      'stateUrl': a['state_url'],
      'start': seconds(times?['start']),
      'end': seconds(times?['end']),
      'largeImage': assets['large_image'],
      'largeText': assets['large_text'],
      'largeUrl': assets['large_url'],
      'smallImage': assets['small_image'],
      'smallText': assets['small_text'],
      'buttonLabels': [for (final b in buttons.take(2)) b['label'] as String],
      'buttonUrls': [for (final b in buttons.take(2)) b['url'] as String],
    };
  }
}
