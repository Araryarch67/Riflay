import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import '../services/network_settings.dart';

/// Native builds use a configured HTTP forward proxy, if enabled. See `network.dart`.
Uri? get webProxy => null;

/// Runs the app. See `network.dart`.
R runWithNetwork<R>(R Function() body) => HttpOverrides.runWithHttpOverrides(body, _NetworkOverrides());

/// A client whose idle connections stay open 75 seconds rather than 15: YouTube closes them itself somewhere between
/// 80 and 100, and asking on one it closed fails. See `network.dart`.
http.Client lingeringClient() {
  final client = http.Client();
  // Anything else is a client a test put in its place.
  return client is IOClient ? IOClient(HttpClient()..idleTimeout = const Duration(seconds: 75)) : client;
}

class _NetworkOverrides extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)..findProxy = NetworkSettings.instance.route;
}

/// Whether the browser plays Opus in WebM. See `network.dart`.
bool get playsOpus => true;

/// The page's title. See `network.dart`; native windows keep their own.
String get pageTitle => 'Riflay';
set pageTitle(String title) {}
