import 'media_session_service.dart';
import 'mpris_player.dart';

/// No D-Bus in a browser.
class MprisControls implements MediaSessionAdapter {
  MprisControls(MprisPlayer _);

  @override
  String get name => 'mpris';

  @override
  Future<bool> attach(void Function(MediaCommand) onCommand) async => false;

  @override
  Future<void> update(MediaSessionState state) async {}

  @override
  Future<void> detach() async {}
}
