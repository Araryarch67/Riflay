import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:riflay/platform/app_icons.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('riflay/app_icons');
  final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('loads the current launcher icon and sends all choices to the host', () async {
    final calls = <Object?>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'current') return 'creamMix';
      expect(call.method, 'set');
      calls.add(call.arguments);
      return null;
    });
    expect(await AppIcons.current(), AppIconStyle.creamMix);
    for (final style in AppIconStyle.values) {
      await AppIcons.set(style);
    }
    expect(calls, ['original', 'violet', 'midnight', 'jade', 'rose', 'amber', 'plumPop', 'creamMix']);
  });

  test('startup reads the chosen style and falls back on native errors', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => 'plumPop');
    expect(await AppIcons.startupStyle(), AppIconStyle.plumPop);
    messenger.setMockMethodCallHandler(channel, (_) async => throw PlatformException(code: 'app_icon'));
    expect(await AppIcons.startupStyle(), AppIconStyle.original);
  });

  test('returns no icon when switching is unavailable on the device', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => null);
    expect(await AppIcons.current(), isNull);
  });

  test('propagates a native update failure to the settings view', () async {
    messenger.setMockMethodCallHandler(channel, (_) async => throw PlatformException(code: 'app_icon'));
    await expectLater(AppIcons.set(AppIconStyle.creamMix), throwsA(isA<PlatformException>()));
  });
}
