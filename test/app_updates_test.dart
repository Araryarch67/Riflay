import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:riflay/platform/windows_setup.dart';
import 'package:riflay/services/app_updates.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> releaseJson({String version = '1.10.0', List<int> data = const [1, 2, 3, 4]}) => {
  'tag_name': 'v$version',
  'html_url': '${AppRelease.repository}/releases/tag/v$version',
  'draft': false,
  'prerelease': false,
  'assets': [
    for (final suffix in ['-arm64', '-arm32', '-x86_64', ''])
      <String, dynamic>{
        'name': 'Riflay-android$suffix.apk',
        'state': 'uploaded',
        'size': data.length,
        'digest': 'sha256:${sha256.convert(data)}',
        'browser_download_url': '${AppRelease.repository}/releases/download/v$version/Riflay-android$suffix.apk',
      },
  ],
};

Map<String, dynamic> windowsReleaseJson({List<int> data = const [1, 2, 3, 4]}) => {
  ...releaseJson(),
  'assets': [
    <String, dynamic>{
      'name': AppRelease.windowsInstallerName,
      'state': 'uploaded',
      'size': data.length,
      'digest': 'sha256:${sha256.convert(data)}',
      'browser_download_url': '${AppRelease.repository}/releases/download/v1.10.0/${AppRelease.windowsInstallerName}',
    },
  ],
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('riflay/updates');
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'info') {
        return {
          'version': '1.9.9',
          'abis': ['x86_64', 'arm64-v8a'],
        };
      }
      return true;
    });
  });
  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(channel, null);
  });

  test('version comparison handles numeric components, downgrade and prerelease', () {
    final release = AppRelease.parse(releaseJson());
    expect(release.newerThan('1.9.9'), isTrue);
    expect(release.newerThan('1.10.0'), isFalse);
    expect(release.newerThan('1.10.0+100'), isFalse);
    expect(release.newerThan('1.10.0-beta.1'), isTrue);
    expect(release.newerThan('2.0.0'), isFalse);
  });

  test('the same version is an update when the release title names a higher build', () {
    final rebuilt = AppRelease.parse({...releaseJson(), 'name': 'v1.10.0+7'});
    expect(rebuilt.build, 7);
    expect(rebuilt.newerThan('1.10.0', build: 6), isTrue);
    expect(rebuilt.newerThan('1.10.0', build: 7), isFalse);
    expect(rebuilt.newerThan('1.10.0'), isFalse, reason: 'an unknown installed build is not older');
    expect(AppRelease.parse({...releaseJson(), 'name': 'v1.10.0'}).newerThan('1.10.0', build: 6), isFalse);
    expect(AppRelease.parse({...releaseJson(), 'name': 'v1.9.0+99'}).build, isNull, reason: 'another version');
  });

  test('only a minor or major release pops up; a patch release waits in Settings', () {
    final release = AppRelease.parse(releaseJson()); // 1.10.0
    expect(release.patchAbove('1.9.9'), isFalse, reason: 'a minor release pops up');
    expect(release.patchAbove('0.10.0'), isFalse, reason: 'a major release pops up');
    expect(release.patchAbove('1.10.0'), isFalse, reason: 'not newer');
    final patch = AppRelease.parse({
      ...releaseJson(),
      'tag_name': 'v1.10.3',
      'html_url': '${AppRelease.repository}/releases/tag/v1.10.3',
      'assets': const [],
    });
    expect(patch.patchAbove('1.10.0'), isTrue);
    expect(patch.patchAbove('1.10.0+104'), isTrue);
    expect(patch.patchAbove('1.10.3'), isFalse);
  });

  test('a release candidate is never offered, and its stable version is offered to it', () {
    // v1.3.0-rc1 is published as a pre-release, with an rc tag: not a stable release.
    final rc = {...releaseJson(), 'tag_name': 'v1.3.0-rc1', 'prerelease': true};
    expect(() => AppRelease.parse(rc), throwsFormatException);
    expect(() => AppRelease.parse({...rc, 'prerelease': false}), throwsFormatException);
    // Someone on 1.3.0-rc1: the last stable 1.2.19 is older; 1.3.0 is newer.
    expect(AppRelease('1.2.19', Uri(), const []).newerThan('1.3.0-rc1'), isFalse);
    expect(AppRelease('1.3.0', Uri(), const []).newerThan('1.3.0-rc1'), isTrue);
  });

  test('ABI selection follows Android preference and falls back to universal', () {
    final release = AppRelease.parse(releaseJson());
    expect(release.androidAsset(['arm64-v8a', 'armeabi-v7a'])!.name, 'Riflay-android-arm64.apk');
    expect(release.androidAsset(['armeabi-v7a'])!.name, 'Riflay-android-arm32.apk');
    expect(release.androidAsset(['x86_64', 'arm64-v8a'])!.name, 'Riflay-android-x86_64.apk');
    expect(release.androidAsset(['unknown'])!.name, 'Riflay-android.apk');
  });

  test('untrusted URLs, missing checksums and unavailable assets cannot be downloaded', () {
    final json = releaseJson();
    final assets = json['assets'] as List;
    assets[0]['browser_download_url'] = 'https://example.org/Riflay-android-arm64.apk';
    assets[1]['digest'] = null;
    assets[2]['state'] = 'new';
    assets[3]['size'] = 1024 * 1024 * 1024;
    final release = AppRelease.parse(json);
    expect(release.assets, isEmpty);
    expect(release.androidAsset(['arm64-v8a']), isNull);
    for (final change in [
      {'draft': true},
      {'prerelease': true},
      {'tag_name': 'v1.10.0/../../oops'},
      {'html_url': 'https://example.org/releases'},
    ]) {
      expect(() => AppRelease.parse({...releaseJson(), ...change}), throwsFormatException);
    }
  });

  test('release check reads the installed version and selects the device APK', () async {
    final updates = AppUpdates(
      android: true,
      client: MockClient((request) async {
        expect(request.url.host, 'api.github.com');
        return http.Response(jsonEncode(releaseJson()), 200);
      }),
    );
    addTearDown(updates.dispose);
    final release = await updates.check();
    expect(updates.installedVersion, '1.9.9');
    expect(updates.assetFor(release)!.name, 'Riflay-android-x86_64.apk');
  });

  test('HTTP failure does not report that the app is up to date', () async {
    final updates = AppUpdates(android: false, client: MockClient((_) async => http.Response('', 403)));
    addTearDown(updates.dispose);
    await expectLater(updates.check(), throwsStateError);
  });

  test('only the registered Windows executable matches, even when path casing differs', () {
    const registered = r'C:\Users\User\Local Apps\Riflay\riflay.exe';
    expect(WindowsSetup.sameExecutable(registered, r'c:\users\user\Local Apps\Riflay\RIFLAY.exe'), isTrue);
    expect(WindowsSetup.sameExecutable(registered, r'C:\Users\User\scoop\apps\riflay\current\riflay.exe'), isFalse);
    expect(WindowsSetup.sameExecutable(registered, r'D:\Portable\Riflay\riflay.exe'), isFalse);
  });

  test('Windows checks the setup again before launching and quits only after setup starts', () async {
    final folder = Directory.systemTemp.createTempSync('riflay-update-windows-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final actions = <String>[];
    String? location;
    final updates = AppUpdates(
      android: false,
      cacheDirectory: () async => folder,
      findWindowsInstall: () async => location,
      client: MockClient(
        (request) async => request.url.host == 'api.github.com'
            ? http.Response(jsonEncode(windowsReleaseJson()), 200)
            : http.Response.bytes([1, 2, 3, 4], 200),
      ),
      launchWindowsSetup: (file, directory) async {
        expect(directory, location);
        expect(File(file).readAsBytesSync(), [1, 2, 3, 4]);
        actions.add('setup');
      },
      quitWindows: () async => actions.add('quit'),
    )..installedVersion = '1.9.9';
    addTearDown(updates.dispose);
    final outsideInstaller = await updates.check();
    expect(
      updates.assetFor(outsideInstaller),
      isNull,
      reason: 'Scoop and portable builds only link to the release page',
    );
    location = r'C:\Users\User\Local Apps\Riflay';
    final release = await updates.check();
    expect(updates.assetFor(release)?.name, AppRelease.windowsInstallerName);
    final path = await updates.download(release, (_) {});
    expect(path, endsWith('.exe'));
    File(path).writeAsBytesSync([4, 3, 2, 1]);
    await expectLater(updates.install(path), throwsFormatException);
    expect(actions, isEmpty);
    File(path).writeAsBytesSync([1, 2, 3, 4]);
    expect(await updates.install(path), isTrue);
    expect(actions, ['setup', 'quit']);
  });

  test('the Arch package updates through pacman: checked again, then reopened; without the password nothing', () async {
    final folder = Directory.systemTemp.createTempSync('riflay-update-linux-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final actions = <String>[];
    var packaged = false;
    var password = false;
    const name = AppRelease.linuxPackageName;
    final json = {
      ...releaseJson(),
      'assets': [
        <String, dynamic>{
          'name': name,
          'state': 'uploaded',
          'size': 4,
          'digest': 'sha256:${sha256.convert([1, 2, 3, 4])}',
          'browser_download_url': '${AppRelease.repository}/releases/download/v1.10.0/$name',
        },
      ],
    };
    final updates = AppUpdates(
      android: false,
      cacheDirectory: () async => folder,
      findWindowsInstall: () async => null,
      findLinuxPackage: () async => packaged,
      client: MockClient(
        (request) async => request.url.host == 'api.github.com'
            ? http.Response(jsonEncode(json), 200)
            : http.Response.bytes([1, 2, 3, 4], 200),
      ),
      installLinuxPackage: (file) async {
        expect(File(file).readAsBytesSync(), [1, 2, 3, 4]);
        actions.add('pacman');
        return password;
      },
      reopenLinux: () async => actions.add('reopen'),
      quitWindows: () async => actions.add('quit'),
    )..installedVersion = '1.9.9';
    addTearDown(updates.dispose);
    expect(updates.assetFor(await updates.check()), isNull, reason: 'the AppImage and others link to the release page');
    packaged = true;
    final release = await updates.check();
    expect(updates.assetFor(release)?.name, name);
    final path = await updates.download(release, (_) {});
    expect(path, endsWith('riflay-1.10.0.pkg.tar.zst'));
    File(path).writeAsBytesSync([4, 3, 2, 1]);
    await expectLater(updates.install(path), throwsFormatException);
    expect(actions, isEmpty);
    File(path).writeAsBytesSync([1, 2, 3, 4]);
    expect(await updates.install(path), isFalse);
    expect(actions, ['pacman'], reason: 'the password window was closed: Riflay stays open');
    actions.clear();
    password = true;
    expect(await updates.install(path), isTrue);
    expect(actions, ['pacman', 'reopen', 'quit']);
  });

  for (final corrupt in [false, true]) {
    test(
      'APK download ${corrupt ? 'rejects corruption and removes partial files' : 'checks size and SHA-256'}',
      () async {
        final folder = Directory.systemTemp.createTempSync('riflay-update-test-');
        addTearDown(() => folder.deleteSync(recursive: true));
        final updates = AppUpdates(
          android: true,
          cacheDirectory: () async => folder,
          client: MockClient((_) async => http.Response.bytes(corrupt ? [4, 3, 2, 1] : [1, 2, 3, 4], 200)),
        )..installedVersion = '1.9.9';
        addTearDown(updates.dispose);
        final release = AppRelease.parse(releaseJson());
        final progress = <double>[];
        if (corrupt) {
          await expectLater(updates.download(release, progress.add), throwsFormatException);
          expect(Directory('${folder.path}/app-updates').listSync(), isEmpty);
        } else {
          final path = await updates.download(release, progress.add);
          expect(File(path).readAsBytesSync(), [1, 2, 3, 4]);
          expect(progress.last, 1);
          expect(File('$path.part').existsSync(), isFalse);
        }
      },
    );
  }

  test('Reinstall fetches the version already installed, and only that one', () async {
    final folder = Directory.systemTemp.createTempSync('riflay-update-test-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final updates = AppUpdates(
      android: true,
      cacheDirectory: () async => folder,
      client: MockClient((_) async => http.Response.bytes([1, 2, 3, 4], 200)),
    )..installedVersion = '1.10.0';
    addTearDown(updates.dispose);
    final same = AppRelease.parse(releaseJson());
    await expectLater(updates.download(same, (_) {}), throwsStateError, reason: 'not an update');
    expect(File(await updates.download(same, (_) {}, reinstall: true)).readAsBytesSync(), [1, 2, 3, 4]);
    final older = AppRelease.parse(releaseJson(version: '1.9.0'));
    await expectLater(updates.download(older, (_) {}, reinstall: true), throwsStateError, reason: 'never older');
  });

  test('an installed update leaves no Arch package behind', () async {
    final temp = Directory.systemTemp.createTempSync('riflay-updates-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final folder = Directory('${temp.path}/app-updates')..createSync();
    File('${folder.path}/riflay-2.2.8.pkg.tar.zst').writeAsBytesSync([1, 2, 3]);
    File('${folder.path}/riflay-2.2.9.pkg.tar.zst.part').writeAsBytesSync([1]);
    File('${folder.path}/riflay-2.2.9.pkg.tar.zst.part.sha').writeAsStringSync('digest');
    final updates = AppUpdates(android: false, cacheDirectory: () async => temp);
    addTearDown(updates.dispose);
    expect(await updates.cleanUp(), 3);
    expect(folder.listSync(), isEmpty);
  }, skip: !Platform.isLinux);

  test('an installed update leaves no APK behind: the next start deletes it', () async {
    final temp = Directory.systemTemp.createTempSync('riflay-updates-');
    addTearDown(() => temp.deleteSync(recursive: true));
    final folder = Directory('${temp.path}/app-updates')..createSync();
    File('${folder.path}/riflay-1.2.1.apk').writeAsBytesSync([1, 2, 3]);
    File('${folder.path}/riflay-1.2.2.apk.part').writeAsBytesSync([1]);
    final other = File('${folder.path}/notes.txt')..writeAsStringSync('kept');
    final updates = AppUpdates(android: true, cacheDirectory: () async => temp);
    addTearDown(updates.dispose);
    expect(await updates.cleanUp(), 2);
    expect(folder.listSync().map((f) => p.normalize(f.path)), [p.normalize(other.path)]);
    expect(await AppUpdates(android: false, cacheDirectory: () async => temp).cleanUp(), 0);
  });

  test('falls back to GitHub web redirect and SHA256SUMS when api.github.com is rate-limited (403)', () async {
    final payload = [10, 20, 30, 40];
    final digest = sha256.convert(payload).toString();
    final folder = Directory.systemTemp.createTempSync('riflay-fallback-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final client = MockClient((request) async {
      if (request.url.host == 'api.github.com') {
        return http.Response('{"message":"API rate limit exceeded"}', 403);
      }
      if (request.url.toString() == '${AppRelease.repository}/releases/latest') {
        return http.Response('', 302, headers: {'location': '${AppRelease.repository}/releases/tag/v2.1.3'});
      }
      if (request.url.toString() == '${AppRelease.repository}/releases/download/v2.1.3/SHA256SUMS') {
        return http.Response('$digest  Riflay-android-x86_64.apk\n$digest  Riflay-android-arm64.apk\n', 200);
      }
      if (request.method == 'HEAD' &&
          request.url.toString() == '${AppRelease.repository}/releases/download/v2.1.3/Riflay-android-x86_64.apk') {
        return http.Response('', 200, headers: {'content-length': '${payload.length}'});
      }
      if (request.method == 'GET' &&
          request.url.toString() == '${AppRelease.repository}/releases/download/v2.1.3/Riflay-android-x86_64.apk') {
        return http.Response.bytes(payload, 200);
      }
      return http.Response('not found', 404);
    });
    final updates = AppUpdates(android: true, client: client, cacheDirectory: () async => folder);
    addTearDown(updates.dispose);

    final release = await updates.check();
    expect(release.version, '2.1.3');
    expect(release.url.toString(), '${AppRelease.repository}/releases/tag/v2.1.3');
    final asset = updates.assetFor(release);
    expect(asset, isNotNull);
    expect(asset!.name, 'Riflay-android-x86_64.apk');
    expect(asset.sha256Digest, digest);
    expect(asset.bytes, payload.length);

    final downloaded = await updates.download(release, (_) {});
    expect(File(downloaded).readAsBytesSync(), payload);
  });

  test('IDM-style auto-resume continues from last byte via HTTP Range 206 after mid-stream drop', () async {
    final payload = List<int>.generate(10, (i) => i + 1);
    final folder = Directory.systemTemp.createTempSync('riflay-resume-auto-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final seenRanges = <String?>[];
    var calls = 0;

    final client = MockClient.streaming((request, _) async {
      seenRanges.add(request.headers['Range']);
      calls++;
      if (calls == 1) {
        // Drop connection halfway after 4 bytes.
        Stream<List<int>> broken() async* {
          yield payload.sublist(0, 4);
          throw const SocketException('Connection reset by peer');
        }

        return http.StreamedResponse(broken(), 200, contentLength: payload.length);
      }
      // Second attempt resumes from byte 4 with HTTP 206 Partial Content.
      final rest = payload.sublist(4);
      return http.StreamedResponse(
        Stream.value(rest),
        206,
        contentLength: rest.length,
        headers: {'content-range': 'bytes 4-${payload.length - 1}/${payload.length}'},
      );
    });

    final updates = AppUpdates(
      android: true,
      client: client,
      cacheDirectory: () async => folder,
      retryDelay: (_) async {},
    )..installedVersion = '1.9.9';
    addTearDown(updates.dispose);

    final release = AppRelease.parse(releaseJson(data: payload));
    final progress = <double>[];
    final path = await updates.download(release, progress.add);
    expect(File(path).readAsBytesSync(), payload);
    expect(seenRanges, [null, 'bytes=4-']);
    expect(progress.first, closeTo(0.4, 0.001));
    expect(progress.last, 1.0);
    expect(File('$path.part').existsSync(), isFalse);
    expect(File('$path.part.sha').existsSync(), isFalse);
  });

  test('keeps partial download on disk after failure so manual retry resumes from saved offset', () async {
    final payload = List<int>.generate(12, (i) => i + 10);
    final folder = Directory.systemTemp.createTempSync('riflay-resume-manual-');
    addTearDown(() => folder.deleteSync(recursive: true));
    var online = false;
    var firstRun = true;
    final seenRanges = <String?>[];

    final client = MockClient.streaming((request, _) async {
      seenRanges.add(request.headers['Range']);
      if (firstRun) {
        firstRun = false;
        Stream<List<int>> partialDrop() async* {
          yield payload.sublist(0, 5);
          throw const SocketException('Network unreachable');
        }

        return http.StreamedResponse(partialDrop(), 200, contentLength: payload.length);
      }
      if (!online) {
        throw const SocketException('Still offline');
      }
      final rest = payload.sublist(5);
      return http.StreamedResponse(
        Stream.value(rest),
        206,
        contentLength: rest.length,
        headers: {'content-range': 'bytes 5-${payload.length - 1}/${payload.length}'},
      );
    });

    final updates = AppUpdates(
      android: true,
      client: client,
      cacheDirectory: () async => folder,
      retryDelay: (_) async {},
    )..installedVersion = '1.9.9';
    addTearDown(updates.dispose);

    final release = AppRelease.parse(releaseJson(data: payload));
    await expectLater(updates.download(release, (_) {}), throwsA(isA<SocketException>()));
    final partFile = File('${folder.path}/app-updates/riflay-1.10.0.apk.part');
    expect(partFile.existsSync(), isTrue);
    expect(partFile.lengthSync(), 5);

    // User reconnects and retries: resumes straight from byte 5.
    online = true;
    final progress = <double>[];
    final path = await updates.download(release, progress.add);
    expect(File(path).readAsBytesSync(), payload);
    expect(seenRanges.last, 'bytes=5-');
    expect(progress.first, closeTo(5 / 12, 0.001));
    expect(progress.last, 1.0);
  });

  test('rebuilt release with a different SHA-256 discards stale partial and starts fresh', () async {
    final oldPayload = [1, 2, 3, 4, 5, 6];
    final newPayload = [9, 8, 7, 6, 5, 4];
    final folder = Directory.systemTemp.createTempSync('riflay-resume-stale-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final updatesDir = Directory('${folder.path}/app-updates')..createSync(recursive: true);
    File('${updatesDir.path}/riflay-1.10.0.apk.part').writeAsBytesSync(oldPayload.sublist(0, 3));
    File('${updatesDir.path}/riflay-1.10.0.apk.part.sha').writeAsStringSync(sha256.convert(oldPayload).toString());

    String? receivedRange;
    final updates = AppUpdates(
      android: true,
      cacheDirectory: () async => folder,
      retryDelay: (_) async {},
      client: MockClient((request) async {
        receivedRange = request.headers['Range'];
        return http.Response.bytes(newPayload, 200);
      }),
    )..installedVersion = '1.9.9';
    addTearDown(updates.dispose);

    final release = AppRelease.parse(releaseJson(data: newPayload));
    final path = await updates.download(release, (_) {});
    expect(receivedRange, isNull);
    expect(File(path).readAsBytesSync(), newPayload);
  });
}
