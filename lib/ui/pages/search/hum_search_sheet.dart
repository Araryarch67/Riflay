import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../services/hum_search.dart';
import '../../../services/ui_beat.dart';
import '../../theme.dart';
import '../../../services/language.dart' show tr;
import '../../widgets/app_icon.dart';
import '../../widgets/smooth_scroll.dart';

/// Opens the Humming & Sing-to-Search modal and returns the chosen search query (if any).
Future<String?> showHumSearchSheet(BuildContext context) {
  return showModalBottomSheet<String>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Theme.of(context).colorScheme.surfaceContainerHigh,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(28))),
    builder: (_) => const _HumSearchSheet(),
  );
}

enum _HumMode { singLyrics, humAudio, sayTitle }

class _HumSearchSheet extends StatefulWidget {
  const _HumSearchSheet();

  @override
  State<_HumSearchSheet> createState() => _HumSearchSheetState();
}

class _HumSearchSheetState extends State<_HumSearchSheet> {
  _HumMode _mode = _HumMode.singLyrics;
  final _lyricCtrl = TextEditingController();
  final _wave = ValueNotifier<double>(0);
  UiBeatListener? _beat;

  bool _listening = false;
  bool _searching = false;
  String? _status;
  List<HumMatch> _matches = const [];

  @override
  void dispose() {
    _beat?.cancel();
    _wave.dispose();
    _lyricCtrl.dispose();
    unawaited(HumSearch.stop());
    super.dispose();
  }

  void _setListening(bool on) {
    setState(() => _listening = on);
    if (on) {
      _beat ??= UiBeat.listen(UiBeat.period, (dt) {
        _wave.value += dt.inMicroseconds / 1e6;
      });
    } else {
      _beat?.cancel();
      _beat = null;
    }
  }

  Future<bool> _ensureMic(bool id) async {
    if (!HumSearch.nativeMicSupported) {
      setState(() {
        _status = id
            ? 'Rekam mikrofon belum tersedia di platform ini. Ketik sepenggal lirik di bawah!'
            : 'Mic recording is not available on this platform yet. Type a lyric snippet below!';
      });
      return false;
    }
    if (await HumSearch.hasMicPermission()) return true;
    await HumSearch.requestMicPermission();
    setState(() {
      _status = id
          ? 'Izinkan akses mikrofon, lalu tekan tombol mic lagi.'
          : 'Allow microphone permission, then tap again.';
    });
    return false;
  }

  Future<void> _startSingLyrics(bool id) async {
    if (!await _ensureMic(id)) return;
    _setListening(true);
    setState(() {
      _status = id ? 'Nyanyikan atau ucapkan sepenggal lirik...' : 'Sing or speak a lyric snippet...';
      _matches = const [];
    });
    try {
      final locale = id ? 'id-ID' : 'en-US';
      final spoken = await HumSearch.listenLyrics(locale: locale);
      _setListening(false);
      if (!mounted) return;
      if (spoken == null || spoken.trim().isEmpty) {
        setState(() => _status = id ? 'Suara tidak terdengar jelas, coba lagi.' : 'Could not hear clearly, try again.');
        return;
      }
      _lyricCtrl.text = spoken;
      await _searchSnippet(spoken, id);
    } catch (e) {
      _setListening(false);
      if (mounted) {
        setState(() => _status = id ? 'Gagal mendengarkan ($e). Coba ketik liriknya.' : 'Listening failed ($e).');
      }
    }
  }

  /// A song or artist said out loud, searched for as if typed ("play" / "putar" in front left out).
  Future<void> _startSayTitle(bool id) async {
    if (!await _ensureMic(id)) return;
    _setListening(true);
    setState(() {
      _status = tr.voiceSearchListening;
      _matches = const [];
    });
    try {
      final spoken = await HumSearch.listenLyrics(locale: id ? 'id-ID' : 'en-US');
      _setListening(false);
      if (!mounted) return;
      final query = voiceQuery(spoken ?? '');
      if (query.isEmpty) {
        setState(() => _status = tr.voiceSearchNotHeard);
        return;
      }
      Navigator.of(context).pop(query);
    } catch (e) {
      _setListening(false);
      if (mounted) setState(() => _status = tr.voiceSearchNotHeard);
    }
  }

  Future<void> _searchSnippet(String text, bool id) async {
    final q = text.trim();
    if (q.length < 3) return;
    setState(() {
      _searching = true;
      _status = id ? 'Mencocokkan lirik...' : 'Matching lyrics...';
    });
    try {
      final found = await HumSearch.searchByLyrics(q);
      if (!mounted) return;
      setState(() {
        _searching = false;
        _matches = found;
        _status = found.isEmpty
            ? (id
                  ? 'Tidak ketemu di database lirik. Coba cari langsung di Search!'
                  : 'No lyric match found. Try searching directly!')
            : null;
      });
    } catch (_) {
      if (mounted) {
        setState(() {
          _searching = false;
          _status = id ? 'Gagal mencari lirik.' : 'Lyric lookup failed.';
        });
      }
    }
  }

  Future<void> _startHumAudio(bool id) async {
    if (!await _ensureMic(id)) return;
    _setListening(true);
    setState(() {
      _status = id ? 'Senandungkan atau dekatkan ke sumber musik (8 detik)...' : 'Hum or hold near the music (8s)...';
      _matches = const [];
    });
    try {
      final wav = await HumSearch.recordClip(seconds: 8);
      _setListening(false);
      if (!mounted || wav == null) return;
      setState(() {
        _searching = true;
        _status = id ? 'Mengenali melodi...' : 'Identifying melody...';
      });
      final match = await HumSearch.recognizeAudio(wav);
      if (!mounted) return;
      setState(() {
        _searching = false;
        if (match != null) {
          _matches = [match];
          _status = null;
        } else {
          _status = id
              ? 'Lagu belum dikenali. Pastikan audio jelas atau isi API key gratis AudD di ikon kunci.'
              : 'Song not recognized. Try clearer audio or set a free AudD API key via the key icon.';
        }
      });
    } catch (e) {
      _setListening(false);
      if (mounted) {
        setState(() {
          _searching = false;
          _status = id ? 'Gagal mengenali audio: $e' : 'Recognition failed: $e';
        });
      }
    }
  }

  Future<void> _configureAuddKey(bool id) async {
    final current = await HumSearch.loadAuddToken();
    if (!mounted) return;
    final ctrl = TextEditingController(text: current);
    final saved = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(id ? 'AudD API Token (Opsional)' : 'AudD API Token (Optional)'),
        content: TextField(
          controller: ctrl,
          decoration: InputDecoration(
            hintText: tr.auddToken,
            helperText: id
                ? 'Kosongkan untuk pakai kuota publik, atau isi token gratis dari audd.io.'
                : 'Leave blank for public trial, or enter your free token from audd.io.',
            helperMaxLines: 2,
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(id ? 'Batal' : 'Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text), child: Text(id ? 'Simpan' : 'Save')),
        ],
      ),
    );
    ctrl.dispose();
    if (saved != null) {
      await HumSearch.saveAuddToken(saved);
      if (mounted) {
        setState(() => _status = id ? 'API token tersimpan.' : 'API token saved.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final id = Localizations.maybeLocaleOf(context)?.languageCode == 'id';
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final busy = _listening || _searching;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 12, 20, MediaQuery.of(context).viewInsets.bottom + 20),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxHeight: 560),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                AppIcon(Icons.graphic_eq_rounded, color: cs.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    id ? 'Senandung & Cari Lirik' : 'Hum & Sing to Search',
                    style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                IconButton(
                  tooltip: 'AudD API Key',
                  onPressed: () => _configureAuddKey(id),
                  icon: const AppIcon(Icons.key_rounded, size: 20),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<_HumMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: _HumMode.singLyrics,
                  icon: const AppIcon(Icons.record_voice_over_rounded, size: 18),
                  label: Text(id ? 'Nyanyikan Lirik' : 'Sing Lyrics'),
                ),
                ButtonSegment(
                  value: _HumMode.humAudio,
                  icon: const AppIcon(Icons.music_note_rounded, size: 18),
                  label: Text(id ? 'Senandung / Lagu' : 'Hum / Identify'),
                ),
                ButtonSegment(
                  value: _HumMode.sayTitle,
                  icon: const AppIcon(Icons.keyboard_voice_rounded, size: 18),
                  label: Text(tr.voiceSearchSay),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: busy
                  ? null
                  : (s) => setState(() {
                      _mode = s.first;
                      _status = null;
                      _matches = const [];
                    }),
            ),
            const SizedBox(height: 18),
            Center(
              child: GestureDetector(
                onTap: busy
                    ? () {
                        unawaited(HumSearch.stop());
                        _setListening(false);
                      }
                    : () => switch (_mode) {
                        _HumMode.singLyrics => _startSingLyrics(id),
                        _HumMode.humAudio => _startHumAudio(id),
                        _HumMode.sayTitle => _startSayTitle(id),
                      },
                child: ValueListenableBuilder<double>(
                  valueListenable: _wave,
                  builder: (context, t, _) {
                    final pulse = _listening ? 1.0 + 0.08 * math.sin(t * 5.0) : 1.0;
                    return Transform.scale(
                      scale: pulse,
                      child: Container(
                        width: 82,
                        height: 82,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _listening ? cs.primary : cs.primaryContainer,
                          boxShadow: _listening
                              ? [BoxShadow(color: cs.primary.withValues(alpha: 0.45), blurRadius: 24, spreadRadius: 4)]
                              : null,
                        ),
                        child: _searching
                            ? Center(
                                child: SizedBox.square(
                                  dimension: 28,
                                  child: CircularProgressIndicator(strokeWidth: 3, color: cs.onPrimaryContainer),
                                ),
                              )
                            : AppIcon(
                                _listening ? Icons.stop_rounded : Icons.mic_rounded,
                                size: 36,
                                color: _listening ? cs.onPrimary : cs.onPrimaryContainer,
                              ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 10),
            if (_status != null)
              Text(
                _status!,
                textAlign: TextAlign.center,
                style: tt.bodySmall?.copyWith(color: AppColors.textSecondary),
              ),
            if (_mode == _HumMode.singLyrics) ...[
              const SizedBox(height: 12),
              TextField(
                controller: _lyricCtrl,
                textInputAction: TextInputAction.search,
                onSubmitted: (v) => _searchSnippet(v, id),
                decoration: InputDecoration(
                  hintText: id
                      ? 'Atau ketik sepenggal lirik yang diingat...'
                      : 'Or type a lyric snippet you remember...',
                  prefixIcon: const AppIcon(Icons.lyrics_outlined, size: 20),
                  suffixIcon: IconButton(
                    icon: const AppIcon(Icons.search_rounded),
                    onPressed: () => _searchSnippet(_lyricCtrl.text, id),
                  ),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
                  isDense: true,
                ),
              ),
            ],
            if (_matches.isNotEmpty) ...[
              const SizedBox(height: 12),
              Flexible(
                child: SmoothWheel(
                  builder: (_, wheel) => ListView.separated(
                    controller: wheel,
                    shrinkWrap: true,
                    itemCount: _matches.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 4),
                    itemBuilder: (context, i) {
                      final m = _matches[i];
                      return ListTile(
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        tileColor: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                        leading: CircleAvatar(
                          backgroundColor: cs.primaryContainer,
                          child: AppIcon(Icons.music_note_rounded, color: cs.onPrimaryContainer, size: 20),
                        ),
                        title: Text(m.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          m.snippet != null ? '${m.artist} · "${m.snippet}"' : m.artist,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: const AppIcon(Icons.arrow_forward_rounded, size: 18),
                        onTap: () => Navigator.of(context).pop(m.query),
                      );
                    },
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// What was said, without a leading "play" / "putar" / "mainkan" / "setel" and its trailing punctuation.
String voiceQuery(String spoken) => spoken
    .trim()
    .replaceFirst(RegExp(r'^(play|putar(kan)?|mainkan|setel|puterin)\s+', caseSensitive: false), '')
    .replaceAll(RegExp(r'[.!?]+$'), '')
    .trim();
