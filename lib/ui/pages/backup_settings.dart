import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../platform/host.dart';
import '../../services/auto_sync.dart';
import '../../services/backup.dart';
import '../../services/language.dart';
import 'sound_settings.dart' show SettingTile, SettingsCard, settingsMuted;
import '../widgets/menus.dart' show OptionPicker;
import '../widgets/app_dialog.dart';
import '../widgets/how_to_steps.dart';
import '../widgets/app_icon.dart';

/// Settings › Library & downloads › Backup & restore: settings, playlists and history in one file.
class BackupSettings extends StatefulWidget {
  const BackupSettings({super.key});

  @override
  State<BackupSettings> createState() => _BackupSettingsState();
}

class _BackupSettingsState extends State<BackupSettings> {
  bool _busy = false;

  /// What is being done while [_busy], shown under the two rows: a backup takes a moment on a big library.
  String? _working;

  void _say(String m) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(m)));

  Future<void> _save() async {
    setState(() {
      _busy = true;
      _working = tr.savingBackup;
    });
    try {
      final text = await Backup.create();
      final saved = await FilePicker.saveFile(
        dialogTitle: tr.saveABackup,
        fileName: Backup.fileName(),
        bytes: utf8.encode(text),
        mimeType: 'application/json',
        type: FileType.custom,
        allowedExtensions: const ['json'],
      );
      if (saved != null && mounted) _say(tr.backupSaved);
    } catch (e) {
      debugPrint('Backup: $e');
      if (mounted) _say(tr.couldntSaveBackup);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _working = null;
        });
      }
    }
  }

  Future<void> _restore() async {
    final BackupSummary backup;
    try {
      final file = (await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['json'],
        dialogTitle: tr.chooseBackup,
      )).firstOrNull;
      if (file == null) return;
      backup = Backup.read(utf8.decode(await file.readAsBytes(), allowMalformed: true));
    } on FormatException catch (e) {
      final newer = e.message == 'Made by a newer Riflay';
      if (mounted) _say(newer ? tr.backupNeedsNewer : tr.notABackup);
      return;
    } catch (e) {
      debugPrint('Backup: $e');
      if (mounted) _say(tr.couldntReadFile);
      return;
    }
    if (!mounted) return;
    final ok = await confirmDialog(
      context,
      title: tr.restoreBackupQuestion,
      body: tr.restoreBackupBody(backup.playlists, backup.plays, backup.lyrics, _made(backup.created)),
      confirmLabel: tr.restore,
    );
    if (ok != true || !mounted) return;
    setState(() {
      _busy = true;
      _working = tr.restoringBackup;
    });
    try {
      await Backup.restore(backup);
    } catch (e) {
      debugPrint('Restore: $e');
      if (mounted) {
        setState(() {
          _busy = false;
          _working = null;
        });
        _say(tr.couldntRestoreBackup);
      }
      return;
    }
    if (!mounted) return;
    // Every part of the app read its settings at start; a fresh start reads the restored ones (and nothing still
    // running writes the old ones back over them).
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AppDialog(
        title: tr.backupRestored,
        width: DialogWidth.compact,
        content: Text(Host.isIOS ? tr.backupRestoredIos : tr.backupRestoredDesktop),
        actions: [FilledButton(onPressed: Host.isIOS ? null : () => exit(0), child: Text(tr.closeRiflay))],
      ),
    );
  }

  static String _made(DateTime? at) {
    if (at == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${tr.madeOn('${at.year}-${two(at.month)}-${two(at.day)}')} ';
  }

  @override
  Widget build(BuildContext context) {
    final muted = settingsMuted(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SettingsCard(
          children: [
            SettingTile(
              icon: Icons.save_alt_rounded,
              title: Text(tr.saveABackup),
              subtitle: Text(tr.saveABackupSubtitle, style: muted),
              control: FilledButton.tonal(onPressed: _busy ? null : _save, child: Text(tr.save)),
            ),
            SettingTile(
              icon: Icons.settings_backup_restore_rounded,
              title: Text(tr.restoreABackup),
              subtitle: Text(tr.restoreABackupSubtitle, style: muted),
              control: TextButton(onPressed: _busy ? null : _restore, child: Text(tr.restore)),
            ),
            if (_working case final working?)
              ListTile(
                leading: const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                title: Text(working),
              ),
            HowToSteps(steps: [tr.howBackup1, tr.howBackup2, tr.howBackup3]),
          ],
        ),
        const SizedBox(height: 16),
        const _AutoSyncCard(),
      ],
    );
  }
}

class _AutoSyncCard extends StatefulWidget {
  const _AutoSyncCard();

  @override
  State<_AutoSyncCard> createState() => _AutoSyncCardState();
}

class _AutoSyncCardState extends State<_AutoSyncCard> {
  final _sync = AutoSync.instance;
  final _urlCtrl = TextEditingController();
  final _userCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _sync.load().then((_) {
      if (!mounted || _initialized) return;
      _initialized = true;
      _urlCtrl.text = _sync.config.webdavUrl;
      _userCtrl.text = _sync.config.webdavUser;
      _passCtrl.text = _sync.config.webdavPass;
      setState(() {});
    });
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    super.dispose();
  }

  void _say(String m) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(m)));

  Future<void> _pickFolder() async {
    final dir = await FilePicker.getDirectoryPath(dialogTitle: tr.autoSyncFolder);
    if (dir == null) return;
    await _sync.saveConfig(_sync.config.copyWith(backend: SyncBackend.folder, folderPath: dir));
  }

  Future<void> _saveWebdav() async {
    await _sync.saveConfig(
      _sync.config.copyWith(
        backend: SyncBackend.webdav,
        webdavUrl: _urlCtrl.text.trim(),
        webdavUser: _userCtrl.text.trim(),
        webdavPass: _passCtrl.text,
      ),
    );
  }

  Future<void> _runSync() async {
    if (_sync.config.backend == SyncBackend.webdav) await _saveWebdav();
    try {
      final out = await _sync.syncNow();
      if (!mounted) return;
      _say(out == SyncOutcome.pulled ? tr.autoSyncPulled : tr.autoSyncPushed);
    } catch (e) {
      if (mounted) _say('$e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = settingsMuted(context);
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: _sync,
      builder: (context, _) {
        final cfg = _sync.config;
        return SettingsCard(
          children: [
            SettingTile(
              icon: Icons.sync_rounded,
              title: Text(tr.autoSyncTitle),
              subtitle: Text(tr.autoSyncSubtitle, style: muted),
              control: OptionPicker<SyncBackend>(
                maxWidth: 180,
                value: cfg.backend,
                onChanged: (v) => _sync.saveConfig(cfg.copyWith(backend: v)),
                options: [
                  (SyncBackend.off, tr.off),
                  (SyncBackend.folder, tr.autoSyncFolder),
                  (SyncBackend.webdav, 'WebDAV'),
                ],
              ),
            ),
            if (cfg.backend == SyncBackend.folder)
              SettingTile(
                icon: Icons.folder_outlined,
                title: Text(tr.autoSyncFolder),
                subtitle: Text(cfg.folderPath.isEmpty ? tr.autoSyncPickFolderHint : cfg.folderPath, style: muted),
                control: FilledButton.tonal(onPressed: _sync.busy ? null : _pickFolder, child: Text(tr.choose)),
              ),
            if (cfg.backend == SyncBackend.webdav)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _urlCtrl,
                      decoration: InputDecoration(
                        labelText: tr.autoSyncWebdavUrl,
                        hintText: 'https://cloud.example.com/remote.php/dav/files/user/Riflay',
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => _saveWebdav(),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _userCtrl,
                            decoration: InputDecoration(
                              labelText: tr.subsonicUsername,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => _saveWebdav(),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: TextField(
                            controller: _passCtrl,
                            obscureText: true,
                            decoration: InputDecoration(
                              labelText: tr.subsonicPassword,
                              border: const OutlineInputBorder(),
                            ),
                            onChanged: (_) => _saveWebdav(),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            if (cfg.backend != SyncBackend.off) ...[
              SwitchListTile(
                secondary: const AppIcon(Icons.bolt_rounded),
                title: Text(tr.autoSyncOnLaunch),
                value: cfg.autoOnLaunch,
                onChanged: (v) => _sync.saveConfig(cfg.copyWith(autoOnLaunch: v)),
              ),
              SettingTile(
                icon: Icons.cloud_sync_outlined,
                title: Text(tr.autoSyncNow),
                subtitle: Text(
                  cfg.lastSyncAt == null
                      ? tr.autoSyncNever
                      : tr.autoSyncLast('${cfg.lastSyncAt!.toLocal()}'.split('.').first),
                  style: muted,
                ),
                control: FilledButton.tonal(
                  onPressed: _sync.busy || !cfg.configured ? null : _runSync,
                  child: _sync.busy
                      ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Text(tr.autoSyncNow),
                ),
              ),
              if (_sync.lastError != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                  child: Text(_sync.lastError!, style: muted?.copyWith(color: cs.error)),
                ),
            ],
          ],
        );
      },
    );
  }
}
