// A line (or a few) of a song's lyrics as a card to share, drawn the way Wrap's cards are, or as a short video
// of the song with the lines lit as they are sung.
part of '../wrap_page.dart';

/// Opens the card maker on [lines] of [track]'s lyrics, with the line at [initial] picked. With [timed] (the same
/// lines with their times, shifted by [shift] against the song) a computer can also make a lyric video.
Future<void> showLyricCard(
  BuildContext context, {
  required Track track,
  required List<String> lines,
  int initial = 0,
  List<LyricLine>? timed,
  Duration shift = Duration.zero,
}) {
  final c = PlayerScope.read(context);
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => PlayerScope(
        controller: c,
        child: LyricCardPage(track: track, lines: lines, initial: initial, timed: timed, shift: shift),
      ),
    ),
  );
}

/// The card maker: the card as it will be saved, how it looks, and the song's lines to pick from (up to
/// [maxLines], kept in the song's order).
class LyricCardPage extends StatefulWidget {
  const LyricCardPage({
    super.key,
    required this.track,
    required this.lines,
    this.initial = 0,
    this.timed,
    this.shift = Duration.zero,
  });

  final Track track;
  final List<String> lines;
  final int initial;
  final List<LyricLine>? timed;
  final Duration shift;

  static const maxLines = 4;

  @override
  State<LyricCardPage> createState() => _LyricCardPageState();
}

class _LyricCardPageState extends State<LyricCardPage> {
  final _card = GlobalKey();
  late final Set<int> _picked = {if (widget.initial >= 0 && widget.initial < widget.lines.length) widget.initial};
  var _look = const LyricCardLook();

  /// While a video is made: what its current frame lights.
  LyricLit? _lit;
  bool _busy = false;

  /// The picked lines that have words, in the song's order.
  List<int> get _shown => [
    for (final i in _picked.toList()..sort())
      if (widget.lines[i].trim().isNotEmpty) i,
  ];

  List<String> get _text => [for (final i in _shown) widget.lines[i].trim()];

  bool get _canVideo =>
      LyricVideo.supported && (widget.timed?.length ?? 0) == widget.lines.length && widget.lines.isNotEmpty;

  String _fileName(String ext) {
    final name = '${widget.track.title} - ${_text.firstOrNull ?? ''}'.replaceAll(RegExp(r'[\\/:*?"<>|]'), '');
    return 'Riflay Lyrics ${name.length > 80 ? name.substring(0, 80) : name}.$ext';
  }

  String get _caption => tr.lyricCardCaption(
    _text.join(' / '),
    widget.track.title,
    widget.track.artist.isEmpty ? 'Riflay' : widget.track.artist,
  );

  void _toggle(int i) => setState(() {
    if (!_picked.remove(i) && _picked.length < LyricCardPage.maxLines) _picked.add(i);
  });

  /// The card at 1080 pixels on its short side, whatever size it has on screen.
  Future<Uint8List> _render() {
    final size = (_card.currentContext?.findRenderObject() as RenderBox?)?.size;
    final short = size == null ? 0.0 : (size.width < size.height ? size.width : size.height);
    return renderCard(_card, pixelRatio: short > 0 ? 1080 / short : 3);
  }

  Future<void> _saveVideo() async {
    final messenger = ScaffoldMessenger.of(context);
    final c = PlayerScope.read(context);
    final t = widget.track;
    final plan = planLyricVideo(widget.timed!, _shown);
    if (plan == null) return;
    // The song's audio: its file (or the downloaded copy of a streamed song), or the YouTube stream.
    final local = t.path != null && t.extensionId == null ? t : c.downloadedCopy(t);
    final path = local?.path;
    final source = path == null && t.videoId != null ? YoutubeAudioSource(t.videoId!, yt: c.youtube.client) : null;
    if (path == null && source == null) {
      messenger.showSnackBar(SnackBar(content: Text(tr.lyricVideoNoAudio)));
      return;
    }
    setState(() => _busy = true);
    try {
      final frames = <(Uint8List, Duration)>[];
      final durations = plan.durations;
      for (var i = 0; i < plan.steps.length; i++) {
        setState(() => _lit = plan.steps[i].lit);
        await WidgetsBinding.instance.endOfFrame;
        frames.add((await _render(), durations[i]));
      }
      if (mounted) setState(() => _lit = null);
      final dir = Host.isAndroid
          ? (Directory(p.join((await getTemporaryDirectory()).path, 'shared'))..createSync(recursive: true))
          : (await getDownloadsDirectory() ?? await getApplicationDocumentsDirectory());
      final out = p.join(dir.path, _fileName('mp4'));
      await LyricVideo.encode(
        frames: frames,
        path: path,
        source: source,
        start: plan.start + widget.shift + (local?.start ?? Duration.zero),
        length: plan.length,
        out: out,
      );
      if (Host.isAndroid && mounted) {
        final shared = await shareFile(context, out, caption: _caption, subject: 'Riflay Lyrics', mime: 'video/mp4');
        if (shared) return;
      }
      messenger.showSnackBar(SnackBar(content: Text(tr.savedFile(p.basename(out)))));
    } catch (e) {
      debugPrint('Making a lyric video failed: $e');
      messenger.showSnackBar(SnackBar(content: Text(tr.lyricVideoFailed)));
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _lit = null;
        });
      }
    }
  }

  /// Renders a looping animated GIF of the lyric lines lighting up (works on all platforms, including mobile).
  Future<Uint8List> _renderGif() async {
    setState(() => _busy = true);
    try {
      final shown = _shown;
      final frames = <(Uint8List, int)>[];
      final plan = widget.timed != null && widget.timed!.length == widget.lines.length
          ? planLyricVideo(widget.timed!, shown)
          : null;
      if (plan != null && plan.steps.isNotEmpty) {
        // Subsample if a word-timed lyric has many tiny steps so mobile GIF export stays fast (<30 frames).
        final steps = plan.steps;
        final durs = plan.durations;
        final stride = steps.length > 28 ? (steps.length / 28).ceil() : 1;
        for (var i = 0; i < steps.length; i += stride) {
          var durMs = 0;
          for (var j = i; j < i + stride && j < durs.length; j++) {
            durMs += durs[j].inMilliseconds;
          }
          setState(() => _lit = steps[i].lit);
          await WidgetsBinding.instance.endOfFrame;
          final png = await renderCard(_card, pixelRatio: 1.5);
          frames.add((png, (durMs / 10).round().clamp(6, 220)));
        }
      } else {
        // Plain lyrics: animate line by line cleanly.
        final lineCount = _text.length;
        for (var i = 0; i < lineCount; i++) {
          setState(() => _lit = (line: i, words: 999));
          await WidgetsBinding.instance.endOfFrame;
          final png = await renderCard(_card, pixelRatio: 1.5);
          frames.add((png, 110));
        }
      }
      return await LiveGif.encode(frames, maxWidth: 540);
    } finally {
      if (mounted) {
        setState(() {
          _busy = false;
          _lit = null;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = widget.track;
    final shown = _shown;
    return AccentBuilder(
      track: t,
      builder: (context, accent) => Scaffold(
        backgroundColor: AppColors.panel,
        appBar: RiflayAppBar(
          title: Text(tr.shareLyrics),
          leading: IconButton(
            tooltip: tr.close,
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const AppIcon(Icons.close_rounded),
          ),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) {
              final wide = box.maxWidth > 760;
              final card = Center(
                child: AspectRatio(
                  aspectRatio: _look.size.aspect,
                  child: RepaintBoundary(
                    key: _card,
                    child: LyricCard(
                      track: t,
                      lines: _text,
                      words: widget.timed == null ? null : [for (final i in shown) widget.timed![i].words],
                      accent: accent,
                      look: _look,
                      lit: _lit,
                    ),
                  ),
                ),
              );
              final none = _text.isEmpty || _busy;
              final buttons = Wrap(
                alignment: WrapAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    onPressed: none
                        ? null
                        : () => shareCard(
                            context,
                            _render,
                            _fileName('png'),
                            caption: _caption,
                            subject: 'Riflay Lyrics',
                          ),
                    icon: const AppIcon(Icons.ios_share_rounded, size: 18),
                    label: Text(tr.share),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: none ? null : () => saveCard(context, _render, _fileName('png')),
                    icon: const AppIcon(Icons.download_rounded, size: 18),
                    label: Text(tr.saveImage),
                  ),
                  OutlinedButton.icon(
                    onPressed: none
                        ? null
                        : () => shareCard(
                            context,
                            _renderGif,
                            _fileName('gif'),
                            caption: _caption,
                            subject: 'Riflay Live Lyrics',
                          ),
                    icon: _busy
                        ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const AppIcon(Icons.gif_box_outlined, size: 18),
                    label: Text(_busy ? tr.lyricVideoMaking : 'Share GIF'),
                  ),
                  if (_canVideo)
                    OutlinedButton.icon(
                      onPressed: none ? null : _saveVideo,
                      icon: _busy
                          ? const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const AppIcon(Icons.movie_creation_outlined, size: 18),
                      label: Text(_busy ? tr.lyricVideoMaking : tr.saveVideo),
                    ),
                ],
              );
              final options = _LookPicker(look: _look, wide: wide, onChanged: (l) => setState(() => _look = l));
              final hint = Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        tr.lyricCardPick(LyricCardPage.maxLines),
                        style: text.labelMedium?.copyWith(color: AppColors.textSecondary, fontWeight: FontWeight.w600),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                      decoration: BoxDecoration(
                        color: AppColors.accent.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${_picked.length}/${LyricCardPage.maxLines}',
                        style: text.labelSmall?.copyWith(color: AppColors.accent, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ),
              );
              final panel = SmoothWheel(
                builder: (_, wheel) => ListView(
                  controller: wheel,
                  padding: const EdgeInsets.only(bottom: 12),
                  children: [
                    options,
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      child: Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
                    ),
                    hint,
                    ..._lineTiles(context),
                  ],
                ),
              );
              if (wide) {
                return Row(
                  children: [
                    Expanded(
                      child: Padding(padding: const EdgeInsets.fromLTRB(24, 12, 24, 24), child: card),
                    ),
                    Container(
                      width: 440,
                      margin: const EdgeInsets.fromLTRB(0, 8, 20, 20),
                      decoration: BoxDecoration(
                        color: AppColors.panel.withValues(alpha: 0.72),
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.09)),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        children: [
                          Expanded(child: panel),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.16),
                              border: Border(top: BorderSide(color: Colors.white.withValues(alpha: 0.08))),
                            ),
                            child: buttons,
                          ),
                        ],
                      ),
                    ),
                  ],
                );
              }
              return Column(
                children: [
                  Expanded(
                    flex: 3,
                    child: Padding(padding: const EdgeInsets.fromLTRB(16, 4, 16, 8), child: card),
                  ),
                  Padding(padding: const EdgeInsets.only(bottom: 4), child: buttons),
                  Expanded(flex: 2, child: panel),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  /// The song's lines, each a tap to put on the card or take off it.
  List<Widget> _lineTiles(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final full = _picked.length >= LyricCardPage.maxLines;
    return [
      for (var i = 0; i < widget.lines.length; i++)
        if (widget.lines[i].trim() case final line when line.isNotEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            child: Material(
              color: _picked.contains(i) ? AppColors.accent.withValues(alpha: 0.16) : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: _busy || (!_picked.contains(i) && full) ? null : () => _toggle(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(
                    children: [
                      AppIcon(
                        _picked.contains(i) ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                        size: 20,
                        color: _picked.contains(i) ? AppColors.accent : AppColors.textMuted,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          line,
                          style: text.bodyLarge?.copyWith(
                            fontWeight: _picked.contains(i) ? FontWeight.w700 : FontWeight.w500,
                            color: _picked.contains(i) || !full ? AppColors.textPrimary : AppColors.textMuted,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
    ];
  }
}

/// The card's size, style, typeface, alignment and what it shows besides the lines.
class _LookPicker extends StatelessWidget {
  const _LookPicker({required this.look, required this.onChanged, this.wide = false});

  final LyricCardLook look;
  final ValueChanged<LyricCardLook> onChanged;
  final bool wide;

  static String sizeName(LyricCardSize s) => switch (s) {
    LyricCardSize.story => tr.lyricSizeStory,
    LyricCardSize.square => tr.lyricSizeSquare,
    LyricCardSize.portrait => tr.lyricSizePortrait,
    LyricCardSize.landscape => tr.lyricSizeLandscape,
  };

  static String styleName(LyricCardStyle s) => switch (s) {
    LyricCardStyle.wrap => tr.lyricStyleWrap,
    LyricCardStyle.blur => tr.lyricStyleBlur,
    LyricCardStyle.gradient => tr.lyricStyleGradient,
    LyricCardStyle.minimal => tr.lyricStyleMinimal,
    LyricCardStyle.block => tr.lyricStyleBlock,
    LyricCardStyle.polaroid => tr.lyricStylePolaroid,
    LyricCardStyle.cassette => tr.lyricStyleCassette,
    LyricCardStyle.poster => tr.lyricStylePoster,
  };

  static String fontName(LyricCardFont f) => switch (f) {
    LyricCardFont.app => tr.lyricFontApp,
    LyricCardFont.figtree => 'Figtree',
    LyricCardFont.serif => tr.lyricFontSerif,
    LyricCardFont.mono => tr.lyricFontMono,
  };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget row<T>(String label, List<T> values, T current, String Function(T) name, LyricCardLook Function(T) pick) =>
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text(label, style: text.labelMedium?.copyWith(color: AppColors.textSecondary)),
              ),
              const SizedBox(height: 6),
              if (wide)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final v in values)
                        ChoiceChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(name(v)),
                          selected: v == current,
                          onSelected: (_) => onChanged(pick(v)),
                        ),
                    ],
                  ),
                )
              else
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      for (final v in values)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: ChoiceChip(
                            label: Text(name(v)),
                            selected: v == current,
                            onSelected: (_) => onChanged(pick(v)),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        row(tr.lyricCardStyle, LyricCardStyle.values, look.style, styleName, (v) => look.copyWith(style: v)),
        row(tr.lyricCardSize, LyricCardSize.values, look.size, sizeName, (v) => look.copyWith(size: v)),
        row(tr.lyricCardFont, LyricCardFont.values, look.font, fontName, (v) => look.copyWith(font: v)),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<LyricCardAlign>(
                showSelectedIcon: false,
                segments: [
                  ButtonSegment(
                    value: LyricCardAlign.start,
                    icon: const AppIcon(Icons.format_align_left_rounded),
                    tooltip: tr.alignStart,
                  ),
                  ButtonSegment(
                    value: LyricCardAlign.center,
                    icon: const AppIcon(Icons.format_align_center_rounded),
                    tooltip: tr.alignCenter,
                  ),
                  ButtonSegment(
                    value: LyricCardAlign.end,
                    icon: const AppIcon(Icons.format_align_right_rounded),
                    tooltip: tr.alignEnd,
                  ),
                ],
                selected: {look.align},
                onSelectionChanged: (s) => onChanged(look.copyWith(align: s.first)),
              ),
              FilterChip(
                label: Text(tr.lyricShowCover),
                selected: look.cover,
                onSelected: (v) => onChanged(look.copyWith(cover: v)),
              ),
              FilterChip(
                label: Text(tr.lyricShowTitle),
                selected: look.title,
                onSelected: (v) => onChanged(look.copyWith(title: v)),
              ),
              FilterChip(
                label: Text(tr.lyricShowArtist),
                selected: look.artist,
                onSelected: (v) => onChanged(look.copyWith(artist: v)),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The card: [lines] of [track] in [look], coloured from [accent]. With [lit] (a video's frame) the lines are
/// lit as far as they have been sung, word by word where [words] times them.
class LyricCard extends StatelessWidget {
  const LyricCard({
    super.key,
    required this.track,
    required this.lines,
    required this.accent,
    this.look = const LyricCardLook(),
    this.words,
    this.lit,
  });

  final Track track;
  final List<String> lines;
  final Color accent;
  final LyricCardLook look;
  final List<List<LyricWord>>? words;
  final LyricLit? lit;

  /// A strong version of [c] for a solid card: never murky, never washed out.
  static Color vivid(Color c) {
    final h = HSLColor.fromColor(c);
    return h.withSaturation(h.saturation.clamp(0.45, 0.85)).withLightness(h.lightness.clamp(0.32, 0.5)).toColor();
  }

  /// White or near-black, whichever reads on [bg].
  static Color on(Color bg) => bg.computeLuminance() > 0.45 ? const Color(0xFF141414) : Colors.white;

  TextAlign get _align => switch (look.align) {
    LyricCardAlign.start => TextAlign.start,
    LyricCardAlign.center => TextAlign.center,
    LyricCardAlign.end => TextAlign.end,
  };

  CrossAxisAlignment get _cross => switch (look.align) {
    LyricCardAlign.start => CrossAxisAlignment.start,
    LyricCardAlign.center => CrossAxisAlignment.center,
    LyricCardAlign.end => CrossAxisAlignment.end,
  };

  TextStyle _font(TextStyle base) => switch (look.font) {
    LyricCardFont.app => base,
    LyricCardFont.figtree => base.copyWith(fontFamily: 'Figtree'),
    // Generic names Android knows; the fallbacks are what computers have.
    LyricCardFont.serif => base.copyWith(
      fontFamily: 'serif',
      fontFamilyFallback: const ['Georgia', 'Times New Roman', 'Noto Serif', 'DejaVu Serif', 'Times'],
      letterSpacing: 0,
    ),
    LyricCardFont.mono => base.copyWith(
      fontFamily: 'monospace',
      fontFamilyFallback: const ['Consolas', 'Menlo', 'DejaVu Sans Mono', 'Courier New'],
      letterSpacing: -0.4,
    ),
  };

  /// The lines in [style] and [color]; in a video frame, what is still to come is faint.
  Widget _lines(BuildContext context, TextStyle style, Color color, {bool upper = false, Color? alt}) {
    final faint = color.withValues(alpha: 0.32);
    String cased(String s) => upper ? s.toUpperCase() : s;
    return Column(
      crossAxisAlignment: _cross,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var k = 0; k < lines.length; k++)
          Padding(
            padding: EdgeInsets.only(bottom: style.fontSize! * 0.2),
            child: Text.rich(
              _span(k, cased, alt != null && k.isOdd ? alt : color, faint),
              textAlign: _align,
              style: _font(style),
            ),
          ),
      ],
    );
  }

  /// Line [k]: in [ink] once (or as far as) it is sung, [faint] before.
  TextSpan _span(int k, String Function(String) cased, Color ink, Color faint) {
    final now = lit;
    final timed = words != null && k < words!.length ? words![k] : const <LyricWord>[];
    if (now == null || k < now.line || (k == now.line && timed.isEmpty)) {
      return TextSpan(
        text: cased(lines[k]),
        style: TextStyle(color: ink),
      );
    }
    if (k > now.line) {
      return TextSpan(
        text: cased(lines[k]),
        style: TextStyle(color: faint),
      );
    }
    return TextSpan(
      children: [
        for (var j = 0; j < timed.length; j++)
          TextSpan(
            text: cased(timed[j].text),
            style: TextStyle(color: j < now.words ? ink : faint),
          ),
      ],
    );
  }

  /// The song's cover, title and artist, as many as are shown.
  Widget _tag(BuildContext context, Color fg, Color sub, {double art = 56, Color? glow}) {
    final text = Theme.of(context).textTheme;
    final words = [
      if (look.title)
        Text(
          track.title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: _align,
          style: text.titleMedium?.copyWith(fontWeight: FontWeight.w800, color: fg),
        ),
      if (look.artist && track.artist.isNotEmpty)
        Text(
          track.artist,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: _align,
          style: text.bodyMedium?.copyWith(color: sub),
        ),
    ];
    final cover = look.cover
        ? DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              boxShadow: [if (glow != null) BoxShadow(color: glow.withValues(alpha: 0.35), blurRadius: 24)],
            ),
            child: Artwork(track: track, size: art, radius: 8),
          )
        : null;
    if (cover == null && words.isEmpty) return const SizedBox.shrink();
    final info = Column(crossAxisAlignment: _cross, mainAxisSize: MainAxisSize.min, children: words);
    if (look.align == LyricCardAlign.center) {
      return Column(children: [?cover, if (cover != null && words.isNotEmpty) const SizedBox(height: 10), info]);
    }
    final row = [
      ?cover,
      if (cover != null && words.isNotEmpty) const SizedBox(width: 14),
      if (words.isNotEmpty) Expanded(child: info),
    ];
    return Row(children: look.align == LyricCardAlign.end ? row.reversed.toList() : row);
  }

  /// [child] laid out [width] wide, shrunk to whatever height is left (a long quote in a wide font).
  Widget _fit(double width, Widget child) => Flexible(
    child: FittedBox(
      fit: BoxFit.scaleDown,
      alignment: switch (look.align) {
        LyricCardAlign.start => Alignment.centerLeft,
        LyricCardAlign.center => Alignment.center,
        LyricCardAlign.end => Alignment.centerRight,
      },
      child: SizedBox(width: width, child: child),
    ),
  );

  double get _inner => look.size.width - _pad.horizontal;

  Widget _mark(Color color) => Row(
    mainAxisAlignment: switch (look.align) {
      LyricCardAlign.start => MainAxisAlignment.start,
      LyricCardAlign.center => MainAxisAlignment.center,
      LyricCardAlign.end => MainAxisAlignment.end,
    },
    children: [
      const AppLogo(size: 16),
      const SizedBox(width: 6),
      Text(
        'Riflay',
        style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: -0.2),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final w = look.size.width;
    final h = look.size.height;
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: w,
          height: h,
          child: switch (look.style) {
            LyricCardStyle.wrap => _wrapStyle(context),
            LyricCardStyle.blur => _blurStyle(context),
            LyricCardStyle.gradient => _gradientStyle(context),
            LyricCardStyle.minimal => _minimalStyle(context),
            LyricCardStyle.block => _blockStyle(context),
            LyricCardStyle.polaroid => _polaroidStyle(context),
            LyricCardStyle.cassette => _cassetteStyle(context),
            LyricCardStyle.poster => _posterStyle(context),
          },
        ),
      ),
    );
  }

  double get _size => lyricFontSize(lines.join(' ').length, look.size, look.style);

  bool get _wide => look.size == LyricCardSize.landscape;

  EdgeInsets get _pad => _wide ? const EdgeInsets.fromLTRB(28, 20, 28, 18) : const EdgeInsets.fromLTRB(24, 22, 24, 18);

  TextStyle _bold(BuildContext context) =>
      Theme.of(context).textTheme.headlineSmall!
          .copyWith(fontSize: _size, fontWeight: FontWeight.w900, height: 1.12, letterSpacing: -0.6);

  /// The layout most styles share: brand, the lines in the middle, the song at the foot.
  Widget _standard(BuildContext context, {required Color fg, required Color sub, Color? glow, Widget? quote}) =>
      Padding(
        padding: _pad,
        child: Column(
          crossAxisAlignment: _cross,
          children: [
            _mark(fg),
            const Spacer(),
            ?quote,
            _fit(_inner, _lines(context, _bold(context), fg)),
            const Spacer(),
            _tag(context, fg, sub, glow: glow, art: _wide ? 48 : 56),
          ],
        ),
      );

  /// Wrap's card: its backdrop in the cover's colour, the faded cover, the lines in a soft gradient.
  Widget _wrapStyle(BuildContext context) {
    final base = AppColors.sink(accent, 0.55);
    final tint = Color.lerp(accent, Colors.white, 0.45)!;
    final fg = Theme.of(context).textTheme.headlineSmall?.color ?? Colors.white;
    final lines = _lines(context, _bold(context), lit == null ? Colors.white : fg);
    return Stack(
      fit: StackFit.expand,
      children: [
        CustomPaint(
          painter: _Backdrop(base: base, glow: accent, seed: track.id.hashCode & 3),
        ),
        Opacity(opacity: 0.28, child: FadedCover(track: track, sharp: false, darken: 0.55)),
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, Colors.black.withValues(alpha: 0.35)],
              stops: const [0.6, 1],
            ),
          ),
        ),
        Padding(
          padding: _pad,
          child: _WrapTint(
            tint: tint,
            child: Column(
              crossAxisAlignment: _cross,
              children: [
                _Brand(month: '', kind: tr.lyrics),
                const Spacer(),
                AppIcon(Icons.format_quote_rounded, size: 44, color: tint.withValues(alpha: 0.8)),
                const SizedBox(height: 6),
                // A still card gets the gradient; a video's frames need the plain colours to show what is lit.
                _fit(
                  _inner,
                  lit == null
                      ? ShaderMask(
                          blendMode: BlendMode.srcIn,
                          shaderCallback: (r) => LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Colors.white, Color.lerp(Colors.white, tint, 0.6)!],
                          ).createShader(r),
                          child: lines,
                        )
                      : lines,
                ),
                const Spacer(),
                _tag(context, fg, tint, glow: tint),
                const SizedBox(height: 14),
                const _Footer(index: 0, count: 0),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// The cover itself, blurred to fill the card, darkened so white lines read on it.
  Widget _blurStyle(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      ColoredBox(color: AppColors.sink(accent, 0.6)),
      ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: 28, sigmaY: 28, tileMode: TileMode.clamp),
        child: Transform.scale(
          scale: 1.25,
          child: FittedBox(
            fit: BoxFit.cover,
            child: Artwork(track: track, size: 160, radius: 0),
          ),
        ),
      ),
      ColoredBox(color: Colors.black.withValues(alpha: 0.42)),
      _standard(context, fg: Colors.white, sub: Colors.white.withValues(alpha: 0.75)),
    ],
  );

  /// A gradient from the cover's colour to a neighbouring hue.
  Widget _gradientStyle(BuildContext context) {
    final a = vivid(accent);
    final hsl = HSLColor.fromColor(a);
    final b = hsl.withHue((hsl.hue + 48) % 360).withLightness((hsl.lightness - 0.12).clamp(0.15, 0.5)).toColor();
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [a, b]),
      ),
      child: _standard(context, fg: Colors.white, sub: Colors.white.withValues(alpha: 0.8)),
    );
  }

  /// Paper and ink: an off-white card, dark lines, a thin stroke of the cover's colour.
  Widget _minimalStyle(BuildContext context) {
    const paper = Color(0xFFF5F2EC);
    const ink = Color(0xFF161616);
    final mark = vivid(accent);
    return ColoredBox(
      color: paper,
      child: _standard(
        context,
        fg: ink,
        sub: ink.withValues(alpha: 0.6),
        quote: Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Container(width: 36, height: 4, color: mark),
        ),
      ),
    );
  }

  /// A solid block in the cover's colour on a darker ground, the song at its top: like the cards music apps
  /// share lyrics with.
  Widget _blockStyle(BuildContext context) {
    final card = vivid(accent);
    final fg = on(card);
    final text = Theme.of(context).textTheme;
    final head = _tag(context, fg, fg.withValues(alpha: 0.75), art: 44);
    return ColoredBox(
      color: AppColors.sink(card, 0.7),
      child: Padding(
        padding: _wide ? const EdgeInsets.fromLTRB(40, 28, 40, 22) : const EdgeInsets.fromLTRB(20, 28, 20, 22),
        child: Column(
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(14)),
                child: Column(
                  crossAxisAlignment: _cross,
                  children: [
                    head,
                    const Spacer(),
                    _fit(
                      look.size.width - (_wide ? 120 : 80),
                      _lines(context, _bold(context).copyWith(fontSize: _size * 0.92), fg),
                    ),
                    const Spacer(),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const AppLogo(size: 16),
                const SizedBox(width: 6),
                Text(
                  tr.madeWithRiflay,
                  style: text.labelSmall?.copyWith(
                    color: Colors.white.withValues(alpha: 0.7),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// A polaroid of the cover, a little crooked, the lines written in its wide bottom margin.
  Widget _polaroidStyle(BuildContext context) {
    const ink = Color(0xFF222222);
    final ground = AppColors.sink(accent, 0.45);
    final photo = AspectRatio(
      aspectRatio: 1,
      child: look.cover
          ? Artwork(track: track, radius: 0)
          : ColoredBox(
              color: vivid(accent),
              child: const Center(child: AppLogo(size: 48)),
            ),
    );
    final text = Theme.of(context).textTheme;
    final caption = Column(
      crossAxisAlignment: _cross,
      mainAxisSize: MainAxisSize.min,
      children: [
        _lines(context, _bold(context).copyWith(fontWeight: FontWeight.w700, letterSpacing: -0.2), ink),
        if (look.title || look.artist)
          Text(
            [if (look.title) track.title, if (look.artist && track.artist.isNotEmpty) track.artist].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: _align,
            style: text.labelMedium?.copyWith(color: ink.withValues(alpha: 0.6)),
          ),
      ],
    );
    final frame = Transform.rotate(
      angle: -0.035,
      child: Container(
        padding: _wide ? const EdgeInsets.fromLTRB(12, 12, 20, 12) : const EdgeInsets.fromLTRB(14, 14, 14, 22),
        decoration: BoxDecoration(
          color: const Color(0xFFFBFAF6),
          borderRadius: BorderRadius.circular(3),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 24, offset: const Offset(0, 10)),
          ],
        ),
        child: _wide
            ? Row(
                children: [
                  SizedBox(height: 260, child: photo),
                  const SizedBox(width: 18),
                  SizedBox(width: 250, child: caption),
                ],
              )
            : SizedBox(
                width: 260,
                child: Column(mainAxisSize: MainAxisSize.min, children: [photo, const SizedBox(height: 14), caption]),
              ),
      ),
    );
    return ColoredBox(
      color: ground,
      child: Padding(
        padding: _pad,
        child: Column(
          children: [
            _mark(Colors.white),
            Expanded(
              // Drawn at one size, shrunk to fit the card.
              child: Center(
                child: FittedBox(fit: BoxFit.scaleDown, child: frame),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A cassette: the lines on its label, the song's name on the label's top strip, two reels below.
  Widget _cassetteStyle(BuildContext context) {
    final shell = const Color(0xFF2A2A2E);
    final label = Color.lerp(vivid(accent), Colors.white, 0.72)!;
    const ink = Color(0xFF1B1B1B);
    final text = Theme.of(context).textTheme;
    Widget reel() => Container(
      width: 46,
      height: 46,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: const Color(0xFF111113),
        border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 3),
      ),
      child: Center(
        child: Container(
          width: 14,
          height: 14,
          decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white70),
        ),
      ),
    );
    final name = [if (look.title) track.title, if (look.artist && track.artist.isNotEmpty) track.artist].join(' — ');
    final tape = AspectRatio(
      aspectRatio: _wide ? 1.6 : 1.2,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: shell,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 30, offset: const Offset(0, 12)),
          ],
        ),
        child: Column(
          children: [
            Expanded(
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                decoration: BoxDecoration(color: label, borderRadius: BorderRadius.circular(6)),
                child: Column(
                  crossAxisAlignment: _cross,
                  children: [
                    Row(
                      children: [
                        if (look.cover) ...[Artwork(track: track, size: 22, radius: 3), const SizedBox(width: 6)],
                        Expanded(
                          child: Text(
                            name.isEmpty ? 'Riflay' : name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: text.labelMedium?.copyWith(color: ink, fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          'A',
                          style: text.labelLarge?.copyWith(color: ink, fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                    Container(height: 2, margin: const EdgeInsets.symmetric(vertical: 6), color: vivid(accent)),
                    Expanded(
                      child: Center(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: SizedBox(
                            width: 220,
                            child: _lines(context, _bold(context).copyWith(fontWeight: FontWeight.w800), ink),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 10),
            Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [reel(), reel()]),
          ],
        ),
      ),
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.sink(accent, 0.5), const Color(0xFF0E0E10)],
        ),
      ),
      child: Padding(
        padding: _pad,
        child: Column(
          children: [
            _mark(Colors.white),
            Expanded(
              child: Center(
                child: SizedBox(width: _wide ? 400 : double.infinity, child: tape),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Type as the picture: the lines huge and upper case, every other one in the cover's colour.
  Widget _posterStyle(BuildContext context) {
    final alt = Color.lerp(vivid(accent), Colors.white, 0.25)!;
    final style = _bold(context).copyWith(height: 0.98, letterSpacing: -1.2);
    return ColoredBox(
      color: const Color(0xFF0B0B0C),
      child: Padding(
        padding: _pad,
        child: Column(
          crossAxisAlignment: _cross,
          children: [
            _mark(Colors.white),
            Expanded(
              child: Align(
                alignment: switch (look.align) {
                  LyricCardAlign.start => Alignment.centerLeft,
                  LyricCardAlign.center => Alignment.center,
                  LyricCardAlign.end => Alignment.centerRight,
                },
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(
                    width: look.size.width - _pad.horizontal,
                    child: _lines(context, style, Colors.white, upper: true, alt: alt),
                  ),
                ),
              ),
            ),
            _tag(context, Colors.white, alt, art: 40),
          ],
        ),
      ),
    );
  }
}
