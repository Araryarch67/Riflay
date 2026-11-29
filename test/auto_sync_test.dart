import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:riflay/services/auto_sync.dart';
import 'package:riflay/services/backup.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    AutoSync.instance.resetForTest();
  });

  test('AutoSync builds WebDAV file URI and Basic Auth header', () {
    expect(
      AutoSync.webdavFileUri('https://cloud.example.com/dav/Riflay/').toString(),
      'https://cloud.example.com/dav/Riflay/riflay-sync.json',
    );
    expect(
      AutoSync.webdavFileUri('https://cloud.example.com/dav/custom.json').toString(),
      'https://cloud.example.com/dav/custom.json',
    );
    final headers = AutoSync.webdavHeaders(
      const AutoSyncConfig(backend: SyncBackend.webdav, webdavUrl: 'https://x', webdavUser: 'u', webdavPass: 'p'),
    );
    expect(headers['Authorization'], startsWith('Basic '));
  });

  test('AutoSync pushes and pulls a backup snapshot via local sync folder', () async {
    SharedPreferences.setMockInitialValues({'volume.v1': 0.75});
    final tmp = await Directory.systemTemp.createTemp('riflay_autosync_test_');
    Backup.dirOverride = tmp;
    addTearDown(() async {
      Backup.dirOverride = null;
      if (tmp.existsSync()) await tmp.delete(recursive: true);
    });

    final sync = AutoSync.instance;
    await sync.load();
    await sync.saveConfig(AutoSyncConfig(backend: SyncBackend.folder, folderPath: tmp.path));

    final outcome = await sync.syncNow();
    expect(outcome, SyncOutcome.pushed);
    final file = File(p.join(tmp.path, AutoSync.syncFileName));
    expect(file.existsSync(), isTrue);

    // Modify local preference, then pull to restore synced value.
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('volume.v1', 0.2);
    expect(await sync.pull(), isTrue);
    expect(prefs.getDouble('volume.v1'), closeTo(0.75, 0.001));
  });
}
