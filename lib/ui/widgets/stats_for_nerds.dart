import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' show UriAudioSource;

import '../../l10n/generated/app_localizations.dart';
import '../../models/track.dart';
import '../../services/android_output.dart';
import '../../services/audio_analysis.dart';
import '../../services/audio_engine.dart';
import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../../services/smart_merge.dart';
import '../../services/spotify_audio_source.dart';
import '../../services/youtube_audio_source.dart';
import '../player/player_styles_page.dart';
import '../theme.dart';
import 'controls.dart';
import 'menus.dart';
import 'signal_path.dart';
import 'tempo_pitch.dart';
import 'frosted.dart';
import 'app_icon.dart';

/// The now-playing cover, with a menu on right-click / long-press for Detail
/// stats, Signal path and Tempo & pitch.
class NowPlayingCover extends StatelessWidget {
  const NowPlayingCover({super.key, required this.child});

  final Widget child;

  /// The menu's entries; [handle] runs the one picked. Also in the ⋯ menu of
  /// the now-playing views, so it isn't only behind a right-click.
  static List<PopupMenuItem<String>> menuItems({bool includeTempoPitch = true}) => [
    if (includeTempoPitch)
      PopupMenuItem(
        value: 'tempoPitch',
        child: MenuRow(leading: const AppIcon(Icons.speed_rounded), title: Text(tr.tempoPitch)),
      ),
    PopupMenuItem(
      value: 'stats',
      child: MenuRow(leading: const AppIcon(Icons.query_stats_rounded), title: Text(tr.detailStats)),
    ),
    PopupMenuItem(
      value: 'path',
      child: MenuRow(leading: AppIcon(Icons.graphic_eq_rounded), title: Text(tr.signalPath)),
    ),
  ];

  /// Does what the picked [menuItems] entry says.
  static Future<void> handle(BuildContext context, String? choice) async {
    switch (choice) {
      case 'tempoPitch':
        await showTempoPitch(context);
      case 'stats':
        await showDetailStats(context);
      case 'path':
        await showSignalPath(context);
    }
  }

  static Future<void> _menu(BuildContext context, Offset at) async {
    final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final choice = await showMenu<String>(
      context: context,
      position: RelativeRect.fromRect(at & Size.zero, Offset.zero & overlay.size),
      color: AppColors.menu,
      shape: menuShape,
      items: menuItems(),
    );
    if (!context.mounted) return;
    await handle(context, choice);
  }

  @override
  Widget build(BuildContext context) {
    if (!AudioEngine.supported) return child;
    return GestureDetector(
      onSecondaryTapUp: (d) => _menu(context, d.globalPosition),
      // Holding the player opens Styles; these stats stay in More and on a right click.
      onLongPress: () => openPlayerStyles(context),
      child: child,
    );
  }
}

/// Detail stats, as on YouTube but laid out like Signal path: the song playing, read live once a second, in a
/// sheet of cards (the song, its source, what is done to the sound, where it goes, the connection).
Future<void> showDetailStats(BuildContext context) {
  final c = PlayerScope.read(context);
  return showAppSheet<void>(
    context: context,
    backgroundColor: AppColors.elevated,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => PlayerScope(controller: c, child: const _DetailStatsSheet()),
  );
}

/// One group of the sheet: its title, then label / value rows; the values of [lit] rows (by label) are in the
/// accent colour. Built in the reader's language for the screen, and in English for Copy (bug reports).
class _Section {
  const _Section({required this.title, required this.rows, this.lit = const {}});

  final String title;
  final List<(String, String)> rows;
  final Set<String> lit;
}

class _DetailStatsSheet extends StatefulWidget {
  const _DetailStatsSheet();

  @override
  State<_DetailStatsSheet> createState() => _DetailStatsSheetState();
}

class _DetailStatsSheetState extends State<_DetailStatsSheet> {
  SignalPath? _path;
  NerdStats _extra = const NerdStats();
  AndroidOutput? _android;
  bool _read = false;
  Timer? _timer;
  bool _polling = false;
  Animation<double>? _opening;
  late final _scroll = ScrollController(
    onAttach: (position) => position.isScrollingNotifier.addListener(_scrollChanged),
    onDetach: (position) => position.isScrollingNotifier.removeListener(_scrollChanged),
  );
  Timer? _resume;
  bool _dirty = false;

  bool get _scrolling => _scroll.hasClients && _scroll.position.isScrollingNotifier.value;

  void _refresh() {
    if (!mounted) return;
    if (_scrolling) {
      _dirty = true;
    } else {
      _dirty = false;
      setState(() {});
    }
  }

  void _scrollChanged() {
    _resume?.cancel();
    if (_scrolling) return;
    _resume = Timer(const Duration(milliseconds: 180), () {
      if (!mounted || _scrolling) return;
      if (_dirty) _refresh();
      unawaited(_poll());
    });
  }

  /// The song's file measured (spectrum, dynamic range, loudness): once per song shown here.
  AudioReport? _report;
  String? _reportFor;
  bool _measuring = false;

  void _measure(Track track, {String? mergedPath}) {
    final effectivePath = mergedPath ?? AudioAnalysis.fileOf(track);
    final reportKey = '${track.id}|${effectivePath ?? ''}';
    if (_reportFor == reportKey) return;
    _reportFor = reportKey;
    _report = null;
    _measuring = false;
    if ((effectivePath == null && track.videoId == null) || !AudioAnalysis.supported) return;
    _measuring = true;
    // When Smart Merge plays a local lossless file for a YouTube Music song, measure that
    // actual local file instead of the lossy YouTube stream so the spectrogram reflects the real audio.
    final target = effectivePath != null && AudioAnalysis.fileOf(track) == null
        ? track.copyWith(uri: Uri.file(effectivePath))
        : track;
    // A stream is fetched once more to be measured, where prefetching is allowed (not on mobile data).
    AudioAnalysis.of(target, spectrogram: true, streams: true)
        .then((r) {
          if (mounted && _reportFor == reportKey) {
            _report = r;
            _refresh();
          }
        }, onError: (Object e) => debugPrint('Measuring ${track.title}: $e'))
        .whenComplete(() {
          if (mounted && _reportFor == reportKey) {
            _measuring = false;
            _refresh();
          }
        });
  }

  /// The quality tier in words, as the quality badge names it: "Hi-Res Lossless", "Lossless", "Lossy", "DSD".
  static String _quality(SignalPath p) {
    final (tier, _) = qualityTier(p);
    return switch (tier) {
      'Hi-Res' => 'Hi-Res Lossless',
      // TrueHD under the Atmos: it is lossless too.
      'Dolby Atmos' when p.lossless => 'Dolby Atmos · Lossless',
      final tier => tier,
    };
  }

  static final _english = lookupAppLocalizations(const Locale('en'));

  /// The line under the title: "FLAC · 24-bit · 48 kHz".
  static String _summary(SignalPath p, AppLocalizations t) => [
    p.codec.toUpperCase(),
    if (p.isAtmos) 'Dolby Atmos',
    if (p.sourceBits case final bits?) t.dsBits(bits),
    SignalPath.formatRate(p.inRate),
    if (p.bitPerfect) t.dsBitPerfect,
  ].join(' · ');

  static String _khz(double hz) {
    final k = (hz / 1000).toStringAsFixed(1);
    return '${k.endsWith('.0') ? k.substring(0, k.length - 2) : k} kHz';
  }

  /// What the spectrum says, in words: for a lossless file, whether it was made from a lossy one.
  static String _spectrum(AudioReport r, bool lossless, AppLocalizations t) => switch (r.verdict) {
    SourceVerdict.lossyCut when lossless => t.dsCutLossless(_khz(r.cutoffHz!)),
    SourceVerdict.lossyCut => t.dsCutLossy(_khz(r.cutoffHz!)),
    SourceVerdict.upsampled => t.dsUpsampled,
    SourceVerdict.fullBand => t.dsFullBand(_khz(r.cutoffHz ?? r.rate / 2)),
  };

  static String _dr(int dr, AppLocalizations t) =>
      'DR$dr (${dr >= 12
          ? t.dsDrDynamic
          : dr >= 8
          ? t.dsDrModerate
          : t.dsDrHeavy})';

  @override
  void initState() {
    super.initState();
    // Let the popup finish opening before starting file analysis and native reads.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final opening = ModalRoute.of(context)?.animation;
      if (opening == null || opening.status == AnimationStatus.completed) {
        _startPolling();
      } else {
        _opening = opening..addStatusListener(_opened);
      }
    });
  }

  void _opened(AnimationStatus status) {
    if (status != AnimationStatus.completed) return;
    _opening?.removeStatusListener(_opened);
    _opening = null;
    _startPolling();
  }

  void _startPolling() {
    if (!mounted || _timer != null) return;
    unawaited(_poll());
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => unawaited(_poll()));
  }

  Future<void> _poll() async {
    if (!mounted || _polling || _scrolling) return;
    _polling = true;
    final c = PlayerScope.read(context);
    final trackId = c.currentTrack?.id;
    try {
      final source = c.player.sequenceState.currentSource;
      final mergedPath = source is UriAudioSource && source.uri.isScheme('file') ? source.uri.toFilePath() : null;
      if (c.currentTrack case final t?) _measure(t, mergedPath: mergedPath);
      final audio = c.audio;
      final path = await audio.signalPath();
      if (!mounted || c.currentTrack?.id != trackId) return;
      final extra = await audio.nerdStats();
      final android = await AndroidOutput.read();
      if (mounted && !_scrolling && c.currentTrack?.id == trackId) {
        setState(() {
          _path = path;
          _extra = extra;
          _android = android;
          _read = true;
        });
      }
    } catch (e) {
      debugPrint('Reading detail stats: $e');
    } finally {
      _polling = false;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _resume?.cancel();
    _scroll.dispose();
    _opening?.removeStatusListener(_opened);
    super.dispose();
  }

  static String _bytes(int n) => n < 1 << 20 ? '${(n / 1024).round()} KB' : '${(n / (1 << 20)).toStringAsFixed(1)} MB';

  static String _channels(int n, AppLocalizations t) => switch (n) {
    1 => t.dsMono,
    2 => t.dsStereo,
    final n => t.dsChannelCount(n),
  };

  static String _db(double gain) => '${(20 * math.log(gain) / math.ln10).toStringAsFixed(1)} dB';

  static String _signed(double v, [int digits = 1]) => '${v >= 0 ? '+' : ''}${v.toStringAsFixed(digits)}';

  /// "2:41.2": where in the song, to a tenth of a second.
  static String _time(Duration d) {
    final tenths = d.inMilliseconds ~/ 100;
    final s = tenths ~/ 10;
    return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}.${tenths % 10}';
  }

  static String _correlation(double c, AppLocalizations t) =>
      '${_signed(c, 2)} (${c >= 0.9
          ? t.dsStereoNarrow
          : c >= 0.3
          ? t.dsStereoWide
          : c >= 0
          ? t.dsStereoVeryWide
          : t.dsStereoOutOfPhase})';

  /// The measured file in full: loudness (EBU R128), dynamics, the stereo image and the tone balance.
  static List<_Section> _detailSections(AudioReport r, AudioDetail d, AppLocalizations t) {
    final hot = (r.truePeakDb ?? r.peakDb) > 0;
    final channelNames = [t.dsChannelLeft, t.dsChannelRight];
    return [
      _Section(
        title: t.dsLoudness,
        lit: {if (hot) t.dsTruePeakLabel},
        rows: [
          (t.dsIntegrated, r.lufs == null ? '-' : '${r.lufs!.toStringAsFixed(1)} LUFS'),
          if (d.loudnessRange case final lra?) (t.dsLoudnessRange, '${lra.toStringAsFixed(1)} LU'),
          if (d.maxMomentary case final m?)
            (t.dsMaxMomentary, t.dsValueAt('${m.toStringAsFixed(1)} LUFS', _time(d.maxMomentaryAt!))),
          if (d.maxShortTerm case final s?)
            (t.dsMaxShortTerm, t.dsValueAt('${s.toStringAsFixed(1)} LUFS', _time(d.maxShortTermAt!))),
          if (r.truePeakDb case final tp?)
            (t.dsTruePeakLabel, t.dsValueAt('${_signed(tp, 2)} dBTP', _time(d.truePeakAt))),
          if (r.lufs case final lufs?)
            (t.dsPeakToLoudness, '${((r.truePeakDb ?? r.peakDb) - lufs).toStringAsFixed(1)} dB'),
          if (r.gainDb case final g?) (t.dsSuggestedGain, t.dsSuggestedGainValue(_signed(g, 2))),
          if (hot) (t.dsClipProtection, t.dsHotMaster),
        ],
      ),
      _Section(
        title: t.dsDynamics,
        lit: {if (d.clippedRuns > 0) t.dsClipping},
        rows: [
          if (r.dr case final dr?) (t.dsDynamicRange, _dr(dr, t)),
          (t.dsSamplePeak, t.dsValueAt('${r.peakDb.toStringAsFixed(2)} dBFS', _time(d.peakAt))),
          ('RMS', '${d.rmsDb.toStringAsFixed(1)} dBFS'),
          (t.dsCrestFactor, '${(r.peakDb - d.rmsDb).toStringAsFixed(1)} dB'),
          (t.dsClipping, t.dsClippedRuns(d.clippedRuns)),
          (t.dsInterSampleOvers, t.dsInterSampleOversValue(d.interSampleOvers)),
          (t.dsDcOffset, '${_signed(d.dcOffset * 100, 4)}%'),
          if (d.channels.length > 1)
            for (final (i, ch) in d.channels.indexed)
              (
                i < channelNames.length ? channelNames[i] : t.dsChannelN(i + 1),
                '${ch.peakDb.toStringAsFixed(2)} dBFS · RMS ${ch.rmsDb.toStringAsFixed(1)} dBFS'
                    '${ch.dr == null ? '' : ' · DR${ch.dr!.toStringAsFixed(1)}'}',
              ),
        ],
      ),
      if (d.correlation != null || d.sideVsMidDb != null)
        _Section(
          title: t.dsStereoImage,
          rows: [
            if (d.correlation case final c?) (t.dsCorrelation, _correlation(c, t)),
            if (d.balanceDb case final b?)
              (
                t.dsBalance,
                b.abs() < 0.05 ? t.dsBalanceCentered : '${b > 0 ? 'R' : 'L'} +${b.abs().toStringAsFixed(2)} dB',
              ),
            if (d.sideVsMidDb case final s?) (t.dsSideVsMid, '${s.toStringAsFixed(1)} dB'),
            (t.dsOutOfPhase, '${(d.outOfPhase.inMilliseconds / 1000).toStringAsFixed(1)} s'),
          ],
        ),
      if (d.bands.length == 5)
        _Section(
          title: t.dsToneBalance,
          rows: [
            for (final (i, name) in [
              t.dsBandSub,
              t.dsBandBass,
              t.dsBandLowMids,
              t.dsBandHighMids,
              t.dsBandHighs,
            ].indexed)
              (
                name,
                d.bands[i] <= -120
                    ? '-'
                    : '${(math.pow(10, d.bands[i] / 10) * 100).toStringAsFixed(1)}% · ${d.bands[i].toStringAsFixed(1)} dB',
              ),
          ],
        ),
    ];
  }

  List<_Section> _sections(PlayerController c, Track track, SignalPath p, AppLocalizations t) {
    final source = c.player.sequenceState.currentSource;
    // Smart merge: the sound is a better source's (Monochrome) or a lossless file in the library, and the song's
    // own YouTube stream until one is found.
    final merged = track.videoId == null ? null : SmartMerge.instance.soundFrom(track.videoId!);
    final mergedStream = source is SmartMergeAudioSource && source.from != null;
    // A Spotify song the account can't play (no Premium) streams from YouTube Music instead.
    final instead = source is SpotifyAudioSource ? source.playingInstead : null;
    final videoId = track.videoId ?? (instead is YoutubeAudioSource ? instead.videoId : null);
    final streaming =
        source is YoutubeAudioSource ||
        instead is YoutubeAudioSource ||
        (source is SmartMergeAudioSource && source.from == null);
    final yt = videoId == null ? null : YoutubeAudioSource.statsOf(videoId);
    final stream = streaming ? yt?.stream : null;
    final audio = c.audio;
    final level = audio.effectiveLeveling;
    final position = c.player.position;
    final duration = c.player.duration;
    final now = ((p.bitrate ?? 0) / 1000).round();
    final avg = stream?.kbps ?? 0;
    final size = stream?.size ?? _extra.fileSize;
    final sections = [
      _Section(
        title: t.dsSong,
        rows: [
          (t.dsTitle, track.title),
          if (track.artist.trim().isNotEmpty) (t.dsArtist, track.artist),
          if (track.album case final album? when album.trim().isNotEmpty) (t.dsAlbum, album),
          (t.dsPosition, '${formatDuration(position)} / ${formatDuration(duration)}'),
          (
            t.dsPlaysFrom,
            track.spotifyId != null
                ? (streaming ? t.dsPlaysSpotifyFallback : 'Spotify')
                : streaming
                ? t.dsPlaysStream
                : mergedStream
                ? t.dsPlaysMerged(source.from!.name)
                : merged?.source == TrackSource.device
                ? t.dsPlaysMerged(t.yourLibrary)
                : track.videoId != null
                ? t.dsPlaysDownloaded
                : t.dsPlaysFile,
          ),
          if (videoId case final id?)
            streaming ? (t.dsVideoIdItag, '$id / ${stream?.formatId ?? '-'}') : (t.dsVideoId, id)
          else if (track.spotifyId case final id?)
            ('Spotify ID', id)
          else
            (t.dsFile, (track.path ?? track.uri.toString()).split(RegExp(r'[/\\]')).last),
        ],
      ),
      _Section(
        title: t.dsSource,
        lit: {t.dsQuality},
        rows: [
          (t.dsQuality, _quality(p)),
          (t.dsFormat, _extra.codecName ?? (stream == null ? p.codec : stream.codec).toUpperCase()),
          (t.dsSampleRate, SignalPath.formatRate(p.inRate)),
          if (p.sourceBits case final bits?) (t.dsBitDepth, t.dsBits(bits)),
          (
            t.dsBitrate,
            switch ((now, avg)) {
              (0, 0) => '-',
              (final now, 0) => '$now kbps',
              (0, final avg) => t.dsKbpsAvg(avg),
              (final now, final avg) => t.dsKbpsNowAvg(now, avg),
            },
          ),
          (t.dsChannels, _channels(p.inChannels, t)),
          if (p.isAtmos) ('Dolby Atmos', t.dsAtmosBed(p.inChannels)),
          (t.dsContainer, stream == null ? p.container.split(',').first : '${stream.ext} (${stream.mimeType})'),
          if (size != null) (t.dsFileSize, _bytes(size)),
        ],
      ),
      if (p.inRate > 0 && !p.isDsd && !p.isDop)
        _Section(
          title: t.dsSignal,
          rows: [
            (t.dsFrequencyRange, t.dsUpToNyquist(_khz(p.inRate / 2))),
            // What the format can hold (6.02 dB a bit), not what the recording uses: lossy files have no bit depth.
            if (p.lossless && p.sourceBits != null) (t.dsTheoreticalRange, '${(p.sourceBits! * 6.02).round()} dB'),
          ],
        ),
      if (_report != null || _measuring)
        _Section(
          title: t.dsAnalysis,
          rows: switch (_report) {
            null => [(t.dsMeasuring, t.dsReadingFile)],
            final r => [
              (t.dsSpectrum, _spectrum(r, p.lossless, t)),
              if (r.usedBits case final used? when r.storedBits != null)
                (
                  t.dsBitsUsed,
                  r.paddedBits
                      ? t.dsBitsPadded(used, r.storedBits!)
                      : used >= r.storedBits!
                      ? t.dsBitsAll(r.storedBits!)
                      : t.dsBitsOf(used, r.storedBits!),
                ),
              if (r.dr case final dr?) (t.dsDynamicRange, _dr(dr, t)),
              (
                t.dsLoudness,
                '${r.lufs == null ? '-' : '${r.lufs!.toStringAsFixed(1)} LUFS'} · ${t.dsPeak(r.peakDb.toStringAsFixed(1))}${r.truePeakDb == null ? '' : ' · ${t.dsTruePeak(r.truePeakDb!.toStringAsFixed(1))}'}',
              ),
              if (r.gainDb case final g?)
                (t.dsMeasuredGain, t.dsMeasuredGainValue('${g >= 0 ? '+' : ''}${g.toStringAsFixed(1)}')),
            ],
          },
        ),
      if (_report?.detail case final d?) ..._detailSections(_report!, d, t),
      _Section(
        title: t.dsSound,
        rows: [
          (
            t.dsDecoded,
            '${SignalPath.describe(p.inFormat, p.inRate, stored: p.sourceBits)} · ${_channels(p.inChannels, t)} (${p.inFormat})',
          ),
          if (audio.virtualSpeakersActive && !p.isPassthrough)
            (
              t.dsVirtualRoom,
              switch (audio.virtualRoom) {
                VirtualRoom.stereo => t.dsRoomStereo,
                VirtualRoom.surround => t.dsRoomSurround,
                VirtualRoom.upmix => t.dsRoomUpmix,
              },
            ),
          (t.dsEffects, p.filters.isEmpty ? t.dsNone : p.filters.join(', ')),
          (
            t.dsVolume,
            p.isDop
                ? '100% (DoP)'
                : '${(c.volume * 100).round()}% (${p.volume <= 0 ? t.dsMuted : _db(p.volume / 100)}, ${p.volumePrecision})',
          ),
          (
            t.dsLeveling,
            level == VolumeLeveling.off
                ? t.dsOff
                : '${level.label}${_extra.gain == null ? ', ${t.dsNoReplayGain}' : ' (${_extra.gain})'}',
          ),
          if (stream?.loudness case final lufs?)
            (
              t.dsLoudness,
              switch (stream!.loudnessTarget) {
                null => '${lufs.toStringAsFixed(1)} LUFS',
                // The level YouTube's own player brings it to.
                final target => t.dsLoudnessTarget(lufs.toStringAsFixed(1), target.toStringAsFixed(0)),
              },
            ),
          if (audio.effectiveTempo != 1 || audio.effectivePitch != 0)
            (
              t.dsTempoPitch,
              t.dsTempoPitchValue(
                audio.effectiveTempo.toStringAsFixed(2),
                '${audio.effectivePitch > 0 ? '+' : ''}${audio.effectivePitch}',
              ),
            ),
          (t.dsCrossfade, audio.crossfade ? '${audio.crossfadeSeconds} s' : t.dsOff),
          if (p.clipGuard) (t.dsClipProtection, t.dsOn),
        ],
      ),
      _Section(
        title: t.dsOutput,
        rows: [
          (
            t.dsFormat,
            '${SignalPath.describe(p.outFormat, p.outRate)} · ${_channels(p.outChannels, t)} (${p.outFormat})',
          ),
          if (p.inRate != p.outRate)
            (
              t.dsResampled,
              '${SignalPath.formatRate(p.inRate)} → ${SignalPath.formatRate(p.outRate)} · ${AudioEngine.resamplerName}',
            ),
          if (p.isPassthrough) (t.dsPassthrough, t.dsPassthroughValue(p.codec.toUpperCase())),
          (t.dsDevice, outputName(p)),
          if (_android case final a?) ...[
            if (a.mixerRate case final r?) (t.dsDeviceRate, SignalPath.formatRate(r)),
            if (a.deviceBits case final bits?) (t.dsDeviceFormat, t.dsBits(bits)),
            if (a.bufferMs case final ms?)
              (t.dsMixerBuffer, t.dsMixerBufferValue(ms.toStringAsFixed(1), a.framesPerBuffer!)),
            (t.dsLowLatency, a.lowLatency ? t.dsSupported : t.dsNotSupported),
            (t.dsProAudio, a.pro ? t.dsSupported : t.dsNotSupported),
            (
              t.dsSpatialAudio,
              switch (a.spatial) {
                AndroidSpatial.on => t.dsOn,
                AndroidSpatial.off => t.dsOff,
                AndroidSpatial.unsupported => t.dsNotSupported,
              },
            ),
            if ((a.volume, a.maxVolume) case (final v?, final max?)) (t.dsSystemVolume, '$v / $max'),
          ],
          if (p.bluetooth case final bt?)
            (t.dsBluetooth, [bt.label ?? (bt.needsPermission ? t.dsBtAllow : t.dsBtUnknown), ?bt.name].join(' · ')),
          if (p.dac case final dac?)
            (
              t.dsDacReceives,
              '${dac.bits == null ? dac.format : '${dac.bits}-bit${dac.isFloat ? ' float' : ''}'} / '
                  '${SignalPath.formatRate(dac.rate)} · ${_channels(dac.channels, t)}${p.dacName == null ? '' : '\n${p.dacName}'}',
            ),
          if (audio.directUsbActive) (t.dsDirectUsb, t.dsOn),
          (t.dsBitPerfect, p.bitPerfect ? t.dsYes : t.dsNo),
        ],
      ),
      if (streaming && yt != null)
        _Section(
          title: t.dsNetwork,
          rows: [
            if (yt.bitsPerSecond case final bps?) (t.dsConnectionSpeed, '${(bps / 1000).round()} Kbps'),
            if (_extra.readSpeed case final speed? when speed > 0) (t.dsReadingNow, '${_bytes(speed)}/s'),
            // Can pass the file's size: mpv reads some parts twice (a webm's index sits at the end).
            (
              t.dsReceived,
              stream?.size == null ? _bytes(yt.received) : t.dsReceivedOf(_bytes(yt.received), _bytes(stream!.size!)),
            ),
            if (_extra.buffered case final s?) (t.dsBufferHealth, '${s.toStringAsFixed(2)} s'),
            if (stream != null) (t.dsStreamUrlFrom, stream.via),
          ],
        )
      else if (_extra.buffered case final s?)
        _Section(title: t.dsReading, rows: [(t.dsBufferHealth, '${s.toStringAsFixed(2)} s')]),
    ];
    // The file first, as a glance at the sheet asks "what am I hearing"; the song's names are on screen already.
    final order = [
      t.dsSource,
      t.dsSignal,
      t.dsAnalysis,
      t.dsLoudness,
      t.dsDynamics,
      t.dsStereoImage,
      t.dsToneBalance,
      t.dsSound,
      t.dsOutput,
      t.dsSong,
    ];
    int rank(_Section s) => switch (order.indexOf(s.title)) {
      -1 => order.length,
      final i => i,
    };
    return sections..sort((a, b) => rank(a).compareTo(rank(b)));
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.identity(context);
    final text = Theme.of(context).textTheme;
    final track = c.currentTrack;
    final p = _path;
    final sections = track == null || p == null ? const <_Section>[] : _sections(c, track, p, tr);
    final status = track == null
        ? tr.statsNothingPlaying
        : c.casting
        ? tr.statsOtherDevice
        : _read
        ? null
        : tr.waitingForAudio;
    void copy() {
      Clipboard.setData(
        ClipboardData(
          text: [
            for (final s in _sections(c, track!, p!, _english)) ...[
              '[${s.title}]',
              for (final (k, v) in s.rows) '$k: ${v.replaceAll('\n', ' · ')}',
            ],
          ].join('\n'),
        ),
      );
      ScaffoldMessenger.maybeOf(context)
          ?.showSnackBar(SnackBar(content: Text(tr.statsCopied), duration: Duration(seconds: 2)));
    }

    // The title and the line under it stay put while the groups scroll under them; Copy floats at the bottom.
    final header = Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr.detailStats, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
          if (p != null && sections.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(_summary(p, tr), style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
          ],
        ],
      ),
    );
    final items = <Widget>[
      if (status != null || sections.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 24),
          child: Text(status ?? tr.waitingForAudio, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
        ),
      for (final (i, s) in sections.indexed) ...[
        SizedBox(height: i == 0 ? 8 : 24),
        RepaintBoundary(child: _Card(section: s)),
      ],
      if (_report case final r? when r.spectrogram != null && r.columns > 0) ...[
        const SizedBox(height: 16),
        RepaintBoundary(child: Spectrogram(report: r)),
      ],
      if (_report?.detail case final d? when d.spectrumAverage.isNotEmpty && d.spectrumPeak.any((v) => v > -150)) ...[
        const SizedBox(height: 24),
        RepaintBoundary(
          child: _SpectrumChart(detail: d, rate: _report!.rate),
        ),
      ],
      if (_report?.detail case final d? when d.loudnessCurve.length > 1) ...[
        const SizedBox(height: 24),
        RepaintBoundary(
          child: _LoudnessCurve(detail: d, integrated: _report!.lufs),
        ),
      ],
      if (sections.isNotEmpty) ...[
        const SizedBox(height: 16),
        Text(tr.statsHint, style: text.bodySmall?.copyWith(color: AppColors.textMuted)),
      ],
    ];
    return SafeArea(
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.85,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: ListView.builder(
                      controller: _scroll,
                      // Room at the end for the Copy button floating over the last rows.
                      padding: EdgeInsets.fromLTRB(24, 0, 24, sections.isEmpty ? 24 : 96),
                      itemCount: items.length,
                      itemBuilder: (_, i) => items[i],
                    ),
                  ),
                  if (sections.isNotEmpty)
                    Positioned(
                      left: 0,
                      right: 0,
                      bottom: 16,
                      child: Center(
                        child: FilledButton.tonalIcon(
                          onPressed: copy,
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 18),
                            shape: const StadiumBorder(),
                            elevation: 2,
                          ),
                          icon: const AppIcon(Icons.copy_rounded, size: 20),
                          label: Text(tr.copyStats),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// One group: its title in the accent colour, then a tile per row (label at the start, value at the end), the
/// group's ends rounded more than the joins between its tiles.
class _Card extends StatelessWidget {
  const _Card({required this.section});

  final _Section section;

  static const _outer = Radius.circular(20), _inner = Radius.circular(4);

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final label = text.bodyLarge?.copyWith(color: AppColors.textPrimary);
    final value = text.bodyMedium?.copyWith(
      color: AppColors.textSecondary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    final lit = value?.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700);
    final rows = section.rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Text(
            section.title,
            style: text.titleSmall?.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700),
          ),
        ),
        for (var i = 0; i < rows.length; i++)
          Padding(
            padding: EdgeInsets.only(top: i == 0 ? 0 : 2),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: AppColors.hover,
                borderRadius: BorderRadius.vertical(
                  top: i == 0 ? _outer : _inner,
                  bottom: i == rows.length - 1 ? _outer : _inner,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Expanded(flex: 3, child: Text(rows[i].$1, style: label)),
                    const SizedBox(width: 16),
                    // Plain text: a selectable one costs an editor each, rebuilt every second (Copy has them all).
                    Expanded(
                      flex: 3,
                      child: Text(
                        rows[i].$2,
                        textAlign: TextAlign.end,
                        style: section.lit.contains(rows[i].$1) ? lit : value,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// A song's spectrogram: time across, frequency up (to the top of the file's band), loudness as colour, with a
/// line where a cut was found.
class Spectrogram extends StatefulWidget {
  const Spectrogram({super.key, required this.report});

  final AudioReport report;

  @override
  State<Spectrogram> createState() => _SpectrogramState();
}

class _SpectrogramState extends State<Spectrogram> {
  ui.Image? _image;
  int _revision = 0;

  /// Dark blue through purple and orange to pale yellow: quiet to loud.
  static const _stops = [
    (0.0, Color(0xFF000004)),
    (0.25, Color(0xFF3B0F70)),
    (0.5, Color(0xFF8C2981)),
    (0.7, Color(0xFFDE4968)),
    (0.85, Color(0xFFFE9F6D)),
    (1.0, Color(0xFFFCFDBF)),
  ];

  static Color _colour(double t) {
    for (var i = 1; i < _stops.length; i++) {
      final (b, cb) = _stops[i];
      final (a, ca) = _stops[i - 1];
      if (t <= b) return Color.lerp(ca, cb, (t - a) / (b - a))!;
    }
    return _stops.last.$2;
  }

  @override
  void initState() {
    super.initState();
    _draw();
  }

  @override
  void didUpdateWidget(Spectrogram old) {
    super.didUpdateWidget(old);
    if (!identical(old.report, widget.report)) _draw();
  }

  static Uint8List _pixels(AudioReport r) {
    final data = r.spectrogram!, w = r.columns, h = AudioAnalyzer.rows;
    final palette = [for (var v = 0; v < 256; v++) _colour(((v / 255) - 0.25).clamp(0.0, 0.75) / 0.75)];
    final pixels = Uint8List(w * h * 4);
    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        // Stored bottom row first; an image's first row is its top.
        final c = palette[data[y * w + x]];
        final o = ((h - 1 - y) * w + x) * 4;
        pixels[o] = (c.r * 255).round();
        pixels[o + 1] = (c.g * 255).round();
        pixels[o + 2] = (c.b * 255).round();
        pixels[o + 3] = 255;
      }
    }
    return pixels;
  }

  Future<void> _draw() async {
    final revision = ++_revision;
    final r = widget.report;
    final pixels = await compute(_pixels, r);
    if (!mounted || revision != _revision) return;
    final w = r.columns, h = AudioAnalyzer.rows;
    ui.decodeImageFromPixels(pixels, w, h, ui.PixelFormat.rgba8888, (image) {
      if (mounted && revision == _revision) {
        setState(() {
          _image?.dispose();
          _image = image;
        });
      } else {
        image.dispose();
      }
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final r = widget.report;
    final top = r.rate / 2;
    final muted = text.labelSmall?.copyWith(color: AppColors.textSecondary);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.hover.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.divider),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AppIcon(Icons.waves_rounded, size: 18, color: AppColors.accent),
                const SizedBox(width: 8),
                Text(tr.dsSpectrogram, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 160,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 52,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (final f in [top, top * 3 / 4, top / 2, top / 4, 0.0])
                          Text('${(f / 1000).round()} kHz', style: muted),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CustomPaint(
                        painter: _SpectrogramPainter(_image, cutoff: r.cutoffHz, top: top),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SpectrogramPainter extends CustomPainter {
  _SpectrogramPainter(this.image, {required this.cutoff, required this.top});

  final ui.Image? image;
  final double? cutoff;
  final double top;

  @override
  void paint(Canvas canvas, Size size) {
    final image = this.image;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF000004));
    if (image != null) {
      paintImage(
        canvas: canvas,
        rect: Offset.zero & size,
        image: image,
        fit: BoxFit.fill,
        filterQuality: FilterQuality.medium,
      );
    }
    if (cutoff case final hz? when hz < top) {
      final y = size.height * (1 - hz / top);
      final pen = Paint()
        ..color = const Color(0xCCFFFFFF)
        ..strokeWidth = 1;
      for (var x = 0.0; x < size.width; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, size.width), y), pen);
      }
    }
  }

  @override
  bool shouldRepaint(_SpectrogramPainter old) => old.image != image || old.cutoff != cutoff || old.top != top;
}

/// Average and peak-hold spectrum (0 Hz to Nyquist, -150 to 0 dB) with 16-bit / 24-bit floor guides.
class _SpectrumChart extends StatefulWidget {
  const _SpectrumChart({required this.detail, required this.rate});

  final AudioDetail detail;
  final int rate;

  @override
  State<_SpectrumChart> createState() => _SpectrumChartState();
}

class _SpectrumChartState extends State<_SpectrumChart> {
  double? _probeX;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final nyquist = widget.rate / 2;
    final avg = widget.detail.spectrumAverage;
    final peak = widget.detail.spectrumPeak;
    final labelStyle = text.bodySmall?.copyWith(
      color: AppColors.textMuted,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    String? readout;
    if (_probeX case final x?) {
      final idx = (x * (avg.length - 1)).round().clamp(0, avg.length - 1);
      final hz = x * nyquist;
      final freq = hz >= 1000 ? '${(hz / 1000).toStringAsFixed(1)} kHz' : '${hz.round()} Hz';
      readout = '$freq · ${peak[idx].toStringAsFixed(1)} dB (${avg[idx].toStringAsFixed(1)} dB)';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Row(
            children: [
              Text(
                tr.dsSpectrum,
                style: text.titleSmall?.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700),
              ),
              const Spacer(),
              _LegendDot(color: const Color(0xFFFF9E44), label: tr.dsPeakHold),
              const SizedBox(width: 12),
              _LegendDot(color: Colors.white70, label: tr.dsAverage),
            ],
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(color: AppColors.hover, borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  height: 180,
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      void probe(Offset local) {
                        final nx = (local.dx / constraints.maxWidth).clamp(0.0, 1.0);
                        setState(() => _probeX = nx);
                      }

                      return GestureDetector(
                        onTapDown: (d) => probe(d.localPosition),
                        onHorizontalDragStart: (d) => probe(d.localPosition),
                        onHorizontalDragUpdate: (d) => probe(d.localPosition),
                        onTapUp: (_) {},
                        child: CustomPaint(
                          painter: _SpectrumPainter(
                            average: avg,
                            peak: peak,
                            probeX: _probeX,
                            accent: const Color(0xFFFF9E44),
                            gridColor: Colors.white.withValues(alpha: 0.08),
                            textColor: AppColors.textMuted,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('0', style: labelStyle),
                    Text('${(nyquist * 0.25 / 1000).toStringAsFixed(0)}k', style: labelStyle),
                    Text('${(nyquist * 0.5 / 1000).toStringAsFixed(0)}k', style: labelStyle),
                    Text('${(nyquist * 0.75 / 1000).toStringAsFixed(0)}k', style: labelStyle),
                    Text('${(nyquist / 1000).toStringAsFixed(0)}k', style: labelStyle),
                  ],
                ),
                if (readout != null) ...[
                  const SizedBox(height: 6),
                  Text(readout, style: text.bodySmall?.copyWith(color: AppColors.textSecondary)),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 10,
        height: 3,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
      ),
      const SizedBox(width: 5),
      Text(label, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary)),
    ],
  );
}

class _SpectrumPainter extends CustomPainter {
  _SpectrumPainter({
    required this.average,
    required this.peak,
    required this.probeX,
    required this.accent,
    required this.gridColor,
    required this.textColor,
  });

  final Float32List average;
  final Float32List peak;
  final double? probeX;
  final Color accent;
  final Color gridColor;
  final Color textColor;

  static const _minDb = -150.0;

  double _y(double db, double h) => ((0 - db.clamp(_minDb, 0.0)) / (0 - _minDb)) * h;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    for (final db in const [-25.0, -50.0, -75.0, -100.0, -125.0]) {
      final y = _y(db, h);
      canvas.drawLine(Offset(0, y), Offset(w, y), grid);
    }

    // 16-bit (-96 dB) and 24-bit (-144 dB) noise floor reference lines.
    void floorLine(double db, String label) {
      final y = _y(db, h);
      final dash = Paint()
        ..color = Colors.white.withValues(alpha: 0.16)
        ..strokeWidth = 1;
      for (var x = 0.0; x < w; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, w), y), dash);
      }
      final tp = TextPainter(
        text: TextSpan(
          text: label,
          style: TextStyle(color: textColor, fontSize: 10),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(canvas, Offset(w - tp.width - 4, math.max(0, y - tp.height - 2)));
    }

    floorLine(-96, '16-bit floor');
    floorLine(-144, '24-bit floor');

    if (peak.length < 2) return;
    final peakPath = Path();
    final fillPath = Path()..moveTo(0, h);
    for (var i = 0; i < peak.length; i++) {
      final x = w * i / (peak.length - 1);
      final y = _y(peak[i], h);
      if (i == 0) {
        peakPath.moveTo(x, y);
      } else {
        peakPath.lineTo(x, y);
      }
      fillPath.lineTo(x, y);
    }
    fillPath
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      fillPath,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [
          accent.withValues(alpha: 0.28),
          accent.withValues(alpha: 0.02),
        ]),
    );
    canvas.drawPath(
      peakPath,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4,
    );

    final avgPath = Path();
    for (var i = 0; i < average.length; i++) {
      final x = w * i / (average.length - 1);
      final y = _y(average[i], h);
      if (i == 0) {
        avgPath.moveTo(x, y);
      } else {
        avgPath.lineTo(x, y);
      }
    }
    canvas.drawPath(
      avgPath,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.72)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.1,
    );

    if (probeX case final px?) {
      final x = px * w;
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, h),
        Paint()
          ..color = Colors.white.withValues(alpha: 0.5)
          ..strokeWidth = 1,
      );
    }
  }

  @override
  bool shouldRepaint(_SpectrumPainter old) =>
      !identical(old.average, average) || !identical(old.peak, peak) || old.probeX != probeX;
}

/// Short-term loudness over the song, with the integrated LUFS reference line.
class _LoudnessCurve extends StatelessWidget {
  const _LoudnessCurve({required this.detail, required this.integrated});

  final AudioDetail detail;
  final double? integrated;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
          child: Text(
            tr.dsLoudnessOverTime,
            style: text.titleSmall?.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700),
          ),
        ),
        DecoratedBox(
          decoration: BoxDecoration(color: AppColors.hover, borderRadius: BorderRadius.circular(20)),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: SizedBox(
              height: 84,
              child: CustomPaint(
                painter: _LoudnessCurvePainter(
                  curve: detail.loudnessCurve,
                  integrated: integrated,
                  accent: const Color(0xFFFF9E44),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _LoudnessCurvePainter extends CustomPainter {
  _LoudnessCurvePainter({required this.curve, required this.integrated, required this.accent});

  final Float32List curve;
  final double? integrated;
  final Color accent;

  @override
  void paint(Canvas canvas, Size size) {
    if (curve.length < 2) return;
    final w = size.width;
    final h = size.height;
    var top = -70.0;
    for (final v in curve) {
      if (v > top) top = v;
    }
    final ceiling = math.max(0.0, top + 2);
    final floor = ceiling - 36.0;
    double yOf(double lufs) => ((ceiling - lufs.clamp(floor, ceiling)) / (ceiling - floor)) * h;

    final line = Path();
    final fill = Path()..moveTo(0, h);
    for (var i = 0; i < curve.length; i++) {
      final x = w * i / (curve.length - 1);
      final y = yOf(curve[i]);
      if (i == 0) {
        line.moveTo(x, y);
      } else {
        line.lineTo(x, y);
      }
      fill.lineTo(x, y);
    }
    fill
      ..lineTo(w, h)
      ..close();
    canvas.drawPath(
      fill,
      Paint()
        ..shader = ui.Gradient.linear(Offset.zero, Offset(0, h), [
          accent.withValues(alpha: 0.34),
          accent.withValues(alpha: 0.02),
        ]),
    );
    canvas.drawPath(
      line,
      Paint()
        ..color = accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    if (integrated case final lufs?) {
      final y = yOf(lufs);
      final dash = Paint()
        ..color = Colors.white.withValues(alpha: 0.35)
        ..strokeWidth = 1;
      for (var x = 0.0; x < w; x += 8) {
        canvas.drawLine(Offset(x, y), Offset(math.min(x + 4, w), y), dash);
      }
    }
  }

  @override
  bool shouldRepaint(_LoudnessCurvePainter old) =>
      !identical(old.curve, curve) || old.integrated != integrated || old.accent != accent;
}
