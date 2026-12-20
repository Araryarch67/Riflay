import 'package:flutter/foundation.dart';

/// A private session: while on, nothing played goes into the listening history or is reported anywhere (Last.fm,
/// ListenBrainz, YouTube Music, Spotify). Not saved: it ends when the app closes.
class PrivateSession extends ValueNotifier<bool> {
  PrivateSession._() : super(false);

  static final instance = PrivateSession._();

  static bool get on => instance.value;
}
