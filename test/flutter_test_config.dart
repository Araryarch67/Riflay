import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/services/layout_prefs.dart';
import 'package:riflay/ui/debug_switches.dart';

/// The look the widget tests were written against (the defaults before Crescent became the default player). A test
/// still sets its own look in its setUp or body; layout_prefs_test checks the real defaults with `restore({})`.
const classicLook = <String, dynamic>{
  'progressBar': 'thin',
  'progressShape': 'wavy',
  'playerCover': 'flower',
  'playerHeader': 'classic',
  'titleActions': 'classic',
  'transport': 'classic',
  'showVolumeRow': true,
  'glassTransport': false,
  'bottomRow': 'classic',
  'lyricsLayout': 'classic',
  'miniPlayer': 'plain',
  'albumHeader': 'classic',
  'playingRow': 'classic',
  'qualityBadgePlace': 'timeRow',
  'volumeSlider': 'classic',
  'tabBar': 'capsule',
  'visualizer': true,
  'visualizerStyle': 'pulse',
  'visualizerVersion': 3,
  'homeStyle': 'classic',
  'showHomeToolbar': true,
};

/// [LayoutPrefs.reset], then [classicLook]: for tests of features shown in the Classic look.
Future<void> resetToClassic() async {
  await LayoutPrefs.instance.reset();
  LayoutPrefs.instance.restore(classicLook);
}

/// Tests run on a computer, where Balanced is frugal (`LayoutPrefs.frugal`). They describe Balanced as a phone has
/// it; the tests of the frugal one turn it back on.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  DebugSwitches.fullBalanced = true;
  DebugSwitches.offline = true;
  setUp(() => LayoutPrefs.instance.restore(classicLook));
  await testMain();
}
