import 'dart:io';

import 'package:flutter/material.dart';

import '../../platform/features.dart';
import '../../platform/host.dart';
import '../../services/clean_up.dart';
import '../../services/language.dart';
import '../../services/app_cache.dart';
import '../../services/merged_download.dart';
import '../../services/sources/music_sources.dart';
import '../player_scope.dart';
import '../widgets/app_dialog.dart';
import '../widgets/controls.dart' show formatBytes;
import 'sound_settings.dart' show SettingsCard, settingsMuted;
import '../widgets/app_icon.dart';
import '../../services/cache_policy.dart';
import '../widgets/menus.dart' show OptionPicker;
import '../../services/youtube_audio_source.dart';
import '../widgets/kept_songs_sheet.dart';

class StorageSettings extends StatefulWidget {
  const StorageSettings({super.key});
  @override
  State<StorageSettings> createState() => _StorageSettingsState();
}

class _StorageSettingsState extends State<StorageSettings> {
  @override
  void initState() {
    super.initState();
    YoutubeAudioSource.kept.warm().then((_) => mounted ? setState(() {}) : null).ignore();
    MusicSources.instance.load();
    CachePolicy.instance.refreshFree(force: true).ignore();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([MusicSources.instance, CachePolicy.instance]),
    builder: (context, _) => Column(
      children: [
        SettingsCard(
          children: [
            ListTile(
              key: const ValueKey('cache-cellular-songs'),
              leading: const AppIcon(Icons.signal_cellular_alt_rounded),
              title: Text(tr.cacheCellularSongs),
              subtitle: Text(tr.cacheCellularSongsHint, style: settingsMuted(context)),
              trailing: OptionPicker<int>(
                value: CachePolicy.instance.cellularSongs,
                options: [(1, tr.cacheThisSongOnly), (2, tr.cacheThisAndNext)],
                onChanged: CachePolicy.instance.setCellularSongs,
              ),
            ),
            if (Host.isAndroid)
              ListTile(
                key: const ValueKey('cache-min-free'),
                leading: const AppIcon(Icons.sd_storage_outlined),
                title: Text(tr.cacheMinFree),
                subtitle: Text(
                  CachePolicy.instance.freeBytes == null
                      ? tr.cacheMinFreeHint
                      : '${tr.cacheMinFreeHint}\n${tr.cacheFreeNow(formatBytes(CachePolicy.instance.freeBytes!))}',
                  style: settingsMuted(context),
                ),
                trailing: OptionPicker<int>(
                  value: CachePolicy.instance.minFreeMb,
                  options: [for (final mb in const [500, 1024, 2048, 4096]) (mb, formatBytes(mb << 20))],
                  onChanged: CachePolicy.instance.setMinFreeMb,
                ),
              ),
            ListTile(
              key: const ValueKey('cache-keep-days'),
              leading: const AppIcon(Icons.timer_outlined),
              title: Text(tr.cacheExpiry),
              subtitle: Text(tr.cacheExpiryHint, style: settingsMuted(context)),
              trailing: OptionPicker<int>(
                value: CachePolicy.instance.keepDays,
                options: [
                  (0, tr.cacheNoLimit),
                  for (final d in const [1, 3, 7, 30]) (d, tr.cacheDays(d)),
                ],
                onChanged: CachePolicy.instance.setKeepDays,
              ),
            ),
            ListTile(
              key: const ValueKey('kept-songs'),
              leading: const AppIcon(Icons.library_music_outlined),
              title: Text(tr.keptSongs),
              subtitle: Text(
                tr.keptSongsLine(YoutubeAudioSource.kept.entries.length, formatBytes(YoutubeAudioSource.kept.bytes)),
                style: settingsMuted(context),
              ),
              trailing: const AppIcon(Icons.chevron_right_rounded),
              onTap: () async {
                await showKeptSongs(context);
                if (mounted) setState(() {});
              },
            ),
            for (final (label, mb, save) in [
              (tr.musicCacheLimit, MusicSources.instance.smartMergeCacheMb, MusicSources.instance.setSmartMergeCacheMb),
              (tr.videoCacheLimit, MusicSources.instance.videoMb, MusicSources.instance.setVideoMb),
              (tr.imageCacheLimit, MusicSources.instance.imageMb, MusicSources.instance.setImageMb),
            ])
              _CacheSlider(
                key: ValueKey((label, mb)),
                label: label,
                mb: mb,
                save: save,
                hint: label == tr.musicCacheLimit ? tr.musicCacheWifiOnly : null,
              ),
          ],
        ),
        if (Features.smartMerge)
          FutureBuilder<int>(
            future: MergedDownload.keptSize(),
            builder: (context, snap) => ListTile(
              title: Text(tr.smartMergeCache),
              subtitle: Text(tr.smartMergeCacheSubtitle(formatBytes(snap.data ?? 0))),
              trailing: TextButton(
                onPressed: (snap.data ?? 0) == 0
                    ? null
                    : () async {
                        await MergedDownload.clearKept();
                        if (mounted) setState(() {});
                      },
                child: Text(tr.smartMergeCacheClear),
              ),
            ),
          ),
        const _ClearCacheTile(),
        const _CleanUpTile(),
      ],
    ),
  );
}

class _CacheSlider extends StatefulWidget {
  const _CacheSlider({super.key, required this.label, required this.mb, required this.save, this.hint});
  final String label;
  final String? hint;
  final int mb;
  final Future<void> Function(int) save;
  @override
  State<_CacheSlider> createState() => _CacheSliderState();
}

class _CacheSliderState extends State<_CacheSlider> {
  late double value = widget.mb.clamp(0, 5120).toDouble();
  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(widget.label),
    trailing: Text('${value.round()} MB'),
    subtitle: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.hint case final hint?) Text(hint, style: settingsMuted(context)),
        Slider(
          value: value,
          max: 5120,
          divisions: 160,
          label: '${value.round()} MB',
          onChanged: (v) => setState(() => value = v),
          onChangeEnd: (v) => widget.save(v.round()),
        ),
      ],
    ),
  );
}

/// Clear cache, with what it would free; asks first ([AppCache]).
class _ClearCacheTile extends StatefulWidget {
  const _ClearCacheTile();

  @override
  State<_ClearCacheTile> createState() => _ClearCacheTileState();
}

class _ClearCacheTileState extends State<_ClearCacheTile> {
  late Future<int> _size = AppCache.size();
  bool _clearing = false;

  Future<void> _clear(int bytes) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AppDialog(
        title: Text(tr.clearCacheConfirm(formatBytes(bytes))),
        content: Text(tr.clearCacheConfirmBody),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: Text(tr.cancel)),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(tr.clearCacheAction)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _clearing = true);
    final freed = await AppCache.clear();
    if (!mounted) return;
    setState(() {
      _clearing = false;
      _size = AppCache.size();
    });
    messenger?.showSnackBar(SnackBar(content: Text(tr.clearCacheDone(formatBytes(freed)))));
  }

  @override
  Widget build(BuildContext context) {
    final muted = settingsMuted(context);
    return FutureBuilder(
      future: _size,
      builder: (context, snap) {
        final bytes = snap.data;
        return ListTile(
          leading: const AppIcon(Icons.cleaning_services_outlined),
          title: Text(tr.clearCache),
          subtitle: Text(
            bytes == null || _clearing ? tr.clearCacheCounting : tr.clearCacheSubtitle(formatBytes(bytes)),
            style: muted,
          ),
          trailing: _clearing
              ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : null,
          enabled: bytes != null && bytes > 0 && !_clearing,
          onTap: bytes == null ? null : () => _clear(bytes),
        );
      },
    );
  }
}

/// Clean up data: Riflay as just installed, signed in or not ([CleanUp]). Closes the app afterwards.
class _CleanUpTile extends StatefulWidget {
  const _CleanUpTile();

  @override
  State<_CleanUpTile> createState() => _CleanUpTileState();
}

class _CleanUpTileState extends State<_CleanUpTile> {
  bool _busy = false;

  Future<void> _cleanUp() async {
    final controller = PlayerScope.read(context);
    final signOut = await showDialog<bool>(context: context, builder: (_) => const CleanUpDialog());
    if (signOut == null || !mounted) return;
    setState(() => _busy = true);
    try {
      await CleanUp.run(controller, keepSignIns: !signOut);
    } catch (e) {
      debugPrint('Clean up: $e');
      if (mounted) {
        setState(() => _busy = false);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(tr.couldntCleanUp)));
      }
      return;
    }
    if (!mounted) return;
    // As after a restore: every part read its settings at start, and nothing still running may write them back.
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AppDialog(
        title: tr.cleanUpDone,
        width: DialogWidth.compact,
        content: Text(Host.isIOS ? tr.backupRestoredIos : tr.backupRestoredDesktop),
        actions: [FilledButton(onPressed: Host.isIOS ? null : () => exit(0), child: Text(tr.closeRiflay))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const AppIcon(Icons.restart_alt_rounded),
    title: Text(tr.cleanUpData),
    subtitle: Text(tr.cleanUpDataSubtitle, style: settingsMuted(context)),
    trailing: _busy ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)) : null,
    enabled: !_busy,
    onTap: _cleanUp,
  );
}

/// Asks before [CleanUp]: what goes, whether to sign out too, and a word to type before Clean up can be pressed.
/// Pops with whether to sign out, or null when cancelled.
@visibleForTesting
class CleanUpDialog extends StatefulWidget {
  const CleanUpDialog({super.key});

  @override
  State<CleanUpDialog> createState() => _CleanUpDialogState();
}

class _CleanUpDialogState extends State<CleanUpDialog> {
  final _typed = TextEditingController();
  bool _signOut = false;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  bool get _confirmed => _typed.text.trim().toLowerCase() == tr.cleanUpConfirmWord.toLowerCase();

  @override
  Widget build(BuildContext context) => AppDialog(
    title: tr.cleanUpDataQuestion,
    width: DialogWidth.compact,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr.cleanUpDataBody),
        const SizedBox(height: DialogGap.label),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _signOut,
          onChanged: (v) => setState(() => _signOut = v ?? false),
          title: Text(tr.cleanUpSignOut),
          subtitle: Text(tr.cleanUpSignOutSubtitle, style: settingsMuted(context)),
        ),
        const SizedBox(height: DialogGap.label),
        TextField(
          controller: _typed,
          autocorrect: false,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: tr.cleanUpTypeToConfirm(tr.cleanUpConfirmWord),
            border: const OutlineInputBorder(),
          ),
        ),
      ],
    ),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(tr.cancel)),
      DestructiveButton(
        filled: true,
        onPressed: _confirmed ? () => Navigator.pop(context, _signOut) : null,
        child: Text(tr.cleanUpAction),
      ),
    ],
  );
}
