import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/track.dart';
import '../../services/language.dart';
import '../../services/layout_prefs.dart';
import '../../services/lyric_share.dart';
import '../../services/youtube_audio_source.dart';
import '../../platform/background.dart';
import '../../services/photo_upscale.dart';
import '../../services/subject_cutout.dart';
import '../card_export.dart';
import '../player_scope.dart';
import '../widgets/app_logo.dart';
import '../widgets/card_3d.dart';
import '../widgets/controls.dart' show Artwork;
import '../widgets/faded_cover.dart';
import '../pages/wrap/wrap_look.dart' show WrapBackdrop;
import '../widgets/grain_overlay.dart';
import '../../services/audio_analysis.dart';
import 'clip_picker.dart';
import 'photo_grade.dart';
import 'poster_draft.dart';
import 'poster_card.dart';
import 'poster_decoration.dart';
import 'poster_presets.dart';
import '../widgets/app_icon.dart';
import '../widgets/smooth_scroll.dart';

/// Opens the poster editor with [songs] on it; [pool] (a playlist's songs, say) comes first when adding more.
Future<void> showPosterEditor(BuildContext context, {List<Track> songs = const [], List<Track> pool = const []}) {
  final c = PlayerScope.read(context);
  return Navigator.of(context, rootNavigator: true).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PlayerScope(
        controller: c,
        child: PosterEditor(songs: songs, pool: pool),
      ),
    ),
  );
}

/// Songs for a poster picked from [tracks] (a playlist, liked songs, all songs…), up to [PosterEditor.maxCards], then
/// the editor with them on it and the rest of the list to add from.
Future<void> showPosterFromList(BuildContext context, List<Track> tracks) async {
  final picked = await showModalBottomSheet<List<Track>>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useRootNavigator: true,
    builder: (context) => _PosterSongPicker(tracks: tracks),
  );
  if (picked == null || picked.isEmpty || !context.mounted) return;
  await showPosterEditor(context, songs: picked, pool: tracks);
}

class _PosterSongPicker extends StatefulWidget {
  const _PosterSongPicker({required this.tracks});

  final List<Track> tracks;

  @override
  State<_PosterSongPicker> createState() => _PosterSongPickerState();
}

class _PosterSongPickerState extends State<_PosterSongPicker> {
  final _picked = <Track>[];

  /// The fewest songs a poster from a list starts with (all of them, in a shorter list).
  static const minSongs = 3;

  @override
  Widget build(BuildContext context) {
    final full = _picked.length >= PosterEditor.maxCards;
    final needed = math.min(minSongs, widget.tracks.length);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.8,
      builder: (context, scroll) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 16, 8),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        tr.posterPickSongs(_picked.length, PosterEditor.maxCards),
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      Text(tr.posterPickAtLeast(needed), style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                FilledButton(
                  onPressed: _picked.length < needed ? null : () => Navigator.of(context).pop(List.of(_picked)),
                  child: Text(tr.makePoster),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: scroll,
              itemCount: widget.tracks.length,
              itemBuilder: (context, i) {
                final t = widget.tracks[i];
                final on = _picked.contains(t);
                return CheckboxListTile(
                  value: on,
                  // Full: only the picked ones can still be changed.
                  onChanged: !on && full ? null : (_) => setState(() => on ? _picked.remove(t) : _picked.add(t)),
                  secondary: Artwork(track: t, size: 44, radius: 8),
                  title: Text(t.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(t.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// How a card moves when the poster plays: comes in faded, slid up, zoomed or swung round in 3D, or beats over and
/// over.
enum PosterMotion { none, fade, slide, zoom, pulse, turn }

/// One song card on the poster: where its centre is (0–1 of the poster), its size, how it is turned in space
/// (radians: [pitch] about the across axis, [yaw] about the up axis, [tilt] in the poster's plane), how far along
/// its progress bar is and its look.
class PosterItem {
  PosterItem(
    this.track, {
    required this.at,
    this.scale = 1,
    this.tilt = 0,
    this.pitch = 0,
    this.yaw = 0,
    this.progress = 0.4,
    this.style = PosterCardStyle.light,
    this.playShape = PosterPlayShape.circle,
    this.bar = PosterBarStyle.straight,
  });

  /// The song on the card; another can be put in its place, the card staying as it is.
  Track track;
  Offset at;
  double scale;
  double tilt;
  double pitch;
  double yaw;
  double progress;
  PosterCardStyle style;
  PosterPlayShape playShape;
  PosterBarStyle bar;

  /// Shown on the poster, and how see-through (Layers).
  bool visible = true;
  double opacity = 1;

  /// How thick the card is in 3D (0: a flat sheet), before it is sized.
  double depth = 4;

  /// Locked: nothing on the poster moves, sizes or turns it, and taps go through to what is under it.
  bool locked = false;

  /// How it moves when the poster plays: [motionLength] seconds each time, starting [motionDelay] seconds in.
  PosterMotion motion = PosterMotion.none;
  double motionLength = 1.2;
  double motionDelay = 0;

  PosterItem copy() =>
      PosterItem(track, at: at, scale: scale, tilt: tilt, pitch: pitch, yaw: yaw, progress: progress, style: style)
        ..playShape = playShape
        ..bar = bar
        ..visible = visible
        ..opacity = opacity
        ..depth = depth
        ..locked = locked
        ..motion = motion
        ..motionLength = motionLength
        ..motionDelay = motionDelay;

  /// Its [motion] [t] seconds into playing (null: still, as edited and saved): how see-through (0–1), how far moved
  /// down (part of the poster's height), how much bigger, how much more turned about its up axis (radians), and where
  /// a streak of light is across it (0–1 from left to right; null: none).
  ({double opacity, double drop, double grow, double turn, double? shine}) motionAt(double? t) {
    const still = (opacity: 1.0, drop: 0.0, grow: 1.0, turn: 0.0, shine: null);
    if (t == null || motion == PosterMotion.none) return still;
    final run = (t - motionDelay) / motionLength;
    final p = Curves.easeOutCubic.transform(run.clamp(0.0, 1.0));
    // Light runs across the card as it comes in, and on each beat of a pulse.
    final shine = run <= 0 || (run >= 1 && motion != PosterMotion.pulse) ? null : run % 1;
    return switch (motion) {
      PosterMotion.none => still,
      PosterMotion.fade => (opacity: p, drop: 0.0, grow: 1.0, turn: 0.0, shine: shine),
      PosterMotion.slide => (opacity: p, drop: (1 - p) * 0.06, grow: 1.0, turn: 0.0, shine: shine),
      PosterMotion.zoom => (opacity: p, drop: 0.0, grow: 0.8 + 0.2 * p, turn: 0.0, shine: shine),
      // Over and over, a soft beat each [motionLength]; still before its delay.
      PosterMotion.pulse => (
        opacity: 1.0,
        drop: 0.0,
        grow: run < 0 ? 1.0 : 1 + 0.025 * (1 - math.cos(2 * math.pi * run)),
        turn: 0.0,
        shine: shine,
      ),
      // Swung in from edge-on, its thickness showing as it turns to face the eye.
      PosterMotion.turn => (opacity: (p * 3).clamp(0.0, 1.0), drop: 0.0, grow: 1.0, turn: (p - 1) * 1.2, shine: shine),
    };
  }

  Map<String, dynamic> toJson() => {
    'track': track.toJson(),
    'x': at.dx,
    'y': at.dy,
    'scale': scale,
    'tilt': tilt,
    'pitch': pitch,
    'yaw': yaw,
    'progress': progress,
    'style': style.name,
    'playShape': playShape.name,
    'bar': bar.name,
    'visible': visible,
    'opacity': opacity,
    'depth': depth,
    'locked': locked,
    'motion': motion.name,
    'motionLength': motionLength,
    'motionDelay': motionDelay,
  };

  static PosterItem fromJson(Map<String, dynamic> j) {
    double n(String k, double d) => (j[k] as num?)?.toDouble() ?? d;
    return PosterItem(
        Track.fromJson((j['track'] as Map).cast<String, dynamic>()),
        at: Offset(n('x', 0.5), n('y', 0.5)),
        scale: n('scale', 1),
        tilt: n('tilt', 0),
        pitch: n('pitch', 0),
        yaw: n('yaw', 0),
        progress: n('progress', 0.4),
        style: PosterCardStyle.values.asNameMap()[j['style']] ?? PosterCardStyle.light,
        playShape: PosterPlayShape.values.asNameMap()[j['playShape']] ?? PosterPlayShape.circle,
        bar: PosterBarStyle.values.asNameMap()[j['bar']] ?? PosterBarStyle.straight,
      )
      ..visible = j['visible'] != false
      ..opacity = n('opacity', 1)
      ..depth = n('depth', 4)
      ..locked = j['locked'] == true
      ..motion = PosterMotion.values.asNameMap()[j['motion']] ?? PosterMotion.none
      ..motionLength = n('motionLength', 1.2)
      ..motionDelay = n('motionDelay', 0);
  }

  /// The card as drawn: seen in perspective, turned about its three axes ([turn] more about the up one), then sized.
  Matrix4 transform(double unit, {double turn = 0}) => Matrix4.identity()
    ..setEntry(3, 2, 0.0022)
    ..rotateX(pitch)
    ..rotateY(yaw + turn)
    ..rotateZ(tilt)
    ..scaleByDouble(scale * unit, scale * unit, 1, 1);
}

/// The person cut out of the photo, as a layer: cards above it stand in front of them, cards below behind.
class PosterPerson {
  const PosterPerson._();
  static const layer = PosterPerson._();
}

/// The photo, as what can be selected (it is always the bottom layer).
class PosterPhoto {
  const PosterPhoto._();
  static const layer = PosterPhoto._();
}

/// A poster's shape: how wide it is to how tall, and how many pixels wide it is saved.
enum PosterShape {
  story(9 / 16, 1080),
  portrait(4 / 5, 1080),
  square(1, 1080),
  landscape(16 / 9, 1920);

  const PosterShape(this.ratio, this.pixelsWide);
  final double ratio;
  final int pixelsWide;

  String get label => switch (this) {
    story => tr.posterShapeStory,
    portrait => tr.posterShapePortrait,
    square => tr.posterShapeSquare,
    landscape => tr.posterShapeLandscape,
  };

  /// "9:16 · 1080 × 1920": its proportions and the size it is saved at.
  String get detail {
    final ratio = switch (this) {
      story => '9:16',
      portrait => '4:5',
      square => '1:1',
      landscape => '16:9',
    };
    return '$ratio · $pixelsWide × ${(pixelsWide / this.ratio).round()}';
  }

  IconData get icon => switch (this) {
    story => Icons.crop_portrait_rounded,
    portrait => Icons.crop_5_4_rounded,
    square => Icons.crop_square_rounded,
    landscape => Icons.crop_landscape_rounded,
  };
}

/// A poster (Story-sized by default, or another [PosterShape]), made of layers like a picture editor: the photo at
/// the bottom, song cards, and the person cut out of the photo (on the device) among them, so cards can stand behind
/// or in front of them. Made step by step from the tabs under it (photo, songs, layout, layers, canvas); a card tapped
/// on the poster gets its own few controls.
class PosterEditor extends StatefulWidget {
  const PosterEditor({super.key, this.songs = const [], this.pool = const []});

  final List<Track> songs;

  /// Where the songs to add are found first: the playlist or mix it was opened from.
  final List<Track> pool;

  /// The most cards a poster takes.
  static const maxCards = 8;

  @override
  State<PosterEditor> createState() => _PosterEditorState();
}

/// One setting under the adjust pills: what it is, its value, range and neutral (where it shows 0), and how it
/// changes.
class _Knob {
  const _Knob(
    this.icon,
    this.label,
    this.value,
    this.min,
    this.max,
    this.set, {
    double? neutral,
    this.percent = false,
    this.raw = false,
  }) : neutral = neutral ?? min;

  final IconData icon;
  final String label;
  final double value, min, max, neutral;
  final ValueChanged<double> set;

  /// Shown as itself in percent (a size, a zoom, an opacity), not as a step from neutral.
  final bool percent;

  /// Shown as itself (a thickness in points).
  final bool raw;

  /// The value as shown: 0 at neutral, up to ±100 at the ends (or itself in percent).
  int get shown => raw
      ? value.round()
      : percent
      ? (value * 100).round()
      : neutral <= min
      ? ((value - min) / (max - min) * 100).round()
      : value >= neutral
      ? ((value - neutral) / (max - neutral) * 100).round()
      : -((neutral - value) / (neutral - min) * 100).round();
}

/// The steps a poster is made in, one tab each.
enum _Step { photo, songs, sound, layout, decor, layers, canvas }

class _PosterEditorState extends State<PosterEditor> with SingleTickerProviderStateMixin {
  final _poster = GlobalKey();

  /// The cards' motions playing (Play), once through; [_playSeconds] long.
  late final _play = AnimationController(vsync: this);
  double _playSeconds = 0;

  /// How far into playing, in seconds; null when still (as edited, and as saved).
  double? get _playAt => _play.isAnimating ? _play.value * _playSeconds : null;

  /// Every card's motion played once from the start, as long as the longest (a beat three times over).
  void _playMotions() {
    final moving = _items.where((i) => i.motion != PosterMotion.none);
    if (moving.isEmpty) return;
    _playSeconds = moving
        .map((i) => i.motionDelay + i.motionLength * (i.motion == PosterMotion.pulse ? 3 : 1))
        .reduce(math.max);
    _play.duration = Duration(milliseconds: (_playSeconds * 1000).round());
    unawaited(_play.forward(from: 0).orCancel.catchError((_) {}));
  }

  bool get _hasMotion => _items.any((i) => i.motion != PosterMotion.none);

  /// Bottom to top, over the photo: the cards and [PosterPerson.layer].
  final _layers = <Object>[PosterPerson.layer];
  Object? _selected;
  Uint8List? _photo, _cutout;

  /// The photo's place: moved by a part of the poster, zoomed from its centre. The cut-out follows it exactly.
  Offset _photoAt = Offset.zero;
  double _photoZoom = 1;
  bool _cutting = false;

  /// The model that finds the person, and one being fetched (with how far).
  CutoutModel _model = CutoutModel.builtIn;
  CutoutModel? _fetching;
  double _fetched = 0;

  /// The model that makes the photo HD (none until one is downloaded), one being fetched, and the photo being made HD
  /// (stopped by [_hdCancel]), with how far either has got.
  UpscaleModel? _hd, _hdFetching;
  void Function()? _hdCancel;
  double _hdDone = 0;
  PosterShape _shape = PosterShape.story;

  /// Shown or hidden, and how see-through, per layer (cards keep theirs).
  bool _photoShown = true, _personShown = true;
  double _photoOpacity = 1, _personOpacity = 1;

  /// The photo locked: a drag on the poster no longer moves or zooms it (nor the cut-out with it).
  bool _photoLocked = false;

  /// The photo's colours; the cut-out takes the same, so the person matches the photo they came from.
  PhotoGrade _grade = PhotoGrade.original;
  PhotoFilter? _filter = PhotoFilter.original;

  /// The look a new card gets: the last one picked.
  PosterCardStyle _style = PosterCardStyle.light;
  bool _livePoster = false;
  double? _liveCapturePhase;
  bool _makingGif = false;
  double? _gifProgress;
  String _gifStatus = '';
  Track? _backsoundTrack;
  Duration _backsoundStart = Duration.zero;
  int _videoDurationSec = 15;
  PosterPreset _preset = PosterPreset.scatter;

  /// "Riflay" at the foot of the poster; off on request.
  bool _watermark = true;

  /// Film grain over the whole poster, saved into the picture too; off on request.
  bool _grain = false;
  _Step _step = _Step.photo;

  /// The poster's zoom while editing (pinch or drag an empty spot); a saved poster is never zoomed.
  final _view = TransformationController();

  /// When on, the magnifying glass zoom/pan mode is active and all cards/stickers are locked from accidental drags.
  bool _zoomMode = false;

  /// The poster's middle lines, shown while a card being dragged sits on them.
  bool _guideX = false, _guideY = false;

  /// How far a finger has gone on a card before the card follows: a touch or a slip doesn't move it.
  static const _deadZone = 6.0;

  /// Where the dragged card would be without snapping: moves add to this, so a slow drag can leave the middle (added
  /// to the snapped place, each small move was snapped back).
  Offset _dragAt = Offset.zero;

  /// The last poster, kept on the device: offered when the editor opens, saved as this one changes (not before the
  /// person has said whether to go on with the last one).
  ({Map<String, dynamic> state, Uint8List? photo, Uint8List? cutout})? _draft;
  bool _draftChecked = false;
  Timer? _autosave;
  String? _savedState;

  Map<String, dynamic> _state() => {
    'layers': [
      for (final l in _layers)
        switch (l) {
          final PosterItem item => item.toJson(),
          final PosterDecoration d => d.toJson(),
          _ => {'person': true},
        },
    ],
    'photoX': _photoAt.dx,
    'photoY': _photoAt.dy,
    'photoZoom': _photoZoom,
    'photoShown': _photoShown,
    'photoLocked': _photoLocked,
    'personShown': _personShown,
    'photoOpacity': _photoOpacity,
    'personOpacity': _personOpacity,
    'grade': [_grade.brightness, _grade.contrast, _grade.saturation, _grade.warmth, _grade.fade, _grade.vignette],
    'filter': _filter?.name,
    'shape': _shape.name,
    'watermark': _watermark,
    'grain': _grain,
    'preset': _preset.name,
  };

  void _load(Map<String, dynamic> j, Uint8List? photo, Uint8List? cutout) {
    double n(String k, double d) => (j[k] as num?)?.toDouble() ?? d;
    _layers
      ..clear()
      ..addAll([
        for (final l in (j['layers'] as List? ?? const []).cast<Map>())
          l['person'] == true
              ? PosterPerson.layer
              : l['decoration'] != null
              ? PosterDecoration.fromJson(l.cast<String, dynamic>())
              : PosterItem.fromJson(l.cast<String, dynamic>()),
      ]);
    if (!_layers.contains(PosterPerson.layer)) _layers.add(PosterPerson.layer);
    _photo = photo;
    _cutout = cutout;
    unawaited(_mapSubject());
    _photoAt = Offset(n('photoX', 0), n('photoY', 0));
    _photoZoom = n('photoZoom', 1);
    _photoShown = j['photoShown'] != false;
    _photoLocked = j['photoLocked'] == true;
    _personShown = j['personShown'] != false;
    _photoOpacity = n('photoOpacity', 1);
    _personOpacity = n('personOpacity', 1);
    final g = (j['grade'] as List? ?? const []).cast<num>();
    if (g.length == 6) {
      _grade = PhotoGrade(
        brightness: g[0].toDouble(),
        contrast: g[1].toDouble(),
        saturation: g[2].toDouble(),
        warmth: g[3].toDouble(),
        fade: g[4].toDouble(),
        vignette: g[5].toDouble(),
      );
    }
    _filter = PhotoFilter.values.asNameMap()[j['filter']];
    _shape = PosterShape.values.asNameMap()[j['shape']] ?? PosterShape.story;
    _watermark = j['watermark'] != false;
    _grain = j['grain'] == true;
    _preset = PosterPreset.values.asNameMap()[j['preset']] ?? PosterPreset.scatter;
    _selected = null;
    _undo.clear();
    _redo.clear();
  }

  Future<void> _checkDraft() async {
    final draft = await PosterDraft.load();
    if (!mounted) return;
    final layers = draft?.state['layers'] as List?;
    setState(() {
      _draft = layers != null && layers.length > 1 ? draft : null;
      _draftChecked = true;
    });
  }

  /// The banner's answer: go on with the last poster, or start this one (the last is then let go).
  void _answerDraft({required bool resume}) {
    final draft = _draft;
    setState(() {
      _draft = null;
      if (resume && draft != null) _load(draft.state, draft.photo, draft.cutout);
    });
    if (!resume) unawaited(PosterDraft.clear());
  }

  /// A moment after the poster stops changing, it is kept.
  void _saveSoon() {
    if (!_draftChecked || _draft != null) return;
    _autosave?.cancel();
    _autosave = Timer(const Duration(milliseconds: 900), _saveNow);
  }

  Future<void> _saveNow() async {
    _autosave?.cancel();
    if (_items.isEmpty && _photo == null) return;
    final state = _state();
    final text = jsonEncode(state);
    if (text == _savedState) return;
    _savedState = text;
    await PosterDraft.save(state, photo: _photo, cutout: _cutout);
  }

  /// Leaving with something on the poster: said that it is kept, and asked.
  Future<void> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(tr.posterLeaveTitle),
        content: Text(tr.posterLeaveBody),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(tr.posterKeepEditing)),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(tr.posterLeave)),
        ],
      ),
    );
    if (leave != true || !mounted) return;
    await _saveNow();
    if (mounted) Navigator.of(context).pop();
  }

  /// Undo and Redo: the poster as it was before each change (cards copied), newest last.
  final _undo = <_Snapshot>[], _redo = <_Snapshot>[];
  static const _historySize = 50;

  /// Taken when a drag starts, kept only once it really moves: a tap leaves nothing to undo.
  _Snapshot? _pending;

  _Snapshot _snapshot() => _Snapshot(
    layers: [
      for (final l in _layers)
        switch (l) {
          final PosterItem item => item.copy(),
          final PosterDecoration d => d.copy(),
          _ => l,
        },
    ],
    photo: _photo,
    cutout: _cutout,
    photoAt: _photoAt,
    photoZoom: _photoZoom,
    photoShown: _photoShown,
    photoLocked: _photoLocked,
    personShown: _personShown,
    photoOpacity: _photoOpacity,
    personOpacity: _personOpacity,
    grade: _grade,
    filter: _filter,
    shape: _shape,
    watermark: _watermark,
    grain: _grain,
    preset: _preset,
  );

  void _restore(_Snapshot s) {
    _layers
      ..clear()
      ..addAll(s.layers);
    _photo = s.photo;
    _cutout = s.cutout;
    unawaited(_mapSubject());
    _photoAt = s.photoAt;
    _photoZoom = s.photoZoom;
    _photoShown = s.photoShown;
    _photoLocked = s.photoLocked;
    _personShown = s.personShown;
    _photoOpacity = s.photoOpacity;
    _personOpacity = s.personOpacity;
    _grade = s.grade;
    _filter = s.filter;
    _shape = s.shape;
    _watermark = s.watermark;
    _grain = s.grain;
    _preset = s.preset;
    _selected = null;
  }

  /// Before a change: the poster as it is now goes on the undo list.
  void _remember([_Snapshot? before]) {
    if (_draft != null) _answerDraft(resume: false);
    _undo.add(before ?? _snapshot());
    if (_undo.length > _historySize) _undo.removeAt(0);
    _redo.clear();
  }

  void _undoLast() => setState(() {
    if (_undo.isEmpty) return;
    _redo.add(_snapshot());
    _restore(_undo.removeLast());
  });

  void _redoLast() => setState(() {
    if (_redo.isEmpty) return;
    _undo.add(_snapshot());
    _restore(_redo.removeLast());
  });

  /// The setting picked under the photo's and the card's adjust pills.
  int _photoKnob = 0, _cardKnob = 0;

  /// The setting being slid and its value, shown on the poster while the finger is on the slider.
  String? _live;

  /// A card snaps to the middle when this near (part of the poster), and to upright when this near (radians).
  static const _snapAt = 0.015, _snapTurn = 0.07;

  @override
  void dispose() {
    if (_autosave?.isActive ?? false) unawaited(_saveNow());
    _autosave?.cancel();
    _hdCancel?.call();
    _view.dispose();
    _play.dispose();
    unawaited(_clipPlayer?.dispose());
    super.dispose();
  }

  final _random = math.Random();

  Iterable<PosterItem> get _items => _layers.whereType<PosterItem>();

  @override
  void initState() {
    super.initState();
    for (final t in widget.songs.take(PosterEditor.maxCards)) {
      _layers.insert(
        _layers.length - 1,
        PosterItem(t, at: const Offset(0.5, 0.5), progress: 0.2 + _random.nextDouble() * 0.6),
      );
    }
    _backsoundTrack = widget.songs.firstOrNull;
    _apply(PosterPreset.scatter);
    unawaited(_checkDraft());
    SubjectCutout.picked().then((m) {
      if (mounted) setState(() => _model = m);
    });
    PhotoUpscale.picked().then((m) {
      if (mounted) setState(() => _hd = m);
    });
  }

  /// Where the person is in [_cutout], once read ([_subjectOf] is the cut-out it was read from).
  SubjectMap? _subject;
  Uint8List? _subjectOf;

  /// [_cutout] read for where the person is, in the background; kept only if the cut-out is still the same.
  Future<void> _mapSubject() async {
    final cut = _cutout;
    if (identical(cut, _subjectOf)) return;
    final map = cut == null ? null : await inBackground(() => SubjectMap.fromPng(cut));
    if (identical(_cutout, cut)) {
      _subject = map;
      _subjectOf = cut;
    }
  }

  /// [preset]'s [count] poses, those the person in the photo would hide moved where they can be seen.
  List<PosterPose> _layout(PosterPreset preset, int count, {bool preview = false}) {
    final poses = preset.layout(count);
    if (!preview && _cutout != null && !identical(_subjectOf, _cutout)) {
      // Not read yet (a poster opened before, a draft just back): read it, then lay the cards out again around them.
      final cut = _cutout;
      unawaited(
        _mapSubject().then((_) {
          if (mounted && identical(_cutout, cut) && _preset == preset) setState(() => _apply(preset));
        }),
      );
    }
    final map = _subject;
    if (map == null || !identical(_subjectOf, _cutout) || !_personShown) return poses;
    // A card's half-size at scale 1 on this poster, as parts of it (260 × 460 at unit 1; see _canvas).
    final ratio = _shape.ratio;
    final halfWide = 130 / 390 * math.min(1.0, 9 / 16 / ratio), halfTall = 230 / 390 * math.min(ratio, 9 / 16);
    // Keep every card at its full preset size even when a photo/cutout is present — only adjust placement around the subject.
    final cleared = clearOfSubject(
      poses,
      (at, scale) => map.covering(
        at,
        halfWide * scale,
        halfTall * scale,
        posterAspect: ratio,
        photoAt: _photoAt,
        zoom: _photoZoom,
      ),
      halfWide: halfWide,
      halfTall: halfTall,
    );
    return [
      for (var i = 0; i < cleared.length; i++)
        (
          at: cleared[i].at,
          scale: math.max(cleared[i].scale, poses[i].scale),
          tilt: cleared[i].tilt,
          pitch: cleared[i].pitch,
          yaw: cleared[i].yaw,
        ),
    ];
  }

  /// The presets' layouts as they would come out on this poster, for their previews; worked out again only when what
  /// they depend on changes (finding them clear of the person tries thousands of placements).
  final _previews = <PosterPreset, List<PosterPose>>{};
  Object? _previewsFor;

  List<PosterPose> _preview(PosterPreset preset) {
    final count = _items.isEmpty ? 4 : _items.length;
    final key = (count, _cutout, _subjectOf, _photoAt, _photoZoom, _shape, _personShown);
    if (key != _previewsFor) {
      _previews.clear();
      _previewsFor = key;
      if (_cutout != null && !identical(_subjectOf, _cutout)) {
        // Read where the person is, then draw the previews again around them.
        unawaited(_mapSubject().then((_) => mounted ? setState(() {}) : null));
      }
    }
    return _previews[preset] ??= _layout(preset, count, preview: true);
  }

  /// Every card placed as [preset] has it (and given its look, when it suggests one), clear of the person.
  void _apply(PosterPreset preset) {
    _preset = preset;
    final items = _items.toList();
    for (final (i, pose) in _layout(preset, items.length).indexed) {
      items[i]
        ..at = pose.at
        ..scale = pose.scale
        ..tilt = pose.tilt
        ..pitch = pose.pitch
        ..yaw = pose.yaw;
      if (preset.style case final style?) items[i].style = style;
    }
    if (preset.style case final style?) _style = style;
  }

  Future<void> _pickPhoto() async {
    final file = (await FilePicker.pickFiles(type: FileType.image, dialogTitle: tr.choosePhoto)).firstOrNull;
    if (file == null) return;
    final bytes = await file.readAsBytes();
    if (!mounted) return;
    _remember();
    setState(() {
      _photo = bytes;
      _cutout = null;
      _photoAt = Offset.zero;
      _photoZoom = 1;
      _photoShown = _personShown = true;
      _cutting = true;
    });
    Uint8List? cut;
    try {
      cut = await SubjectCutout.cutout(bytes, model: _model);
    } catch (e) {
      debugPrint('Poster: no cutout: $e');
    }
    if (!mounted || !identical(_photo, bytes)) return;
    setState(() {
      _cutout = cut;
      _cutting = false;
    });
    // Map the subject cutout without shrinking any existing cards on the poster.
    if (cut != null) {
      await _mapSubject();
      if (mounted && identical(_cutout, cut)) {
        final items = _items.toList();
        final prevScales = [for (final item in items) item.scale];
        setState(() {
          _apply(_preset);
          for (var i = 0; i < items.length && i < prevScales.length; i++) {
            if (items[i].scale < prevScales[i]) items[i].scale = prevScales[i];
          }
        });
      }
    }
    if (cut == null && mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.posterNoCutout)));
  }

  /// A song from the playlist it was opened from, what plays, what played and the library; null when none is picked.
  Future<Track?> _pickSong() async {
    final c = PlayerScope.read(context);
    final seen = <String>{};
    final songs = [
      for (final t in [...widget.pool, ?c.currentTrack, ...c.recentlyPlayed, ...c.library])
        if (seen.add(t.id)) t,
    ];
    final picked = await showModalBottomSheet<Track>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        builder: (context, scroll) => ListView.builder(
          controller: scroll,
          itemCount: songs.length,
          itemBuilder: (context, i) => ListTile(
            leading: Artwork(track: songs[i], size: 44, radius: 8),
            title: Text(songs[i].title, maxLines: 1, overflow: TextOverflow.ellipsis),
            subtitle: Text(songs[i].artist, maxLines: 1, overflow: TextOverflow.ellipsis),
            onTap: () => Navigator.of(context).pop(songs[i]),
          ),
        ),
      ),
    );
    return picked;
  }

  /// The card's song swapped for another: where it sits, its size, turn and look stay.
  Future<void> _replaceSong(PosterItem item) async {
    final picked = await _pickSong();
    if (picked == null || !mounted) return;
    setState(() {
      _remember();
      item.track = picked;
    });
  }

  Future<void> _addSong() async {
    final picked = await _pickSong();
    if (picked == null || !mounted) return;
    setState(() {
      // Where the chosen preset puts one more card.
      final pose = _layout(_preset, _items.length + 1).last;
      final item = PosterItem(
        picked,
        at: pose.at,
        scale: pose.scale,
        tilt: pose.tilt,
        pitch: pose.pitch,
        yaw: pose.yaw,
        progress: 0.2 + _random.nextDouble() * 0.6,
        style: _style,
      );
      // Under the person, like the others.
      _remember();
      _layers.insert(_layers.indexOf(PosterPerson.layer), item);
    });
  }

  /// [layer] one step up (+1) or down (−1) among the layers.
  void _move(Object layer, int by) => setState(() {
    _remember();
    final i = _layers.indexOf(layer);
    final to = (i + by).clamp(0, _layers.length - 1);
    _layers
      ..removeAt(i)
      ..insert(to, layer);
  });

  void _duplicate(PosterItem item) => setState(() {
    _remember();
    final copy =
        PosterItem(
            item.track,
            at: Offset((item.at.dx + 0.06).clamp(0.0, 1.0), (item.at.dy + 0.04).clamp(0.0, 1.0)),
            scale: item.scale,
            tilt: item.tilt,
            pitch: item.pitch,
            yaw: item.yaw,
            progress: item.progress,
            style: item.style,
            playShape: item.playShape,
            bar: item.bar,
          )
          ..opacity = item.opacity
          ..depth = item.depth
          ..motion = item.motion
          ..motionLength = item.motionLength
          ..motionDelay = item.motionDelay;
    _layers.insert(_layers.indexOf(item) + 1, copy);
    _selected = copy;
  });

  void _remove(Object layer) => setState(() {
    _remember();
    if (layer is PosterItem || layer is PosterDecoration) _layers.remove(layer);
    if (layer is PosterPhoto) _photo = _cutout = null;
    _selected = null;
  });

  String get _fileName => 'Riflay Poster ${DateTime.now().millisecondsSinceEpoch}.png';
  String get _mp4FileName => 'Riflay Story ${DateTime.now().millisecondsSinceEpoch}.mp4';

  /// Renders a crisp 1080p HD MP4 ready for Instagram Stories, with optional Backsound audio.
  Future<void> _exportMp4({required bool share}) async {
    if (_items.isEmpty || _makingGif) return;
    final messenger = ScaffoldMessenger.of(context);
    if (!LyricVideo.supported) {
      messenger.showSnackBar(SnackBar(content: Text(tr.posterMp4Unsupported)));
      return;
    }
    if (_play.isAnimating) setState(_play.stop);
    if (_selected != null) {
      setState(() => _selected = null);
      await Future<void>.delayed(_pickFade);
      await WidgetsBinding.instance.endOfFrame;
    }
    if (!mounted) return;
    setState(() {
      _makingGif = true;
      _gifProgress = 0;
      _gifStatus = 'Menyiapkan video HD…';
    });
    File? tempOut;
    try {
      final width = _poster.currentContext?.size?.width ?? 360;
      final targetWidth = math.min(_shape.pixelsWide, 1080);
      final ratio = (targetWidth / width).clamp(2.0, 6.0);
      final totalDuration = Duration(seconds: _videoDurationSec);
      final frames = <(Uint8List, Duration)>[];

      if (_livePoster) {
        // Capture 1 seamless 24-frame 3D loop (2.4s) at Full HD, then repeat references across totalDuration.
        const count = 24;
        const frameDur = Duration(milliseconds: 100);
        final loopFrames = <Uint8List>[];
        for (var i = 0; i < count; i++) {
          if (!mounted) throw StateError('Closed');
          setState(() {
            _liveCapturePhase = (i / count) * math.pi * 2;
            _gifProgress = (i + 1) / (count + 6);
            _gifStatus = 'Merender frame HD ${i + 1}/$count…';
          });
          await WidgetsBinding.instance.endOfFrame;
          loopFrames.add(await renderCard(_poster, pixelRatio: ratio));
        }
        var elapsed = Duration.zero;
        var idx = 0;
        while (elapsed < totalDuration) {
          final remaining = totalDuration - elapsed;
          final d = remaining < frameDur ? remaining : frameDur;
          frames.add((loopFrames[idx % loopFrames.length], d));
          elapsed += d;
          idx++;
        }
      } else {
        // Static poster (or motion end state) at crisp 1080p HD — single capture, instant!
        setState(() {
          _gifProgress = 0.35;
          _gifStatus = 'Mengambil gambar Full HD…';
        });
        await WidgetsBinding.instance.endOfFrame;
        final still = await renderCard(_poster, pixelRatio: ratio);
        frames.add((still, totalDuration));
      }

      if (!mounted) throw StateError('Closed');
      setState(() {
        _gifProgress = null;
        _gifStatus = _backsoundTrack != null ? 'Menggabungkan audio & video MP4…' : 'Mengemas video MP4 HD…';
      });

      final c = PlayerScope.read(context);
      final t = _backsoundTrack;
      String? audioPath;
      YoutubeAudioSource? audioSource;
      var audioStart = t?.duration == null
          ? _backsoundStart
          : clipStartIn(_backsoundStart, _videoDurationSec, t!.duration!);
      if (t != null) {
        final local = t.path != null && t.extensionId == null ? t : c.downloadedCopy(t);
        audioPath = local?.path;
        if (audioPath == null && t.videoId != null) {
          audioSource = YoutubeAudioSource(t.videoId!, yt: c.youtube.client, aac: true);
        }
        if (local != null) audioStart += local.start ?? Duration.zero;
      }

      final dir = Directory(p.join((await getTemporaryDirectory()).path, 'shared'))..createSync(recursive: true);
      final outPath = p.join(dir.path, _mp4FileName);
      tempOut = File(outPath);

      await LyricVideo.encode(
        frames: frames,
        path: audioPath,
        source: audioSource,
        start: audioStart,
        length: totalDuration,
        out: outPath,
      );

      if (!mounted) return;
      if (share) {
        final shared = await shareFile(
          context,
          outPath,
          caption: tr.posterCaption,
          subject: 'Riflay Story',
          mime: 'video/mp4',
        );
        if (!shared && mounted) {
          await saveVideoFile(context, outPath, _mp4FileName);
        }
      } else {
        await saveVideoFile(context, outPath, _mp4FileName);
      }
    } catch (e) {
      debugPrint('Poster MP4 export failed: $e');
      if (mounted) {
        messenger.showSnackBar(SnackBar(content: Text(tr.posterMp4Failed('$e'))));
      }
    } finally {
      if (!share && tempOut != null) {
        tempOut.delete().ignore();
      }
      if (mounted) {
        setState(() {
          _liveCapturePhase = null;
          _makingGif = false;
          _gifProgress = null;
          _gifStatus = '';
        });
      }
    }
  }

  /// The poster at its shape's width in pixels, nothing selected on it.
  Future<Uint8List> _render() async {
    // Saved still, as edited: a motion playing stopped.
    if (_play.isAnimating) setState(_play.stop);
    if (_selected != null) {
      setState(() => _selected = null);
      // The pick's outline and the dimming faded out first.
      await Future<void>.delayed(_pickFade);
      await WidgetsBinding.instance.endOfFrame;
    }
    final width = _poster.currentContext?.size?.width ?? 360;
    return renderCard(_poster, pixelRatio: (_shape.pixelsWide / width).clamp(2.0, 6.0));
  }

  Future<void> _openExportSheet() async {
    if (_items.isEmpty || _makingGif) return;
    var asVideo = _livePoster || _backsoundTrack != null;
    final action = await showModalBottomSheet<({bool video, bool share, bool pickSound})>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: Theme.of(context).colorScheme.surfaceContainerLow,
      constraints: const BoxConstraints(maxWidth: 480),
      builder: (ctx) {
        final scheme = Theme.of(ctx).colorScheme;
        final text = Theme.of(ctx).textTheme;
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            Widget formatCard({
              required bool selected,
              required IconData icon,
              required String title,
              required String subtitle,
              required String badge,
              required VoidCallback onTap,
            }) {
              return Expanded(
                child: Material(
                  color: selected ? scheme.primaryContainer : scheme.surfaceContainerHigh,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(22),
                    side: BorderSide(
                      color: selected ? scheme.primary : scheme.outlineVariant.withValues(alpha: 0.4),
                      width: selected ? 1.8 : 1,
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: onTap,
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: selected
                                      ? scheme.primary.withValues(alpha: 0.16)
                                      : scheme.surfaceContainerHighest,
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: AppIcon(
                                  icon,
                                  size: 20,
                                  color: selected ? scheme.primary : scheme.onSurfaceVariant,
                                ),
                              ),
                              const Spacer(),
                              if (selected)
                                AppIcon(Icons.check_circle_rounded, size: 20, color: scheme.primary)
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: scheme.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                  child: Text(
                                    badge,
                                    style: text.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            title,
                            style: text.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: selected ? scheme.onPrimaryContainer : scheme.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            subtitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.bodySmall?.copyWith(
                              color: (selected ? scheme.onPrimaryContainer : scheme.onSurfaceVariant).withValues(
                                alpha: 0.85,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }

            final soundLabel = _backsoundTrack == null
                ? 'Tanpa backsound · $_videoDurationSec dtk'
                : '🎵 ${_backsoundTrack!.title}';

            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: scheme.primaryContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: AppIcon(Icons.ios_share_rounded, size: 20, color: scheme.onPrimaryContainer),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Export Poster', style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                            Text(
                              '${_shape.label} · ${_shape.pixelsWide} px · Siap Story IG',
                              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      formatCard(
                        selected: !asVideo,
                        icon: Icons.image_outlined,
                        title: 'Gambar PNG',
                        subtitle: 'Statis · Full HD',
                        badge: 'PNG',
                        onTap: () => setModalState(() => asVideo = false),
                      ),
                      const SizedBox(width: 10),
                      formatCard(
                        selected: asVideo,
                        icon: Icons.movie_creation_outlined,
                        title: 'Video MP4',
                        subtitle: soundLabel,
                        badge: 'HD MP4',
                        onTap: () => setModalState(() => asVideo = true),
                      ),
                    ],
                  ),
                  if (asVideo) ...[
                    const SizedBox(height: 10),
                    Material(
                      color: scheme.surfaceContainerHigh,
                      borderRadius: BorderRadius.circular(14),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => Navigator.pop(ctx, (video: true, share: false, pickSound: true)),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          child: Row(
                            children: [
                              AppIcon(Icons.music_note_rounded, size: 18, color: scheme.primary),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _backsoundTrack == null
                                      ? 'Tambahkan Backsound untuk Story'
                                      : 'Backsound: ${_backsoundTrack!.title} · $_videoDurationSec dtk',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.labelLarge?.copyWith(fontWeight: FontWeight.w600),
                                ),
                              ),
                              Text(
                                tr.posterAdjust,
                                style: text.labelMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.tonalIcon(
                          onPressed: () => Navigator.pop(ctx, (video: asVideo, share: false, pickSound: false)),
                          icon: const AppIcon(Icons.download_rounded),
                          label: Text(tr.save),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: const StadiumBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => Navigator.pop(ctx, (video: asVideo, share: true, pickSound: false)),
                          icon: const AppIcon(Icons.ios_share_rounded),
                          label: Text(tr.share),
                          style: FilledButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: const StadiumBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
    if (action == null || !mounted) return;
    if (action.pickSound) {
      setState(() {
        _step = _Step.sound;
        _selected = null;
      });
      return;
    }
    if (action.video) {
      await _exportMp4(share: action.share);
    } else {
      if (action.share) {
        await shareCard(context, _render, _fileName, caption: tr.posterCaption, subject: 'Riflay');
      } else {
        await saveCard(context, _render, _fileName);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final card = _selected is PosterItem ? _selected as PosterItem : null;
    final decoration = _selected is PosterDecoration ? _selected as PosterDecoration : null;
    _saveSoon();
    final hasWork = _items.isNotEmpty || _photo != null;
    return PopScope(
      canPop: !hasWork,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _confirmLeave();
      },
      child: Scaffold(
        backgroundColor: scheme.surface,
        appBar: AppBar(
          backgroundColor: scheme.surface,
          title: Text(tr.poster),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 2),
              child: FilterChip(
                selected: _livePoster,
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                avatar: AppIcon(
                  _livePoster ? Icons.motion_photos_on_rounded : Icons.motion_photos_off_rounded,
                  size: 16,
                  color: _livePoster ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                ),
                label: Text(tr.posterLive),
                selectedColor: scheme.primaryContainer,
                side: BorderSide(color: _livePoster ? scheme.primary.withValues(alpha: 0.45) : scheme.outlineVariant),
                shape: const StadiumBorder(),
                onSelected: _makingGif ? null : (v) => setState(() => _livePoster = v),
              ),
            ),
            IconButton(
              tooltip: tr.undo,
              visualDensity: VisualDensity.compact,
              onPressed: _undo.isEmpty ? null : _undoLast,
              icon: const AppIcon(Icons.undo_rounded, size: 20),
            ),
            IconButton(
              tooltip: tr.redo,
              visualDensity: VisualDensity.compact,
              onPressed: _redo.isEmpty ? null : _redoLast,
              icon: const AppIcon(Icons.redo_rounded, size: 20),
            ),
            Padding(
              padding: const EdgeInsets.only(right: 10, left: 2),
              child: FilledButton.icon(
                onPressed: _items.isEmpty || _makingGif ? null : _openExportSheet,
                icon: _makingGif
                    ? const SizedBox.square(dimension: 15, child: CircularProgressIndicator(strokeWidth: 2))
                    : const AppIcon(Icons.ios_share_rounded, size: 17),
                label: Text(tr.export),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                  minimumSize: const Size(0, 36),
                ),
              ),
            ),
          ],
        ),
        body: Stack(
          children: [
            SafeArea(
              // A wide window gets a picture editor's layout: the steps down the side, the poster as big as it can be,
              // and the settings in a panel at full height; a phone, the poster over its panel and the steps' tabs.
              child: LayoutBuilder(
                builder: (context, box) {
                  final wide = _wide = box.maxWidth >= 840;
                  final panel = AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    // At the top, not floating in the middle of a tall side panel.
                    layoutBuilder: (current, previous) =>
                        Stack(alignment: Alignment.topCenter, children: [...previous, ?current]),
                    child: card != null
                        ? _cardControls(card)
                        : decoration != null
                        ? _decorationControls(decoration)
                        : _stepPanel(),
                  );
                  return Column(
                    children: [
                      if (_draft != null)
                        MaterialBanner(
                          leading: const AppIcon(Icons.restore_rounded),
                          content: Text(tr.posterResume),
                          actions: [
                            TextButton(onPressed: () => _answerDraft(resume: false), child: Text(tr.posterStartNew)),
                            FilledButton(onPressed: () => _answerDraft(resume: true), child: Text(tr.posterContinue)),
                          ],
                        ),
                      if (wide)
                        Expanded(
                          // Separate panels floating on the page, a gap between each, as an editor's are.
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              spacing: 12,
                              children: [
                                Material(
                                  color: scheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(10),
                                  clipBehavior: Clip.antiAlias,
                                  child: _stepRail(),
                                ),
                                Expanded(child: _posterArea(scheme)),
                                // A Material, not a coloured box: the list tiles in it draw their ink on it.
                                Material(
                                  color: scheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(10),
                                  clipBehavior: Clip.antiAlias,
                                  // A quieter, denser kit for the side panel, as an editor's panels are.
                                  child: Theme(
                                    data: Theme.of(context).copyWith(
                                      visualDensity: VisualDensity.compact,
                                      chipTheme: ChipThemeData(
                                        labelStyle: Theme.of(context).textTheme.labelMedium,
                                        padding: const EdgeInsets.symmetric(horizontal: 4),
                                        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
                                        shape: const StadiumBorder(),
                                        showCheckmark: false,
                                      ),
                                      iconButtonTheme: IconButtonThemeData(
                                        style: IconButton.styleFrom(
                                          iconSize: 20,
                                          foregroundColor: scheme.onSurfaceVariant,
                                        ),
                                      ),
                                    ),
                                    child: Container(
                                      width: 380,
                                      padding: const EdgeInsets.only(top: 20),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.stretch,
                                        children: [
                                          if (card == null)
                                            Padding(
                                              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                                              child: Text(
                                                switch (_step) {
                                                  _Step.photo => tr.posterPhoto,
                                                  _Step.songs => tr.posterSongs,
                                                  _Step.sound => 'Backsound',
                                                  _Step.layout => tr.posterLayout,
                                                  _Step.decor => tr.posterDecor,
                                                  _Step.layers => tr.posterLayers,
                                                  _Step.canvas => tr.posterCanvas,
                                                },
                                                style: Theme.of(context).textTheme.titleMedium
                                                    ?.copyWith(fontWeight: FontWeight.w600),
                                              ),
                                            ),
                                          Expanded(child: panel),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else ...[
                        Expanded(child: _posterArea(scheme)),
                        // A sheet of its own under the poster, at a steady height: the poster doesn't jump as panels change.
                        Material(
                          color: scheme.surfaceContainerLow,
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
                          clipBehavior: Clip.antiAlias,
                          child: Padding(
                            padding: const EdgeInsets.only(top: 14),
                            child: SizedBox(height: 248, child: panel),
                          ),
                        ),
                        if (card == null && decoration == null) _stepTabs(),
                      ],
                    ],
                  );
                },
              ),
            ),
            if (_makingGif)
              Positioned.fill(
                child: ColoredBox(
                  color: scheme.scrim.withValues(alpha: 0.35),
                  child: Center(
                    child: Material(
                      color: scheme.surfaceContainerHigh,
                      elevation: 6,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppIcon(Icons.motion_photos_on_rounded, color: scheme.primary, size: 28),
                              const SizedBox(height: 10),
                              Text(
                                _gifStatus.isEmpty ? 'Merender Live Poster…' : _gifStatus,
                                style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 12),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(99),
                                child: LinearProgressIndicator(value: _gifProgress, minHeight: 6),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  void _stepZoom(double factor) {
    final current = _view.value.getMaxScaleOnAxis();
    final next = (current * factor).clamp(1.0, 5.0);
    if ((next - 1.0).abs() < 0.02) {
      _view.value = Matrix4.identity();
      return;
    }
    final ratio = next / current;
    final m = _view.value.clone()..scaleByDouble(ratio, ratio, 1, 1);
    _view.value = m;
  }

  /// The poster, zoomable via the magnifying glass toggle, with Fit once zoomed.
  Widget _posterArea(ColorScheme scheme) => GestureDetector(
    // A click or tap beside the poster lets go of what is picked, as on the poster's empty part.
    behavior: HitTestBehavior.opaque,
    onTap: _zoomMode || _selected == null ? null : () => setState(() => _selected = null),
    child: Center(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Stack(
          children: [
            if (_zoomMode)
              InteractiveViewer(
                transformationController: _view,
                minScale: 1,
                maxScale: 5,
                panEnabled: true,
                scaleEnabled: true,
                child: Center(
                  child: AspectRatio(
                    aspectRatio: _shape.ratio,
                    child: IgnorePointer(ignoring: true, child: _canvas(scheme)),
                  ),
                ),
              )
            else
              // Bypass InteractiveViewer's ScaleGestureRecognizer when not in Zoom Mode so card drags never lose the arena.
              ListenableBuilder(
                listenable: _view,
                builder: (context, child) => Transform(transform: _view.value, child: child),
                child: Center(
                  child: AspectRatio(aspectRatio: _shape.ratio, child: _canvas(scheme)),
                ),
              ),
            if (_live != null) Positioned(left: 0, right: 0, bottom: 16, child: Center(child: _liveLabel(_live!))),
            if (_hasMotion)
              Positioned(
                left: 8,
                bottom: 8,
                child: FilledButton.tonalIcon(
                  onPressed: _playMotions,
                  icon: const AppIcon(Icons.play_arrow_rounded),
                  label: Text(tr.posterPlay),
                ),
              ),
            Positioned(
              right: 8,
              bottom: 8,
              child: ListenableBuilder(
                listenable: _view,
                builder: (context, _) {
                  final zoomed = _view.value.getMaxScaleOnAxis() > 1.01;
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_zoomMode) ...[
                        IconButton.filledTonal(
                          tooltip: tr.coverZoomOut,
                          onPressed: zoomed ? () => _stepZoom(0.75) : null,
                          icon: const AppIcon(Icons.zoom_out_rounded),
                        ),
                        const SizedBox(width: 6),
                        IconButton.filledTonal(
                          tooltip: tr.coverZoomIn,
                          onPressed: () => _stepZoom(1.35),
                          icon: const AppIcon(Icons.add_rounded),
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (zoomed) ...[
                        FilledButton.tonalIcon(
                          onPressed: () => _view.value = Matrix4.identity(),
                          icon: const AppIcon(Icons.fit_screen_rounded),
                          label: Text(tr.posterFit),
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (_zoomMode)
                        IconButton.filled(
                          tooltip: tr.zoomMode,
                          onPressed: () => setState(() => _zoomMode = false),
                          icon: const AppIcon(Icons.zoom_in_rounded),
                        )
                      else
                        IconButton.filledTonal(
                          tooltip: tr.zoomMode,
                          onPressed: () => setState(() {
                            _zoomMode = true;
                            _selected = null;
                          }),
                          icon: const AppIcon(Icons.zoom_in_rounded),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// The steps down the side of a wide window.
  Widget _stepRail() => NavigationRail(
    backgroundColor: Colors.transparent,
    selectedIndex: _step.index,
    onDestinationSelected: (i) => setState(() {
      _step = _Step.values[i];
      _selected = null;
    }),
    labelType: NavigationRailLabelType.all,
    groupAlignment: -0.85,
    destinations: [
      NavigationRailDestination(icon: const AppIcon(Icons.image_outlined), label: Text(tr.posterPhoto)),
      NavigationRailDestination(icon: const AppIcon(Icons.library_music_outlined), label: Text(tr.posterSongs)),
      NavigationRailDestination(icon: AppIcon(Icons.music_note_rounded), label: Text(tr.kindAudio)),
      NavigationRailDestination(icon: const AppIcon(Icons.auto_awesome_mosaic_outlined), label: Text(tr.posterLayout)),
      NavigationRailDestination(icon: const AppIcon(Icons.auto_awesome_outlined), label: Text(tr.posterDecor)),
      NavigationRailDestination(icon: const AppIcon(Icons.layers_outlined), label: Text(tr.posterLayers)),
      NavigationRailDestination(icon: const AppIcon(Icons.aspect_ratio_rounded), label: Text(tr.posterCanvas)),
    ],
  );

  // The poster ---------------------------------------------------------------------------------------------------

  /// A drag on the poster's empty part moves the photo: on the Photo step, or with the photo picked in Layers.
  bool get _movingPhoto =>
      _photo != null && !_photoLocked && (_selected is PosterPhoto || (_selected == null && _step == _Step.photo));

  Widget _canvas(ColorScheme scheme) => LayoutBuilder(
    builder: (context, box) {
      final size = box.biggest;
      // Cards are drawn at a phone's width (390) and scaled with the poster's shorter side, so a saved poster looks
      // as edited and a wide one doesn't blow them up.
      final unit = math.min(size.width, size.height * 9 / 16) / 390;
      var startZoom = _photoZoom;
      // Square corners, as the saved picture has: what is edited is exactly what is kept. No film grain over it.
      return GrainFree(
        child: ClipRect(
          child: Listener(
            onPointerDown: _fingerDown,
            onPointerMove: (e) => _fingerMove(e, size),
            onPointerUp: _fingerUp,
            onPointerCancel: _fingerUp,
            onPointerSignal: _wheel,
            child: RepaintBoundary(
              key: _poster,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  // The empty poster and the photo: a tap clears the pick; a drag moves the photo, a pinch zooms it.
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _selected = null),
                    onScaleStart: (_) {
                      startZoom = _photoZoom;
                      _pending = _movingPhoto ? _snapshot() : null;
                    },
                    onScaleUpdate: !_movingPhoto
                        ? null
                        : (d) => setState(() {
                            if (_pending case final before?) {
                              _remember(before);
                              _pending = null;
                            }
                            _photoAt += Offset(d.focalPointDelta.dx / size.width, d.focalPointDelta.dy / size.height);
                            if (d.pointerCount > 1) _photoZoom = (startZoom * d.scale).clamp(1.0, 4.0);
                          }),
                    child: _background(scheme, size),
                  ),
                  // Keep every layer in its true z-order so the preview stays accurate (e.g. cards behind the person
                  // cutout stay behind); only the selection border is drawn on top below.
                  for (final layer in _layers)
                    KeyedSubtree(
                      key: ObjectKey(layer),
                      child: switch (layer) {
                        final PosterItem item when item.visible => _card(item, size, unit),
                        final PosterDecoration d when d.visible => _decoration(d, size, unit),
                        // The person over the cards below them, from the same photo at the same place.
                        PosterPerson() when _cutout != null && _personShown => IgnorePointer(
                          child: Opacity(opacity: _personOpacity, child: _placed(_cutout!, size)),
                        ),
                        _ => const SizedBox.shrink(),
                      },
                    ),
                  if (_grain)
                    IgnorePointer(
                      child: CustomPaint(painter: _PosterGrain(), size: Size.infinite),
                    ),
                  if (_selected case final PosterItem item when item.visible && !_zoomMode)
                    _cardSelectionOutline(item, size, unit),
                  if (_guideX)
                    IgnorePointer(
                      child: Center(child: Container(width: 1.5, color: Colors.pinkAccent.withValues(alpha: 0.9))),
                    ),
                  if (_guideY)
                    IgnorePointer(
                      child: Center(child: Container(height: 1.5, color: Colors.pinkAccent.withValues(alpha: 0.9))),
                    ),
                  if (_watermark) _watermarkMark(unit),
                  if (_items.isEmpty && _photo == null)
                    IgnorePointer(
                      child: Center(
                        child: Padding(
                          padding: const EdgeInsets.all(32),
                          child: Text(
                            tr.posterEmpty,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.white70),
                          ),
                        ),
                      ),
                    ),
                  if (_cutting)
                    ColoredBox(
                      color: Colors.black45,
                      child: Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const CircularProgressIndicator(),
                            const SizedBox(height: 16),
                            Text(tr.posterFindingYou, style: const TextStyle(color: Colors.white)),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );

  Widget _watermarkMark(double unit) => IgnorePointer(
    child: Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: EdgeInsets.only(bottom: 24 * unit),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            AppLogo(size: 28 * unit),
            SizedBox(width: 8 * unit),
            Text(
              'Riflay',
              style: TextStyle(
                color: Colors.white,
                fontSize: 23 * unit,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.4,
                shadows: const [Shadow(color: Color(0x80000000), blurRadius: 8)],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// [bytes] (the photo or its cut-out) where the photo is: covering the poster, moved and zoomed.
  Widget _placed(Uint8List bytes, Size size) => Transform(
    alignment: Alignment.center,
    transform: Matrix4.translationValues(_photoAt.dx * size.width, _photoAt.dy * size.height, 0)
      ..scaleByDouble(_photoZoom, _photoZoom, 1, 1),
    child: Graded(
      grade: _grade,
      child: Image.memory(bytes, fit: BoxFit.cover, width: size.width, height: size.height, gaplessPlayback: true),
    ),
  );

  Widget _background(ColorScheme scheme, Size size) {
    if (_photo case final photo? when _photoShown) {
      return Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(color: scheme.surfaceContainerLowest),
          Opacity(opacity: _photoOpacity, child: _placed(photo, size)),
          Vignette(amount: _grade.vignette),
        ],
      );
    }
    if (_items.firstOrNull case final first?) return FadedCover(track: first.track, darken: 0.3, sharp: false);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [scheme.primaryContainer, scheme.surface],
        ),
      ),
    );
  }

  /// The picked card or decoration, drawn on top of the others.
  final _cardKeys = Expando<GlobalKey>();
  GlobalKey _keyFor(PosterItem item) => _cardKeys[item] ??= GlobalKey();

  double _handleStartScale = 1;
  double _handleStartDist = 1;
  double _handleStartAngle = 0;
  double _handleStartTilt = 0;
  double _handleStartPitch = 0;
  double _handleStartYaw = 0;

  /// Canva-style interactive selection bounding box drawn above all layers:
  /// - 4 corner circular handles for proportional resize (keeps card aspect ratio intact)
  /// - Bottom-center circular rotate handle (2D rotation, double-tap to reset)
  /// - Bottom-center circular 3D tilt handle (drag X/Y for yaw/pitch, double-tap to reset)
  Widget _cardSelectionOutline(PosterItem item, Size size, double unit) {
    final box = _cardKeys[item]?.currentContext?.findRenderObject() as RenderBox?;
    final cardSize = box != null && box.hasSize ? box.size : const Size(PosterCard.width, 396);
    final accent = Theme.of(context).colorScheme.primary;

    if (item.locked) {
      return Positioned(
        left: item.at.dx * size.width - cardSize.width / 2,
        top: item.at.dy * size.height,
        child: IgnorePointer(
          child: FractionalTranslation(
            translation: const Offset(0, -0.5),
            child: Transform(
              alignment: Alignment.center,
              transform: item.transform(unit),
              child: SizedBox(
                width: cardSize.width,
                height: cardSize.height,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(32),
                    border: Border.all(color: Colors.white54, width: 2 / (item.scale * unit)),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    final w = cardSize.width * item.scale * unit;
    final h = cardSize.height * item.scale * unit;
    final center = Offset(item.at.dx * size.width, item.at.dy * size.height);
    const pad = 48.0; // room around the box for corner dots + bottom rotate/3D buttons

    Offset localCenter() {
      final posterBox = _poster.currentContext?.findRenderObject() as RenderBox?;
      return posterBox != null ? posterBox.localToGlobal(center) : center;
    }

    Widget cornerDot(Alignment align, SystemMouseCursor cursor) {
      final dx = align.x < 0 ? pad - 9.0 : pad + w - 9.0;
      final dy = align.y < 0 ? pad - 9.0 : pad + h - 9.0;
      return Positioned(
        left: dx,
        top: dy,
        child: MouseRegion(
          cursor: cursor,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onPanStart: (d) {
              _remember();
              _handleStartScale = item.scale;
              _handleStartDist = (d.globalPosition - localCenter()).distance.clamp(24.0, 4000.0);
            },
            onPanUpdate: (d) {
              final dist = (d.globalPosition - localCenter()).distance;
              final next = (_handleStartScale * (dist / _handleStartDist)).clamp(0.35, 2.4);
              setState(() => item.scale = next);
            },
            child: Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: accent, width: 2),
                boxShadow: const [BoxShadow(color: Color(0x4D000000), blurRadius: 6, offset: Offset(0, 2))],
              ),
            ),
          ),
        ),
      );
    }

    Widget actionCircle({
      required IconData icon,
      required String tooltip,
      required VoidCallback onDoubleTap,
      required GestureDragStartCallback onPanStart,
      required GestureDragUpdateCallback onPanUpdate,
    }) {
      return Tooltip(
        message: tooltip,
        child: MouseRegion(
          cursor: SystemMouseCursors.grab,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTap: onDoubleTap,
            onPanStart: onPanStart,
            onPanUpdate: onPanUpdate,
            child: Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: accent.withValues(alpha: 0.7), width: 1.5),
                boxShadow: const [BoxShadow(color: Color(0x52000000), blurRadius: 8, offset: Offset(0, 2))],
              ),
              child: AppIcon(icon, size: 17, color: const Color(0xFF1A1B1F)),
            ),
          ),
        ),
      );
    }

    return Positioned(
      left: center.dx - (w / 2 + pad),
      top: center.dy - (h / 2 + pad),
      width: w + pad * 2,
      height: h + pad * 2,
      child: Transform.rotate(
        angle: item.tilt,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            // Crisp Canva-style bounding border + direct drag surface so moving a selected card always works smoothly.
            Positioned(
              left: pad,
              top: pad,
              width: w,
              height: h,
              child: MouseRegion(
                cursor: _dragging ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onScaleStart: (d) => _dragStart(item, d.focalPoint),
                  onScaleUpdate: (d) => _dragUpdate(item, d, size),
                  onScaleEnd: (_) => _dragEnd(),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular((28 * item.scale * unit).clamp(8.0, 40.0)),
                      border: Border.all(color: accent, width: 2),
                    ),
                  ),
                ),
              ),
            ),
            // 4 proportional corner resize handles (no side-stretch handles so card aspect ratio stays crisp).
            cornerDot(Alignment.topLeft, SystemMouseCursors.resizeUpLeftDownRight),
            cornerDot(Alignment.topRight, SystemMouseCursors.resizeUpRightDownLeft),
            cornerDot(Alignment.bottomLeft, SystemMouseCursors.resizeUpRightDownLeft),
            cornerDot(Alignment.bottomRight, SystemMouseCursors.resizeUpLeftDownRight),
            // Bottom-center Rotate (2D) + 3D Tilt handles.
            Positioned(
              left: 0,
              right: 0,
              top: pad + h + 12,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  actionCircle(
                    icon: Icons.sync_rounded,
                    tooltip: tr.posterRotateHint,
                    onDoubleTap: () {
                      _remember();
                      setState(() => item.tilt = 0);
                    },
                    onPanStart: (d) {
                      _remember();
                      final v = d.globalPosition - localCenter();
                      _handleStartAngle = math.atan2(v.dy, v.dx);
                      _handleStartTilt = item.tilt;
                    },
                    onPanUpdate: (d) {
                      final v = d.globalPosition - localCenter();
                      final angle = math.atan2(v.dy, v.dx);
                      var next = _handleStartTilt + (angle - _handleStartAngle);
                      while (next > math.pi) {
                        next -= 2 * math.pi;
                      }
                      while (next < -math.pi) {
                        next += 2 * math.pi;
                      }
                      if (next.abs() < 0.06) next = 0; // gentle snap to 0°
                      setState(() => item.tilt = next);
                    },
                  ),
                  const SizedBox(width: 10),
                  actionCircle(
                    icon: Icons.threed_rotation_rounded,
                    tooltip: tr.posterTiltHint,
                    onDoubleTap: () {
                      _remember();
                      setState(() {
                        item.pitch = 0;
                        item.yaw = 0;
                      });
                    },
                    onPanStart: (_) {
                      _remember();
                      _handleStartPitch = item.pitch;
                      _handleStartYaw = item.yaw;
                    },
                    onPanUpdate: (d) {
                      _handleStartYaw = (_handleStartYaw + d.delta.dx * 0.008).clamp(-0.75, 0.75);
                      _handleStartPitch = (_handleStartPitch - d.delta.dy * 0.008).clamp(-0.75, 0.75);
                      setState(() {
                        item.yaw = _handleStartYaw;
                        item.pitch = _handleStartPitch;
                      });
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// How long the pick's outline and the other cards' dimming take to change.
  static const _pickFade = Duration(milliseconds: 160);

  Widget _card(PosterItem item, Size size, double unit) {
    final selected = identical(item, _selected);
    // The other cards a little dimmed while one is picked, as Lightroom does: the picked one stands out.
    final dimmed = !selected && _selected is PosterItem;
    return Positioned(
      left: item.at.dx * size.width - PosterCard.width / 2,
      top: item.at.dy * size.height,
      // Its middle on its place, whatever its height (a fixed guess had drawn cards higher than their place).
      child: FractionalTranslation(
        translation: const Offset(0, -0.5),
        child: IgnorePointer(
          ignoring: item.locked,
          // Its motion while the poster plays; still otherwise.
          child: ListenableBuilder(
            listenable: _play,
            builder: (context, child) {
              final m = item.motionAt(_playAt);
              // Reduced motion: no swing and no light; it still fades, slides and grows in.
              final moves = LayoutPrefs.moves && !MediaQuery.disableAnimationsOf(context);
              final shine = moves ? m.shine : null;
              return Transform.translate(
                offset: Offset(0, m.drop * size.height),
                child: Transform.scale(
                  scale: m.grow,
                  child: Opacity(
                    opacity: m.opacity,
                    child: AnimatedOpacity(
                      opacity: item.opacity * (dimmed ? 0.6 : 1),
                      duration: _pickFade,
                      child: PosterSlab(
                        style: item.style,
                        thickness: item.depth,
                        transform: item.transform(unit, turn: moves ? m.turn : 0),
                        child: shine == null
                            ? child!
                            : Stack(
                                children: [
                                  child!,
                                  Positioned.fill(
                                    child: CardGlare(
                                      radius: 32,
                                      light: Offset(shine * 2 - 1, -0.6),
                                      band: -2.2 + 4.4 * shine,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                  ),
                ),
              );
            },
            child: Listener(
              onPointerDown: (e) => _touched(item, e.position),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() => _selected = item),
                onScaleStart: (d) => _dragStart(item, d.focalPoint),
                onScaleUpdate: (d) => _dragUpdate(item, d, size),
                onScaleEnd: (_) => _dragEnd(),
                // A thin, firm white outline (2 points on screen whatever the card's size), faded in and out.
                child: AnimatedContainer(
                  duration: _pickFade,
                  curve: Curves.easeOut,
                  foregroundDecoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(32),
                    border: Border.all(
                      color: selected ? Colors.white : Colors.white.withValues(alpha: 0),
                      width: 2 / (item.scale * unit),
                    ),
                  ),
                  // A hand over what can be dragged, closed while dragging.
                  child: MouseRegion(
                    cursor: _dragging && selected ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
                    child: PosterCard(
                      key: _keyFor(item),
                      track: item.track,
                      progress: item.progress,
                      style: item.style,
                      playShape: item.playShape,
                      bar: item.bar,
                      live: _livePoster,
                      livePhase: _liveCapturePhase,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // Moving a card or a decoration ---------------------------------------------------------------------------------

  /// Whether [layer] is a card or a decoration that can be moved (not locked).
  bool _movable(Object? layer) =>
      (layer is PosterItem && !layer.locked) || (layer is PosterDecoration && !layer.locked);

  ({Offset at, double scale, double tilt}) _poseOf(Object layer) => switch (layer) {
    final PosterItem i => (at: i.at, scale: i.scale, tilt: i.tilt),
    final PosterDecoration d => (at: d.at, scale: d.scale, tilt: d.tilt),
    _ => (at: const Offset(0.5, 0.5), scale: 1, tilt: 0),
  };

  /// Upright now (its turn snapped to 0), so the snap is felt once, as it is reached.
  bool _upright = false;

  /// [layer] put at [_dragAt] (snapped to the middle lines when near them), and sized and turned when given (snapped
  /// upright when near it), a light tick felt as either snap is reached.
  void _place(Object layer, {double? scale, double? tilt}) {
    // Kept on the poster, [_dragAt] itself left as it is: back from past the edge, it is under the pointer again.
    final to = Offset(_dragAt.dx.clamp(0.0, 1.0), _dragAt.dy.clamp(0.0, 1.0));
    final x = (to.dx - 0.5).abs() < _snapAt, y = (to.dy - 0.5).abs() < _snapAt;
    if ((x && !_guideX) || (y && !_guideY)) unawaited(HapticFeedback.selectionClick());
    _guideX = x;
    _guideY = y;
    final at = Offset(x ? 0.5 : to.dx, y ? 0.5 : to.dy);
    double? turn;
    if (tilt != null) {
      // Kept within a half turn either way: a pinch crossing the angle's wrap had spun the card round.
      final t = (tilt + math.pi) % (2 * math.pi) - math.pi;
      final upright = t.abs() < _snapTurn;
      if (upright && !_upright) unawaited(HapticFeedback.selectionClick());
      _upright = upright;
      turn = upright ? 0 : t;
    }
    switch (layer) {
      case final PosterItem i:
        i.at = at;
        if (scale != null) i.scale = scale.clamp(0.3, 2.5);
        if (turn != null) i.tilt = turn;
      case final PosterDecoration d:
        d.at = at;
        if (scale != null) d.scale = scale.clamp(0.2, 6.0);
        if (turn != null) d.tilt = turn;
    }
  }

  /// A finger's or the mouse's drag on a card or decoration (one finger: two are the canvas's pinch, below).
  bool _dragging = false;

  /// Where the drag began on screen, and where the layer was then: the layer is placed by how far the pointer has
  /// gone from there, so the spot held stays under it. Moves added up step by step had left it behind: the first
  /// few points (the dead zone) were lost, and so was every move past the poster's edge.
  Offset? _dragFrom;
  Offset _dragStartAt = Offset.zero;

  void _dragStart(Object layer, Offset from) {
    _dragFrom = identical(layer, _downOn) ? _downAt ?? from : from;
    _dragStartAt = _dragAt = _poseOf(layer).at;
    _pending = _snapshot();
    _dragging = true;
    setState(() => _selected = layer);
  }

  void _dragUpdate(Object layer, ScaleUpdateDetails d, Size size) {
    if (_pinch != null) {
      // Picked up again from wherever the pinch leaves it.
      _dragFrom = null;
      return;
    }
    final from = _dragFrom;
    if (from == null) {
      _dragFrom = d.focalPoint;
      _dragStartAt = _poseOf(layer).at;
      return;
    }
    final moved = d.focalPoint - from;
    if (_pending != null && moved.distance <= _deadZone) return;
    setState(() {
      if (_pending case final before?) {
        _remember(before);
        _pending = null;
      }
      // The pointer's move on screen (through the view's zoom), as a part of the poster.
      final zoom = _view.value.getMaxScaleOnAxis();
      _dragAt = _dragStartAt + Offset(moved.dx / size.width, moved.dy / size.height) / zoom;
      _place(layer);
    });
  }

  void _dragEnd() => setState(() {
    _dragging = false;
    _dragFrom = null;
    _downOn = null;
    _downAt = null;
    _pending = null;
    _guideX = _guideY = false;
  });

  /// The fingers on the canvas, where they are (in the poster's own points), first down first.
  final _fingers = <int, Offset>{};

  /// The card or decoration the first finger came down on, if any.
  Object? _downOn;

  /// Two fingers sizing, turning and moving one layer: the picked one, or the one the first finger is on, wherever
  /// the second lands (two on a small decoration had been hard to fit).
  ({Object layer, double span, double angle, Offset middle, double scale, double tilt, Offset at})? _pinch;

  Offset? _downAt;

  void _touched(Object layer, Offset at) {
    // Runs before the canvas counts the finger: the first finger's layer.
    if (_fingers.isEmpty) {
      _downOn = layer;
      _downAt = at;
    }
  }

  void _fingerDown(PointerDownEvent e) {
    _fingers[e.pointer] = e.localPosition;
    if (_fingers.length != 2) return;
    final layer = _movable(_downOn) ? _downOn : (_movable(_selected) ? _selected : null);
    if (layer == null) return;
    final [a, b] = _fingers.values.toList();
    final pose = _poseOf(layer);
    setState(() {
      if (_pending case final before?) {
        _remember(before);
        _pending = null;
      } else if (!_dragging) {
        _remember();
      }
      _selected = layer;
      _upright = pose.tilt == 0;
      _pinch = (
        layer: layer,
        span: math.max(1.0, (a - b).distance),
        angle: (b - a).direction,
        middle: (a + b) / 2,
        scale: pose.scale,
        tilt: pose.tilt,
        at: pose.at,
      );
    });
  }

  void _fingerMove(PointerMoveEvent e, Size size) {
    if (!_fingers.containsKey(e.pointer)) return;
    _fingers[e.pointer] = e.localPosition;
    final p = _pinch;
    if (p == null || _fingers.length < 2) return;
    final [a, b] = _fingers.values.take(2).toList();
    setState(() {
      final middle = (a + b) / 2;
      _dragAt = p.at + Offset((middle.dx - p.middle.dx) / size.width, (middle.dy - p.middle.dy) / size.height);
      _place(p.layer, scale: p.scale * (a - b).distance / p.span, tilt: p.tilt + (b - a).direction - p.angle);
    });
  }

  void _fingerUp(PointerEvent e) {
    _fingers.remove(e.pointer);
    if (_fingers.isEmpty) _downOn = _downAt = null;
    if (_pinch != null && _fingers.length < 2) {
      setState(() {
        _pinch = null;
        _guideX = _guideY = false;
      });
    }
  }

  /// When the wheel last turned: a burst of wheel steps is one change to undo.
  DateTime _lastWheel = DateTime(0);

  /// The mouse wheel over the poster sizes the picked card or decoration; with Shift (or sideways), turns it.
  void _wheel(PointerSignalEvent e) {
    final layer = _selected;
    if (e is! PointerScrollEvent || layer == null || !_movable(layer)) return;
    GestureBinding.instance.pointerSignalResolver.register(e, (e) {
      final scroll = (e as PointerScrollEvent).scrollDelta;
      final turn = HardwareKeyboard.instance.isShiftPressed || (scroll.dy == 0 && scroll.dx != 0);
      final by = scroll.dy != 0 ? scroll.dy : scroll.dx;
      final now = DateTime.now();
      setState(() {
        if (now.difference(_lastWheel) > const Duration(milliseconds: 700)) _remember();
        _lastWheel = now;
        final pose = _poseOf(layer);
        _dragAt = pose.at;
        _upright = pose.tilt == 0;
        // A wheel step (100) a fifteenth bigger or smaller, or about 9° round.
        turn ? _place(layer, tilt: pose.tilt + by * 0.0015) : _place(layer, scale: pose.scale * math.exp(-by / 1500));
        _guideX = _guideY = false;
      });
    });
  }

  // The steps ----------------------------------------------------------------------------------------------------

  /// The steps, in the order a poster is made: horizontally scrollable M3 pill tabs so 7 steps stay crisp on phones.
  Widget _stepTabs() {
    final scheme = Theme.of(context).colorScheme;
    final items = <(_Step, IconData, String)>[
      (_Step.photo, Icons.image_outlined, tr.posterPhoto),
      (_Step.songs, Icons.library_music_outlined, tr.posterSongs),
      (_Step.sound, Icons.music_note_rounded, tr.kindAudio),
      (_Step.layout, Icons.auto_awesome_mosaic_outlined, tr.posterLayout),
      (_Step.decor, Icons.auto_awesome_outlined, tr.posterDecor),
      (_Step.layers, Icons.layers_outlined, tr.posterLayers),
      (_Step.canvas, Icons.aspect_ratio_rounded, tr.posterCanvas),
    ];
    return Material(
      color: scheme.surfaceContainer,
      child: SizedBox(
        height: 62,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          itemCount: items.length,
          separatorBuilder: (_, _) => const SizedBox(width: 6),
          itemBuilder: (context, i) {
            final (step, icon, label) = items[i];
            final active = _step == step;
            return Material(
              color: active ? scheme.secondaryContainer : Colors.transparent,
              shape: const StadiumBorder(),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => setState(() => _step = step),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      AppIcon(icon, size: 19, color: active ? scheme.onSecondaryContainer : scheme.onSurfaceVariant),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                          fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                          color: active ? scheme.onSecondaryContainer : scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _stepPanel() => Padding(
    key: ValueKey(_step),
    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
    child: switch (_step) {
      _Step.photo => _photoStep(),
      _Step.songs => _songsStep(),
      _Step.sound => _soundStep(),
      _Step.layout => _layoutStep(),
      _Step.decor => _decorStep(),
      _Step.layers => _layersStep(),
      _Step.canvas => _canvasStep(),
    },
  );

  String _mmss(Duration d) {
    final s = d.inSeconds.clamp(0, 36000);
    final m = s ~/ 60;
    final rem = s % 60;
    return '$m:${rem.toString().padLeft(2, '0')}';
  }

  /// Plays the picked part of the backsound, apart from the app's own player.
  AudioPlayer? _clipPlayer;
  bool _clipPlaying = false;

  /// Where in the file the clip being previewed starts.
  Duration _clipFrom = Duration.zero;

  /// The backsound's waveform for the clip picker; null for a stream, or until it is measured.
  Uint8List? _clipBars;
  String? _clipBarsFor;

  void _wantClipBars(Track? t) {
    if (t?.id == _clipBarsFor) return;
    _clipBarsFor = t?.id;
    _clipBars = null;
    if (t == null || LayoutPrefs.lightweight) return;
    final local = t.path != null && t.extensionId == null ? t : PlayerScope.read(context).downloadedCopy(t);
    // A part of a bigger file (a cue sheet) would need the file's own length to slice its waveform.
    if (local == null || local.start != null) return;
    AudioAnalysis.of(local, waveform: true).then((r) {
      if (mounted && _clipBarsFor == t.id && r?.waveform != null) setState(() => _clipBars = r!.waveform);
    }, onError: (Object e) => debugPrint('Clip waveform of ${t.title}: $e'));
  }

  /// Plays the clip once from its start, restarting it if it was playing.
  Future<void> _playClip() async {
    final t = _backsoundTrack;
    if (t == null) return;
    final c = PlayerScope.read(context);
    final local = t.path != null && t.extensionId == null ? t : c.downloadedCopy(t);
    final AudioSource song;
    var offset = Duration.zero;
    if (local?.path case final path?) {
      song = AudioSource.file(path);
      offset = local!.start ?? Duration.zero;
    } else if (t.videoId case final id?) {
      song = YoutubeAudioSource(id, yt: c.youtube.client, aac: true);
    } else {
      return;
    }
    if (c.isPlaying) unawaited(c.pause());
    _clipFrom = offset + _backsoundStart;
    // A stream (YouTube) can't be clipped: it is played from the clip's start and stopped at its end.
    final player = _clipPlayer ??= AudioPlayer()
      ..positionStream.listen((at) {
        if (_clipPlaying && at >= _clipFrom + Duration(seconds: _videoDurationSec)) unawaited(_stopClip());
      })
      ..playerStateStream.listen((s) {
        if (s.processingState == ProcessingState.completed && mounted) unawaited(_stopClip());
      });
    setState(() => _clipPlaying = true);
    try {
      await player.setAudioSource(song, initialPosition: _clipFrom);
      if (_clipPlaying) unawaited(player.play());
    } catch (e) {
      debugPrint('Poster clip preview failed: $e');
      if (mounted) setState(() => _clipPlaying = false);
    }
  }

  Future<void> _stopClip() async {
    if (mounted && _clipPlaying) setState(() => _clipPlaying = false);
    await _clipPlayer?.stop();
  }

  Widget _soundStep() {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final track = _backsoundTrack;
    final trackDur = track?.duration ?? const Duration(minutes: 3);
    _backsoundStart = clipStartIn(_backsoundStart, _videoDurationSec, trackDur);
    _wantClipBars(track);

    return SmoothWheel(
      builder: (_, wheel) => ListView(
        controller: wheel,
        padding: const EdgeInsets.only(bottom: 12),
        children: [
          // Selected Backsound card
          Material(
            color: scheme.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(18),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  if (track != null)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Artwork(track: track, size: 42),
                    )
                  else
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: AppIcon(Icons.music_off_rounded, color: scheme.onSurfaceVariant, size: 20),
                    ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track?.title ?? 'Tanpa Backsound',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          track != null
                              ? (track.artist.isEmpty ? 'Audio MP4 Story' : track.artist)
                              : 'Pilih lagu untuk video MP4 IG Story',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: () async {
                      final picked = await _pickSong();
                      if (picked != null && mounted) {
                        setState(() {
                          _backsoundTrack = picked;
                          _backsoundStart = Duration.zero;
                          unawaited(_stopClip());
                        });
                      }
                    },
                    style: FilledButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
                      minimumSize: const Size(0, 34),
                    ),
                    child: Text(track == null ? 'Pilih' : 'Ganti'),
                  ),
                  if (track != null) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: tr.posterRemoveBacksound,
                      visualDensity: VisualDensity.compact,
                      onPressed: () {
                        unawaited(_stopClip());
                        setState(() => _backsoundTrack = null);
                      },
                      icon: const AppIcon(Icons.close_rounded, size: 18),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (_items.length > 1) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final item in _items) ...[
                    ChoiceChip(
                      selected: track?.id == item.track.id,
                      label: Text(item.track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      onSelected: (_) => setState(() {
                        _backsoundTrack = item.track;
                        _backsoundStart = Duration.zero;
                        unawaited(_stopClip());
                      }),
                    ),
                    const SizedBox(width: 6),
                  ],
                ],
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (track != null)
            Row(
              children: [
                Text(tr.posterAudioClip, style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                const Spacer(),
                Text(
                  '${_mmss(_backsoundStart)} → ${_mmss(_backsoundStart + Duration(seconds: _videoDurationSec))}',
                  style: text.labelMedium?.copyWith(color: scheme.primary, fontWeight: FontWeight.w700),
                ),
              ],
            ),
          const SizedBox(height: 10),
          StreamBuilder<Duration>(
            stream: _clipPlayer?.positionStream,
            builder: (context, snap) {
              final played = (snap.data ?? Duration.zero) - _clipFrom;
              return ClipPicker(
                lengthSec: _videoDurationSec,
                onLength: (sec) {
                  setState(() => _videoDurationSec = sec);
                  if (_clipPlaying) unawaited(_playClip());
                },
                total: track == null ? null : trackDur,
                start: _backsoundStart,
                bars: _clipBars,
                onStart: (at) => setState(() => _backsoundStart = at),
                onSettled: () {
                  if (_clipPlaying) unawaited(_playClip());
                },
                progress: _clipPlaying ? (played.inMilliseconds / (_videoDurationSec * 1000)).clamp(0.0, 1.0) : null,
              );
            },
          ),
          if (track != null) ...[
            const SizedBox(height: 10),
            Center(
              child: FilledButton.tonalIcon(
                key: const ValueKey('posterClipPreview'),
                onPressed: _clipPlaying ? _stopClip : _playClip,
                icon: AppIcon(_clipPlaying ? Icons.stop_rounded : Icons.play_arrow_rounded),
                label: Text(_clipPlaying ? tr.stop : tr.settingsPreview),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _liveLabel(String text) {
    final scheme = Theme.of(context).colorScheme;
    final (name, value) = (text.substring(0, text.lastIndexOf(' ')), text.substring(text.lastIndexOf(' ') + 1));
    return Material(
      color: scheme.surfaceContainerHighest,
      shape: const StadiumBorder(),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(name, style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: ShapeDecoration(color: scheme.primary, shape: const StadiumBorder()),
              child: Text(
                value,
                style: TextStyle(color: scheme.onPrimary, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Material's adjust row: a pill per setting, the picked one lit, and one slider for it.
  Widget _adjuster(List<_Knob> knobs, int at, ValueChanged<int> pick, {bool locked = false}) {
    final scheme = Theme.of(context).colorScheme;
    final knob = knobs[at.clamp(0, knobs.length - 1)];
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            children: [
              for (final (i, k) in knobs.indexed)
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: Tooltip(
                    message: k.label,
                    child: Material(
                      color: identical(k, knob) ? scheme.primaryContainer : scheme.surfaceContainerHigh,
                      shape: const StadiumBorder(),
                      clipBehavior: Clip.antiAlias,
                      child: InkWell(
                        onTap: () => pick(i),
                        child: SizedBox(
                          width: 64,
                          child: AppIcon(
                            k.icon,
                            color: identical(k, knob) ? scheme.onPrimaryContainer : scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          children: [
            SizedBox(width: 96, child: Text(knob.label, style: Theme.of(context).textTheme.labelLarge)),
            Expanded(
              child: Slider(
                // ignore: deprecated_member_use
                year2023: _classicSlider ? false : null,
                value: knob.value.clamp(knob.min, knob.max),
                min: knob.min,
                max: knob.max,
                onChangeStart: (_) => setState(() {
                  _remember();
                  _live = '${knob.label} ${knob.shown}';
                }),
                onChanged: locked
                    ? null
                    : (v) => setState(() {
                        knob.set(v);
                        final now = _Knob(
                          knob.icon,
                          knob.label,
                          v,
                          knob.min,
                          knob.max,
                          knob.set,
                          neutral: knob.neutral,
                          percent: knob.percent,
                          raw: knob.raw,
                        );
                        _live = '${knob.label} ${now.shown}';
                      }),
                onChangeEnd: (_) => setState(() => _live = null),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// The photo cut out again, with the model now picked.
  Future<void> _recut() async {
    final photo = _photo;
    if (photo == null) return;
    setState(() => _cutting = true);
    Uint8List? cut;
    try {
      cut = await SubjectCutout.cutout(photo, model: _model);
    } catch (e) {
      debugPrint('Poster: no cutout: $e');
    }
    if (!mounted || !identical(_photo, photo)) return;
    setState(() {
      _remember();
      _cutout = cut;
      _cutting = false;
    });
  }

  /// [m] picked: fetched first when it isn't on the device (its size said, and its licence accepted where it has one).
  Future<void> _chooseModel(CutoutModel m) async {
    if (m == _model || _fetching != null) return;
    if (!m.downloaded) {
      final size = (m.bytes / (1 << 20)).round();
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(tr.posterModelDownloadTitle(_modelName(m))),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(tr.posterModelDownloadBody(size)),
              if (m.licence case final licence?) ...[
                const SizedBox(height: 12),
                Text(tr.posterModelRmbgLicence),
                TextButton.icon(
                  onPressed: () => launchUrl(Uri.parse(licence), mode: LaunchMode.externalApplication),
                  icon: const AppIcon(Icons.open_in_new_rounded, size: 18),
                  label: Text(tr.posterReadLicence),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(tr.cancel)),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              child: Text(m.licence == null ? tr.posterDownload : tr.posterAcceptDownload),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      setState(() {
        _fetching = m;
        _fetched = 0;
      });
      try {
        await SubjectCutout.download(
          m,
          progress: (v) {
            if (mounted) setState(() => _fetched = v);
          },
        );
      } catch (e) {
        debugPrint('Poster: model not downloaded: $e');
        if (mounted) {
          setState(() => _fetching = null);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.posterModelFailed)));
        }
        return;
      }
      if (!mounted) return;
      setState(() => _fetching = null);
    }
    setState(() => _model = m);
    unawaited(SubjectCutout.pick(m));
    await _recut();
  }

  String _modelName(CutoutModel m) => switch (m) {
    CutoutModel.builtIn => tr.posterModelBuiltIn,
    CutoutModel.modnet => 'MODNet',
    CutoutModel.rmbg => 'RMBG',
  };

  /// The cut-out models to pick from, a line on each, and a download's progress.
  Widget _modelChooser() {
    final text = Theme.of(context).textTheme;
    final fetching = _fetching;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(tr.posterCutoutModel, style: text.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final m in CutoutModel.values)
              ChoiceChip(
                avatar: m.downloaded ? null : const AppIcon(Icons.download_rounded, size: 16),
                label: Text(_modelName(m)),
                selected: _model == m,
                onSelected: _cutting || fetching != null ? null : (_) => _chooseModel(m),
              ),
          ],
        ),
        const SizedBox(height: 4),
        if (fetching != null) ...[
          Text(tr.posterModelDownloading(_modelName(fetching)), style: text.bodySmall),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: _fetched > 0 ? _fetched : null),
        ] else
          Text(switch (_model) {
            CutoutModel.builtIn => tr.posterModelBuiltInHint,
            CutoutModel.modnet => tr.posterModelModnetHint,
            CutoutModel.rmbg => tr.posterModelRmbgHint,
          }, style: text.bodySmall),
      ],
    );
  }

  String _hdName(UpscaleModel m) => switch (m) {
    UpscaleModel.fast => tr.posterHdFast,
    UpscaleModel.best => tr.posterHdBest,
  };

  int _megabytes(UpscaleModel m) => (m.bytes / (1 << 20)).round();

  /// [m] picked to make photos HD: fetched first when it isn't on the device (its size said; Cancel keeps the one
  /// picked before).
  Future<void> _chooseHd(UpscaleModel m) async {
    if (_hdFetching != null || _hdCancel != null) return;
    if (!m.downloaded) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(tr.posterModelDownloadTitle(_hdName(m))),
          content: Text(tr.posterModelDownloadBody(_megabytes(m))),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: Text(tr.cancel)),
            FilledButton(onPressed: () => Navigator.of(context).pop(true), child: Text(tr.posterDownload)),
          ],
        ),
      );
      if (ok != true || !mounted) return;
      setState(() {
        _hdFetching = m;
        _hdDone = 0;
      });
      try {
        await PhotoUpscale.download(
          m,
          progress: (v) {
            if (mounted) setState(() => _hdDone = v);
          },
        );
      } catch (e) {
        debugPrint('Poster: HD model not downloaded: $e');
        if (mounted) {
          setState(() => _hdFetching = null);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.posterModelFailed)));
        }
        return;
      }
      if (!mounted) return;
      setState(() => _hdFetching = null);
    }
    setState(() => _hd = m);
    unawaited(PhotoUpscale.pick(m));
  }

  /// The photo made HD with the picked model, then cut out again so the person is as sharp; one step to undo.
  Future<void> _makeHd() async {
    final photo = _photo, m = _hd;
    if (photo == null || m == null) return;
    final run = PhotoUpscale.upscale(
      photo,
      m,
      progress: (v) {
        if (mounted) setState(() => _hdDone = v);
      },
    );
    setState(() {
      _hdCancel = run.cancel;
      _hdDone = 0;
    });
    Uint8List? hd;
    try {
      hd = await run.result;
    } catch (e) {
      debugPrint('Poster: no HD photo: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.posterHdFailed)));
    }
    if (!mounted) return;
    setState(() => _hdCancel = null);
    if (hd == null || !identical(_photo, photo)) return;
    setState(() {
      _remember();
      _photo = hd;
      _cutting = true;
    });
    Uint8List? cut;
    try {
      cut = await SubjectCutout.cutout(hd, model: _model);
    } catch (e) {
      debugPrint('Poster: no cutout: $e');
    }
    if (!mounted || !identical(_photo, hd)) return;
    // The cut-out from before stays when the HD photo can't be cut out: it has the same proportions.
    setState(() {
      _cutout = cut ?? _cutout;
      _cutting = false;
    });
  }

  /// The HD models to pick from, with their size and a line on each, and the button that makes the photo HD (or a
  /// download's or the work's progress, with Cancel).
  Widget _hdChooser() {
    final text = Theme.of(context).textTheme;
    final hd = _hd, busy = _hdFetching != null || _hdCancel != null;
    final ready = hd != null && hd.downloaded;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(tr.posterHd, style: text.labelLarge),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final m in UpscaleModel.values)
              ChoiceChip(
                avatar: m.downloaded ? null : const AppIcon(Icons.download_rounded, size: 16),
                label: Text(tr.posterHdModel(_hdName(m), _megabytes(m))),
                selected: hd == m,
                onSelected: busy || _cutting ? null : (_) => _chooseHd(m),
              ),
          ],
        ),
        const SizedBox(height: 4),
        if (_hdFetching case final m?) ...[
          Text(tr.posterModelDownloading(_hdName(m)), style: text.bodySmall),
          const SizedBox(height: 4),
          LinearProgressIndicator(value: _hdDone > 0 ? _hdDone : null),
        ] else if (_hdCancel case final cancel?)
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr.posterHdWorking, style: text.bodySmall),
                    const SizedBox(height: 4),
                    LinearProgressIndicator(value: _hdDone > 0 ? _hdDone : null),
                  ],
                ),
              ),
              TextButton(onPressed: cancel, child: Text(tr.cancel)),
            ],
          )
        else ...[
          Text(switch (hd) {
            null => tr.posterHdHint,
            UpscaleModel.fast => tr.posterHdFastHint,
            UpscaleModel.best => tr.posterHdBestHint,
          }, style: text.bodySmall),
          const SizedBox(height: 6),
          Row(
            children: [
              FilledButton.tonalIcon(
                onPressed: _photo != null && ready && !_cutting ? _makeHd : null,
                icon: const AppIcon(Icons.hd_outlined),
                label: Text(tr.posterMakeHd),
              ),
              if (ready)
                IconButton(
                  tooltip: tr.posterHdDelete,
                  onPressed: () async {
                    await PhotoUpscale.delete(hd);
                    if (mounted) setState(() {});
                  },
                  icon: const AppIcon(Icons.delete_outline_rounded),
                ),
            ],
          ),
        ],
      ],
    );
  }

  /// The editor in a wide window (a side panel), set as it is laid out.
  bool _wide = false;

  /// A row of choices: a strip to scroll sideways on a phone, all of them in rows in a wide window's side panel.
  /// Choices in rows down the panel, centred on a phone: a phone's panel filled instead of one row scrolled sideways
  /// with room left empty under it.
  Widget _grid({required List<Widget> children}) => Wrap(
    spacing: 12,
    runSpacing: 10,
    alignment: _wide ? WrapAlignment.start : WrapAlignment.center,
    children: children,
  );

  Widget _row({required double height, required List<Widget> children}) => _wide
      ? Wrap(runSpacing: 10, children: children)
      : SizedBox(
          height: height,
          // Not cut off at the panel's margins: a row scrolled sideways runs on to the screen's edges.
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            // A handful of choices: all built, not only those on screen.
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: children),
          ),
        );

  /// The side panel's sections folded away, by title.
  final _folded = <String>{};

  /// A Lightroom-style section: its name in small capitals with a chevron to fold it, its settings under it.
  Widget _section(String title, List<Widget> children, {List<Widget> actions = const []}) {
    final open = !_folded.contains(title);
    final text = Theme.of(context).textTheme;
    final quiet = Theme.of(context).colorScheme.onSurfaceVariant;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => setState(() => open ? _folded.add(title) : _folded.remove(title)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 12, 12, 12),
            child: Row(
              children: [
                AppIcon(open ? Icons.expand_more_rounded : Icons.chevron_right_rounded, size: 16, color: quiet),
                const SizedBox(width: 8),
                Text(
                  title.toUpperCase(),
                  style: text.labelSmall?.copyWith(
                    fontSize: 11,
                    letterSpacing: 1.6,
                    fontWeight: FontWeight.w600,
                    color: quiet,
                  ),
                ),
                const Spacer(),
                ...actions,
              ],
            ),
          ),
        ),
        if (open)
          Padding(
            padding: const EdgeInsets.fromLTRB(22, 0, 18, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        Divider(height: 1, color: Theme.of(context).colorScheme.outlineVariant.withValues(alpha: 0.4)),
      ],
    );
  }

  /// A Lightroom slider: the name, the slider and the value on one line; a double click on the name sets it back to
  /// neutral.
  /// Whether the user's slider look is Classic: only then do the editor's sliders take a look of their own.
  bool get _classicSlider => LayoutPrefs.instance.volumeSlider == VolumeSliderShape.classic;

  Widget _lrSlider(_Knob k, {bool locked = false}) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final centred = k.neutral > k.min && !k.percent && !k.raw;
    final shown = k.shown;
    return SizedBox(
      height: 34,
      child: Row(
        children: [
          SizedBox(
            width: 96,
            child: GestureDetector(
              onDoubleTap: locked
                  ? null
                  : () => setState(() {
                      _remember();
                      k.set(k.neutral);
                    }),
              child: Text(
                k.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.bodyMedium?.copyWith(fontSize: 13, color: scheme.onSurface.withValues(alpha: 0.9)),
              ),
            ),
          ),
          Expanded(
            child: SliderTheme(
              // The look the user picked for sliders (Pill, Thin line) as anywhere else; Classic gets the slim one.
              data: !_classicSlider
                  ? SliderTheme.of(context)
                  : SliderTheme.of(context).copyWith(
                      trackHeight: 1.5,
                      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 5, elevation: 0, pressedElevation: 0),
                      overlayShape: const RoundSliderOverlayShape(overlayRadius: 12),
                      activeTrackColor: scheme.onSurface.withValues(alpha: 0.7),
                      inactiveTrackColor: scheme.outlineVariant.withValues(alpha: 0.6),
                      thumbColor: scheme.onSurface,
                    ),
              child: Slider(
                value: k.value.clamp(k.min, k.max),
                min: k.min,
                max: k.max,
                onChangeStart: (_) => _remember(),
                onChanged: locked ? null : (v) => setState(() => k.set(v)),
              ),
            ),
          ),
          SizedBox(
            width: 40,
            child: Text(
              k.percent ? '$shown%' : (centred && shown > 0 ? '+$shown' : '$shown'),
              textAlign: TextAlign.end,
              style: text.bodySmall?.copyWith(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The photo's panel in a wide window: its source and zoom, the presets, then light, colour and effects.
  Widget _lightroomPhoto(List<_Knob> k) {
    final text = Theme.of(context).textTheme;
    return SmoothWheel(
      builder: (_, wheel) => ListView(
        controller: wheel,
        padding: EdgeInsets.zero,
        children: [
          _section(tr.posterSectionImage, [
            Text(
              _photo == null
                  ? tr.posterStepPhoto
                  : _cutting
                  ? tr.posterFindingYou
                  : _cutout == null
                  ? tr.posterNoCutout
                  : tr.posterFoundYou,
              style: text.bodySmall,
            ),
            const SizedBox(height: 10),
            FilledButton.tonalIcon(
              onPressed: _cutting ? null : _pickPhoto,
              icon: AppIcon(_photo == null ? Icons.add_photo_alternate_outlined : Icons.swap_horiz_rounded),
              label: Text(_photo == null ? tr.choosePhoto : tr.posterReplacePhoto),
            ),
            if (_photo != null) ...[const SizedBox(height: 6), _lrSlider(k[0])],
            const SizedBox(height: 10),
            _modelChooser(),
            const SizedBox(height: 14),
            _hdChooser(),
          ]),
          if (_photo != null) ...[
            _section(tr.posterPresets, [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final filter in PhotoFilter.values)
                    ChoiceChip(
                      label: Text(filter.label),
                      selected: _filter == filter,
                      onSelected: (_) => setState(() {
                        _remember();
                        _filter = filter;
                        _grade = filter.grade;
                      }),
                    ),
                ],
              ),
            ]),
            _section(tr.posterSectionLight, [_lrSlider(k[1]), _lrSlider(k[2]), _lrSlider(k[5])]),
            _section(tr.posterSectionColor, [_lrSlider(k[3]), _lrSlider(k[4])]),
            _section(tr.posterSectionEffects, [_lrSlider(k[6])]),
          ],
        ],
      ),
    );
  }

  /// A picked card's panel in a wide window: what it is and what can be done with it, then its transform, 3D and look.
  Widget _lightroomCard(PosterItem item, List<_Knob> k) {
    final text = Theme.of(context).textTheme;
    final locked = item.locked;
    return SmoothWheel(
      builder: (_, wheel) => ListView(
        controller: wheel,
        key: ObjectKey(item),
        padding: EdgeInsets.zero,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
            child: Row(
              children: [
                Artwork(track: item.track, size: 40, radius: 8),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(item.track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: text.titleSmall),
                      Text(
                        locked ? tr.posterLockedHint : item.track.artist,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: text.bodySmall,
                      ),
                    ],
                  ),
                ),
                FilledButton(onPressed: () => setState(() => _selected = null), child: Text(tr.done)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                IconButton(
                  tooltip: tr.posterReplaceSong,
                  onPressed: () => _replaceSong(item),
                  icon: const AppIcon(Icons.swap_horiz_rounded),
                ),
                IconButton(
                  tooltip: tr.posterDuplicate,
                  onPressed: () => _duplicate(item),
                  icon: const AppIcon(Icons.copy_rounded),
                ),
                IconButton(
                  tooltip: tr.posterForward,
                  onPressed: () => _move(item, 1),
                  icon: const AppIcon(Icons.flip_to_front_rounded),
                ),
                IconButton(
                  tooltip: tr.posterBackward,
                  onPressed: () => _move(item, -1),
                  icon: const AppIcon(Icons.flip_to_back_rounded),
                ),
                IconButton(
                  tooltip: locked ? tr.posterUnlock : tr.posterLock,
                  isSelected: locked,
                  onPressed: () => setState(() {
                    _remember();
                    item.locked = !item.locked;
                  }),
                  icon: AppIcon(locked ? Icons.lock_rounded : Icons.lock_open_rounded),
                ),
                IconButton(
                  tooltip: tr.remove,
                  onPressed: () => _remove(item),
                  icon: const AppIcon(Icons.delete_outline_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          _section(tr.posterSectionTransform, [_lrSlider(k[0], locked: locked), _lrSlider(k[1], locked: locked)]),
          _section(
            '3D',
            [_lrSlider(k[2], locked: locked), _lrSlider(k[3], locked: locked), _lrSlider(k[4], locked: locked)],
            actions: [
              TextButton(
                onPressed: locked
                    ? null
                    : () => setState(() {
                        _remember();
                        item
                          ..pitch = 0
                          ..yaw = 0;
                      }),
                child: Text(tr.posterFlat),
              ),
            ],
          ),
          _section(tr.posterSectionCard, [
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final style in PosterCardStyle.values)
                  ChoiceChip(
                    label: Text(switch (style) {
                      PosterCardStyle.light => tr.posterLight,
                      PosterCardStyle.dark => tr.posterDark,
                      PosterCardStyle.glass => tr.posterGlass,
                      PosterCardStyle.liquid => tr.styleLiquidGlass,
                      PosterCardStyle.cover => tr.posterCoverColour,
                    }),
                    selected: item.style == style,
                    onSelected: locked
                        ? null
                        : (_) => setState(() {
                            _remember();
                            item.style = _style = style;
                          }),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            _lrSlider(k[5], locked: locked),
            ..._controlChips(item, locked: locked),
            const SizedBox(height: 8),
            _lrSlider(k[6], locked: locked),
          ]),
          _motionSection(item),
        ],
      ),
    );
  }

  /// A card's motion when the poster plays: which, how long and after how long, and Play to see it.
  Widget _motionSection(PosterItem item) {
    String seconds(double v) => '${v.toStringAsFixed(1)} s';
    return _section(
      tr.posterSectionMotion,
      [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final m in PosterMotion.values)
                ChoiceChip(
                  label: Text(switch (m) {
                    PosterMotion.none => tr.posterMotionNone,
                    PosterMotion.fade => tr.posterMotionFade,
                    PosterMotion.slide => tr.posterMotionSlide,
                    PosterMotion.zoom => tr.posterMotionZoom,
                    PosterMotion.pulse => tr.posterMotionPulse,
                    PosterMotion.turn => tr.posterMotionTurn,
                  }),
                  selected: item.motion == m,
                  // Played as soon as picked, as PixelLab shows a look at once: seen before anything else is asked.
                  onSelected: (_) {
                    setState(() {
                      _remember();
                      item.motion = m;
                    });
                    _playMotions();
                  },
                ),
            ],
          ),
        ),
        if (item.motion != PosterMotion.none)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Column(
              children: [
                _slider(
                  tr.posterMotionLength,
                  item.motionLength,
                  0.3,
                  4,
                  (v) => item.motionLength = v,
                  divisions: 37,
                  shown: seconds(item.motionLength),
                ),
                _slider(
                  tr.posterMotionDelay,
                  item.motionDelay,
                  0,
                  3,
                  (v) => item.motionDelay = v,
                  divisions: 30,
                  shown: seconds(item.motionDelay),
                ),
              ],
            ),
          ),
      ],
      actions: [
        TextButton.icon(
          onPressed: item.motion == PosterMotion.none ? null : _playMotions,
          icon: const AppIcon(Icons.play_arrow_rounded),
          label: Text(tr.posterPlay),
        ),
      ],
    );
  }

  /// A short line saying what this step is for.
  Widget _say(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: Theme.of(context).textTheme.bodyMedium,
      textAlign: _wide ? TextAlign.start : TextAlign.center,
    ),
  );

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> change, {
    int? divisions,
    String? shown,
  }) => Row(
    children: [
      SizedBox(width: 84, child: Text(label, style: Theme.of(context).textTheme.labelLarge)),
      Expanded(
        child: Slider(
          value: value.clamp(min, max),
          min: min,
          max: max,
          divisions: divisions,
          label: shown,
          onChangeStart: (_) => _remember(),
          onChanged: (v) => setState(() => change(v)),
        ),
      ),
    ],
  );

  Widget _photoStep() {
    void grade(PhotoGrade g) {
      _grade = g;
      _filter = null;
    }

    final knobs = [
      _Knob(Icons.zoom_in_rounded, tr.posterZoom, _photoZoom, 1, 4, (v) => _photoZoom = v, percent: true),
      _Knob(
        Icons.light_mode_outlined,
        tr.posterBrightness,
        _grade.brightness,
        -0.5,
        0.5,
        (v) => grade(_grade.copyWith(brightness: v)),
        neutral: 0,
      ),
      _Knob(
        Icons.contrast_rounded,
        tr.posterContrast,
        _grade.contrast,
        0.5,
        1.5,
        (v) => grade(_grade.copyWith(contrast: v)),
        neutral: 1,
      ),
      _Knob(
        Icons.water_drop_outlined,
        tr.posterSaturation,
        _grade.saturation,
        0,
        2,
        (v) => grade(_grade.copyWith(saturation: v)),
        neutral: 1,
      ),
      _Knob(
        Icons.thermostat_rounded,
        tr.posterWarmth,
        _grade.warmth,
        -1,
        1,
        (v) => grade(_grade.copyWith(warmth: v)),
        neutral: 0,
      ),
      _Knob(Icons.blur_on_rounded, tr.posterFade, _grade.fade, 0, 1, (v) => grade(_grade.copyWith(fade: v))),
      _Knob(
        Icons.vignette_outlined,
        tr.posterVignette,
        _grade.vignette,
        0,
        1,
        (v) => grade(_grade.copyWith(vignette: v)),
      ),
    ];
    if (_wide) return _lightroomPhoto(knobs);
    return SmoothWheel(
      builder: (_, wheel) => SingleChildScrollView(
        controller: wheel,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_photo == null || _cutting) ...[
              _say(_photo == null ? tr.posterStepPhoto : tr.posterFindingYou),
              FilledButton.icon(
                onPressed: _cutting ? null : _pickPhoto,
                icon: const AppIcon(Icons.add_photo_alternate_outlined),
                label: Text(tr.choosePhoto),
                style: FilledButton.styleFrom(minimumSize: const Size(220, 48)),
              ),
              if (!_cutting) ...[const SizedBox(height: 12), _modelChooser()],
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _cutout == null ? tr.posterNoCutout : tr.posterFoundYou,
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _pickPhoto,
                    icon: const AppIcon(Icons.swap_horiz_rounded),
                    label: Text(tr.posterReplacePhoto),
                  ),
                ],
              ),
              _modelChooser(),
              const SizedBox(height: 14),
              _hdChooser(),
              const SizedBox(height: 10),
              // Colour: a filter in one tap, then a setting at a time.
              _row(
                height: 40,
                children: [
                  for (final filter in PhotoFilter.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(filter.label),
                        selected: _filter == filter,
                        onSelected: (_) => setState(() {
                          _remember();
                          _filter = filter;
                          _grade = filter.grade;
                        }),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              _adjuster(knobs, _photoKnob, (i) => setState(() => _photoKnob = i)),
            ],
          ],
        ),
      ),
    );
  }

  Widget _songsStep() {
    Widget tile({required Widget picture, required String label}) => SizedBox(
      width: 80,
      child: Column(
        children: [
          picture,
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
    return SmoothWheel(
      builder: (_, wheel) => SingleChildScrollView(
        controller: wheel,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _say(tr.posterStepSongs),
            _grid(
              children: [
                if (_items.length < PosterEditor.maxCards)
                  tile(
                    picture: SizedBox.square(
                      dimension: 80,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          padding: EdgeInsets.zero,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: _addSong,
                        child: const AppIcon(Icons.add_rounded, size: 30),
                      ),
                    ),
                    label: tr.posterAddSong,
                  ),
                for (final item in _items)
                  tile(
                    picture: Stack(
                      children: [
                        Artwork(track: item.track, size: 80, radius: 14),
                        Positioned(
                          top: 4,
                          right: 4,
                          child: Material(
                            color: Colors.black.withValues(alpha: 0.55),
                            shape: const CircleBorder(),
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: () => _remove(item),
                              child: Tooltip(
                                message: tr.remove,
                                child: const Padding(
                                  padding: EdgeInsets.all(4),
                                  child: AppIcon(Icons.close_rounded, size: 16, color: Colors.white),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    label: item.track.title,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _layoutStep() => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      _say(_items.isEmpty ? tr.posterStepLayoutEmpty : tr.posterStepLayout),
      _row(
        height: 150,
        children: [
          for (final preset in PosterPreset.values)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: SizedBox(
                width: 96,
                height: 150,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _items.isEmpty
                      ? null
                      : () => setState(() {
                          _remember();
                          _apply(preset);
                        }),
                  child: Column(
                    children: [
                      Expanded(
                        child: PosterPresetPreview(
                          preset: preset,
                          selected: preset == _preset,
                          poses: _preview(preset),
                          aspect: _shape.ratio,
                          photo: _photoShown ? _photo : null,
                          front: _personShown ? _cutout : null,
                          photoAt: _photoAt,
                          zoom: _photoZoom,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(preset.label, style: Theme.of(context).textTheme.labelLarge),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ],
  );

  /// The poster's size as frames drawn to its proportions, the one in use lit; the Riflay mark under them.
  Widget _canvasStep() {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    Widget tile(PosterShape shape) {
      final on = shape == _shape;
      // Each frame as tall as the row, as wide as its proportions make it.
      const tall = 72.0;
      final wide = (tall * shape.ratio).clamp(40.0, 128.0);
      return Padding(
        padding: const EdgeInsets.only(right: 10),
        child: Material(
          color: on ? scheme.secondaryContainer : scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() {
              _remember();
              _shape = shape;
            }),
            child: Container(
              width: 150,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: on ? scheme.primary : Colors.transparent, width: 2),
              ),
              child: Column(
                children: [
                  SizedBox(
                    height: tall,
                    child: Center(
                      child: Container(
                        width: wide,
                        height: wide / shape.ratio,
                        decoration: BoxDecoration(
                          color: on ? scheme.primary : scheme.outlineVariant,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: AppIcon(shape.icon, size: 20, color: on ? scheme.onPrimary : scheme.onSurfaceVariant),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    shape.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.labelLarge?.copyWith(fontWeight: on ? FontWeight.w700 : null),
                  ),
                  Text(shape.detail, style: text.labelSmall?.copyWith(color: scheme.onSurfaceVariant)),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return SmoothWheel(
      builder: (_, wheel) => SingleChildScrollView(
        controller: wheel,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _row(height: 182, children: [for (final s in PosterShape.values) tile(s)]),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              secondary: const AppIcon(Icons.branding_watermark_outlined),
              title: Text(tr.posterWatermark),
              subtitle: Text(tr.posterWatermarkHint),
              value: _watermark,
              onChanged: (v) => setState(() {
                _remember();
                _watermark = v;
              }),
            ),
            SwitchListTile(
              key: const ValueKey('posterGrain'),
              contentPadding: EdgeInsets.zero,
              secondary: const AppIcon(Icons.grain_rounded),
              title: Text(tr.grainTexture),
              subtitle: Text(tr.posterGrainHint),
              value: _grain,
              onChanged: (v) => setState(() {
                _remember();
                _grain = v;
              }),
            ),
          ],
        ),
      ),
    );
  }

  // Layers, as a picture editor lists them -----------------------------------------------------------------------

  /// Top first: each with its eye, picture and name, dragged by its handle to reorder; the picked one's opacity and
  /// actions under the list. The photo stays at the bottom, as a picture editor's background layer does.
  Widget _layersStep() {
    final scheme = Theme.of(context).colorScheme;
    final shown = _layers.reversed.where((l) => l is! PosterPerson || _cutout != null).toList();
    final picked = _selected;
    Widget row(Object layer, {required int? index}) {
      final on = identical(layer, picked);
      final locked = switch (layer) {
        final PosterItem item => item.locked,
        final PosterDecoration d => d.locked,
        PosterPhoto() => _photoLocked,
        _ => false,
      };
      final (Widget thumb, String name, String kind, bool visible) = switch (layer) {
        PosterItem(:final track, :final visible) => (
          Artwork(track: track, size: 36, radius: 6),
          track.title,
          tr.posterCard,
          visible,
        ),
        final PosterDecoration d => (
          AppIcon(d.kind.icon, color: d.colour, shadows: const [Shadow(blurRadius: 4)]),
          d.kind == DecorationKind.text && d.text.isNotEmpty ? d.text : tr.posterDecoration,
          tr.posterDecoration,
          d.visible,
        ),
        PosterPerson() => (
          _cutout == null ? const AppIcon(Icons.person_outline_rounded) : Image.memory(_cutout!, width: 36, height: 36),
          tr.posterYou,
          tr.posterCutOut,
          _personShown,
        ),
        _ => (
          _photo == null
              ? const AppIcon(Icons.image_outlined)
              : ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: Image.memory(_photo!, width: 36, height: 36, fit: BoxFit.cover),
                ),
          tr.posterPhoto,
          tr.posterBackground,
          _photoShown,
        ),
      };
      return Material(
        key: ObjectKey(layer),
        color: on ? scheme.secondaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () => setState(() => _selected = on ? null : layer),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                IconButton(
                  tooltip: visible ? tr.posterHide : tr.posterShow,
                  onPressed: () => setState(() {
                    _remember();
                    switch (layer) {
                      case final PosterItem item:
                        item.visible = !item.visible;
                      case final PosterDecoration d:
                        d.visible = !d.visible;
                      case PosterPerson():
                        _personShown = !_personShown;
                      default:
                        _photoShown = !_photoShown;
                    }
                  }),
                  icon: AppIcon(visible ? Icons.visibility_outlined : Icons.visibility_off_outlined, size: 20),
                ),
                SizedBox.square(dimension: 36, child: Center(child: thumb)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: visible ? null : scheme.onSurface.withValues(alpha: 0.5)),
                      ),
                      Text(kind, style: Theme.of(context).textTheme.labelSmall),
                    ],
                  ),
                ),
                if (layer is! PosterPerson)
                  IconButton(
                    tooltip: locked ? tr.posterUnlock : tr.posterLock,
                    isSelected: locked,
                    onPressed: () => setState(() {
                      _remember();
                      switch (layer) {
                        case final PosterItem item:
                          item.locked = !item.locked;
                        case final PosterDecoration d:
                          d.locked = !d.locked;
                        default:
                          _photoLocked = !_photoLocked;
                      }
                    }),
                    icon: AppIcon(locked ? Icons.lock_rounded : Icons.lock_open_rounded, size: 20),
                  ),
                if (index != null)
                  ReorderableDragStartListener(
                    index: index,
                    child: const Padding(padding: EdgeInsets.all(8), child: AppIcon(Icons.drag_handle_rounded)),
                  )
                else
                  // The photo stays at the bottom, as a picture editor's background does.
                  const SizedBox(width: 40),
              ],
            ),
          ),
        ),
      );
    }

    final opacity = switch (picked) {
      final PosterItem item => item.opacity,
      final PosterDecoration d => d.opacity,
      PosterPerson() => _personOpacity,
      PosterPhoto() => _photoOpacity,
      _ => null,
    };
    return Column(
      children: [
        if (opacity != null)
          _slider(tr.posterOpacity, opacity, 0, 1, (v) {
            switch (picked) {
              case final PosterItem item:
                item.opacity = v;
              case final PosterDecoration d:
                d.opacity = v;
              case PosterPerson():
                _personOpacity = v;
              default:
                _photoOpacity = v;
            }
          })
        else
          _say(tr.posterStepLayers),
        Expanded(
          child: ReorderableListView(
            buildDefaultDragHandles: false,
            onReorderItem: (from, to) => setState(() {
              _remember();
              final layer = shown.removeAt(from);
              shown.insert(to, layer);
              final hidden = _cutout == null ? [PosterPerson.layer] : const <Object>[];
              _layers
                ..clear()
                ..addAll(hidden)
                ..addAll(shown.reversed);
            }),
            footer: _photo == null ? null : row(PosterPhoto.layer, index: null),
            children: [for (final (i, layer) in shown.indexed) row(layer, index: i)],
          ),
        ),
        if (picked != null && picked is! PosterPhoto)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              if (picked is PosterItem || picked is PosterDecoration)
                IconButton(
                  tooltip: tr.posterDuplicate,
                  onPressed: () =>
                      picked is PosterItem ? _duplicate(picked) : _duplicateDecoration(picked as PosterDecoration),
                  icon: const AppIcon(Icons.copy_rounded),
                ),
              IconButton(
                tooltip: tr.posterForward,
                onPressed: () => _move(picked, 1),
                icon: const AppIcon(Icons.arrow_upward_rounded),
              ),
              IconButton(
                tooltip: tr.posterBackward,
                onPressed: () => _move(picked, -1),
                icon: const AppIcon(Icons.arrow_downward_rounded),
              ),
              if (picked is PosterItem || picked is PosterDecoration)
                IconButton(
                  tooltip: tr.remove,
                  onPressed: () => _remove(picked),
                  icon: const AppIcon(Icons.delete_outline_rounded),
                ),
            ],
          ),
      ],
    );
  }

  // Decorations ----------------------------------------------------------------------------------------------------

  /// [kind] added at the top of the poster's layers, picked, a little off the middle so a few added in a row don't
  /// pile up exactly; words are asked for first.
  Future<void> _addDecoration(DecorationKind kind) async {
    var text = '';
    if (kind == DecorationKind.text) {
      final typed = await _askText('');
      if (typed == null || typed.trim().isEmpty || !mounted) return;
      text = typed.trim();
    }
    setState(() {
      _remember();
      final d = PosterDecoration(
        kind,
        at: Offset(0.3 + _random.nextDouble() * 0.4, 0.15 + _random.nextDouble() * 0.2),
        scale: kind == DecorationKind.text ? 1 : 0.8 + _random.nextDouble() * 0.4,
        tilt: (kind == DecorationKind.text ? 0 : _random.nextDouble() - 0.5) * 0.5,
        text: text,
      );
      _layers.add(d);
      _selected = d;
    });
  }

  Future<String?> _askText(String start) => showDialog<String>(
    context: context,
    builder: (context) => _TextDialog(start: start),
  );

  void _duplicateDecoration(PosterDecoration d) => setState(() {
    _remember();
    final copy = d.copy()
      ..at = Offset((d.at.dx + 0.06).clamp(0.0, 1.0), (d.at.dy + 0.04).clamp(0.0, 1.0))
      ..locked = false;
    _layers.insert(_layers.indexOf(d) + 1, copy);
    _selected = copy;
  });

  /// Whether [d] is in front of the person (over their cut-out) rather than behind them.
  bool _inFront(PosterDecoration d) => _layers.indexOf(d) > _layers.indexOf(PosterPerson.layer);

  void _toggleFront(PosterDecoration d) => setState(() {
    _remember();
    final front = !_inFront(d);
    _layers.remove(d);
    final person = _layers.indexOf(PosterPerson.layer);
    _layers.insert(front ? person + 1 : person, d);
  });

  /// A decoration on the poster: dragged, pinched to size and turned with two fingers, as a card is.
  Widget _decoration(PosterDecoration d, Size size, double unit) {
    final selected = identical(d, _selected);
    return Positioned(
      left: d.at.dx * size.width,
      top: d.at.dy * size.height,
      child: FractionalTranslation(
        translation: const Offset(-0.5, -0.5),
        child: IgnorePointer(
          ignoring: d.locked,
          child: Opacity(
            opacity: d.opacity,
            child: Transform.rotate(
              angle: d.tilt,
              child: Listener(
                onPointerDown: (e) => _touched(d, e.position),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => setState(() => _selected = d),
                  onScaleStart: (u) => _dragStart(d, u.focalPoint),
                  onScaleUpdate: (u) => _dragUpdate(d, u, size),
                  onScaleEnd: (_) => _dragEnd(),
                  child: Container(
                    padding: EdgeInsets.all(8 * unit),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10 * unit),
                      border: selected ? Border.all(color: Colors.white, width: 2) : null,
                    ),
                    child: MouseRegion(
                      cursor: _dragging && selected ? SystemMouseCursors.grabbing : SystemMouseCursors.grab,
                      child: PosterDecorationView(decoration: d, unit: unit),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Decorations to add, a tap each: words first, then the drawings; in a row a phone scrolls sideways.
  Widget _decorStep() {
    Widget choice(DecorationKind kind) => IconButton.filledTonal(
      tooltip: kind == DecorationKind.text ? tr.posterAddText : tr.posterDecoration,
      iconSize: 26,
      style: IconButton.styleFrom(minimumSize: const Size(52, 52)),
      onPressed: () => _addDecoration(kind),
      icon: AppIcon(kind.icon),
    );
    return SmoothWheel(
      builder: (_, wheel) => SingleChildScrollView(
        controller: wheel,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _say(tr.posterStepDecor),
            _grid(
              children: [
                choice(DecorationKind.text),
                for (final kind in DecorationKind.values)
                  if (kind != DecorationKind.text) choice(kind),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// A picked decoration's controls: what can be done with it, its colour, then its size, turn and opacity.
  Widget _decorationControls(PosterDecoration d) {
    final text = Theme.of(context).textTheme;
    final locked = d.locked;
    final knobs = [
      _Knob(Icons.open_in_full_rounded, tr.posterSize, d.scale, 0.2, 6, (v) => d.scale = v, neutral: 1, percent: true),
      _Knob(Icons.rotate_right_rounded, tr.posterRotate, d.tilt, -math.pi, math.pi, (v) => d.tilt = v, neutral: 0),
      _Knob(Icons.opacity_rounded, tr.posterOpacity, d.opacity, 0, 1, (v) => d.opacity = v, neutral: 1, percent: true),
    ];
    final front = _inFront(d);
    return SmoothWheel(
      builder: (_, wheel) => ListView(
        controller: wheel,
        key: ObjectKey(d),
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
        children: [
          Row(
            children: [
              AppIcon(d.kind.icon, color: d.colour, shadows: const [Shadow(blurRadius: 4)]),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  d.kind == DecorationKind.text ? d.text : tr.posterDecoration,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.titleSmall,
                ),
              ),
              FilledButton(onPressed: () => setState(() => _selected = null), child: Text(tr.done)),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              if (d.kind == DecorationKind.text)
                IconButton(
                  tooltip: tr.posterEditText,
                  onPressed: () async {
                    final typed = await _askText(d.text);
                    if (typed == null || typed.trim().isEmpty || !mounted) return;
                    setState(() {
                      _remember();
                      d.text = typed.trim();
                    });
                  },
                  icon: const AppIcon(Icons.edit_rounded),
                ),
              if (_cutout != null)
                IconButton(
                  tooltip: front ? tr.posterBehind : tr.posterInFront,
                  isSelected: front,
                  onPressed: () => _toggleFront(d),
                  icon: AppIcon(front ? Icons.person_rounded : Icons.person_outline_rounded),
                ),
              IconButton(
                tooltip: tr.posterDuplicate,
                onPressed: () => _duplicateDecoration(d),
                icon: const AppIcon(Icons.copy_rounded),
              ),
              IconButton(
                tooltip: locked ? tr.posterUnlock : tr.posterLock,
                isSelected: locked,
                onPressed: () => setState(() {
                  _remember();
                  d.locked = !d.locked;
                }),
                icon: AppIcon(locked ? Icons.lock_rounded : Icons.lock_open_rounded),
              ),
              IconButton(
                tooltip: tr.remove,
                onPressed: () => _remove(d),
                icon: const AppIcon(Icons.delete_outline_rounded),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(tr.posterColour, style: text.labelLarge),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in decorationColours)
                Semantics(
                  button: true,
                  selected: d.colour.toARGB32() == c.toARGB32(),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: locked
                        ? null
                        : () => setState(() {
                            _remember();
                            d.colour = c;
                          }),
                    child: Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: c,
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: d.colour.toARGB32() == c.toARGB32()
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context).colorScheme.outlineVariant,
                          width: d.colour.toARGB32() == c.toARGB32() ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final k in knobs) _lrSlider(k, locked: locked),
        ],
      ),
    );
  }

  // A picked card ------------------------------------------------------------------------------------------------

  /// A card's controls: its settings a pill at a time, its look, and what can be done with it; Done back to the
  /// steps.
  Widget _cardControls(PosterItem item) {
    final knobs = [
      _Knob(
        Icons.open_in_full_rounded,
        tr.posterSize,
        item.scale,
        0.3,
        2.5,
        (v) => item.scale = v,
        neutral: 1,
        percent: true,
      ),
      _Knob(
        Icons.rotate_right_rounded,
        tr.posterRotate,
        item.tilt,
        -math.pi,
        math.pi,
        (v) => item.tilt = v,
        neutral: 0,
      ),
      _Knob(
        Icons.swap_vert_rounded,
        tr.posterTilt,
        item.pitch,
        -math.pi / 3,
        math.pi / 3,
        (v) => item.pitch = v,
        neutral: 0,
      ),
      _Knob(
        Icons.swap_horiz_rounded,
        tr.posterTurn,
        item.yaw,
        -math.pi / 3,
        math.pi / 3,
        (v) => item.yaw = v,
        neutral: 0,
      ),
      _Knob(Icons.view_in_ar_rounded, tr.posterThickness, item.depth, 0, 20, (v) => item.depth = v, raw: true),
      _Knob(Icons.linear_scale_rounded, tr.posterProgress, item.progress, 0, 1, (v) => item.progress = v),
      _Knob(Icons.opacity_rounded, tr.posterOpacity, item.opacity, 0.1, 1, (v) => item.opacity = v, percent: true),
    ];
    if (_wide) return _lightroomCard(item, knobs);
    return Padding(
      key: ObjectKey(item),
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: SmoothWheel(
        builder: (_, wheel) => SingleChildScrollView(
          controller: wheel,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.track.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  IconButton(
                    tooltip: tr.posterReplaceSong,
                    onPressed: () => _replaceSong(item),
                    icon: const AppIcon(Icons.swap_horiz_rounded),
                  ),
                  IconButton(
                    tooltip: tr.posterDuplicate,
                    onPressed: () => _duplicate(item),
                    icon: const AppIcon(Icons.copy_rounded),
                  ),
                  IconButton(
                    tooltip: tr.posterForward,
                    onPressed: () => _move(item, 1),
                    icon: const AppIcon(Icons.flip_to_front_rounded),
                  ),
                  IconButton(
                    tooltip: tr.remove,
                    onPressed: () => _remove(item),
                    icon: const AppIcon(Icons.delete_outline_rounded),
                  ),
                  const SizedBox(width: 4),
                  FilledButton(onPressed: () => setState(() => _selected = null), child: Text(tr.done)),
                ],
              ),
              const SizedBox(height: 6),
              if (item.locked)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(tr.posterLockedHint, style: Theme.of(context).textTheme.bodySmall),
                ),
              _adjuster(knobs, _cardKnob, (i) => setState(() => _cardKnob = i), locked: item.locked),
              const SizedBox(height: 4),
              _row(
                height: 40,
                children: [
                  for (final style in PosterCardStyle.values)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(switch (style) {
                          PosterCardStyle.light => tr.posterLight,
                          PosterCardStyle.dark => tr.posterDark,
                          PosterCardStyle.glass => tr.posterGlass,
                          PosterCardStyle.liquid => tr.styleLiquidGlass,
                          PosterCardStyle.cover => tr.posterCoverColour,
                        }),
                        selected: item.style == style,
                        onSelected: (_) => setState(() {
                          _remember();
                          item.style = _style = style;
                        }),
                      ),
                    ),
                ],
              ),
              ..._controlChips(item, locked: item.locked),
              _motionSection(item),
            ],
          ),
        ),
      ),
    );
  }

  /// The card's play button shape and progress bar look, each a row of chips under its name.
  List<Widget> _controlChips(PosterItem item, {required bool locked}) {
    Widget choices<T>(String name, List<T> values, T current, String Function(T) label, void Function(T) pick) =>
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, style: Theme.of(context).textTheme.labelMedium),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final v in values)
                    ChoiceChip(
                      label: Text(label(v)),
                      selected: current == v,
                      onSelected: locked
                          ? null
                          : (_) => setState(() {
                              _remember();
                              pick(v);
                            }),
                    ),
                ],
              ),
            ],
          ),
        );
    return [
      choices(
        tr.playButton,
        PosterPlayShape.values,
        item.playShape,
        (v) => switch (v) {
          PosterPlayShape.circle => tr.shapeCircle,
          PosterPlayShape.flower => tr.shapeFlower,
          PosterPlayShape.square => tr.shapeSquare,
        },
        (v) => item.playShape = v,
      ),
      choices(
        tr.posterProgressBar,
        PosterBarStyle.values,
        item.bar,
        (v) => switch (v) {
          PosterBarStyle.straight => tr.shapeStraight,
          PosterBarStyle.wavy => tr.shapeWavy,
        },
        (v) => item.bar = v,
      ),
    ];
  }
}

/// Film grain over the whole poster: the Wrap cards' own, the same each time it is drawn.
class _PosterGrain extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) => WrapBackdrop.filmGrain(canvas, size, 1);

  @override
  bool shouldRepaint(_PosterGrain old) => false;
}

/// The poster at one moment, for Undo and Redo.
class _Snapshot {
  _Snapshot({
    required this.layers,
    required this.photo,
    required this.cutout,
    required this.photoAt,
    required this.photoZoom,
    required this.photoShown,
    required this.photoLocked,
    required this.personShown,
    required this.photoOpacity,
    required this.personOpacity,
    required this.grade,
    required this.filter,
    required this.shape,
    required this.watermark,
    required this.grain,
    required this.preset,
  });

  final List<Object> layers;
  final Uint8List? photo, cutout;
  final Offset photoAt;
  final double photoZoom, photoOpacity, personOpacity;
  final bool photoShown, photoLocked, personShown, watermark, grain;
  final PhotoGrade grade;
  final PhotoFilter? filter;
  final PosterShape shape;
  final PosterPreset preset;
}

/// Words for a decoration, typed in a dialog that owns its field (disposed with it, once its closing has played out).
class _TextDialog extends StatefulWidget {
  const _TextDialog({required this.start});

  final String start;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _field = TextEditingController(text: widget.start);

  @override
  void dispose() {
    _field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.start.isEmpty ? tr.posterAddText : tr.posterEditText),
    content: TextField(
      controller: _field,
      autofocus: true,
      maxLines: 3,
      minLines: 1,
      textCapitalization: TextCapitalization.sentences,
      decoration: InputDecoration(hintText: tr.posterTextHint),
    ),
    actions: [
      TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr.cancel)),
      FilledButton(onPressed: () => Navigator.of(context).pop(_field.text), child: Text(tr.done)),
    ],
  );
}
