import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_media_kit/just_audio_media_kit.dart';
import 'package:media_kit/media_kit.dart' hide NativePlayer;
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/host.dart';
import '../platform/mpv.dart';
import '../platform/mpv_snapshot.dart';
import '../platform/web_audio.dart';
import '../platform/web_effects.dart';
import '../ui/debug_switches.dart';
import 'audio_analysis.dart';
import 'bluetooth_codec.dart';
import 'layout_prefs.dart';
import 'carla_locator.dart';
import 'crossfade.dart';
import 'desktop_visibility.dart';
import 'beta_features.dart';
import 'device_audio_profiles.dart';
import 'direct_usb.dart';
import 'eq_level_match.dart';
import 'karaoke.dart';
import 'ios_route.dart';
import 'linux_alsa.dart';
import 'usb_dac.dart';
import 'visualizer_levels.dart';
import 'visualizer_spectrum.dart';
import 'language.dart';
import 'youtube_audio_source.dart';
import '../models/track.dart' as model;

/// How loudness differences between songs are evened out (mpv `replaygain`).
enum VolumeLeveling {
  off('no'),
  track('track'),
  album('album');

  const VolumeLeveling(this.mpv);
  String get label => switch (this) {
    off => tr.off,
    track => tr.levelingPerSong,
    album => tr.levelingPerAlbum,
  };
  final String mpv;
}

/// How the dither noise added when the sound is rounded to 16 bits is spread over the spectrum. libswresample
/// already implements these as `dither_method` (noise shaping filters), so nothing is written here: the shaped
/// ones push the hiss up to where the ear is least sensitive, at the cost of more total noise above 10 kHz.
enum DitherShape {
  /// Plain TPDF: flat noise, the safe default.
  flat('triangular_hp'),

  /// Lipshitz's filter: a gentle shift of the noise to high frequencies.
  lipshitz('lipshitz'),

  /// Shibata's filter: a steeper shift, for the quietest floor in the audible band.
  shibata('shibata');

  const DitherShape(this.swresample);
  String get label => switch (this) {
    flat => tr.ditherFlat,
    lipshitz => tr.ditherLipshitz,
    shibata => tr.ditherShibata,
  };
  final String swresample;
}

/// Output buffering: shorter reacts faster, longer survives a busy system.
enum BufferSize {
  low(0.05),
  balanced(0.2),
  stable(1.0);

  const BufferSize(this.seconds);
  String get label => switch (this) {
    low => tr.bufferLow,
    balanced => tr.perfBalanced,
    stable => tr.bufferStable,
  };
  final double seconds;
}

/// The room Virtual speakers place the song's channels in, see [AudioEngine.virtualRoom].
enum VirtualRoom {
  /// Two speakers at ±30°: a stereo song.
  stereo,

  /// 7.1: a song with more channels than two, each in its place.
  surround,

  /// 7.1, a stereo song spread over it ([AudioEngine.surroundUpmix]).
  upmix,
}

/// Both sides played as one sound: in both ears, or in one when the other side
/// of the headphones doesn't work.
enum MonoAudio {
  off,
  both,
  left,
  right;

  String get label => switch (this) {
    off => tr.monoOff,
    both => tr.monoBoth,
    left => tr.monoLeft,
    right => tr.monoRight,
  };
}

/// One peaking filter of the equalizer.
class EqBand {
  const EqBand(this.frequency, this.gain, {this.q = 1.41});

  factory EqBand.fromJson(Map<String, dynamic> j) =>
      EqBand((j['f'] as num).toDouble(), (j['g'] as num).toDouble(), q: (j['q'] as num).toDouble());

  final double frequency;

  /// dB, -12..12.
  final double gain;

  /// Bandwidth; 1.41 is one octave, larger is narrower.
  final double q;

  EqBand copyWith({double? frequency, double? gain, double? q}) =>
      EqBand(frequency ?? this.frequency, gain ?? this.gain, q: q ?? this.q);

  Map<String, dynamic> toJson() => {'f': frequency, 'g': gain, 'q': q};
}

/// Ready-made equalizer curves (gains for the ten default bands).
const eqPresets = <String, List<double>>{
  'Flat': [0, 0, 0, 0, 0, 0, 0, 0, 0, 0],
  'Bass boost': [6, 5, 4, 2, 0, 0, 0, 0, 0, 0],
  'Bass cut': [-6, -5, -3, -1, 0, 0, 0, 0, 0, 0],
  'Treble boost': [0, 0, 0, 0, 0, 1, 2, 4, 5, 6],
  'Vocal': [-2, -2, -1, 1, 3, 4, 3, 1, 0, -1],
  'Rock': [4, 3, 2, 0, -1, -1, 1, 2, 3, 4],
  'Pop': [-1, 1, 3, 4, 3, 0, -1, -1, 0, 1],
  'Jazz': [3, 2, 1, 2, -1, -1, 0, 1, 2, 3],
  'Classical': [4, 3, 2, 1, -1, -1, 0, 2, 3, 4],
  'Electronic': [5, 4, 1, 0, -2, 1, 0, 1, 4, 5],
  'Loudness': [5, 3, 0, 0, -1, 0, -1, 0, 3, 4],
};

/// The name of an [eqPresets] entry (or 'Custom') in the language shown; the English name is what is saved.
String eqPresetLabel(String name) => switch (name) {
  'Flat' => tr.eqFlat,
  'Bass boost' => tr.eqBassBoost,
  'Bass cut' => tr.eqBassCut,
  'Treble boost' => tr.eqTrebleBoost,
  'Vocal' => tr.eqVocal,
  'Rock' => tr.eqRock,
  'Pop' => tr.eqPop,
  'Jazz' => tr.eqJazz,
  'Classical' => tr.eqClassical,
  'Electronic' => tr.eqElectronic,
  'Loudness' => tr.eqLoudness,
  'Custom' => tr.custom,
  _ => name,
};

const defaultEqFrequencies = [31.0, 62.0, 125.0, 250.0, 500.0, 1000.0, 2000.0, 4000.0, 8000.0, 16000.0];

/// An output the user can pick (mpv `audio-device`).
class OutputDevice {
  const OutputDevice(this.name, this.description, {this.direct = false});

  /// mpv's id, e.g. `pipewire/alsa_output...`, `alsa/front:CARD=DAC,DEV=0`, `wasapi/{...}`.
  final String name;
  final String description;

  /// Bypasses the system mixer (a Linux ALSA hardware device, a Windows ASIO
  /// driver): nothing else can play meanwhile, and the DAC gets the file's own rate and bits.
  final bool direct;
}

/// A DSD file being sent as DoP.
class DsdPlayback {
  const DsdPlayback(this.bitRate);

  /// 1-bit samples per second: 2822400 for DSD64.
  final int bitRate;
}

/// What Detail stats reads from mpv beside the [SignalPath] (see [AudioEngine.nerdStats]); null where mpv has none.
class NerdStats {
  const NerdStats({this.buffered, this.gain, this.codecName, this.fileSize, this.readSpeed});

  /// Seconds of the song read ahead of the playhead.
  final double? buffered;

  /// The ReplayGain tag leveling applies, e.g. "-7.50 dB".
  final String? gain;

  /// The decoder's full name, e.g. "Opus (Opus Audio Codec)".
  final String? codecName;

  /// The file's size in bytes.
  final int? fileSize;

  /// How fast mpv is reading the file right now, in bytes per second.
  final int? readSpeed;
}

/// What is actually happening to the sound right now, read back from mpv.
class SignalPath {
  const SignalPath({
    required this.codec,
    required this.container,
    required this.inFormat,
    required this.inRate,
    required this.inChannels,
    required this.outFormat,
    required this.outRate,
    required this.outChannels,
    required this.output,
    required this.device,
    this.exclusive = false,
    required this.filters,
    required this.volume,
    this.volumeAtOutput = false,
    this.clipGuard = false,
    required this.leveling,
    this.levelingStream = false,
    this.levelingGain,
    required this.bitrate,
    this.sourceBits,
    this.dac,
    this.dacName,
    this.dopBitRate,
    this.usbDacName,
    this.usbBitPerfect = false,
    this.bluetooth,
    this.profile,
  });

  /// The codec's profile as FFmpeg names it ("LC", "Dolby Digital Plus + Dolby Atmos"), when it has one.
  final String? profile;

  /// A Dolby Atmos song: E-AC-3 with joint object coding or TrueHD with Atmos. FFmpeg decodes its 5.1 / 7.1 bed;
  /// the height objects need Dolby's own decoder (an AV receiver, through [AudioEngine.passthrough]).
  bool get isAtmos => profile?.contains('Atmos') ?? false;

  /// The song goes out undecoded to a receiver (mpv's `spdif-…` formats), see [AudioEngine.passthrough].
  bool get isPassthrough => outFormat.startsWith('spdif');

  /// Android: the Bluetooth headphones the sound goes to, and their codec.
  final BluetoothOutput? bluetooth;

  final String codec;
  final String container;
  final String inFormat;
  final int inRate;
  final int inChannels;
  final String outFormat;
  final int outRate;
  final int outChannels;

  /// mpv audio output driver (pipewire, alsa, wasapi, coreaudio...).
  final String output;
  final String device;

  /// The output is held exclusively (WASAPI / CoreAudio exclusive mode), past the OS mixer.
  final bool exclusive;

  /// Processing stages between decoder and output, in order.
  final List<String> filters;

  /// Gain in percent (100 is untouched).
  final double volume;

  /// [volume] is mpv's own, applied to the output's samples (float through
  /// the system mixer) rather than by Riflay's 64-bit float filter.
  final bool volumeAtOutput;

  /// Clip protection is last before the output ([AudioEngine.clipGuardActive]). It
  /// isn't in [filters]: it changes only samples past full scale, which an integer
  /// source never has, so it doesn't make a song less [untouched].
  final bool clipGuard;

  /// The arithmetic [volume] is applied in.
  String get volumePrecision => !volumeAtOutput || outFormat.startsWith('double')
      ? '64-bit float'
      : outFormat.startsWith('float')
      ? '32-bit float'
      : 'fixed point';

  final bool leveling;

  /// Leveling a stream by YouTube's loudness: [levelingGain] is the gain it gives, null when there is none.
  final bool levelingStream;
  final double? levelingGain;
  final int? bitrate;

  /// Bit depth stored in the file (24 for a 24-bit FLAC that decodes to `s32`), when known.
  final int? sourceBits;

  /// Set while a DSD file goes out as DoP: its 1-bit rate (2822400 for DSD64).
  /// mpv then sees 24-bit PCM, and only bit-perfect output keeps it DSD.
  final int? dopBitRate;

  bool get isDop => dopBitRate != null;

  /// Android: the USB DAC the sound goes to, when one is plugged in and bit-perfect mode is on.
  final String? usbDacName;

  /// Android 14: the DAC gets the song in exactly the format Android's mixer was set to, so the
  /// mixer passes it through untouched. False when the DAC lacks the song's rate or bit depth.
  final bool usbBitPerfect;

  /// What the sound card is really being fed (Linux reads it from the kernel).
  final HwParams? dac;
  final String? dacName;

  /// The card gets this stream's samples as they are: same rate and channels,
  /// integer, at least as many bits as the file has.
  bool get dacMatches {
    final d = dac;
    if (d == null) return true;
    final need = sourceBits ?? bitsOf(inFormat) ?? 99;
    return d.rate == inRate && d.channels == inChannels && !d.isFloat && (d.bits ?? 0) >= need;
  }

  /// The system mixer runs the card at another rate than Riflay hands it (Riflay's own resampling, done before,
  /// is its own step of the path).
  bool get mixerResamples => viaSystemMixer && dac != null && dac!.rate != outRate;

  static const _lossless = {
    'flac', 'alac', 'wavpack', 'ape', 'tta', 'truehd', 'mlp', 'shorten', 'tak', //
    'pcm_s16le', 'pcm_s16be', 'pcm_s24le', 'pcm_s24be', 'pcm_s32le', 'pcm_s32be', 'pcm_f32le', 'pcm_f32be',
    'pcm_f64le', 'pcm_f64be', 'pcm_u8', 'pcm_s8',
  };

  /// DSD, or DST (an SACD's losslessly compressed DSD).
  bool get isDsd => codec.startsWith('dsd_') || codec == 'dst';
  bool get lossless => _lossless.contains(codec) || isDsd || codec.startsWith('pcm_');

  /// Bits per sample of a decoded format name like `s16`, `s32p`, `floatp`.
  static int? bitsOf(String format) => switch (format.replaceAll(RegExp(r'p$'), '')) {
    'u8' || 's8' => 8,
    's16' => 16,
    's24' => 24,
    's32' => 32,
    'float' => 32,
    'double' => 64,
    's64' => 64,
    _ => null,
  };

  static bool _isFloat(String f) => f.startsWith('float') || f.startsWith('double');

  /// Mixed by the OS (PipeWire / PulseAudio / shared WASAPI) rather than sent to the DAC as-is.
  bool get viaSystemMixer => usbBitPerfect
      ? false
      : switch (output) {
          'pipewire' ||
          'pulse' ||
          'jack' ||
          'openal' ||
          'sdl' ||
          'opensles' ||
          'audiotrack' ||
          'aaudio' ||
          'audiounit' => true,
          // Shared mode goes through Windows' / macOS's mixer (its volume, effects and rate).
          'wasapi' || 'coreaudio' => !exclusive,
          // mpv hands an exclusive Core Audio output to this driver (hog mode, the DAC's own format).
          'coreaudio_exclusive' => false,
          'alsa' =>
            !RegExp(r'^alsa/(hw|plughw|front|iec958|hdmi|usbstream):').hasMatch(device) || device.contains('plughw'),
          _ => false,
        };

  /// The decoded samples reach the output untouched: same rate, channels and
  /// sample values (an integer format may be padded wider, which is lossless).
  bool get untouched {
    if (filters.isNotEmpty || leveling || (volume - 100).abs() > 0.01) return false;
    if (inRate != outRate || inChannels != outChannels) return false;
    if (inFormat == outFormat) return true;
    final a = bitsOf(inFormat), b = bitsOf(outFormat);
    if (a == null || b == null) return false;
    // The system mixer gets float (for mpv's volume, see [volumeAtOutput]; shared WASAPI takes
    // nothing else). It holds every sample exactly when its mantissa (24 bits, 53 in 64-bit
    // float) is as wide as the file's.
    if ((viaSystemMixer || volumeAtOutput) && !_isFloat(inFormat) && _isFloat(outFormat)) {
      return (b == 64 ? 53 : 24) >= (sourceBits ?? a);
    }
    if (_isFloat(inFormat) != _isFloat(outFormat)) return false;
    return b >= a;
  }

  bool get bitPerfect => untouched && !viaSystemMixer && !isDsd && dacMatches;

  /// e.g. "24-bit / 96 kHz". [stored] overrides the bit count for padded formats.
  static String describe(String format, int rate, {int? stored}) {
    final bits = _isFloat(format) ? bitsOf(format) : stored ?? bitsOf(format);
    final f = _isFloat(format) ? '${bits ?? 32}-bit float' : (bits == null ? format : '$bits-bit');
    return '$f / ${formatRate(rate)}';
  }

  /// The short quality line shown outside the app (Discord): "FLAC · 24-bit / 96 kHz" for lossless,
  /// "Opus · 160 kbps" for lossy, "DSD64" for DSD. Unknown parts are left out, never guessed;
  /// null when not even the format is known. Pure, so it is tested without mpv.
  static String? qualityLabel({
    required String codec,
    String container = '',
    String inFormat = '',
    int inRate = 0,
    int? sourceBits,
    int? bitrate,
    int? dopBitRate,
  }) {
    // DSD over DoP reaches mpv as PCM, so the DoP rate is what tells.
    if (dopBitRate != null) return 'DSD${dopBitRate ~/ 44100}';
    if (codec.startsWith('dsd_')) return inRate > 0 ? 'DSD${inRate * 8 ~/ 44100}' : 'DSD';
    if (codec == 'dst') return 'DST';
    if (codec.isEmpty) return null;
    final name = switch (codec) {
      'flac' => 'FLAC',
      'alac' => 'ALAC',
      'wavpack' => 'WavPack',
      'ape' => 'APE',
      'tta' => 'TTA',
      'opus' => 'Opus',
      'vorbis' => 'Vorbis',
      'aac' => 'AAC',
      'mp3' || 'mp3float' => 'MP3',
      final c when c.startsWith('pcm_') => container == 'aiff' ? 'AIFF' : 'WAV',
      final c => c.toUpperCase(),
    };
    if (_lossless.contains(codec) || codec.startsWith('pcm_')) {
      final float = _isFloat(inFormat);
      final bits = float ? bitsOf(inFormat) : sourceBits ?? bitsOf(inFormat);
      final parts = [if (bits != null) float ? '$bits-bit float' : '$bits-bit', if (inRate > 0) formatRate(inRate)];
      return parts.isEmpty ? name : '$name · ${parts.join(' / ')}';
    }
    return bitrate == null || bitrate <= 0 ? name : '$name · ${(bitrate / 1000).round()} kbps';
  }

  /// [qualityLabel] for what is playing now.
  String? get qualityText => qualityLabel(
    codec: codec,
    container: container,
    inFormat: inFormat,
    inRate: inRate,
    sourceBits: sourceBits,
    bitrate: bitrate,
    dopBitRate: dopBitRate,
  );

  /// Nothing more will be learnt: a lossy song's bitrate arrives later than its codec.
  bool get qualityComplete => lossless || (bitrate ?? 0) > 0;

  static String formatRate(int rate) {
    final k = rate / 1000;
    return '${k == k.roundToDouble() ? k.toStringAsFixed(0) : k.toStringAsFixed(1)} kHz';
  }
}

/// Audio settings applied to libmpv and read back as a [SignalPath].
///
/// Everything here goes through mpv properties on the player behind just_audio:
/// equalizer, crossfeed, room correction and Virtual speakers are lavfi filters,
/// Mono audio mpv's own channel conversion, leveling mpv's ReplayGain, and
/// output/exclusive/rate/resampler are AO options. Every platform's libmpv has
/// the FFmpeg filters these need: Linux's system one, and Riflay's own
/// builds elsewhere (tool/build_libmpv_*.sh). What an OS can't offer (a device
/// choice on Android) has its `has…` flag.
class AudioEngine extends ChangeNotifier {
  AudioEngine() {
    _visualizerWasOn = LayoutPrefs.instance.visualizerEnabled;
    LayoutPrefs.instance.addListener(_onLayoutChanged);
    // Pitch control makes media_kit own the `af` property (scaletempo); the app needs it for EQ.
    JustAudioMediaKit.pitch = false;
    JustAudioMediaKit.bufferSize = _audioCacheBytes = audioCacheBytes;
    // mpv's `title`: the app's name in Windows' volume mixer (media_kit's default is "JustAudioMediaKit").
    // PulseAudio / PipeWire take `audio-client-name` instead (see [_applyProps]).
    JustAudioMediaKit.title = 'Riflay';
    JustAudioMediaKit.volumeOverride = _volumeTo;
    JustAudioMediaKit.changingOutput = () => changingSettings;
    JustAudioMediaKit.onPlayerCreated = (p) => unawaited(_applyAll(p));
    JustAudioMediaKit.onSecondaryCreated = (p) => unawaited(_applySecondary(p));
    if (hasRoutePicker) _iosRoute.current().then((r) => route = r);
  }

  static bool get supported => Host.isLinux || Host.isWindows || Host.isAndroid || Host.isMacOS || Host.isIOS;

  /// The web build's share of the effects: the equalizer, crossfeed and mono audio, and the visualizer, done
  /// with Web Audio (`web_audio.dart`) instead of mpv. Never true where [supported] is.
  static bool get webEffects => !supported && WebAudio.available;

  /// What [webEffects] applies, from the same settings mpv's [filterChain] is made of.
  @visibleForTesting
  WebEffects get webEffectsNow => WebEffects(
    preamp: preamp + abTrim,
    eq: eqActive
        ? [
            for (final b in bands)
              if (b.gain.abs() > 0.05) (frequency: b.frequency, gain: b.gain, q: b.q),
          ]
        : const [],
    crossfeed: crossfeedActive ? crossfeed : 0,
    crossfeedRange: crossfeedRange,
    mono: monoActive
        ? switch (mono) {
            MonoAudio.left => WebMono.left,
            MonoAudio.right => WebMono.right,
            _ => WebMono.both,
          }
        : null,
  );

  /// Android and iOS offer no device choice or exclusive output: the system mixer plays everything.
  /// iOS has no device list but lets the user pick the route (speaker, Bluetooth, AirPlay, a USB DAC) with
  /// the system picker, and Riflay asks it to run that output at each song's rate.
  static bool get hasRoutePicker => Host.isIOS;

  /// Where iOS sends the sound now, kept current by the route change notification.
  AudioRoute? route;
  late final IosRoute _iosRoute = IosRoute(
    onChanged: (r) {
      route = r;
      notifyListeners();
    },
  );

  static bool get hasOutputChoice => !Host.isAndroid && !Host.isIOS;

  /// Whether the OS output can be opened exclusively by mpv's own option
  /// (WASAPI / CoreAudio). On Linux a direct ALSA device does the same.
  static bool get hasExclusiveMode =>
      defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.macOS;

  static const _key = 'audio.v1';

  bool gapless = true;

  /// Songs overlap for [crossfadeSeconds] when one changes to the next (see crossfade.dart).
  bool crossfade = false;
  int crossfadeSeconds = CrossfadeRules.defaultSeconds;

  /// Songs that follow each other on one album keep their gapless change.
  bool crossfadeSkipAlbums = true;

  VolumeLeveling leveling = VolumeLeveling.off;
  int levelingTarget = -18;
  BufferSize buffer = BufferSize.balanced;

  bool eqEnabled = false;
  String eqPreset = 'Flat';

  /// The AutoEQ profile the bands came from ("KZ ZSN Pro (crinacle)"), until a band or preset changes them.
  String? eqProfile;
  List<EqBand> bands = [for (final f in defaultEqFrequencies) EqBand(f, 0)];

  /// Headphone crossfeed strength 0..1 (0 = off).
  double crossfeed = 0;

  /// Settings › Sound › Playback: silent stretches are cut short (a quiet intro or outro, a gap in a live set).
  bool skipSilence = false;

  /// Tempo & pitch (the player's ⋯ › Tempo & pitch): how fast songs play (1 as recorded) and how many semitones
  /// higher or lower. Kept between songs, until reset.
  double tempo = 1;
  bool varispeed = false;
  int pitch = 0;

  /// Off in bit-perfect mode (they change every sample), on DSD sent as DoP, and while listening together
  /// ([tempoPitchHeld]: everyone hears the host's song at its own pace).
  bool get tempoPitchActive => !bitPerfect && _dop == null && !tempoPitchHeld;
  bool tempoPitchHeld = false;

  double get effectiveTempo => tempoPitchActive ? tempo : 1;
  int get effectivePitch => tempoPitchActive && !varispeed ? pitch : 0;

  /// mpv's `speed`. A pitch shift plays faster or slower without pitch correction (the pitch moves with it), and
  /// the `@pitch` scaletempo brings the tempo back: mpv's own filters only, so every platform's build has them.
  double get mpvSpeed => effectiveTempo * math.pow(2, effectivePitch / 12).toDouble();

  /// Stereo range of the crossfeed processor (0..1).
  double crossfeedRange = 0.5;

  /// Clip protection by true peak: the limiter runs on a 4× oversampled signal (2× past 96 kHz), so it also
  /// catches the peaks between samples a DAC rebuilds, not only the samples. Off by default: the round trip
  /// through the resampler changes every sample, so a song is no longer untouched.
  bool truePeakLimiter = false;

  /// The decoded song's rate, which the oversampling goes back to.
  int? sourceRate;

  bool get truePeakLimiterActive => truePeakLimiter && hasOutputChoice && !bitPerfect && (sourceRate ?? 0) > 0;

  /// -0.5 dBTP ceiling: room for the downsampling filter's own ripple.
  String get _truePeakChain {
    final rate = sourceRate!;
    final up = rate * (rate <= 96000 ? 4 : 2);
    final q = (_resamplerOptions ?? '').replaceAll(',', ':');
    final o = q.isEmpty ? '' : ':$q';
    return '@truepeak:lavfi=[aresample=$up$o,alimiter=limit=0.944:level=0:latency=1,aresample=$rate$o]';
  }

  /// Output trim for the virtual speaker simulation, in dB.
  double virtualSpeakerGain = 0;

  /// Output trim after applying the room correction impulse, in dB.
  double convolutionGain = 0;

  /// Headphones play the song as two loudspeakers in front of the listener
  /// would sound: each ear hears both speakers, through the head-related
  /// impulse responses in [hrirAsset] (FFmpeg's `headphone` filter).
  bool virtualSpeakers = false;

  /// MIT's KEMAR dummy head, speakers at ±30°, 48 kHz (made by `tool/make_hrir.sh`).
  static const hrirAsset = 'assets/audio/hrir_kemar_48k.wav';

  /// The rate [hrirAsset] was made at.
  static const _hrirRate = 48000;

  /// [hrirAsset] as a file FFmpeg can open (assets aren't files on Android, iOS or macOS).
  String? hrirPath;

  /// The same head in a 7.1 room (ITU-R BS.775: front ±30°, centre, sides ±90°, backs ±135°; made by
  /// `tool/make_hrir.sh`, at [hrirAsset]'s gain): for songs with more channels than two (5.1 / 7.1, the bed of a
  /// Dolby Atmos song) and stereo under [surroundUpmix]. See [virtualRoom].
  static const hrir71Asset = 'assets/audio/hrir_kemar_71_48k.wav';

  /// [hrir71Asset] as a file FFmpeg can open.
  String? hrir71Path;

  /// Virtual speakers spread a stereo song over the 7.1 room too: what differs between left and right (the room,
  /// the width) goes to the side and back speakers, what both share (the voice) stays in front.
  bool surroundUpmix = false;

  /// Channels the playing song decodes to (mpv's `audio-params`), which picks [virtualRoom]; null before one opens.
  int? sourceChannels;

  /// Karaoke's levels (the vocals and the music, each 0–1), null with Karaoke off.
  KaraokeLevels? karaokeLevels;

  Future<void> setKaraokeLevels(KaraokeLevels? v) => _set(() => karaokeLevels = v);

  /// Karaoke's stems play (4 channels: the music, then the vocals) and are mixed down to stereo first.
  bool get karaokeActive => karaokeLevels != null && sourceChannels == 4;

  /// Dolby Digital, Dolby Digital Plus (Atmos too), TrueHD and DTS go out untouched over HDMI or S/PDIF, for an AV
  /// receiver or soundbar to decode (the only way to hear Atmos' height objects: no free decoder has them).
  /// Effects, volume and the visualizer don't apply to those songs; others play as always.
  bool passthrough = false;

  /// The codecs [passthrough] sends as they are (mpv's `audio-spdif`).
  static const passthroughCodecs = 'ac3,eac3,truehd,dts,dts-hd';

  MonoAudio mono = MonoAudio.off;

  /// Room correction: an impulse response (WAV/FLAC, e.g. from REW) convolved
  /// with everything played. Kept as a copy in the app's folder, see [setImpulse].
  String? impulsePath;
  String? impulseName;
  bool convolution = false;

  String device = 'auto';

  /// Windows: WASAPI exclusive mode, past Windows' mixer. Other apps go silent
  /// meanwhile and Windows' volume mixer can't reach the player, so only this
  /// switch asks for it (Bit-perfect mode alone keeps the device shared).
  bool exclusive = false;

  /// mpv's `audio-exclusive`.
  bool get exclusiveOutput => hasExclusiveMode && exclusive;

  /// The sound reaches the DAC without the OS mixer in between: Exclusive mode
  /// or an ASIO driver on Windows, a direct card (Bit-perfect mode's) on Linux.
  bool get bypassesMixer => Host.isAndroid
      ? bitPerfect
      : hasExclusiveMode
      ? exclusive || device.startsWith('asio/')
      : bitPerfect || device.startsWith('alsa/');

  /// Null follows each song's own rate.
  int? outputRate;
  bool hqResampler = true;
  DitherShape dither = DitherShape.flat;

  /// Bit-perfect mode leaves the rate alone, except through Windows' shared
  /// mixer: mpv still converts to the mixer's rate there, so with this resampler.
  bool get hqResamplerActive => hqResampler && !(bitPerfect && bypassesMixer && !Host.isAndroid);

  /// Everything off: nothing in the player touches the samples. On Linux the
  /// output goes straight to the card; on Windows that takes [exclusive] too. The
  /// player's volume still works (the DAC may have none): untouched at 100%, 64-bit float below.
  bool bitPerfectWanted = false;

  /// [bitPerfectWanted], and on Android only while a USB DAC is plugged in: there the switch is
  /// Android 14's bit-perfect USB output, and without a DAC nothing can be bit-perfect.
  bool get bitPerfect => (bitPerfectWanted && (!Host.isAndroid || androidUsb)) || directUsbActive;

  /// Android: Direct USB (Settings › Sound › Output & quality): libusbdac streams to the USB DAC itself, so it is
  /// bit-perfect on any phone. Asked for in Settings; [directUsbActive] while a DAC is plugged in and it runs.
  bool directUsbWanted = false;
  final directUsb = DirectUsbOutput();
  bool get directUsbActive =>
      Host.isAndroid && directUsbAllowed && directUsbWanted && directUsb.running && directUsb.hasDac;

  /// Direct USB's beta switch ([BetaFeature.directUsb]): off, Direct USB is neither offered nor run.
  bool get directUsbAllowed => BetaFeatures.instance.isOn(BetaFeature.directUsb);
  bool _directUsbWas = false;

  /// mpv's own output before Direct USB took it over (media_kit's choice), put back when it ends.
  String? _defaultAo;

  Future<void> setDirectUsb(bool v) async {
    if (!v) {
      // mpv leaves the pipe before its reader goes: a write into a pipe nobody reads fails.
      directUsbWanted = false;
      _directUsbWas = false;
      await _set(() {}, reopen: true);
      await directUsb.enable(false);
      return;
    }
    if (!directUsbAllowed) return;
    directUsbWanted = true;
    await directUsb.enable(true);
    // Couldn't start: off again, and Settings says why ([DirectUsbOutput.failed]). Songs stay on Android's output.
    if (!directUsb.running) directUsbWanted = false;
    _directUsbWas = directUsbActive;
    await _set(() {}, reopen: true);
  }

  void _onDirectUsb() {
    // It stopped by itself (the reader or the USB driver failed): off, and saved so, so the next start doesn't
    // try it again unasked. mpv goes back to Android's output below.
    final stopped = directUsb.failed && directUsbWanted;
    if (stopped) directUsbWanted = false;
    notifyListeners();
    if (stopped) {
      _directUsbWas = directUsbActive;
      _changed(reopenOutput: true).ignore();
      return;
    }
    // A DAC plugged in or pulled out while Direct USB is on: mpv's output switches over.
    if (directUsbActive != _directUsbWas) {
      _directUsbWas = directUsbActive;
      _changed(reopenOutput: true).ignore();
    }
  }

  set bitPerfect(bool v) => bitPerfectWanted = v;

  /// Android 14+ with a USB DAC that takes bit-perfect formats.
  bool get androidUsb => Host.isAndroid && usb.supported && usb.device != null;

  /// Which output the sound goes to, for remembering the volume of each: on Android the phone's own output, or a
  /// USB DAC that Android holds at full volume (bit-perfect, Direct USB), where only the app's volume turns it
  /// down; on a computer the device actually opened ("auto" while a chosen one is unplugged).
  String get outputKey => Host.isAndroid ? (bitPerfect ? 'android-dac' : 'android') : (_openedDevice ?? device);

  /// Whether Bit-perfect mode can be offered here: a computer's own output choice, or Android 14+.
  bool get hasBitPerfect => hasOutputChoice || (Host.isAndroid && usb.supported);

  /// Android's USB DAC (bit-perfect mixer attributes), see [_syncMixer].
  final usb = UsbDac();

  /// The mixer format set for the song that plays; null when bit-perfect is off or no format fits.
  MixerChoice? _mixer;

  /// What the DAC is set to for the playing song (shown in the signal path).
  MixerChoice? get mixerChoice => _mixer;

  /// Audio plugins (VST2, LV2, CLAP, LADSPA...) set up in Carla's window and
  /// run in the filter chain through the bundled LADSPA bridge.
  bool plugins = false;

  /// The LADSPA bridge shipped with the app (null where there is none).
  static String? get pluginBridge => CarlaLocator.bridge;

  /// Whether Carla is installed (the bridge loads it when a song starts).
  static bool get carlaInstalled => CarlaLocator.installed;

  /// Plugins can run: the bridge in the app and Carla installed.
  static bool get hasPlugins => pluginBridge != null && carlaInstalled;

  /// The Carla project the bridge loads (it reads the same place).
  static String get pluginsProject => CarlaLocator.project;

  bool get pluginsActive => plugins && !bitPerfect && hasPlugins && File(pluginsProject).existsSync();

  Future<void> setPlugins(bool v) => _set(() => plugins = v);

  StreamSubscription<FileSystemEvent>? _projectWatch;

  /// Opens Carla on the plugins project (made empty the first time). Saving
  /// there applies the plugins: a new filter instance loads the project.
  Future<void> editPlugins() async {
    final project = File(pluginsProject);
    if (!project.existsSync()) {
      await project.parent.create(recursive: true);
      await project.writeAsString(
        "<?xml version='1.0' encoding='UTF-8'?>\n<!DOCTYPE CARLA-PROJECT>\n<CARLA-PROJECT VERSION='2.5'>\n</CARLA-PROJECT>\n",
      );
    }
    _projectWatch ??= project.parent.watch().where((e) => e.path == project.path).listen((_) {
      if (pluginsActive) _changed();
    });
    await Process.start(CarlaLocator.executable, [project.path], mode: ProcessStartMode.detached);
    if (!plugins) await setPlugins(true);
  }

  /// DSD files go to the DAC as DSD, packed as DoP, instead of being
  /// converted to PCM. Needs [bitPerfect] (any change to the samples destroys
  /// DoP) and a DAC that understands DoP; others play it as faint hiss.
  bool nativeDsd = false;

  /// Whether DSD files are sent as DoP right now (a mixer in between would destroy it).
  bool get dopActive =>
      nativeDsd &&
      bitPerfect &&
      bypassesMixer &&
      (hasOutputChoice || (Host.isAndroid && usb.device?.dopCapable == true));

  /// Whether a DSD file of [bitRate] can go out as DoP: the DAC must take its PCM rate (176.4 kHz for DSD64,
  /// 352.8 kHz for DSD128); Android's as 32-bit. On Linux a USB DAC says which rates it takes; one that stops
  /// below gets the song as PCM instead (DoP at a rate it refuses would be silence). Other outputs: any.
  bool dopFits(int bitRate) {
    if (Host.isAndroid) return usb.device?.takesDop(bitRate) ?? false;
    final rates = _dopCardRates;
    return rates == null || rates.contains(bitRate ~/ 16);
  }

  /// Linux: the rates of the card bit-perfect mode plays to, when it says; null otherwise.
  Set<int>? get _dopCardRates {
    if (!LinuxAlsa.supported) return null;
    final card =
        LinuxAlsa.byMpvName(_openedDevice ?? device)?.card ?? LinuxAlsa.byMpvName(device)?.card ?? _reservation?.card;
    return card == null ? null : LinuxAlsa.playbackRates(card);
  }

  /// Why DSD can't go out as DoP on this DAC, in plain words; null when it can (or nothing says otherwise).
  String? get dopNote {
    final rates = _dopCardRates;
    if (rates == null || rates.contains(176400)) return null;
    final top = rates.reduce((a, b) => a > b ? a : b);
    return tr.dopNote(SignalPath.formatRate(top));
  }

  DsdPlayback? _dop;

  /// The DSD file playing as DoP, if one is (set by the player). Volume is
  /// held at 100% meanwhile: scaling the samples would destroy the DSD.
  DsdPlayback? get dopPlaying => _dop;

  set dopPlaying(DsdPlayback? v) {
    if (v?.bitRate == _dop?.bitRate) {
      _dop = v;
      return;
    }
    final volumeWasOn = _volumeActive;
    _dop = v;
    notifyListeners();
    if (_native case final p?) {
      _setChain(p).then((_) {
        // The output would otherwise stay in the volume filter's float format.
        if (v != null && volumeWasOn) return _reloadOutput(p);
      }).ignore();
    }
  }

  List<OutputDevice> devices = [OutputDevice('auto', tr.systemDefault)];

  /// Why the chosen output couldn't be used as asked (shown under Output device).
  String? deviceError;

  /// Linux: the sound card held for direct, bit-perfect output.
  CardReservation? _reservation;
  String? _heldTarget;

  Player? get _player => JustAudioMediaKit.activePlayer;

  NativePlayer? get _native => switch (_player?.platform) {
    final NativePlayer p => p,
    _ => null,
  };

  /// Metering is leased by visible player views, never by background playback.
  final visualizerLevels = VisualizerLevels();
  int _visualizerUsers = 0;

  /// Leases that want the levels whatever the visualizer switch says: the mini player island's bars, a setting of
  /// their own (Settings › Pages & navigation).
  int _ownMeterUsers = 0;
  Timer? _visualizerTimer;
  bool _visualizerReading = false;
  Future<void> _visualizerSync = Future.value();
  bool get visualizerActive =>
      (LayoutPrefs.instance.visualizerEnabled || _ownMeterUsers > 0) &&
      _visualizerUsers > 0 &&
      !bitPerfect &&
      _dop == null;

  bool _visualizerWasOn = false;

  /// Seconds mpv waits for a stream's next bytes; it asks twice before it gives up. media_kit's 5 ended a song on a
  /// weak mobile signal while its address was still being looked up, and each retry started the lookup over. Twice 10
  /// covers [PlayerController.openTimeout]. Not longer: another song chosen waits for mpv to let go of a dead connection.
  static const _networkTimeout = '10';

  /// The RAM cap for each mpv audio demuxer, including a second player during a crossfade.
  static int get audioCacheBytes => switch (LayoutPrefs.instance.performance) {
    PerformanceMode.heavy => 16 << 20,
    PerformanceMode.balanced => 12 << 20,
    PerformanceMode.lightweight => 8 << 20,
  };

  int _audioCacheBytes = 0;

  void _onLayoutChanged() {
    final bytes = audioCacheBytes;
    if (bytes != _audioCacheBytes) {
      JustAudioMediaKit.bufferSize = _audioCacheBytes = bytes;
      _native?.setProperty('demuxer-max-bytes', '$bytes').ignore();
      _secondaryNative?.setProperty('demuxer-max-bytes', '$bytes').ignore();
    }
    // Balanced and Heavy measure different bands ([_frugalMeter]): a change of mode rebuilds the meter.
    if (_frugalMeter != _meterWasFrugal) {
      _meterWasFrugal = _frugalMeter;
      if (_visualizerTimer != null) {
        _visualizerTimer!.cancel();
        _visualizerTimer = Timer.periodic(_visualizerEvery, (_) => _readVisualizer());
      }
      if (visualizerActive) _syncVisualizer();
    }
    if (LayoutPrefs.instance.visualizerEnabled == _visualizerWasOn) return;
    _visualizerWasOn = LayoutPrefs.instance.visualizerEnabled;
    if (!visualizerActive) visualizerLevels.clear();
    if (_visualizerUsers > 0) _syncVisualizer();
    notifyListeners();
  }

  static String get visualizerFilter => VisualizerSpectrum.filter();
  ({int channels, String layout, int rate})? _visualizerFormat;

  /// Balanced on a computer: fewer, longer-windowed bands ([VisualizerSpectrum.frugalBands]), read as often as its
  /// visualizer draws. Off with `RIFLAY_FULL_VISUALIZER`.
  static bool get _frugalMeter => LayoutPrefs.frugal && !DebugSwitches.fullVisualizer;
  bool _meterWasFrugal = _frugalMeter;

  /// The bands and window of the meter in the filter chain now (what the metadata read back is made of).
  int _meterBands = VisualizerSpectrum.bands, _meterWindow = 1024;

  /// How often the meter is read: 25 times a second, 10 in Balanced on a computer (its visualizer's rate).
  static Duration get _visualizerEvery => Duration(milliseconds: _frugalMeter ? 100 : 40);
  String get _currentVisualizerFilter {
    final format = _visualizerFormat;
    return format == null
        ? _visualizerStandbyFilter
        : VisualizerSpectrum.filter(
            channels: format.channels,
            layout: format.layout,
            rate: format.rate,
            spectral: _spectral,
            count: _meterBands,
            window: _meterWindow,
          );
  }

  /// The bands are measured with `aspectralstats` until an mpv refuses it (its FFmpeg is older than 5.1), then with
  /// `astats`. See [VisualizerSpectrum.filter].
  bool _spectral = !DebugSwitches.astatsVisualizer;

  // A format-neutral meter while the decoder is opening the next song.
  static const _visualizerStandbyFilter =
      '@visualizer:lavfi=[astats=metadata=1:reset=1:measure_perchannel=none:measure_overall=RMS_level]';

  // This mpv build dereferences null when querying a metadata sub-key's type.
  // Read the complete filter map and extract RMS in Dart instead.
  static const visualizerMetadataProperty = 'af-metadata/visualizer';

  /// The caller releases its lease when hidden, paused, or disposed.
  /// [own]: the levels are wanted even with the visualizer switch off (the island's bars).
  VoidCallback watchVisualizer({bool own = false}) {
    _visualizerUsers++;
    if (own) _ownMeterUsers++;
    if (_visualizerUsers == 1 || (own && _ownMeterUsers == 1)) _syncVisualizer();
    _visualizerTimer ??= Timer.periodic(_visualizerEvery, (_) => _readVisualizer());
    var released = false;
    return () {
      if (released || _disposed) return;
      released = true;
      _visualizerUsers--;
      if (own && --_ownMeterUsers == 0 && _visualizerUsers > 0 && !LayoutPrefs.instance.visualizerEnabled) {
        visualizerLevels.clear();
        _syncVisualizer();
      }
      if (_visualizerUsers == 0) {
        _visualizerTimer?.cancel();
        _visualizerTimer = null;
        visualizerLevels.clear();
        _syncVisualizer();
      }
    };
  }

  /// The meter in [_meterOn]'s `af` now (its whole filter string), or null for none. Each `af add` or `af remove`
  /// rebuilds mpv's whole audio graph on its audio thread (~270 ms when opening Now Playing), so changes wait
  /// [_meterSettle] for the last one, and a meter already as wanted is left alone.
  String? _meterApplied;
  Object? _meterOn;
  Timer? _meterSoon;
  static const _meterSettle = Duration(milliseconds: 300);

  /// The meter in the whole chain [p] was just given ([filterChain] has it while the visualizer is on).
  void _chainGiven(Object p, String chain) {
    _meterOn = p;
    _meterApplied = chain.contains('@visualizer:') ? _currentVisualizerFilter : null;
  }

  void _syncVisualizer() {
    _meterSoon?.cancel();
    if (DebugSwitches.meterEverySync) return _syncVisualizerNow();
    _meterSoon = Timer(_meterSettle, _syncVisualizerNow);
  }

  void _syncVisualizerNow() {
    _meterSoon = null;
    _visualizerSync = _visualizerSync
        .then((_) async {
          if (_disposed) return;
          if (_native case final p?) {
            // Only add/remove the meter: rebuilding the DSP chain would reset effects.
            if (visualizerActive) {
              final raw = await p.getProperty('audio-params');
              if (_disposed || !identical(p, _native) || !visualizerActive) return;
              try {
                final params = jsonDecode(raw) as Map<String, dynamic>;
                final stereo = virtualSpeakersActive || crossfeedActive || monoActive;
                final channels = stereo ? 2 : (params['channel-count'] as num?)?.toInt();
                final layout = stereo ? 'stereo' : params['channels'] as String?;
                final rate = (params['samplerate'] as num?)?.toInt();
                if (channels != null && layout != null && rate != null) {
                  // Validate before changing the audio graph; unknown layouts retain plain RMS only.
                  VisualizerSpectrum.filter(channels: channels, layout: layout, rate: rate);
                  _visualizerFormat = (channels: channels, layout: layout, rate: rate);
                }
              } catch (_) {
                _visualizerFormat = null;
              }
              _meterBands = _frugalMeter ? VisualizerSpectrum.frugalBands : VisualizerSpectrum.bands;
              _meterWindow = _frugalMeter ? VisualizerSpectrum.frugalWindow : 1024;
              final meter = _currentVisualizerFilter;
              // Already in place (the same graph, on this player): a rebuild would only cost mpv's audio thread.
              if (identical(p, _meterOn) && _meterApplied == meter && !DebugSwitches.meterEverySync) return;
              await p.command(['af', 'add', meter]);
              _meterOn = p;
              _meterApplied = meter;
              // mpv logs a graph it can't build and plays on without it, so look for the filter.
              if (_spectral && _visualizerFormat != null && !(await p.getProperty('af')).contains('visualizer')) {
                if (_disposed || !identical(p, _native) || !visualizerActive) return;
                _spectral = false;
                await p.command(['af', 'add', _meterApplied = _currentVisualizerFilter]);
              }
            } else {
              if (identical(p, _meterOn) && _meterApplied == null && !DebugSwitches.meterEverySync) return;
              await p.command(['af', 'remove', '@visualizer']);
              _meterOn = p;
              _meterApplied = null;
            }
            _chainSent = null;
          }
        })
        .catchError((Object e) => debugPrint('Audio visualizer unavailable: $e'));
  }

  Future<void> _readVisualizer() async {
    if (_visualizerReading || _disposed || !visualizerActive || !DesktopVisibility.instance.value) return;
    if (webEffects) return _readWebVisualizer();
    final p = _native;
    if (p == null || _player?.state.playing != true || _player?.state.buffering == true) return;
    _visualizerReading = true;
    try {
      if (_visualizerFormat == null) {
        // Polling is faster than the setup delay. Keep the pending setup rather than
        // restarting its timer on every read and preventing the meter from ever starting.
        if (_meterSoon == null) _syncVisualizer();
        return;
      }
      final metadata = await p.getProperty(visualizerMetadataProperty);
      if (!_disposed && visualizerActive && identical(p, _native) && _visualizerFormat != null) {
        visualizerLevels.addMetadata(
          metadata,
          firstBandChannel: _visualizerFormat!.channels + 1,
          bands: _meterBands,
          window: _meterWindow,
        );
      }
    } catch (_) {
      // A player can be replaced or disposed while the asynchronous read runs.
    } finally {
      _visualizerReading = false;
    }
  }

  late final _webBandEdges = bandEdges([
    for (var i = 0; i < VisualizerSpectrum.bands; i++) VisualizerSpectrum.frequency(i, WebAudio.sampleRate.round()),
  ], 0.55);
  final _webBandLevels = Float64List(VisualizerSpectrum.bands);

  /// The web build's visualizer: the same bands as mpv's filter bank, read from Web Audio's analyser.
  void _readWebVisualizer() {
    if (!WebAudio.readBands(_webBandEdges, _webBandLevels)) return;
    visualizerLevels.addBands([for (final db in _webBandLevels) VisualizerLevels.amplitudeOfDb(db)]);
  }

  Future<void> load() async {
    if (Host.isAndroid) {
      await usb.init();
      usb.addListener(_onUsb);
      await directUsb.init();
      directUsb.addListener(_onDirectUsb);
    }
    final raw = (await SharedPreferences.getInstance()).getString(_key);
    if (raw == null) return;
    var turnedOffDirectUsb = false;
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      gapless = j['gapless'] as bool? ?? gapless;
      crossfade = j['crossfade'] as bool? ?? crossfade;
      crossfadeSeconds = ((j['crossfadeSeconds'] as num?)?.round() ?? crossfadeSeconds).clamp(
        CrossfadeRules.minSeconds,
        CrossfadeRules.maxSeconds,
      );
      crossfadeSkipAlbums = j['crossfadeSkipAlbums'] as bool? ?? crossfadeSkipAlbums;
      varispeed = j['varispeed'] as bool? ?? false;
      levelingTarget = (j['levelingTarget'] as num?)?.round().clamp(-30, -7) ?? -18;
      leveling = VolumeLeveling.values.asNameMap()[j['leveling']] ?? leveling;
      buffer = BufferSize.values.asNameMap()[j['buffer']] ?? buffer;
      eqEnabled = j['eqEnabled'] as bool? ?? eqEnabled;
      autoHeadroom = j['autoHeadroom'] as bool? ?? false;
      headroomLimiter = j['headroomLimiter'] as bool? ?? false;
      // Auto and a hand-set value never stand together (older saves could hold both): Auto wins, as switching it on does.
      preampOverride = autoHeadroom ? null : (j['preampOverride'] as num?)?.toDouble().clamp(-20.0, 0.0);
      eqPreset = j['eqPreset'] as String? ?? eqPreset;
      eqProfile = j['eqProfile'] as String?;
      final b = j['bands'] as List?;
      if (b != null && b.isNotEmpty) bands = [for (final x in b) EqBand.fromJson((x as Map).cast())];
      crossfeed = (j['crossfeed'] as num?)?.toDouble() ?? crossfeed;
      skipSilence = j['skipSilence'] as bool? ?? skipSilence;
      tempo = ((j['tempo'] as num?)?.toDouble() ?? tempo).clamp(0.5, 2.0);
      pitch = ((j['pitch'] as num?)?.round() ?? pitch).clamp(-12, 12);
      virtualSpeakers = j['virtualSpeakers'] as bool? ?? virtualSpeakers;
      surroundUpmix = j['surroundUpmix'] as bool? ?? surroundUpmix;
      bassManagement = j['bassManagement'] as bool? ?? bassManagement;
      bassCrossover = ((j['bassCrossover'] as num?)?.toDouble() ?? defaultBassCrossover).clamp(
        minBassCrossover,
        maxBassCrossover,
      );
      passthrough = j['passthrough'] as bool? ?? passthrough;
      crossfeedRange = ((j['crossfeedRange'] as num?)?.toDouble() ?? 0.5).clamp(0, 1);
      truePeakLimiter = j['truePeakLimiter'] as bool? ?? false;
      virtualSpeakerGain = ((j['virtualSpeakerGain'] as num?)?.toDouble() ?? 0).clamp(-12, 6);
      convolutionGain = ((j['convolutionGain'] as num?)?.toDouble() ?? 0).clamp(-24, 0);
      mono = MonoAudio.values.asNameMap()[j['mono']] ?? mono;
      device = j['device'] as String? ?? device;
      exclusive = j['exclusive'] as bool? ?? exclusive;
      outputRate = j['outputRate'] as int?;
      hqResampler = j['hqResampler'] as bool? ?? hqResampler;
      dither = DitherShape.values.asNameMap()[j['dither']] ?? dither;
      bitPerfectWanted = j['bitPerfect'] as bool? ?? bitPerfectWanted;
      nativeDsd = j['nativeDsd'] as bool? ?? nativeDsd;
      directUsbWanted = Host.isAndroid && (j['directUsb'] as bool? ?? false);
      if (directUsbWanted) {
        await BetaFeatures.instance.load();
        // On from before it was a beta, or the beta was turned off: normal output until it is turned on again.
        if (!directUsbAllowed) {
          directUsbWanted = false;
          turnedOffDirectUsb = true;
        }
      }
      if (directUsbWanted && await DirectUsbOutput.closedLastTime()) {
        // The app closed while Direct USB was starting last time: left off, so it doesn't close again.
        directUsbWanted = false;
        directUsb.closedWhileStarting = true;
        turnedOffDirectUsb = true;
      }
      if (directUsbWanted) {
        await directUsb.enable(true);
        if (!directUsb.running) directUsbWanted = false;
        _directUsbWas = directUsbActive;
      }
      plugins = j['plugins'] as bool? ?? plugins;
      impulsePath = j['impulsePath'] as String?;
      impulseName = j['impulseName'] as String?;
      convolution = (j['convolution'] as bool? ?? false) && impulsePath != null && File(impulsePath!).existsSync();
      if (!hasOutputChoice) {
        device = 'auto';
        if (!Host.isAndroid) bitPerfectWanted = false;
        exclusive = false;
      }
    } catch (e) {
      debugPrint('Ignoring bad audio settings: $e');
    }
    if (turnedOffDirectUsb) await _save();
    if (virtualSpeakers) await _installHrir();
    if (webEffects) WebAudio.apply(webEffectsNow);
  }

  /// Copies [hrirAsset] and [hrir71Asset] next to the app's other files, for [hrirPath] and [hrir71Path].
  Future<void> _installHrir() async {
    hrirPath ??= await _installAsset(hrirAsset);
    hrir71Path ??= await _installAsset(hrir71Asset);
  }

  static Future<String?> _installAsset(String asset) async {
    try {
      final data = await rootBundle.load(asset);
      final bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      final file = File(p.join((await getApplicationSupportDirectory()).path, p.basename(asset)));
      if (!file.existsSync() || !listEquals(await file.readAsBytes(), bytes)) {
        await file.parent.create(recursive: true);
        final part = File('${file.path}.part');
        await part.writeAsBytes(bytes, flush: true);
        await part.rename(file.path);
      }
      return file.path;
    } catch (e) {
      debugPrint('Virtual speakers: $e');
      return null;
    }
  }

  Future<void> _save() async => (await SharedPreferences.getInstance()).setString(
    _key,
    jsonEncode({
      'gapless': gapless,
      'crossfade': crossfade,
      'crossfadeSeconds': crossfadeSeconds,
      'crossfadeSkipAlbums': crossfadeSkipAlbums,
      'varispeed': varispeed,
      'levelingTarget': levelingTarget,
      'leveling': leveling.name,
      'buffer': buffer.name,
      'eqEnabled': eqEnabled,
      'autoHeadroom': autoHeadroom,
      'headroomLimiter': headroomLimiter,
      'preampOverride': preampOverride,
      'eqPreset': eqPreset,
      'eqProfile': eqProfile,
      'bands': [for (final b in bands) b.toJson()],
      'crossfeed': crossfeed,
      'skipSilence': skipSilence,
      'tempo': tempo,
      'pitch': pitch,
      'virtualSpeakers': virtualSpeakers,
      'crossfeedRange': crossfeedRange,
      'truePeakLimiter': truePeakLimiter,
      'virtualSpeakerGain': virtualSpeakerGain,
      'surroundUpmix': surroundUpmix,
      'bassManagement': bassManagement,
      'bassCrossover': bassCrossover,
      'passthrough': passthrough,
      'convolutionGain': convolutionGain,
      'mono': mono.name,
      'device': device,
      'exclusive': exclusive,
      'outputRate': outputRate,
      'hqResampler': hqResampler,
      'dither': dither.name,
      'bitPerfect': bitPerfectWanted,
      'nativeDsd': nativeDsd,
      'directUsb': directUsbWanted,
      'plugins': plugins,
      'impulsePath': impulsePath,
      'impulseName': impulseName,
      'convolution': convolution,
    }),
  );

  /// Persists, notifies, and pushes the change to the running player.
  ///
  /// Coalesced: dragging an EQ slider fires dozens of changes a second, and
  /// each rebuilds mpv's filter chain.
  Future<void> _changed({bool reopenOutput = false}) {
    notifyListeners();
    _settingsTouchedAt = DateTime.now();
    _reopen |= reopenOutput;
    _pending?.cancel();
    final done = _done ??= Completer<void>();
    _pending = Timer(const Duration(milliseconds: 80), () async {
      final reopen = _reopen;
      _reopen = false;
      _done = null;
      try {
        await _save();
        if (webEffects) WebAudio.apply(webEffectsNow);
        final p = _native;
        if (p != null) {
          final mixerMoved = Host.isAndroid && await _syncMixer(p);
          final volumeMoved = await _applyProps(p);
          if (reopen || volumeMoved || mixerMoved) await _reloadOutput(p);
        }
      } catch (e) {
        debugPrint('Applying audio settings failed: $e');
      } finally {
        _settingsTouchedAt = DateTime.now();
        done.complete();
      }
    });
    return done.future;
  }

  /// When a sound setting last changed or finished applying.
  DateTime _settingsTouchedAt = DateTime(0);

  /// A sound setting is being applied, or was a moment ago: mpv rebuilds the output and the filters, and
  /// the errors it may report then are not the song's (see [JustAudioMediaKit.changingOutput]).
  bool get changingSettings =>
      (_pending?.isActive ?? false) ||
      _done != null ||
      DateTime.now().difference(_settingsTouchedAt) < const Duration(seconds: 4);

  Timer? _pending;
  Completer<void>? _done;
  bool _reopen = false;

  Future<void> setGapless(bool v) => _set(() => gapless = v);
  Future<void> setSkipSilence(bool v) => _set(() => skipSilence = v);
  Future<void> setTempo(double v) => _set(() => tempo = ((v * 20).round() / 20.0).clamp(0.5, 2.0));
  Future<void> setPitch(int v) => _set(() => pitch = v.clamp(-12, 12));
  Future<void> resetTempoPitch() => _set(() {
    tempo = 1;
    pitch = 0;
  });

  /// Listen together started or ended: tempo and pitch wait meanwhile.
  void holdTempoPitch(bool held) {
    if (held == tempoPitchHeld) return;
    _set(() => tempoPitchHeld = held).ignore();
  }

  Future<void> setCrossfade(bool v) => _set(() => crossfade = v);
  Future<void> setCrossfadeSeconds(int v) =>
      _set(() => crossfadeSeconds = v.clamp(CrossfadeRules.minSeconds, CrossfadeRules.maxSeconds));
  Future<void> setCrossfadeSkipAlbums(bool v) => _set(() => crossfadeSkipAlbums = v);
  Future<void> setVarispeed(bool value) => _set(() => varispeed = value);
  Future<void> setLevelingTarget(int target) => _set(() => levelingTarget = target.clamp(-30, -7));
  Future<void> setLeveling(VolumeLeveling v) => _set(() => leveling = v);
  Future<void> setBuffer(BufferSize v) => _set(() => buffer = v, reopen: true);
  Future<void> setCrossfeed(double v) => _set(() => crossfeed = v.clamp(0, 1));
  Future<void> setCrossfeedRange(double v) => _set(() => crossfeedRange = v.clamp(0, 1));
  Future<void> setTruePeakLimiter(bool v) => _set(() => truePeakLimiter = v);
  Future<void> setVirtualSpeakerGain(double v) => _set(() => virtualSpeakerGain = v.clamp(-12, 6));
  Future<void> setConvolutionGain(double v) => _set(() => convolutionGain = v.clamp(-24, 0));
  Future<void> setMono(MonoAudio v) => _set(() => mono = v);
  Future<void> setDevice(String v) async {
    await _set(() => device = v);
    await DeviceAudioProfiles.instance.applyIfMatched(this, v);
  }

  /// Applies a saved per-device audio profile atomically (reopening the device only if bit-perfect or exclusive
  /// mode changed).
  Future<void> applyDeviceProfile(DeviceAudioProfile profile) {
    final reopen = bitPerfectWanted != profile.bitPerfect || exclusive != profile.exclusive;
    return _set(() {
      _endAb();
      eqEnabled = profile.eqEnabled;
      eqPreset = profile.eqPreset;
      eqProfile = profile.eqProfile;
      if (profile.bands.isNotEmpty) bands = List<EqBand>.from(profile.bands);
      crossfeed = profile.crossfeed.clamp(0, 1);
      virtualSpeakers = profile.virtualSpeakers;
      bitPerfectWanted = profile.bitPerfect;
      exclusive = profile.exclusive;
    }, reopen: reopen);
  }

  Future<void> setVirtualSpeakers(bool v) async {
    if (v) await _installHrir();
    return _set(() => virtualSpeakers = v);
  }

  Future<void> setSurroundUpmix(bool v) => _set(() => surroundUpmix = v);
  Future<void> setBassManagement(bool v) => _set(() => bassManagement = v);
  Future<void> setBassCrossover(double v) => _set(() => bassCrossover = v.clamp(minBassCrossover, maxBassCrossover));
  Future<void> setPassthrough(bool v) => _set(() => passthrough = v, reopen: true);

  /// [passthrough] where it can reach a receiver: not through Direct USB's pipe, nor in a browser.
  bool get passthroughActive => passthrough && !directUsbActive && !kIsWeb;

  Future<void> setExclusive(bool v) => _set(() => exclusive = v, reopen: true);
  Future<void> setOutputRate(int? v) => _set(() => outputRate = v, reopen: true);
  Future<void> setHqResampler(bool v) => _set(() => hqResampler = v);
  Future<void> setDither(DitherShape v) => _set(() => dither = v);
  Future<void> setBitPerfect(bool v) => _set(() => bitPerfectWanted = v, reopen: true);
  Future<void> setNativeDsd(bool v) => _set(() => nativeDsd = v, reopen: true);

  Future<void> setEqEnabled(bool v) => _set(() {
    eqEnabled = v;
    _endAb();
  });

  /// The equalizer's A/B comparison: side B plays without the equalizer, turned down by [abTrim] to be as
  /// loud as side A, so the difference heard isn't just loudness. Not saved: it ends with any change to the curve.
  bool abBypass = false;
  double abTrim = 0;

  void _endAb() {
    abBypass = false;
    abTrim = 0;
  }

  Future<void> setAbBypass(bool v) => _set(() {
    _endAb();
    if (!v || !eqActive) return;
    // [preamp] only reads 0 once [abBypass] is set, so it is taken now, with the equalizer still on.
    abTrim = eqBypassTrim(bands, preamp);
    abBypass = true;
  });

  Future<void> setConvolution(bool v) => _set(() => convolution = v && impulsePath != null);

  /// Uses [file] as the room-correction impulse response. It's copied under
  /// a plain name: the path goes inside an FFmpeg filter graph, where commas,
  /// colons and brackets in a user's file name would need escaping.
  Future<void> setImpulse(File file, {required String name, required Directory into}) async {
    await into.create(recursive: true);
    // The extension too: a name like "room.wav],..." would have written filters of its own into the graph.
    final base = file.path.split(RegExp(r'[/\\]')).last;
    final given = base.contains('.') ? base.split('.').last.toLowerCase() : '';
    final ext = RegExp(r'^[a-z0-9]{1,5}$').hasMatch(given) ? given : 'wav';
    final copy = File('${into.path}${Host.pathSeparator}impulse-${DateTime.now().millisecondsSinceEpoch}.$ext');
    await file.copy(copy.path);
    final old = impulsePath;
    await _set(() {
      impulsePath = copy.path;
      impulseName = name;
      convolution = true;
    });
    if (old != null && old != copy.path) File(old).delete().ignore();
  }

  Future<void> setBand(int i, EqBand band) => _set(() {
    _endAb();
    bands = [...bands]..[i] = band;
    eqPreset = 'Custom';
    eqProfile = null;
  });

  /// Bands made for a headphone or IEM ([AutoEq]), named [profile].
  Future<void> applyEqProfile(String profile, List<EqBand> profileBands) => _set(() {
    _endAb();
    bands = profileBands;
    eqPreset = 'Custom';
    eqProfile = profile;
    eqEnabled = true;
  });

  Future<void> applyPreset(String name) => _set(() {
    _endAb();
    final gains = eqPresets[name];
    if (gains == null) return;
    eqPreset = name;
    eqProfile = null;
    eqEnabled = true;
    bands = [for (var i = 0; i < defaultEqFrequencies.length; i++) EqBand(defaultEqFrequencies[i], gains[i])];
  });

  Future<void> _set(void Function() change, {bool reopen = false}) {
    change();
    return _changed(reopenOutput: reopen);
  }

  /// The player's volume (a gain, 0-1): mpv's own volume through the system
  /// mixer, the 64-bit float filter in [filterChain] otherwise (see [_volumeAtOutput]).
  double _volume = 1;

  /// The device mpv was last told to open: [_outputDevice] may stand in for [device].
  String? _openedDevice;

  /// Through the system mixer (outside bit-perfect mode) mpv's own volume is
  /// used. mpv applies it as the sound leaves its output buffer, so a slider
  /// drag is heard at once rather than a buffer later, and it holds from song
  /// to song. [filterChain] makes that output float, so it is the same float
  /// multiply as the filter (64-bit where the mixer takes it, as PipeWire does).
  ///
  /// Elsewhere (a DAC direct, exclusive or ASIO output) the output is integer,
  /// where mpv's volume has only 256 steps, so the 64-bit filter applies it
  /// ahead of the buffer. Android keeps the filter too: its outputs aren't
  /// known to take float.
  bool get _volumeAtOutput {
    if (!hasOutputChoice || bitPerfect) return false;
    final d = _openedDevice ?? device;
    return hasExclusiveMode ? !exclusive && !d.startsWith('asio/') : !d.startsWith('alsa/');
  }

  /// Whether [_volumeAtOutput] held when the settings last reached mpv.
  bool? _volumeAtOutputApplied;

  /// mpv's `volume` for [_volume] (mpv's gain is the cube of volume / 100).
  String get _mpvVolume {
    if (!_volumeAtOutput && _fade >= 1) return '100';
    final level = _volumeAtOutput ? _volume : 1.0;
    return (100 * math.pow(level * _fade, 1 / 3)).toStringAsFixed(6);
  }

  bool get _volumeActive => _volume < 0.99999 && _dop == null && !_volumeAtOutput;

  /// Clip protection: a look-ahead limiter at full scale, last in [filterChain].
  ///
  /// Where mpv feeds the DAC itself (Exclusive mode, ASIO, a card held
  /// directly), it converts to the DAC's integer format, which holds nothing
  /// past full scale: such a sample is cut off flat, heard as crackling. Songs
  /// decoded from Opus or AAC (YouTube) go past it now and then, and so can the
  /// equalizer, leveling or a plugin. Through the system mixer the sound stays
  /// float, and Windows' and macOS' mixers soften it themselves.
  ///
  /// Samples within full scale pass exactly as they were, so an untouched
  /// lossless song stays bit-perfect; Bit-perfect mode leaves it out all the same.
  bool get clipGuardActive => hasOutputChoice && !bitPerfect && !_volumeAtOutput;

  @visibleForTesting
  set debugVolume(double v) => _volume = v;

  /// The player's volume (a gain, 0-1), as the app's volume control set it.
  double get volume => _volume;

  /// Sets [volume] for the song playing and every one after it, in any mpv
  /// player to come. Only the app sets it: just_audio's own volume is ignored.
  Future<void> setVolume(double gain) {
    _volume = gain.clamp(0, 1);
    return switch (_player) {
      final p? => _volumeTo(p),
      null => Future.value(), // no player yet: [_applyProps] gives the next one [volume]
    };
  }

  Future<void>? _volumeApplying;
  bool _volumeDirty = false;

  /// Applies [volume] to [player]. Also what just_audio's setVolume does, so
  /// the level it replays to each new player (or changes itself) is never used.
  Future<void> _volumeTo(Player player) {
    if (_dop != null) return Future.value(); // held at 100% while DoP plays; applied when it ends
    if (player.platform case final NativePlayer p) {
      if (_volumeAtOutput) return p.setProperty('volume', _mpvVolume);
      // A slider drag sends dozens of levels a second. Sent concurrently, an
      // `af-command` could reach mpv before the chain holding the volume filter
      // was set (and be lost), so they go one at a time and the last one wins.
      _volumeDirty = true;
      return _volumeApplying ??= _applyVolume(p);
    }
    return Future.value();
  }

  /// When `af` was last set: mpv builds the new filter graph only once audio flows through it.
  DateTime _chainSetAt = DateTime(0);

  /// The `af` mpv holds. A level sent to the running filter isn't in it, and
  /// mpv builds each song's filters afresh from it (see [_applyAll]).
  String? _chainSent;

  Future<void> _setChain(NativePlayer p) async {
    final chain = filterChain;
    await p.setProperty('af', chain);
    _chainGiven(p, chain);
    _chainSent = chain;
    _chainSetAt = DateTime.now();
  }

  Future<void> _applyVolume(NativePlayer p) async {
    try {
      while (_volumeDirty && _dop == null) {
        _volumeDirty = false;
        // What mpv runs now, not what was last asked: settings changes rebuild the chain too.
        final inChain = (await p.getProperty('af')).contains('@volume:');
        // mpv refuses a filter command while no audio flows (paused, loading, a graph not
        // built yet), and media_kit only logs that. Rebuilding the chain is silent then.
        final flowing = await p.getProperty('core-idle') == 'no';
        if (inChain && _volumeActive && flowing) {
          // A graph set a moment ago may not be running yet.
          final wait = _chainSetAt.add(const Duration(milliseconds: 150)).difference(DateTime.now());
          if (wait > Duration.zero) await Future<void>.delayed(wait);
          // Just a new level: tell the running filter instead of rebuilding the chain (no click).
          // No target argument: the bundled Windows libmpv's af-command takes only three (and
          // ignores four), and the `@volume` graph holds nothing but the volume filter.
          await p.command(['af-command', 'volume', 'volume', _volume.toStringAsFixed(6)]);
        } else if (inChain || _volumeActive) {
          await _setChain(p);
          // Back at 100%: the output still runs in the volume filter's 64-bit float
          // until it reopens, so bit-perfect mode would stay not bit-perfect.
          if (inChain && !_volumeActive && bitPerfect) await _reloadOutput(p);
        }
      }
    } catch (e) {
      debugPrint('Applying volume failed: $e');
    } finally {
      _volumeApplying = null;
    }
    // Once a drag settles, `af` gets the level the running filter has, so filters mpv
    // rebuilds mid-song (an output reopening by itself) don't go back to the old one.
    // Only the volume filter's level differs, and mpv swaps it without a click.
    _chainSync?.cancel();
    _chainSync = Timer(const Duration(milliseconds: 500), () {
      if (_volumeApplying == null && _chainSent != filterChain && identical(_native, p)) _setChain(p).ignore();
    });
  }

  Timer? _chainSync;

  /// Equalizer curve active right now (bit-perfect mode bypasses everything).
  bool get eqActive => eqEnabled && !abBypass && !bitPerfect && bands.any((b) => b.gain.abs() > 0.05);
  bool get monoActive => mono != MonoAudio.off && !bitPerfect;

  /// It changes what is played, so never in bit-perfect mode, nor on DSD sent as DoP.
  bool get skipSilenceActive => hasSkipSilence && skipSilence && !bitPerfect && _dop == null;

  /// Where mpv has FFmpeg's `silenceremove`: Linux's own libmpv, and Riflay's Android build
  /// (`tool/build_libmpv_android.sh`). The Windows and Apple builds list only the filters their sound settings
  /// need (`tool/build_libmpv_*.sh`); a missing one fails the whole chain, so the switch isn't offered there
  /// until they are built with it.
  static bool get hasSkipSilence => Host.isLinux || Host.isAndroid;

  /// Cuts any silence longer than a second down to 0.4 s, and the silence a song starts with. -70 dB: a soft
  /// passage (a whispered intro at -60 dB) is music, not silence, and plays whole.
  static const skipSilenceFilter =
      '@skipsilence:lavfi=[silenceremove=start_periods=1:start_threshold=-70dB:'
      'stop_periods=-1:stop_duration=1:stop_threshold=-70dB:stop_silence=0.4]';

  /// Off under [monoActive]: summed to one channel, the two ears' responses
  /// would only colour the sound.
  bool get virtualSpeakersActive => virtualSpeakers && hrirPath != null && !bitPerfect && !monoActive;

  /// The room Virtual speakers play in: 7.1 for a song with more than two channels, so each keeps its own place
  /// around the head, and for stereo under [surroundUpmix].
  VirtualRoom get virtualRoom {
    if (hrir71Path == null || DebugSwitches.stereoVirtualSpeakers) return VirtualRoom.stereo;
    if ((sourceChannels ?? 2) > 2 && !karaokeActive) return VirtualRoom.surround;
    return surroundUpmix ? VirtualRoom.upmix : VirtualRoom.stereo;
  }

  /// Stereo into 7.1 for [VirtualRoom.upmix], passively (`pan`: in every libmpv build Riflay ships): left and right
  /// stay in front as they were; their difference, what isn't in the middle, also goes to the sides and, lower,
  /// to the back, in opposite phase on the two sides. A voice in the middle cancels there and stays in front.
  static const upmixFilter =
      'pan=7.1|FL=c0|FR=c1|SL=0.35*c0-0.35*c1|SR=0.35*c1-0.35*c0|BL=0.25*c0-0.25*c1|BR=0.25*c1-0.25*c0';

  /// Bass management: the sound below [bassCrossover] goes to the subwoofer (LFE), the main speakers keep the rest.
  bool bassManagement = false;
  double bassCrossover = defaultBassCrossover;
  static const defaultBassCrossover = 80.0;
  static const minBassCrossover = 40.0, maxBassCrossover = 200.0;

  /// It adds an LFE channel (2.1), which only a stereo song can be split into: Virtual speakers and mono
  /// leave two channels, a 5.1 / 7.1 song already has its own LFE, and bit-perfect and Direct USB take the
  /// song untouched. Karaoke's 4-channel stems are stereo again by the time this runs.
  bool get bassManagementActive =>
      bassManagement &&
      !bitPerfect &&
      !directUsbActive &&
      !monoActive &&
      !virtualSpeakersActive &&
      ((sourceChannels ?? 2) <= 2 || karaokeActive);

  /// Stereo into 2.1 at [hz]: Linkwitz-Riley 4th order (two cascaded 2nd-order Butterworth), so the two sides add
  /// back to a flat response at the crossover. The sub gets left and right at half each, so it can't clip.
  @visibleForTesting
  static String bassManagementFilter(double hz) {
    final f = hz.clamp(minBassCrossover, maxBassCrossover).toStringAsFixed(1);
    final lp = 'lowpass=f=$f:poles=2', hp = 'highpass=f=$f:poles=2';
    return 'aformat=channel_layouts=stereo,asplit[a][b];'
        '[a]$hp,$hp[main];'
        '[b]pan=mono|c0=0.5*c0+0.5*c1,$lp,$lp[sub];'
        '[main][sub]join=inputs=2:channel_layout=2.1:map=0.0-FL|0.1-FR|1.0-LFE';
  }

  /// Virtual speakers already feed each ear the other side, the way crossfeed does.
  bool get crossfeedActive => crossfeed > 0 && !bitPerfect && !monoActive && !virtualSpeakersActive;
  bool get convolutionActive => convolution && impulsePath != null && !bitPerfect;
  VolumeLeveling get effectiveLeveling => bitPerfect ? VolumeLeveling.off : leveling;

  /// Whether the equalizer automatically lowers preamp to keep boosted bands
  /// from clipping. Off by default so music stays at 0.0 dB alongside other apps.
  bool autoHeadroom = false;

  /// Lowered manually via [preampOverride] (works even when EQ is OFF), or
  /// lowered automatically when [autoHeadroom] and EQ are both on. Stays at
  /// 0.0 dB when [bitPerfect] is active.
  double get preamp {
    if (bitPerfect) return 0;
    if (preampOverride != null) return preampOverride!;
    if (!eqEnabled || abBypass || !autoHeadroom || !eqActive) return 0;
    if (!identical(_peakOf, bands)) {
      _peakOf = bands;
      _peak = peakGain(bands);
    }
    if (_peak <= 0) return 0;
    // With the limiter, half the boost is room enough: it catches the peaks that still reach full scale.
    return headroomLimiterActive ? -_peak / 2 : -_peak;
  }

  double? preampOverride;

  /// Auto headroom's louder way: lower by half the boost and let a limiter at the end catch what still peaks.
  /// Only where mpv has alimiter, as the clip guard (not Android's libmpv, tool/build_libmpv_android.sh).
  bool headroomLimiter = false;

  bool get headroomLimiterActive => headroomLimiter && autoHeadroom && hasOutputChoice && !bitPerfect;

  Future<void> setHeadroomLimiter(bool v) => _set(() => headroomLimiter = v);

  Future<void> setAutoHeadroom(bool v) => _set(() {
    autoHeadroom = v;
    if (v) preampOverride = null;
  });

  Future<void> setPreampOverride(double? db) => _set(() => preampOverride = db?.clamp(-20.0, 0.0));

  List<EqBand>? _peakOf;
  double _peak = 0;

  /// The highest point, in dB, of [bands]' combined response from 20 Hz to
  /// 20 kHz, as FFmpeg's `equalizer` makes them (RBJ peaking filters), at the
  /// two common rates.
  @visibleForTesting
  static double peakGain(List<EqBand> bands) {
    final on = bands.where((b) => b.gain.abs() > 0.05).toList();
    // 1/100 octave steps, and each band's own centre.
    final freqs = [
      for (var i = 0; i < 1000; i++) 20 * math.pow(2, i / 100).toDouble(),
      for (final b in on) b.frequency,
    ];
    var peak = 1.0;
    for (final rate in const [44100, 48000]) {
      final filters = [
        for (final b in on)
          () {
            final w0 = 2 * math.pi * b.frequency / rate, alpha = math.sin(w0) / (2 * b.q);
            final a = math.pow(10, b.gain / 40).toDouble(), c = -2 * math.cos(w0);
            return (1 + alpha * a, c, 1 - alpha * a, 1 + alpha / a, 1 - alpha / a);
          }(),
      ];
      for (final f in freqs) {
        final cos1 = math.cos(2 * math.pi * f / rate), cos2 = 2 * cos1 * cos1 - 1;
        // |c0 + c1 z⁻¹ + c2 z⁻²|² on the unit circle.
        double power(double c0, double c1, double c2) =>
            c0 * c0 + c1 * c1 + c2 * c2 + 2 * c1 * (c0 + c2) * cos1 + 2 * c0 * c2 * cos2;
        var gain = 1.0; // power
        for (final (b0, c, b2, a0, a2) in filters) {
          gain *= power(b0, c, b2) / power(a0, c, a2);
        }
        if (gain > peak) peak = gain;
      }
    }
    return 10 * math.log(peak) / math.ln10;
  }

  /// A file name as an FFmpeg filter option inside a filter graph: escaped once
  /// for the option (`:`), once more for the graph (`[`, `,`, `;`). Windows'
  /// drive letters, an apostrophe in a user name, brackets in a folder name...
  @visibleForTesting
  static String graphPath(String path) {
    String escape(String s, String special) => s.split('').map((c) => special.contains(c) ? '\\$c' : c).join();
    return escape(escape(path.replaceAll('\\', '/'), "\\':"), "\\'[],;");
  }

  /// An mpv `lavfi` filter whose graph mpv takes as it is, by length (`%n%`):
  /// a bracket in a file name can't end it early.
  static String _lavfi(String label, String graph) => '@$label:lavfi=graph=%${utf8.encode(graph).length}%$graph';

  /// Mono through mpv's own channel conversion (FFmpeg's `pan` is missing from
  /// some libmpv builds): mixed to one channel, then to both sides, each at
  /// half of left plus right, so nothing can clip. For one ear, the copy on
  /// the other side is relabelled as LFE, which mixing back to stereo drops.
  String get _monoChain => [
    '@${switch (mono) {
      MonoAudio.left => 'monoleft',
      MonoAudio.right => 'monoright',
      _ => 'mono',
    }}:format=format=double:channels=mono',
    'format=channels=stereo',
    if (mono == MonoAudio.left || mono == MonoAudio.right) ...[
      'format=channels=3.1',
      mono == MonoAudio.left ? 'format=out-channels=fl-lfe-fc-fr' : 'format=out-channels=lfe-fr-fc-fl',
      'format=channels=stereo',
    ],
  ].join(',');

  /// Virtual speakers at the output's rate, 48 kHz when it follows the song:
  /// `headphone` would otherwise move the whole song to [hrirAsset]'s rate,
  /// with FFmpeg's default resampler. Here mpv converts the song (with the
  /// high-quality resampler), and only the IR is resampled when the rates differ.
  String get _virtualSpeakersChain {
    final rate = outputRate ?? _hrirRate;
    final room = virtualRoom;
    final surround = room != VirtualRoom.stereo;
    // `headphone` lowers by 3 dB per input channel (2, or 8 in the 7.1 room); a resampled IR has rate / 48k more
    // gain. Both rooms play a stereo song as loud.
    final gain = 6.0206 + (surround ? 18 : 0) + 20 * math.log(_hrirRate / rate) / math.ln10 + virtualSpeakerGain;
    final file = surround ? hrir71Path! : hrirPath!;
    final ir = 'amovie=filename=${graphPath(file)}${rate == _hrirRate ? '' : ',aresample=$rate'}';
    final map = surround ? 'FL|FR|FC|LFE|BL|BR|SL|SR' : 'FL|FR';
    return [
      // Any other layout (5.1 with back or side speakers, 6.1, mono) is put into the room's by mpv.
      'format=srate=$rate:channels=${room == VirtualRoom.surround ? '7.1' : 'stereo'}',
      if (room == VirtualRoom.upmix) _lavfi('upmix', upmixFilter),
      _lavfi('hrtf', '$ir[ir];[in][ir]headphone=map=$map:hrir=multich:type=freq:gain=${gain.toStringAsFixed(4)}[out]'),
    ].join(',');
  }

  /// arealtime sleeps in mpv's core thread until each frame is due, so property reads wait up to a
  /// frame (85 ms for FLAC); cut into 256-sample frames first (no padding, samples untouched) they wait ~2 ms.
  /// Needs both filters in Android's libmpv (tool/build_libmpv_android.sh).
  static const directUsbPaceFilter = '@realtime:lavfi=[asetnsamples=n=256:p=0,arealtime]';

  /// The mpv `af` chain. Labels let the signal path name each stage.
  String get filterChain {
    String n(double v) => v.toStringAsFixed(2);
    return [
      // First, Karaoke's stems become the stereo song every later stage expects.
      if (karaokeActive) Karaoke.karaokeFilter(karaokeLevels!.vocals, music: karaokeLevels!.music),
      // Before everything else: what is cut needs no processing.
      if (skipSilenceActive) skipSilenceFilter,
      // A pitch shift: mpv plays faster or slower by the pitch (see [mpvSpeed]); this undoes the tempo part.
      if (effectivePitch != 0) '@pitch:scaletempo=scale=${(1 / math.pow(2, effectivePitch / 12)).toStringAsFixed(6)}',
      // First: room correction applies to the signal as a whole.
      if (convolutionActive)
        _lavfi(
          'convolution',
          'amovie=filename=${graphPath(impulsePath!)}[ir];[in][ir]afir${convolutionGain == 0 ? '' : ',volume=volume=${n(convolutionGain)}dB'}[out]',
        ),
      // The equalizer's A/B side with it bypassed gets a gain of its own to match the other's loudness.
      if (abBypass && abTrim < 0) '@abtrim:lavfi=[volume=volume=${n(abTrim)}dB]',
      if (preamp < 0) '@preamp:lavfi=[volume=volume=${n(preamp)}dB]',
      if (eqActive)
        '@eq:lavfi=[${bands.where((b) => b.gain.abs() > 0.05).map((b) => 'equalizer=f=${n(b.frequency)}:t=q:w=${n(b.q)}:g=${n(b.gain)}').join(',')}]',
      if (pluginsActive) _lavfi('plugins', 'ladspa=file=${graphPath(pluginBridge!)}:plugin=riflay_carla'),
      if (virtualSpeakersActive) _virtualSpeakersChain,
      if (crossfeedActive)
        '@crossfeed:lavfi=[crossfeed=strength=${n(0.1 + crossfeed * 0.6)}:range=${n(crossfeedRange)}]',
      // After the stereo stages: what's left is one channel.
      if (monoActive) _monoChain,
      // After every stereo-only stage (it makes a third channel), before the gain stages.
      if (bassManagementActive) _lavfi('bass', bassManagementFilter(bassCrossover)),
      // After the stages that add gain, so none can clip what it lowered.
      if (_volumeActive) '@volume:lavfi=[volume=volume=${_volume.toStringAsFixed(6)}:precision=double]',
      // Past the volume: at a lower level nothing reaches full scale, and it has nothing to do.
      // `latency` keeps its look-ahead from delaying the song and lets it hand on the song's
      // last milliseconds at the end (gapless); `level=0`, or it would raise everything to the limit.
      if (truePeakLimiterActive)
        _truePeakChain
      else if (clipGuardActive || headroomLimiterActive)
        '@limiter:lavfi=[alimiter=limit=1:level=0:latency=1]',
      if (visualizerActive) _currentVisualizerFilter,
      // Float output for mpv's volume (lossless: the system mixer works in float anyway).
      if (_volumeAtOutput) '@output:format=format=double',
      // Last, Direct USB: mpv's pcm output has no clock, so without this mpv holds its lock through each ~1.4 s
      // write into the full pipe and every property read stalls. arealtime hands the samples on untouched at the
      // song's own pace, and the pipe stays near empty.
      if (directUsbActive) directUsbPaceFilter,
    ].join(',');
  }

  /// A DAC was plugged in or pulled out: bit-perfect starts or stops with it.
  void _onUsb() {
    notifyListeners();
    if (bitPerfectWanted) _changed(reopenOutput: true).ignore();
  }

  StreamSubscription<AudioParams>? _paramsSub;
  StreamSubscription<AudioParams>? _channelsSub;
  Future<void> _mixerBusy = Future.value();

  /// Android bit-perfect: sets the DAC's mixer attributes to what the playing song needs, and
  /// returns whether that changed (the output must then reopen). It reads the decoded format from mpv
  /// because a song's rate is only known once it is open.
  Future<bool> _syncMixer(NativePlayer p) async {
    final before = _mixer;
    final dac = usb.device;
    MixerChoice? choice;
    // Direct USB reaches the DAC by itself: Android's mixer attributes stay as they are.
    if (bitPerfect && dac != null && !directUsbActive) {
      final rate = int.tryParse(await _read(p, 'audio-params/samplerate')) ?? 0;
      if (rate == 0) return false; // nothing decoded yet: the next song's parameters call again
      final bits = SignalPath.bitsOf(await _read(p, 'audio-params/format')) ?? 32;
      choice = chooseMixer(dac.formats, rate: rate, bits: bits);
      if (choice != null && !await usb.prefer(choice.format)) choice = null;
    }
    if (choice == null) await usb.clear();
    _mixer = choice;
    return choice != before;
  }

  /// Reopens mpv's audio output, and keeps the song where it was. A reopen drops what was already
  /// handed to the old output (and when the new one can't open, the playback clock is off too),
  /// so the song would jump ahead by a buffer's worth, or a paused one would creep on. If it did,
  /// seek back to where it should be: a short dropout, never another place or another song.
  Future<void> _reloadOutput(NativePlayer p) async {
    Future<double?> time() async => double.tryParse(await _read(p, 'time-pos'));
    final song = await _read(p, 'playlist-pos');
    final before = await time();
    final paused = await _read(p, 'pause') == 'yes';
    final speed = double.tryParse(await _read(p, 'speed')) ?? 1;
    final clock = Stopwatch()..start();
    await p.command(['ao-reload']);
    if (before == null || song.isEmpty) return;
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (_disposed || !identical(_native, p) || await _read(p, 'playlist-pos') != song) return;
    final expected = before + (paused ? 0 : clock.elapsedMilliseconds / 1000 * speed);
    final now = await time();
    if (now != null && (now - expected).abs() > 0.5) {
      await p.command(['seek', expected.toStringAsFixed(3), 'absolute+exact']);
    }
  }

  /// Each song that opens may need other mixer attributes (its rate), so follow what mpv decodes.
  void _followSong(Player player, NativePlayer p) {
    // Virtual speakers' room follows the song's channels: a 5.1 song after a stereo one gets the 7.1 room.
    _channelsSub?.cancel();
    _channelsSub = player.stream.audioParams.listen((a) {
      final n = a.channelCount;
      final rate = a.sampleRate;
      if ((n == null || n <= 0 || n == sourceChannels) && (rate == null || rate <= 0 || rate == sourceRate)) return;
      final before = filterChain;
      if (n != null && n > 0) sourceChannels = n;
      if (rate != null && rate > 0) sourceRate = rate;
      if (filterChain != before && !_disposed && identical(_native, p)) {
        _setChain(p).catchError((Object e) => debugPrint('Virtual speakers\' room: $e'));
      }
    });
    if (!Host.isAndroid) return;
    _paramsSub?.cancel();
    _paramsSub = player.stream.audioParams.listen((_) {
      _mixerBusy = _mixerBusy
          .then((_) async {
            if (_disposed || !identical(_native, p)) return;
            if (await _syncMixer(p)) {
              await _applyProps(p);
              await _reloadOutput(p);
            }
          })
          .catchError((Object e) => debugPrint('Following the song\'s format failed: $e'));
    });
  }

  Future<void> _applyAll(Player player) async {
    if (player.platform case final NativePlayer p) {
      _followSong(player, p);
      if (Host.isAndroid) _defaultAo ??= await _read(p, 'ao');
      // A level sent to the running filter is lost when the next song's filters
      // are built from `af`, and the song would start at the old level. Before a
      // song loads (no filters run then), `af` gets the current one. That also puts
      // the chain in place if the first song loads before [_applyProps] is done.
      _chainSent = null; // a new mpv: its `af` is empty
      // just_audio loads the first song without waiting for this setup, and mpv takes the
      // output's settings (device, exclusive mode, rate, buffer) when the song opens it:
      // the song waits here until they are in.
      final applied = Completer<void>();
      p.onLoadHooks.add(() async {
        await applied.future;
        _visualizerFormat = null;
        await _scannedGain(p);
        if (hasRoutePicker) await _matchRate(p);
        if (_chainSent != filterChain) await _setChain(p);
      });
      try {
        await refreshDevices(p);
        await _applyProps(p);
      } finally {
        applied.complete();
      }
    }
  }

  /// A file without ReplayGain tags is leveled by the gain measured from its sound ([AudioAnalysis]), a YouTube
  /// stream by YouTube's own loudness measurement ([YoutubeAudioSource.gainOf]); mpv takes either as its fallback.
  /// Anything else keeps 0 dB.
  Future<void> _scannedGain(NativePlayer p) async {
    _streamGainSub?.cancel();
    _levelingStream = false;
    _levelingGain = null;
    if (effectiveLeveling == VolumeLeveling.off) return;
    try {
      final path = await _read(p, 'path');
      final videoId = streamVideoId(path);
      double? gain;
      if (videoId != null) {
        _levelingStream = true;
        gain = YoutubeAudioSource.gainOf(videoId);
        // A stream is mostly looked up when mpv opens it, after this hook: its gain follows then. mpv applies a
        // changed fallback at once.
        if (gain == null) {
          _streamGainSub = YoutubeAudioSource.resolved.where((id) => id == videoId).take(1).listen((_) async {
            final later = YoutubeAudioSource.gainOf(videoId);
            if (later == null || _disposed || !identical(_native, p) || await _read(p, 'path') != path) return;
            _levelingGain = later;
            await p.setProperty('replaygain-fallback', later.toStringAsFixed(2));
          });
        }
      } else if (path.isNotEmpty && !path.contains('://')) {
        gain = AudioAnalysis.gainFor(path);
      }
      _levelingGain = gain;
      await p.setProperty('replaygain-fallback', (gain ?? 0).toStringAsFixed(2));
    } catch (e) {
      debugPrint('Measured leveling: $e');
    }
  }

  StreamSubscription<String>? _streamGainSub;
  bool _levelingStream = false;
  double? _levelingGain;

  /// The YouTube video behind an mpv path: a stream just_audio serves from its local proxy, with the song as
  /// the source's tag.
  @visibleForTesting
  static String? streamVideoId(String path) {
    final uri = Uri.tryParse(path);
    if (uri == null || !const {'127.0.0.1', 'localhost'}.contains(uri.host) || !uri.path.startsWith('/id/')) {
      return null;
    }
    return switch (Media(path).extras?['riflayTag']) {
      final model.Track t => t.videoId,
      _ => null,
    };
  }

  /// iOS: before a song opens the output, asks the session for the song's rate (or the fixed output
  /// rate), so a USB DAC switches to it instead of iOS's mixer resampling everything to 48 kHz.
  /// Only a request: the speaker and most Bluetooth keep their own rate, and [route] says which.
  Future<void> _matchRate(NativePlayer p) async {
    try {
      final rate = preferredRate(outputRate: outputRate, songRate: await _headerRate(await _read(p, 'path')));
      if (rate != null) route = await _iosRoute.prefer(rate) ?? route;
      notifyListeners();
    } catch (e) {
      debugPrint('Matching the output rate failed: $e');
    }
  }

  static Future<int?> _headerRate(String path) async {
    if (path.isEmpty || path.startsWith('http')) return null;
    try {
      final f = await File(path).open();
      try {
        return parseSourceRate(await f.read(64 * 1024));
      } finally {
        await f.close();
      }
    } catch (_) {
      return null;
    }
  }

  /// What [_applyProps] last wrote, and to which player.
  NativePlayer? _propsSentTo;
  Map<String, String> _propsSent = const {};

  /// Whether the volume moved between mpv's volume and the filter
  /// ([_volumeAtOutput]): the output must then reopen, in float or back in the song's format.
  Future<bool> _applyProps(NativePlayer p) async {
    final opened = await _outputDevice();
    // Another device than before (a DAC pulled out: the default output): the player keeps a volume for each.
    if (opened != _openedDevice && _openedDevice != null) scheduleMicrotask(notifyListeners);
    _openedDevice = opened;
    final props = <String, String>{
      // media_kit turns on mpv's disk cache, which fails ("Failed to create file
      // cache") without a writable cache dir. Audio needs no more than the RAM cache.
      'cache-on-disk': 'no',
      // Seeking back a few seconds stays instant; further back re-reads the file.
      'demuxer-max-bytes': '${JustAudioMediaKit.bufferSize}',
      // Keep enough recent audio for small seeks without reducing forward read-ahead.
      'demuxer-max-back-bytes': '${1 << 20}',
      // Smooth over brief stalls from remote lossless sources such as Monochrome.
      'cache': 'yes',
      'cache-secs': '20',
      'network-timeout': _networkTimeout,
      'cache-pause': 'yes',
      'cache-pause-wait': '2',
      'gapless-audio': gapless ? 'weak' : 'no',
      'prefetch-playlist': gapless ? 'yes' : 'no',
      'replaygain': effectiveLeveling.mpv,
      'replaygain-preamp': effectiveLeveling == VolumeLeveling.off ? '0' : (levelingTarget + 18).toString(),
      'replaygain-clip': 'no',
      'replaygain-fallback': '0',
      // A pitch shift moves the pitch with the speed on purpose (the `@pitch` filter fixes the tempo); otherwise
      // mpv keeps the pitch while the tempo changes.
      'audio-pitch-correction': effectivePitch == 0 && !(varispeed && tempoPitchActive) ? 'yes' : 'no',
      // An output that can't open (busy device, a format or exclusive mode it can't take) must not
      // end the song: with no audio output mpv treats an audio file as finished and moves on to the
      // next one. The null output keeps it going, silently and in time, from the same place.
      'audio-fallback-to-null': 'yes',
      // A downloaded music video plays as sound: its picture is neither decoded nor shown here.
      'vid': 'no',
      // Android, Direct USB: the decoded song goes into the pipe DirectUsb.kt reads, a WAV header for each
      // stream so it knows the format, at the song's own rate and depth (see bitPerfect). Otherwise mpv's own.
      // The pipe first: switching `ao` may reopen the output at once, and it must open the pipe, not a file.
      if (Host.isAndroid) ...{
        'ao-pcm-file': directUsbActive ? directUsb.fifo! : '',
        'ao-pcm-waveheader': 'yes',
        'ao': directUsbActive ? 'pcm' : (_defaultAo ?? ''),
      },
      'audio-buffer': buffer.seconds.toString(),
      'audio-spdif': passthroughActive ? passthroughCodecs : '',
      'af': filterChain,
      'audio-device': _openedDevice!,
      // The app's name in the Linux mixers (PulseAudio / PipeWire); mpv's default is "mpv".
      'audio-client-name': 'Riflay',
      // macOS, shared: in bit-perfect mode the DAC follows each song's rate, so Core Audio's mixer
      // doesn't resample (Exclusive mode takes the device's own format anyway).
      if (Host.isMacOS) 'coreaudio-change-physical-format': bitPerfect ? 'yes' : 'no',
      'audio-exclusive': exclusiveOutput ? 'yes' : 'no',
      'audio-samplerate': _mixer != null
          ? '${_mixer!.format.rate}'
          : bitPerfect
          ? '0'
          : '${outputRate ?? await _systemMixerRate() ?? 0}',
      // Android bit-perfect: the exact format of the mixer attributes, so the track matches them. Only then: mpv
      // takes no "no" (its own default, the song's format) nor packed `s24`, and a song loaded with either fails
      // ("unknown format name"). Direct USB gets each song in its own format.
      if (Host.isAndroid && !directUsbActive && _mixer != null) 'audio-format': _mixer!.format.mpvFormat,
      // Only used when the rate has to change; keeps the default otherwise.
      'audio-swresample-o': await _swresampleOptions(),
      // 100 where the filter applies the volume: mpv must not scale samples too.
      'volume': _mpvVolume,
      ..._extraMpvOptions,
    };
    // Only what changed: each write of an output option (device, rate, format, buffer, exclusive...) makes
    // mpv rebuild the sound output, even with the same value, and a streamed song is read again for it.
    // The filters and the volume go every time: other code changes them in between.
    final sent = identical(_propsSentTo, p) ? _propsSent : const <String, String>{};
    for (final e in props.entries) {
      if (e.key != 'af' && e.key != 'volume' && sent[e.key] == e.value) continue;
      await p.setProperty(e.key, e.value);
    }
    _propsSentTo = p;
    _propsSent = props;
    _chainSent = props['af'];
    if (props['af'] case final chain?) _chainGiven(p, chain);
    _chainSetAt = DateTime.now();
    final moved = _volumeAtOutputApplied != null && _volumeAtOutputApplied != _volumeAtOutput;
    _volumeAtOutputApplied = _volumeAtOutput;
    return moved;
  }

  /// Why crossfade can't run with the current output, in plain words; null when it can.
  /// Two players would fight over a DAC held for one, and a crossfade changes the samples.
  String? get crossfadeBlock =>
      CrossfadeRules.blockedNote(bitPerfect: bitPerfect, direct: bypassesMixer || exclusiveOutput);

  /// Crossfade is on and the output allows it.
  bool get crossfadeActive => crossfade && crossfadeBlock == null;

  // Two factors on top of the volume the user set: the crossfade's and the sleep timer's.
  // Neither touches [_volume], so each leaves the volume exactly as it found it.
  double _crossGain = 1;
  double _sleepGain = 1;
  double get _fade => _crossGain * _sleepGain;

  /// The main player's share of the volume during a crossfade (0-1).
  Future<void> setCrossGain(double gain) {
    _crossGain = gain.clamp(0.0, 1.0);
    return _applyFade();
  }

  /// The sleep timer's fade-down (0-1). Not used in bit-perfect mode, which leaves the samples alone.
  Future<void> setSleepGain(double gain) {
    _sleepGain = bitPerfect ? 1 : gain.clamp(0.0, 1.0);
    return _applyFade();
  }

  Future<void> _applyFade() async {
    // A DSD stream is held at 100%: scaling it would destroy it.
    if (_dop != null) return;
    try {
      if (_native case final p?) await p.setProperty('volume', _mpvVolume);
      await _applySecondaryVolume();
    } catch (e) {
      debugPrint('Applying a fade failed: $e');
    }
  }

  // The crossfade's second player: a plain libmpv with the same settings as the main one.
  Player? _secondary;
  double _secondaryGain = 0;

  NativePlayer? get _secondaryNative => switch (_secondary?.platform) {
    final NativePlayer p => p,
    _ => null,
  };

  /// The next player just_audio creates is the crossfade's, not the app's.
  void expectSecondaryPlayer() {
    _secondaryWanted = true;
    JustAudioMediaKit.secondaryRequestedAt = DateTime.now();
  }

  /// A second player is wanted and not yet closed. A player created after [releaseSecondary] (a load that was
  /// still going when the crossfade dropped it) is not used: it would stand in for the live one.
  bool _secondaryWanted = false;

  /// The second player is created (or the attempt failed): the next one is the app's again.
  void secondaryPlayerRequested() => JustAudioMediaKit.secondaryRequestedAt = null;

  Future<void> _applySecondary(Player player) async {
    if (!_secondaryWanted) return;
    _secondary = player;
    _secondaryGain = 0;
    if (player.platform case final NativePlayer p) {
      final applied = Completer<void>();
      p.onLoadHooks.add(() => applied.future);
      try {
        final props = <String, String>{
          'cache-on-disk': 'no',
          'demuxer-max-bytes': '${JustAudioMediaKit.bufferSize}',
          'demuxer-max-back-bytes': '${2 << 20}',
          'cache': 'yes',
          'cache-secs': '30',
          'network-timeout': _networkTimeout,
          'cache-pause': 'yes',
          'cache-pause-wait': '2',
          'gapless-audio': 'no',
          'prefetch-playlist': 'no',
          'replaygain': effectiveLeveling.mpv,
          'replaygain-preamp': effectiveLeveling == VolumeLeveling.off ? '0' : (levelingTarget + 18).toString(),
          'replaygain-clip': 'no',
          'replaygain-fallback': '0',
          'audio-fallback-to-null': 'yes',
          'vid': 'no',
          'audio-buffer': buffer.seconds.toString(),
          'af': filterChain,
          'audio-device': _openedDevice ?? device,
          'audio-client-name': 'Riflay',
          'audio-exclusive': 'no',
          'audio-samplerate': '${outputRate ?? await _systemMixerRate() ?? 0}',
          'audio-swresample-o': await _swresampleOptions(),
          'volume': '0',
        };
        for (final e in props.entries) {
          await p.setProperty(e.key, e.value);
        }
      } catch (e) {
        debugPrint('Setting up the crossfade player failed: $e');
      } finally {
        applied.complete();
      }
    }
  }

  /// The second player's share of the volume (0-1), on top of the volume the user set.
  Future<void> setSecondaryGain(double gain) {
    _secondaryGain = gain.clamp(0.0, 1.0);
    return _applySecondaryVolume();
  }

  Future<void> _applySecondaryVolume() async {
    final p = _secondaryNative;
    if (p == null) return;
    final level = _volumeAtOutput ? _volume : 1.0;
    final volume = (100 * math.pow(level * _secondaryGain * _sleepGain, 1 / 3)).toStringAsFixed(6);
    // A player that is being closed may never answer: the fade must not wait for it.
    await p.setProperty('volume', volume).timeout(_secondaryTimeout, onTimeout: () {});
  }

  static const _secondaryTimeout = Duration(seconds: 2);

  /// Seconds into the file, from mpv's own clock; null when it has none yet.
  static Future<double?> _clock(NativePlayer? p) async {
    if (p == null) return null;
    // A second player that is being closed may never answer (then there is no clock).
    final at = await p.getProperty('time-pos').timeout(_secondaryTimeout, onTimeout: () => '');
    return double.tryParse(at);
  }

  Future<double?> mainTimePos() => _clock(_native);

  /// What the main player has open (a file's path or a stream's address), for decoding the same song again.
  Future<String?> mainPath() async {
    final path = await _native?.getProperty('path').timeout(_secondaryTimeout, onTimeout: () => '');
    return path == null || path.isEmpty ? null : path;
  }

  /// Which song plays: changes when another one starts (see [_songKey]).
  String get songKey => _songKey;
  Future<double?> secondaryTimePos() => _clock(_secondaryNative);

  Future<void> secondarySeek(double seconds) async {
    await _secondaryNative
        ?.command(['seek', seconds.toStringAsFixed(3), 'absolute+exact'])
        .timeout(_secondaryTimeout, onTimeout: () {});
  }

  void releaseSecondary() {
    _secondary = null;
    _secondaryWanted = false;
  }

  /// An mpv property of the main or the crossfade's player, for tests.
  @visibleForTesting
  Future<String?> debugProperty(String name, {bool secondary = false}) async =>
      (secondary ? _secondaryNative : _native)?.getProperty(name);

  /// The mpv device to open. On Linux, bit-perfect mode goes straight to the
  /// sound card behind the chosen output (the system mixer would resample),
  /// and a direct card is first taken over from PipeWire.
  Future<String> _outputDevice() async {
    // The chosen output is unplugged (e.g. a USB DAC): forcing it gives no sound
    // at all, so play through the system default until it's back. The choice is
    // kept; [refreshDevices] runs for every new player, so it returns by itself.
    final listed = devices.length > 1; // the list failed to load otherwise
    if (device != 'auto' && listed && !devices.any((d) => d.name == device)) {
      _releaseCard();
      _setDeviceError(tr.outputNotConnected);
      return 'auto';
    }
    if (!LinuxAlsa.supported) return device;
    var target = device;
    if (bitPerfect && LinuxAlsa.byMpvName(device) == null) {
      // Already holding the card: keep it. (While it's held, PipeWire's default
      // output is some other card, so asking again would pick the wrong one.)
      final held = _reservation == null ? null : _heldTarget;
      final hw = held == null ? await _behind(device) : null;
      target = held ?? hw?.mpvName ?? device;
    }
    final card = LinuxAlsa.byMpvName(target);
    if (card == null) {
      _releaseCard();
      _setDeviceError(null);
      return target;
    }
    if (_reservation?.card == card.card) return target;
    _releaseCard();
    final got = await CardReservation.acquire(card.card);
    if (_disposed) {
      got?.release(); // closed while waiting: don't leave the card held
      return target;
    }
    _reservation = got;
    _heldTarget = got == null ? null : target;
    if (_reservation == null) {
      _setDeviceError(tr.cardBusy(card.name));
      return device == target ? 'auto' : device;
    }
    _setDeviceError(null);
    return target;
  }

  void _setDeviceError(String? e) {
    if (deviceError == e) return;
    deviceError = e;
    notifyListeners();
  }

  void _releaseCard() {
    _reservation?.release().ignore();
    _reservation = null;
    _behindCache.clear(); // the card's output comes back under a new id
  }

  final _behindCache = <String, (DateTime, AlsaOutput?)>{};

  /// The card behind a mixer output (`auto`, `pipewire/<node>`), cached briefly:
  /// asking PipeWire spawns a process, and this runs on every settings change.
  Future<AlsaOutput?> _behind(String mpvDevice) async {
    final hit = _behindCache[mpvDevice];
    if (hit != null && DateTime.now().difference(hit.$1) < const Duration(seconds: 10)) return hit.$2;
    final node = switch (mpvDevice) {
      'auto' || 'pipewire' || 'pulse' => null,
      final d when d.startsWith('pipewire/') => d.substring('pipewire/'.length),
      final d when d.startsWith('pulse/') => d.substring('pulse/'.length),
      _ => null,
    };
    final out = await LinuxAlsa.behind(node);
    _behindCache[mpvDevice] = (DateTime.now(), out);
    return out;
  }

  bool _disposed = false;

  @override
  void dispose() {
    _meterSoon?.cancel();
    _disposed = true;
    LayoutPrefs.instance.removeListener(_onLayoutChanged);
    _visualizerTimer?.cancel();
    visualizerLevels.dispose();
    _streamGainSub?.cancel();
    _channelsSub?.cancel();
    _paramsSub?.cancel();
    if (Host.isAndroid) usb.clear().ignore();
    _chainSync?.cancel();
    _projectWatch?.cancel();
    _releaseCard();
    super.dispose();
  }

  static String? _resamplerOptions;

  /// libswresample's options for SoX's resampler (see [_hqResampler]).
  @visibleForTesting
  static const soxrOptions = 'resampler=soxr,precision=28,cutoff=0.95';

  /// SoX's resampler (or libswresample's best) with TPDF dither, for converting a file outside playback (a FLAC
  /// made without ffmpeg), whatever the playback switch says.
  static Future<String> hqResamplerOptions() async => '${await _hqResampler()},dither_method=triangular_hp';

  /// What mpv's converter is told: the high-quality resampler (when on), and always TPDF dither, which only acts
  /// where the sound loses bits (a 16-bit output after the equalizer or the volume): rounding to 16 bits without
  /// it leaves distortion that follows the music; with it, a steady hiss far below hearing. Bit-perfect playback
  /// at 100% converts nothing, so it is never dithered.
  Future<String> _swresampleOptions() async =>
      [if (hqResamplerActive) await _hqResampler(), 'dither_method=${dither.swresample}'].join(',');

  /// Linux, through PipeWire: the one rate PipeWire runs at, so Riflay's resampler converts to it rather than
  /// PipeWire's (see [LinuxAlsa.pipewireFixedRate]). Null elsewhere, with the resampler off, or when PipeWire
  /// follows each song's rate. Asked once a minute at most: it spawns a process, and runs on settings changes.
  Future<int?> _systemMixerRate() async {
    if (!LinuxAlsa.supported || bypassesMixer || !hqResamplerActive) return null;
    final at = _mixerRateAt;
    if (at != null && DateTime.now().difference(at) < const Duration(minutes: 1)) return _mixerRate;
    _mixerRateAt = DateTime.now();
    return _mixerRate = await LinuxAlsa.pipewireFixedRate();
  }

  int? _mixerRate;
  DateTime? _mixerRateAt;

  /// SoX's resampler where libswresample was built with it, otherwise
  /// libswresample's own filter at its highest quality settings.
  ///
  /// SoX's passband is widened (`cutoff=0.95`): its default rolls the top octave off (-8.5 dB at 20 kHz from
  /// 44.1 kHz to 48 kHz), more than PipeWire's own resampler. At 0.95 it is flat to 21 kHz, its distortion stays
  /// near -150 dB and what lies above the new rate's limit still stays out (-150 dB, where PipeWire lets a 25 kHz
  /// tone of a 96 kHz file through at -96 dB). Measured with test tones through mpv; see test/resampler_test.dart.
  static Future<String> _hqResampler() async {
    if (_resamplerOptions != null) return _resamplerOptions!;
    var soxr = false;
    if (Host.isLinux) {
      try {
        final r = await Process.run('ffmpeg', ['-hide_banner', '-buildconf']);
        soxr = (r.stdout as String).contains('--enable-libsoxr');
      } catch (_) {}
    }
    return _resamplerOptions = soxr ? soxrOptions : 'filter_size=64,phase_shift=10,cutoff=0.97,linear_interp=1';
  }

  /// The resampler that is used whenever a rate change is needed.
  static String get resamplerName =>
      (_resamplerOptions ?? '').contains('soxr') ? 'SoX (VHQ)' : 'libswresample (high quality)';

  Future<void> refreshDevices([NativePlayer? player]) async {
    final p = player ?? _native;
    if (p == null) return;
    try {
      final raw = await p.getProperty('audio-device-list');
      final list = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
      devices = _usable([for (final d in list) (d['name'] as String, d['description'] as String? ?? '')]);
      if (LinuxAlsa.supported) {
        // mpv lists few raw cards (often not USB DACs); the kernel lists them all.
        devices = [
          ...devices.where((d) => !d.name.startsWith('alsa/')),
          for (final o in LinuxAlsa.outputs()) OutputDevice(o.mpvName, o.name, direct: true),
        ];
      }
      notifyListeners();
    } catch (e) {
      debugPrint('audio-device-list: $e');
    }
  }

  /// Hides mpv's plumbing entries (ALSA plugins, duplicate PulseAudio
  /// mirrors of PipeWire nodes...) and marks direct hardware outputs.
  static List<OutputDevice> _usable(List<(String, String)> all) {
    final hasPipewire = all.any((d) => d.$1.startsWith('pipewire/'));
    final out = <OutputDevice>[OutputDevice('auto', tr.systemDefault)];
    for (final (name, desc) in all) {
      if (!name.contains('/')) continue; // "pipewire", "alsa", "jack": just "default of this API"
      final api = name.split('/').first;
      if (api == 'pulse' && hasPipewire) continue;
      if (api == 'alsa') {
        final hw = RegExp(r'^alsa/(front|iec958|hdmi):').hasMatch(name);
        if (!hw) continue;
        out.add(OutputDevice(name, desc.split('/').first, direct: true));
        continue;
      }
      out.add(OutputDevice(name, desc, direct: api == 'asio'));
    }
    return out;
  }

  static final _bitsCache = <String, int?>{};

  /// Reads the stored bit depth from a FLAC / WAV / AIFF / WavPack / APE / ALAC header. mpv only
  /// reports the decoder's sample format, which pads 24-bit into 32.
  static Future<int?> sourceBitsOf(String path) async {
    if (path.isEmpty || path.startsWith('http')) return null;
    try {
      final f = await File(path).open();
      try {
        final head = await f.read(64 * 1024);
        final bits = parseSourceBits(head);
        if (bits != null) return bits;
        // MP4 files often keep their index (with ALAC's bit depth) at the end.
        final length = await f.length();
        if (length <= head.length) return null;
        await f.setPosition((length - 512 * 1024).clamp(0, length));
        return parseSourceBits(await f.read(512 * 1024));
      } finally {
        await f.close();
      }
    } catch (_) {
      return null;
    }
  }

  /// Stored PCM bit depth from a bounded file header, when the format exposes it.
  static int? parseSourceBits(Uint8List b) {
    String tag(int at) => at + 4 <= b.length ? String.fromCharCodes(b.sublist(at, at + 4)) : '';
    int le32(int at) => b[at] | b[at + 1] << 8 | b[at + 2] << 16 | b[at + 3] << 24;
    int be32(int at) => b[at] << 24 | b[at + 1] << 16 | b[at + 2] << 8 | b[at + 3];
    if (tag(0) == 'fLaC' && b.length > 22) {
      // STREAMINFO follows the 4-byte block header; bits-per-sample − 1 straddles bytes 12–13.
      return (((b[8 + 12] & 0x01) << 4) | (b[8 + 13] >> 4)) + 1;
    }
    if (tag(0) == 'RIFF' && tag(8) == 'WAVE') {
      for (var at = 12; at + 8 <= b.length;) {
        final size = le32(at + 4);
        if (tag(at) == 'fmt ' && at + 24 <= b.length) return b[at + 22] | b[at + 23] << 8;
        at += 8 + size + (size & 1);
      }
    }
    int le16(int at) => b[at] | b[at + 1] << 8;
    if (tag(0) == 'wvpk' && b.length >= 32) {
      // WavPack block header: flags at 24, bytes per sample − 1 in the low two bits.
      final flags = le32(24);
      return flags & 0x80 != 0 ? 32 : ((flags & 3) + 1) * 8;
    }
    if (tag(0) == 'MAC ' && b.length >= 64) {
      // Monkey's Audio ≥ 3.98: descriptor, then the header with the bit depth at +16.
      final version = le16(4);
      if (version >= 3980) {
        final header = le32(8);
        if (header + 18 <= b.length) return le16(header + 16);
      } else {
        // Older files: flags at 6 (8-bit / 24-bit), 16-bit otherwise.
        final flags = le16(6);
        return flags & 0x1 != 0
            ? 8
            : flags & 0x8 != 0
            ? 24
            : 16;
      }
    }
    // ALAC in MP4: the "alac" magic cookie inside the sample description.
    for (var at = b.indexOfAlac(); at >= 0 && at + 21 < b.length; at = b.indexOfAlac(at + 4)) {
      // The sample entry is named "alac" too; the cookie is the nested one: size, "alac", version/flags,
      // frameLength(4), compatibleVersion(1), bitDepth(1).
      if (tag(at + 4) == 'alac' && be32(at) == 36) return b[at + 4 + 4 + 4 + 4 + 1];
    }
    if (tag(0) == 'FORM' && (tag(8) == 'AIFF' || tag(8) == 'AIFC')) {
      for (var at = 12; at + 8 <= b.length;) {
        final size = be32(at + 4);
        if (tag(at) == 'COMM' && at + 16 <= b.length) return b[at + 14] << 8 | b[at + 15];
        at += 8 + size + (size & 1);
      }
    }
    return null;
  }

  /// An mpv property as text, empty when mpv has none.
  static Future<String> _read(NativePlayer p, String key) async {
    try {
      return await p.getProperty(key, waitForInitialization: false);
    } catch (_) {
      return '';
    }
  }

  /// What Detail stats shows beside [signalPath]: seconds of the song read
  /// ahead of the playhead, the ReplayGain tag leveling applies ("-7.50 dB"),
  /// the decoder's full name ("Opus (Opus Audio Codec)"), the file's size and
  /// how fast mpv is reading it now (bytes per second).
  Future<NerdStats> nerdStats() async {
    final p = _native;
    if (p == null) return const NerdStats();
    // Direct USB: once per song, like [signalPath] (each read waits on mpv's paced core, ~80 ms measured).
    if (directUsbActive) {
      final song = _songKey;
      final kept = _directUsbNerd;
      if (kept != null && kept.song == song && song.isNotEmpty) return kept.stats;
      final stats = await _readNerdStats(p);
      _directUsbNerd = (song: song, stats: stats);
      return stats;
    }
    return _readNerdStats(p);
  }

  Future<NerdStats> _readNerdStats(NativePlayer p) async {
    final values = await readMpvSnapshot(p, [
      if (!directUsbActive) ...['audio-codec', 'file-size', 'cache-speed'],
      'metadata/by-key/REPLAYGAIN_TRACK_GAIN',
      if (effectiveLeveling == VolumeLeveling.album) 'metadata/by-key/REPLAYGAIN_ALBUM_GAIN',
      'demuxer-cache-duration',
    ]);
    Future<String> g(String k) async => values[k] ?? '';
    // Direct USB: every read waits on mpv's paced core (see signalPath), so only what is needed once a second.
    final more = !directUsbActive;
    final codecName = more ? await g('audio-codec') : '';
    final fileSize = more ? int.tryParse(await g('file-size')) : null;
    final readSpeed = more ? int.tryParse(await g('cache-speed')) : null;
    final track = await g('metadata/by-key/REPLAYGAIN_TRACK_GAIN');
    final gain = switch (effectiveLeveling) {
      VolumeLeveling.off => '',
      VolumeLeveling.track => track,
      // mpv falls back to the track's gain where the album has none.
      VolumeLeveling.album => switch (await g('metadata/by-key/REPLAYGAIN_ALBUM_GAIN')) {
        '' => track,
        final album => album,
      },
    };
    return NerdStats(
      buffered: double.tryParse(await g('demuxer-cache-duration')),
      gain: gain.isEmpty ? null : gain,
      codecName: codecName.isEmpty ? null : codecName,
      fileSize: fileSize,
      readSpeed: readSpeed,
    );
  }

  /// The song playing, from media_kit's state in Dart (no mpv read): its place in the playlist and its address.
  String get _songKey {
    final list = _player?.state.playlist;
    if (list == null || list.index < 0 || list.index >= list.medias.length) return '';
    return '${list.index} ${list.medias[list.index].uri}';
  }

  /// Direct USB: [nerdStats] of the song playing, read once.
  ({String song, NerdStats stats})? _directUsbNerd;

  /// Direct USB: the signal path of the song playing, read once (see [signalPath]).
  ({NativePlayer player, String file, SignalPath path})? _directUsbSignal;

  /// For measuring and debugging: mpv options set over Riflay's own, from `RIFLAY_MPV_OPTIONS`
  /// (`name=value;name=value`, e.g. `pipewire-buffer=170`). Empty when it isn't set.
  static final Map<String, String> _extraMpvOptions = {
    for (final o in (Host.environment['RIFLAY_MPV_OPTIONS'] ?? '').split(';'))
      if (o.contains('=')) o.substring(0, o.indexOf('=')).trim(): o.substring(o.indexOf('=') + 1).trim(),
  };

  /// The latest [signalPath] read and when it started. Off with `RIFLAY_NO_SHARED_SIGNAL_PATH`: every caller reads.
  static const _shareSignalPath = !bool.fromEnvironment('RIFLAY_NO_SHARED_SIGNAL_PATH');
  Future<SignalPath?>? _sharedPath;
  DateTime _sharedPathAt = DateTime(0);
  NativePlayer? _sharedPathPlayer;

  /// A changed setting changes the path at once: the next read is a fresh one, not the shared read from before it.
  @override
  void notifyListeners() {
    _sharedPath = null;
    super.notifyListeners();
  }

  /// One read of the live signal path, or null when nothing is playing.
  ///
  /// One read shared by everyone who asks within a second: the quality badge, Signal path, Detail stats and the
  /// Discord presence each poll once a second. Native reads are batched on a worker isolate, so waiting on mpv
  /// never blocks the sheet's animation or scrolling.
  Future<SignalPath?> signalPath() {
    if (!_shareSignalPath) return _signalPathNow();
    final now = DateTime.now();
    final shared = _sharedPath;
    // A new player (a new song, or the settings rebuilt it) has a path of its own.
    final player = _native;
    if (shared != null &&
        identical(player, _sharedPathPlayer) &&
        now.difference(_sharedPathAt) < const Duration(milliseconds: 900)) {
      return shared;
    }
    _sharedPathAt = now;
    _sharedPathPlayer = player;
    return _sharedPath = _signalPathNow();
  }

  Future<SignalPath?> _signalPathNow() async {
    if (!directUsbActive) return _readSignalPath();
    // Direct USB: mpv's core paces the song (directUsbPaceFilter), so each property read waits a little for it,
    // ~14 ms on a phone, and Signal path's ~15 reads a second took most of the UI thread (the app lagged). Read once
    // per song, as soon as it is complete (a stream's bitrate comes a little later); then one read a second.
    final p = _native;
    if (p == null) return null;
    // Which song from media_kit's own state, not from mpv: no read at all while the song plays on.
    final file = _songKey;
    final kept = _directUsbSignal;
    if (kept != null && identical(kept.player, p) && kept.file == file) return kept.path;
    final path = await _readSignalPath();
    if (path != null && path.qualityComplete) _directUsbSignal = (player: p, file: file, path: path);
    return path;
  }

  Future<SignalPath?> _readSignalPath() async {
    final p = _native;
    if (p == null) return null;
    final values = await readMpvSnapshot(p, const [
      'audio-params/samplerate',
      'af',
      'path',
      'current-ao',
      'audio-device',
      'audio-codec-name',
      'current-tracks/audio/codec-profile',
      'file-format',
      'audio-params/format',
      'audio-params/channel-count',
      'audio-out-params/format',
      'audio-out-params/samplerate',
      'audio-out-params/channel-count',
      'audio-exclusive',
      'audio-bitrate',
    ]);
    if (_disposed || !identical(p, _native)) return null;
    Future<String> g(String k) async => values[k] ?? '';

    final inRate = int.tryParse(await g('audio-params/samplerate')) ?? 0;
    if (inRate == 0) return null;
    final af = await g('af');
    final file = await g('path');
    final output = await g('current-ao');
    final device = await g('audio-device');
    AlsaOutput? card;
    if (LinuxAlsa.supported) {
      card = LinuxAlsa.byMpvName(device) ?? (output == 'pipewire' || output == 'pulse' ? await _behind(device) : null);
    }
    // iOS: what the session really runs at (iOS's mixer resamples to it, in float).
    final iosOut = hasRoutePicker ? await _iosRoute.current() : null;
    if (iosOut != null) route = iosOut;
    return SignalPath(
      dac: iosOut == null
          ? card == null
                ? null
                : LinuxAlsa.hwParams(card)
          : HwParams(format: 'FLOAT_LE', rate: iosOut.rate, channels: iosOut.channels),
      dacName: iosOut?.name ?? card?.name,
      sourceBits: _bitsCache[file] ??= await sourceBitsOf(file),
      codec: await g('audio-codec-name'),
      profile: switch (await g('current-tracks/audio/codec-profile')) {
        '' || '(unavailable)' => null,
        final profile => profile,
      },
      container: await g('file-format'),
      inFormat: await g('audio-params/format'),
      inRate: inRate,
      inChannels: int.tryParse(await g('audio-params/channel-count')) ?? 0,
      outFormat: await g('audio-out-params/format'),
      outRate: int.tryParse(await g('audio-out-params/samplerate')) ?? 0,
      outChannels: int.tryParse(await g('audio-out-params/channel-count')) ?? 0,
      output: output,
      device: device,
      exclusive: await g('audio-exclusive') == 'yes',
      filters: [
        // Volume and clip protection have their own stages, and the float output is the Output's
        // format; the rest are in order.
        for (final m in RegExp(
          r'@(\w+):',
        ).allMatches(af).where((m) => !const {'volume', 'limiter', 'output'}.contains(m[1])))
          switch (m[1]) {
            'eq' => tr.equalizer,
            'truepeak' => tr.truePeakLimiter,
            'preamp' => tr.fxEqHeadroom,
            'crossfeed' => tr.headphoneCrossfeed,
            'hrtf' => tr.fxHrtf,
            'upmix' => tr.fxUpmix,
            'mono' => tr.fxMonoBoth,
            'monoleft' => tr.fxMonoLeft,
            'monoright' => tr.fxMonoRight,
            'convolution' => tr.fxRoomCorrection(impulseName ?? 'convolution'),
            'plugins' => tr.fxPlugins,
            final other => other!,
          },
      ],
      // DoP holds the volume at 100% (the filter is left out).
      volume: _dop == null ? 100 * _volume : 100,
      volumeAtOutput: _volumeAtOutput,
      clipGuard: af.contains('@limiter:'),
      leveling: effectiveLeveling != VolumeLeveling.off,
      levelingStream: _levelingStream,
      levelingGain: _levelingGain,
      bitrate: int.tryParse(await g('audio-bitrate')),
      dopBitRate: _dop?.bitRate,
      usbDacName: androidUsb && bitPerfect ? usb.device!.name : null,
      usbBitPerfect: _mixer?.bitPerfect ?? false,
      bluetooth: Host.isAndroid && !androidUsb ? await BluetoothCodecs.read() : null,
    );
  }
}

extension on Uint8List {
  /// Offset of the 4-byte box size before an "alac" atom name, or -1.
  int indexOfAlac([int from = 0]) {
    for (var i = from + 4; i + 4 <= length; i++) {
      if (this[i] == 0x61 && this[i + 1] == 0x6c && this[i + 2] == 0x61 && this[i + 3] == 0x63) return i - 4;
    }
    return -1;
  }
}
