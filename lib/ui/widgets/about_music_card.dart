import 'dart:async';

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/beta_features.dart';
import '../../services/lyrics_sources.dart';
import '../../services/player_controller.dart';
import '../../services/recommendation_engine.dart';
import '../../services/video_mode.dart';
import '../../services/ytmusic_web.dart';
import '../theme.dart';
import 'frosted.dart';
import '../../services/language.dart' show tr;
import 'flower_cover.dart' show FlowerBorder;
import 'app_icon.dart';
import 'smooth_scroll.dart';

/// Opens a Material You modal bottom sheet showing [AboutMusicCard] (views, release date,
/// credits/description, Like/Dislike actions, and live YouTube Music comments) — ideal for mobile.
Future<void> showAboutMusicSheet(BuildContext context, Track track) {
  final c = PlayerScope.read(context);
  return showAppSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.elevated,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (sheetCtx) => PlayerScope(
      controller: c,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          0,
          16,
          16 + MediaQuery.viewInsetsOf(sheetCtx).bottom + MediaQuery.paddingOf(sheetCtx).bottom,
        ),
        child: SmoothWheel(
          builder: (_, wheel) => SingleChildScrollView(
            controller: wheel,
            child: AboutMusicCard(track: track),
          ),
        ),
      ),
    ),
  );
}

/// Material You card showing "About this music" metadata (views, release date,
/// expandable description/credits), YouTube Music Like & Dislike actions, and
/// live YouTube Music comments (with posting when signed in).
/// The times written in a comment or a description ("27:01", "1:02:03"), as YouTube links them: where each sits in
/// [text] and the moment it names. Minutes and seconds past 59 (a score "3:75") are not times.
List<({int start, int end, Duration at})> textTimestamps(String text) => [
  for (final m in RegExp(r'(?<![\d:])(?:(\d{1,2}):)?(\d{1,2}):(\d{2})(?![\d:])').allMatches(text))
    if (int.parse(m[3]!) < 60 && (m[1] == null || int.parse(m[2]!) < 60))
      (
        start: m.start,
        end: m.end,
        at: Duration(hours: int.tryParse(m[1] ?? '') ?? 0, minutes: int.parse(m[2]!), seconds: int.parse(m[3]!)),
      ),
];

class AboutMusicCard extends StatefulWidget {
  const AboutMusicCard({super.key, required this.track, this.watch = false});

  final Track track;

  /// A video's watch page, laid out as YouTube's: like and dislike sit beside the channel ([VideoLikeButtons]), so
  /// here only the grey box (views and date in bold, the description) and, under it, the comments, open.
  final bool watch;

  @override
  State<AboutMusicCard> createState() => _AboutMusicCardState();
}

class _AboutMusicCardState extends State<AboutMusicCard> {
  String? _loadedFor;
  WebSongDetails? _details;
  bool _loadingDetails = false;
  bool _descExpanded = false;

  /// Album, genres, release and writers from Musixmatch (Settings › Beta features › Musixmatch).
  MusixmatchAbout? _mxm;

  bool _commentsOpen = false;
  bool _loadingComments = false;
  List<WebSongComment> _comments = const [];
  String? _createCommentParams;
  final _commentCtrl = TextEditingController();
  bool _postingComment = false;

  @override
  void dispose() {
    _commentCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _load();
  }

  @override
  void didUpdateWidget(AboutMusicCard old) {
    super.didUpdateWidget(old);
    if (old.track.videoId != widget.track.videoId) _load();
  }

  void _load() {
    final vid = widget.track.videoId;
    if (vid == null || vid == _loadedFor) return;
    _loadedFor = vid;
    _details = null;
    _mxm = null;
    _descExpanded = false;
    _commentsOpen = false;
    _comments = const [];
    _createCommentParams = null;
    _loadingDetails = true;
    if (BetaFeatures.instance.isOn(BetaFeature.musixmatch)) {
      MoreLyrics.musixmatchAbout(widget.track).then((a) {
        if (mounted && _loadedFor == vid && a != null) setState(() => _mxm = a);
      }, onError: (_) {});
    }
    final yt = PlayerScope.read(context).ytMusic;
    yt
        .songDetails(vid)
        .then(
          (d) {
            if (!mounted || _loadedFor != vid) return;
            setState(() {
              _details = d;
              _createCommentParams = d?.createCommentParams;
              _loadingDetails = false;
            });
            if (widget.watch && d?.commentContinuation != null) unawaited(_toggleComments());
          },
          onError: (_) {
            if (mounted && _loadedFor == vid) setState(() => _loadingDetails = false);
          },
        );
  }

  Future<void> _toggleComments() async {
    final next = !_commentsOpen;
    setState(() => _commentsOpen = next);
    if (!next || _comments.isNotEmpty || _loadingComments) return;
    final cont = _details?.commentContinuation;
    if (cont == null) return;
    setState(() => _loadingComments = true);
    final vid = _loadedFor;
    try {
      final res = await PlayerScope.read(context).ytMusic.songComments(cont);
      if (!mounted || _loadedFor != vid) return;
      setState(() {
        _comments = res.comments;
        _createCommentParams ??= res.createCommentParams;
        _loadingComments = false;
      });
    } catch (_) {
      if (mounted && _loadedFor == vid) setState(() => _loadingComments = false);
    }
  }

  Future<void> _postComment() async {
    final text = _commentCtrl.text.trim();
    final params = _createCommentParams;
    if (text.isEmpty || params == null || _postingComment) return;
    final yt = PlayerScope.read(context).ytMusic;
    setState(() => _postingComment = true);
    try {
      await yt.postComment(params, text);
      if (!mounted) return;
      _commentCtrl.clear();
      setState(() {
        _comments = [
          WebSongComment(
            author: yt.accountName ?? 'You',
            avatarUrl: yt.avatarUrl,
            text: text,
            publishedTime: 'Just now',
          ),
          ..._comments,
        ];
        _postingComment = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _postingComment = false);
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(tr.couldNotPostComment('$e'))));
    }
  }

  /// The comments: the box to write one, then the first of them (their open state lives in this card).
  List<Widget> _commentsList(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final yt = PlayerScope.read(context).ytMusic;
    return [
      if (yt.canEdit && _createCommentParams != null && widget.watch) ...[
        // YouTube's: the account's picture, then a line to write on that takes the comment at reading size.
        Row(
          children: [
            ClipPath.shape(
              shape: const FlowerBorder(),
              child: CircleAvatar(
                radius: 20,
                backgroundColor: cs.secondaryContainer,
                foregroundImage: yt.avatarUrl == null ? null : NetworkImage(yt.avatarUrl!),
                child: AppIcon(Icons.person_rounded, size: 20, color: cs.onSecondaryContainer),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _commentCtrl,
                enabled: !_postingComment,
                style: text.bodyLarge,
                minLines: 1,
                maxLines: 5,
                decoration: InputDecoration(hintText: tr.videoAddComment, isDense: true),
                onSubmitted: (_) => _postComment(),
              ),
            ),
            const SizedBox(width: 8),
            IconButton.filledTonal(
              tooltip: tr.postComment,
              onPressed: _postingComment ? null : _postComment,
              icon: _postingComment
                  ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const AppIcon(Icons.send_rounded, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 20),
      ] else if (yt.canEdit && _createCommentParams != null) ...[
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _commentCtrl,
                enabled: !_postingComment,
                style: text.bodySmall?.copyWith(color: cs.onSurface),
                decoration: InputDecoration(
                  hintText: 'Add a comment...',
                  hintStyle: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  isDense: true,
                  filled: true,
                  fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                  border: const OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(500)),
                    borderSide: BorderSide.none,
                  ),
                ),
                onSubmitted: (_) => _postComment(),
              ),
            ),
            const SizedBox(width: 6),
            IconButton.filledTonal(
              tooltip: tr.postComment,
              visualDensity: VisualDensity.compact,
              onPressed: _postingComment ? null : _postComment,
              icon: _postingComment
                  ? const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  : const AppIcon(Icons.send_rounded, size: 16),
            ),
          ],
        ),
        const SizedBox(height: 10),
      ],
      if (_loadingComments)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        )
      else if (_comments.isEmpty)
        Text(tr.videoNoComments, style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant))
      else
        Column(
          children: [
            // A watch page sets them at YouTube's size (40 px pictures, reading-size text); the song card smaller.
            for (final c in _comments.take(widget.watch ? 20 : 15))
              Padding(
                padding: EdgeInsets.only(bottom: widget.watch ? 18 : 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // On a watch page in the five-petal flower, as the channel's.
                    ClipPath.shape(
                      shape: widget.watch ? const FlowerBorder() : const CircleBorder(),
                      child: CircleAvatar(
                        radius: widget.watch ? 20 : 13,
                        backgroundColor: cs.secondaryContainer,
                        foregroundImage: c.avatarUrl != null && c.avatarUrl!.isNotEmpty
                            ? NetworkImage(c.avatarUrl!)
                            : null,
                        child: AppIcon(
                          Icons.person_rounded,
                          size: widget.watch ? 20 : 14,
                          color: cs.onSecondaryContainer,
                        ),
                      ),
                    ),
                    SizedBox(width: widget.watch ? 14 : 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  c.author,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: (widget.watch ? text.bodyMedium : text.labelSmall)?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    color: cs.onSurface,
                                  ),
                                ),
                              ),
                              if (c.publishedTime != null) ...[
                                const SizedBox(width: 6),
                                Text(
                                  c.publishedTime!,
                                  style: widget.watch
                                      ? text.bodySmall?.copyWith(color: cs.onSurfaceVariant)
                                      : text.labelSmall?.copyWith(fontSize: 10.5, color: cs.onSurfaceVariant),
                                ),
                              ],
                            ],
                          ),
                          SizedBox(height: widget.watch ? 4 : 2),
                          Text.rich(
                            _withTimes(
                              context,
                              c.text,
                              (widget.watch ? text.bodyLarge : text.bodySmall)?.copyWith(
                                color: cs.onSurface,
                                height: 1.4,
                              ),
                            ),
                          ),
                          if (c.likeCount != null) ...[
                            SizedBox(height: widget.watch ? 6 : 3),
                            Row(
                              children: [
                                AppIcon(
                                  Icons.thumb_up_outlined,
                                  size: widget.watch ? 16 : 11,
                                  color: cs.onSurfaceVariant,
                                ),
                                SizedBox(width: widget.watch ? 6 : 4),
                                Text(
                                  c.likeCount!,
                                  style: widget.watch
                                      ? text.bodySmall?.copyWith(color: cs.onSurfaceVariant)
                                      : text.labelSmall?.copyWith(fontSize: 10.5, color: cs.onSurfaceVariant),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
    ];
  }

  /// [s] with its times ([textTimestamps]) as links, in the theme's colour, that take the video to that moment
  /// while it is the one playing, as YouTube's.
  TextSpan _withTimes(BuildContext context, String s, TextStyle? style) {
    final times = textTimestamps(s);
    if (times.isEmpty) return TextSpan(text: s, style: style);
    final c = PlayerScope.read(context);
    final link = style?.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600);
    var from = 0;
    return TextSpan(
      style: style,
      children: [
        for (final t in times) ...[
          TextSpan(text: s.substring(from, t.start)),
          WidgetSpan(
            alignment: PlaceholderAlignment.baseline,
            baseline: TextBaseline.alphabetic,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: GestureDetector(
                onTap: () {
                  if (c.currentTrack?.videoId == widget.track.videoId) c.seek(t.at);
                },
                child: Text(s.substring(t.start, from = t.end), style: link),
              ),
            ),
          ),
        ],
        TextSpan(text: s.substring(from)),
      ],
    );
  }

  Widget _watchLayout(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final details = _details;
    final facts = [?details?.viewCount == null ? null : tr.videoViews(details!.viewCount!), ?details?.publishDate];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // YouTube's box, in the theme's tonal colour: views and date in bold, the description under them, shown in full on a tap.
        Material(
          color: cs.secondaryContainer.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: details?.description == null ? null : () => setState(() => _descExpanded = !_descExpanded),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_loadingDetails)
                    const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2))
                  else if (facts.isNotEmpty)
                    Text(facts.join('  '), style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
                  if (details?.description case final d?) ...[
                    const SizedBox(height: 6),
                    Text.rich(
                      _withTimes(context, d, text.bodyMedium?.copyWith(height: 1.4)),
                      maxLines: _descExpanded ? null : 3,
                      overflow: _descExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _descExpanded ? tr.showLess : tr.showMore,
                      style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
        if (details?.commentContinuation != null) ...[
          const SizedBox(height: 20),
          Text(
            _comments.isEmpty ? tr.videoCommentsTitle : tr.videoCommentsCount(_comments.length),
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          ..._commentsList(context),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final vid = widget.track.videoId;
    if (vid == null) return const SizedBox.shrink();

    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final yt = PlayerScope.read(context).ytMusic;
    final cardBg = AppColors.glass
        ? Color.lerp(cs.surfaceContainerHigh, cs.primaryContainer, 0.14)!.withValues(alpha: 0.42)
        : cs.surfaceContainerLow;

    if (widget.watch) return _watchLayout(context);
    return ListenableBuilder(
      listenable: yt,
      builder: (context, _) {
        final liked = yt.isLiked(widget.track);
        final disliked = yt.isDisliked(widget.track);
        final details = _details;

        return Material(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      VideoMode.youtube.value ? tr.aboutThisVideo : tr.aboutThisMusic,
                      style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700, color: cs.onSurface),
                    ),
                    const Spacer(),
                    if (_loadingDetails)
                      const SizedBox.square(dimension: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                  ],
                ),
                const SizedBox(height: 10),

                // Like / Dislike / Comments action pills
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (yt.canEdit) ...[
                      _ActionPill(
                        icon: liked ? Icons.thumb_up_rounded : Icons.thumb_up_outlined,
                        label: details?.likeCount ?? 'Like',
                        selected: liked,
                        onTap: () => unawaited(yt.setLiked(widget.track, !liked)),
                      ),
                      _ActionPill(
                        icon: disliked ? Icons.thumb_down_rounded : Icons.thumb_down_outlined,
                        label: tr.dislike,
                        selected: disliked,
                        onTap: () {
                          final next = !disliked;
                          RecommendationEngine.instance.recordDislike(widget.track, disliked: next);
                          unawaited(yt.setDisliked(widget.track, next));
                        },
                      ),
                    ],
                    if (details?.commentContinuation != null)
                      _ActionPill(
                        icon: _commentsOpen ? Icons.chat_bubble_rounded : Icons.chat_bubble_outline_rounded,
                        label: _comments.isNotEmpty ? 'Comments (${_comments.length})' : 'Comments',
                        selected: _commentsOpen,
                        onTap: _toggleComments,
                      ),
                  ],
                ),

                // Metadata badges (views, release date)
                if (details != null && (details.viewCount != null || details.publishDate != null)) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      if (details.viewCount != null)
                        Text(
                          '${details.viewCount} views',
                          style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
                        ),
                      if (details.publishDate != null)
                        Text(details.publishDate!, style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                    ],
                  ),
                ],

                if (_mxm case final m?) ...[
                  const SizedBox(height: 8),
                  if ([
                        ?m.album,
                        ...m.genres,
                        if (DateTime.tryParse(m.released ?? '') case final day?)
                          MaterialLocalizations.of(context).formatMediumDate(day),
                      ]
                      case final facts when facts.isNotEmpty)
                    Text(facts.join(' · '), style: text.labelMedium?.copyWith(color: cs.onSurfaceVariant)),
                  if (m.writers case final w?)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(tr.writtenBy(w), style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                    ),
                  Text(tr.fromMusixmatch, style: text.labelSmall?.copyWith(color: cs.outline)),
                ],

                // Expandable song description / credits
                if (details?.description != null) ...[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () => setState(() => _descExpanded = !_descExpanded),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          details!.description!,
                          maxLines: _descExpanded ? null : 3,
                          overflow: _descExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.4),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _descExpanded ? 'Show less' : 'Show more',
                          style: text.labelSmall?.copyWith(color: cs.primary, fontWeight: FontWeight.w700),
                        ),
                      ],
                    ),
                  ),
                ],

                // Live YouTube Music Comments section
                if (_commentsOpen) ...[
                  const SizedBox(height: 12),
                  Divider(height: 1, color: cs.outlineVariant.withValues(alpha: 0.25)),
                  const SizedBox(height: 10),
                  ..._commentsList(context),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _ActionPill extends StatelessWidget {
  const _ActionPill({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final bg = selected ? cs.primaryContainer : cs.surfaceContainerHighest.withValues(alpha: 0.65);
    final fg = selected ? cs.onPrimaryContainer : cs.onSurface;
    return Material(
      color: bg,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AppIcon(icon, size: 15, color: fg),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Like and dislike beside the channel, as Material 3's connected buttons: two tonal buttons a hair apart, round on
/// the outside; the chosen one fills with the theme's colour and rounds fully. The likes are counted on the first.
class VideoLikeButtons extends StatelessWidget {
  const VideoLikeButtons({super.key, required this.track});

  final Track track;

  @override
  Widget build(BuildContext context) {
    final yt = PlayerScope.read(context).ytMusic;
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: yt,
      builder: (context, _) {
        if (!yt.canEdit) return const SizedBox.shrink();
        final liked = yt.isLiked(track), disliked = yt.isDisliked(track);
        Widget button({
          required bool on,
          required bool first,
          required IconData icon,
          String? label,
          required String tooltip,
          required VoidCallback onTap,
        }) {
          const full = Radius.circular(20), inner = Radius.circular(6);
          final shape = RoundedRectangleBorder(
            borderRadius: on
                ? const BorderRadius.all(full)
                : first
                ? const BorderRadius.horizontal(left: full, right: inner)
                : const BorderRadius.horizontal(left: inner, right: full),
          );
          final style = FilledButton.styleFrom(
            shape: shape,
            backgroundColor: on ? cs.primary : cs.secondaryContainer,
            foregroundColor: on ? cs.onPrimary : cs.onSecondaryContainer,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            animationDuration: const Duration(milliseconds: 200),
          );
          return Tooltip(
            message: tooltip,
            child: label == null
                ? FilledButton(style: style, onPressed: onTap, child: AppIcon(icon, size: 20))
                : FilledButton.icon(style: style, onPressed: onTap, icon: AppIcon(icon, size: 20), label: Text(label)),
          );
        }

        return FutureBuilder(
          future: yt.songDetails(track.videoId!),
          builder: (context, snap) => Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              button(
                on: liked,
                first: true,
                icon: liked ? Icons.thumb_up_rounded : Icons.thumb_up_outlined,
                label: snap.data?.likeCount,
                tooltip: tr.like,
                onTap: () => unawaited(yt.setLiked(track, !liked)),
              ),
              const SizedBox(width: 3),
              button(
                on: disliked,
                first: false,
                icon: disliked ? Icons.thumb_down_rounded : Icons.thumb_down_outlined,
                tooltip: tr.dislike,
                onTap: () {
                  RecommendationEngine.instance.recordDislike(track, disliked: !disliked);
                  unawaited(yt.setDisliked(track, !disliked));
                },
              ),
            ],
          ),
        );
      },
    );
  }
}
