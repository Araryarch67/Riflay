import 'dart:async';

import 'package:flutter/material.dart';
import 'package:window_manager/window_manager.dart';

import '../../platform/host.dart';
import '../../services/language.dart';
import '../../services/lyrics.dart';
import '../../services/player_controller.dart';
import '../../services/ui_beat.dart';
import '../widgets/app_icon.dart';

/// Opens a compact, translucent, always-on-top Floating Mini-Lyrics bar on desktop (Windows, Linux, macOS).
Future<void> openFloatingLyrics(BuildContext context) {
  final c = PlayerScope.read(context);
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PlayerScope(controller: c, child: const FloatingLyricsPage()),
    ),
  );
}

/// Desktop Floating Mini-Lyrics: shrinks the window into a compact always-on-top bar showing live synced lyrics
/// while you work or game, then restores the previous window size and always-on-top state on exit.
class FloatingLyricsPage extends StatefulWidget {
  const FloatingLyricsPage({super.key});

  @override
  State<FloatingLyricsPage> createState() => _FloatingLyricsPageState();
}

class _FloatingLyricsPageState extends State<FloatingLyricsPage> {
  static bool get _isDesktop => !Host.isWeb && (Host.isWindows || Host.isLinux || Host.isMacOS);

  Size? _prevSize;
  bool _alwaysOnTop = true;
  Lyrics? _lyrics;
  String? _lyricsTrackId;
  UiBeatListener? _beat;

  @override
  void initState() {
    super.initState();
    _enterOverlay();
    _beat = UiBeat.listen(const Duration(milliseconds: 250), (_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _enterOverlay() async {
    if (!_isDesktop) return;
    try {
      _prevSize = await windowManager.getSize();
      await windowManager.setAlwaysOnTop(true);
      await windowManager.setSize(const Size(640, 148));
    } catch (e) {
      debugPrint('FloatingLyricsPage._enterOverlay: $e');
    }
  }

  Future<void> _restoreWindow() async {
    if (!_isDesktop) return;
    try {
      await windowManager.setAlwaysOnTop(false);
      if (_prevSize case final size?) {
        await windowManager.setSize(size);
      }
    } catch (e) {
      debugPrint('FloatingLyricsPage._restoreWindow: $e');
    }
  }

  @override
  void dispose() {
    _beat?.cancel();
    unawaited(_restoreWindow());
    super.dispose();
  }

  Future<void> _ensureLyrics(PlayerController c) async {
    final track = c.currentTrack;
    if (track == null || track.id == _lyricsTrackId) return;
    _lyricsTrackId = track.id;
    _lyrics = null;
    try {
      final fetched = await LyricsService.forTrack(track);
      if (mounted && _lyricsTrackId == track.id) {
        setState(() => _lyrics = fetched);
      }
    } catch (_) {}
  }

  String _activeLine(PlayerController c) {
    final res = _lyrics;
    if (res == null || !res.synced) {
      final t = c.currentTrack;
      return t == null ? tr.nothingPlaying : '${t.title} — ${t.artist}';
    }
    final pos = c.position;
    final lines = res.lines;
    var active = lines.first.text;
    for (final line in lines) {
      if (line.time <= pos) {
        if (line.text.trim().isNotEmpty) active = line.text;
      } else {
        break;
      }
    }
    return active;
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    unawaited(_ensureLyrics(c));

    return Scaffold(
      backgroundColor: Colors.black.withValues(alpha: 0.88),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanStart: (_) {
          if (_isDesktop) unawaited(windowManager.startDragging());
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      c.currentTrack?.title ?? tr.floatingLyricsTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white60, fontSize: 12, fontWeight: FontWeight.w600),
                    ),
                  ),
                  IconButton(
                    icon: AppIcon(c.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, color: Colors.white),
                    iconSize: 20,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => unawaited(c.togglePlay()),
                  ),
                  IconButton(
                    icon: const AppIcon(Icons.skip_next_rounded, color: Colors.white),
                    iconSize: 20,
                    visualDensity: VisualDensity.compact,
                    onPressed: c.hasNext ? () => unawaited(c.next()) : null,
                  ),
                  if (_isDesktop)
                    IconButton(
                      icon: AppIcon(
                        _alwaysOnTop ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                        color: _alwaysOnTop ? Colors.amberAccent : Colors.white54,
                      ),
                      tooltip: tr.floatingLyricsPin,
                      iconSize: 18,
                      visualDensity: VisualDensity.compact,
                      onPressed: () async {
                        setState(() => _alwaysOnTop = !_alwaysOnTop);
                        await windowManager.setAlwaysOnTop(_alwaysOnTop);
                      },
                    ),
                  IconButton(
                    icon: const AppIcon(Icons.close_rounded, color: Colors.white70),
                    tooltip: tr.close,
                    iconSize: 20,
                    visualDensity: VisualDensity.compact,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Center(
                  child: Text(
                    _activeLine(c),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      height: 1.25,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
