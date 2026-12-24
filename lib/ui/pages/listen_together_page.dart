import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../platform/features.dart';
import '../../platform/host.dart';
import '../../services/layout_prefs.dart';
import '../../services/listen_together/listen_together.dart';
import '../../services/listen_together/protocol.dart';
import '../../services/listen_together/public_rooms.dart';
import '../../services/listen_together/transport.dart';
import '../../services/listen_together/windows_firewall.dart';
import '../../services/player_controller.dart';
import '../navigation.dart';
import 'listen_qr.dart';
import 'listen_together_game.dart';
import 'taste_match_page.dart';
import '../shell_scope.dart';
import '../widgets/controls.dart';
import '../widgets/page_scaffold.dart';
import '../../services/language.dart';
import '../../services/web_invites.dart';
import '../widgets/invite_paste.dart';
import '../widgets/app_icon.dart';
import '../widgets/menus.dart';
import '../widgets/smooth_scroll.dart';

/// Opens the Listen together page. From the phone's full-screen player the player closes first,
/// so the page is not hidden underneath it.
void openListenTogether(BuildContext context, {bool closePlayer = false}) {
  final shell = ShellScope.of(context);
  if (closePlayer) Navigator.of(context).maybePop();
  shell.open(const ListenTogetherPage(), location: Locations.listen);
}

/// A small button for the player: a plain icon, or "Listening with Ana" while in a session.
class ListenTogetherButton extends StatelessWidget {
  const ListenTogetherButton({super.key, this.size, this.color, this.closePlayer = false});

  final double? size;
  final Color? color;
  final bool closePlayer;

  @override
  Widget build(BuildContext context) {
    final session = ListenTogether.of(PlayerScope.read(context));
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final label = listenStatusLabel(session);
        if (label == null) {
          return IconButton(
            tooltip: tr.listenTogether,
            color: color,
            onPressed: () => openListenTogether(context, closePlayer: closePlayer),
            icon: AppIcon(Icons.group_outlined, size: size),
          );
        }
        return Tooltip(
          message: label,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ActionChip(
              visualDensity: VisualDensity.compact,
              backgroundColor: Theme.of(context).colorScheme.secondaryContainer,
              side: BorderSide.none,
              avatar: AppIcon(Icons.group_rounded, size: 16, color: Theme.of(context).colorScheme.onSecondaryContainer),
              label: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 150),
                child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              onPressed: () => openListenTogether(context, closePlayer: closePlayer),
            ),
          ),
        );
      },
    );
  }
}

/// "Listening with Ana" / "3 listening", or null outside a session.
String? listenStatusLabel(ListenTogether s) => switch (s.role) {
  ListenRole.none => null,
  ListenRole.guest => tr.listeningWith(s.hostName ?? tr.aFriend),
  ListenRole.host => s.listeners.isEmpty ? tr.hosting : tr.listeningCount(s.listeners.length),
};

/// Start a session, join one, or see the one you are in.
class ListenTogetherPage extends StatefulWidget {
  const ListenTogetherPage({super.key, this.initialCode});

  /// A friend's code from an invite link, filled in to join.
  final String? initialCode;

  @override
  State<ListenTogetherPage> createState() => _ListenTogetherPageState();
}

class _ListenTogetherPageState extends State<ListenTogetherPage> {
  final _name = TextEditingController();
  final _nameFocus = FocusNode();

  /// Start or Join was tried without a name: the field says it's needed.
  bool _nameMissing = false;
  final _code = TextEditingController();
  bool _busy = false;
  String? _error;

  /// The code being joined, for a spinner on its row.
  String? _joining;
  ListenMode _mode = Features.listenOnLan ? ListenMode.wifi : ListenMode.internet;

  StreamSubscription<List<FoundSession>>? _search;
  List<FoundSession> _nearby = const [];
  ListenTogether? _session;

  /// The public rooms, listened for while idle.
  PublicRoomBrowser? _rooms;

  @override
  void initState() {
    super.initState();
    _name.text = _defaultName();
    final invited = widget.initialCode;
    if (invited != null) {
      _code.text = invited;
      // A 10-character code is a room on the internet; 6 is one on the same Wi-Fi.
      if (invited.length == 10 || !Features.listenOnLan) _mode = ListenMode.internet;
    }
    SharedPreferences.getInstance()
        .then((p) {
          final saved = p.getString('listen.name');
          if (saved != null && saved.trim().isNotEmpty && mounted) _name.text = saved;
          if (invited == null && p.getString('listen.mode') == 'internet' && mounted) {
            setState(() => _mode = ListenMode.internet);
          }
        })
        .catchError((Object _) {});
  }

  static String _defaultName() {
    try {
      final user = Host.environment['USER'] ?? Host.environment['USERNAME'] ?? '';
      if (user.isNotEmpty) return user[0].toUpperCase() + user.substring(1);
    } catch (_) {}
    return '';
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = ListenTogether.of(PlayerScope.read(context));
    if (identical(s, _session)) return;
    _session = s;
    s.addListener(_followSession);
    _followSession();
  }

  /// Nearby sessions are searched only while idle.
  void _followSession() {
    final free = _session!.role == ListenRole.none;
    if (free && _rooms == null) {
      _rooms = PublicRoomBrowser();
      unawaited(_rooms!.start());
    } else if (!free && _rooms != null) {
      _rooms!.dispose();
      _rooms = null;
    }
    final idle = free && Features.listenOnLan;
    if (idle && _search == null) {
      _search = _session!.findNearby().listen((found) {
        if (mounted) setState(() => _nearby = found);
      }, onError: (Object _) {});
    } else if (!idle && _search != null) {
      _search!.cancel();
      _search = null;
      _nearby = const [];
    }
  }

  @override
  void dispose() {
    _session?.removeListener(_followSession);
    _search?.cancel();
    _rooms?.dispose();
    _name.dispose();
    _nameFocus.dispose();
    _code.dispose();
    super.dispose();
  }

  Future<void> _saveName() async {
    try {
      (await SharedPreferences.getInstance()).setString('listen.name', _name.text.trim());
    } catch (_) {}
  }

  String get _who => _name.text.trim();

  /// Everyone in a session goes by a name (the host sees who joined, friends see who's listening): none, no start.
  bool _hasName() {
    if (_who.isNotEmpty) return true;
    setState(() => _nameMissing = true);
    _nameFocus.requestFocus();
    return false;
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    await _saveName();
    try {
      await action();
    } catch (e) {
      debugPrint('Listen together: $e');
      if (mounted) setState(() => _error = _session?.problem ?? tr.couldntConnect);
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _setMode(ListenMode mode) async {
    setState(() => _mode = mode);
    try {
      (await SharedPreferences.getInstance()).setString('listen.mode', mode.name);
    } catch (_) {}
  }

  Future<void> _start() async {
    if (_hasName()) await _run(() => _session!.host(mode: _mode, name: _who));
  }

  Future<void> _join(String code) async {
    if (!_hasName()) return;
    setState(() => _joining = code);
    await _run(() => _session!.join(code: code, name: _who));
    if (mounted) setState(() => _joining = null);
  }

  @override
  Widget build(BuildContext context) {
    final session = _session!;
    final compact = ShellScope.of(context).compact;
    final pad = compact ? 16.0 : 24.0;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) {
        final text = Theme.of(context).textTheme;
        final cs = Theme.of(context).colorScheme;
        final body = switch (session.role) {
          ListenRole.none => _idle(context),
          ListenRole.host => _hosting(context, session),
          ListenRole.guest => _guest(context, session),
        };
        final problem = session.problem ?? _error;
        return PageScaffold(
          title: tr.listenTogether,
          slivers: [
            SliverToBoxAdapter(
              child: Align(
                alignment: Alignment.topLeft,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(pad, 0, pad, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr.listenTogether, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w600)),
                        const SizedBox(height: 16),
                        if (problem != null) ...[
                          Card.filled(
                            margin: EdgeInsets.zero,
                            color: cs.errorContainer,
                            shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(16)),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  AppIcon(Icons.info_outline_rounded, color: cs.onErrorContainer),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(problem, style: text.bodyMedium?.copyWith(color: cs.onErrorContainer)),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        body,
                        if (session.role != ListenRole.none) ...[
                          const SizedBox(height: 12),
                          _RoomChatEntry(session: session),
                          const SizedBox(height: 12),
                          GuessGameEntry(session: session),
                          TasteMatchEntry(session: session),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// One block of the page: a tonal Material 3 card with an optional title.
  Widget _card(BuildContext context, {String? title, Widget? trailing, required List<Widget> children, Color? color}) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Card.filled(
      margin: const EdgeInsets.only(bottom: 12),
      color: color ?? cs.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: LayoutPrefs.corner(28)),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(title, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
                  ),
                  ?trailing,
                ],
              ),
              const SizedBox(height: 12),
            ],
            ...children,
          ],
        ),
      ),
    );
  }

  /// A person in the room: their initial in a tonal circle, and a Host badge on the host.
  Widget _person(BuildContext context, String name, {bool host = false, ListenTogether? hostOf}) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: CircleAvatar(
        backgroundColor: host ? cs.primaryContainer : cs.secondaryContainer,
        foregroundColor: host ? cs.onPrimaryContainer : cs.onSecondaryContainer,
        child: host
            ? const AppIcon(Icons.headphones_rounded, size: 20)
            : Text(name.isEmpty ? '?' : name.characters.first.toUpperCase()),
      ),
      title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: host
          ? Badge(
              label: Text(tr.host),
              backgroundColor: cs.primary,
              textColor: cs.onPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            )
          : hostOf == null
          ? null
          // The host's say over who stays: out now, or out for the rest of the session.
          : PopupMenuButton<bool>(
              key: ValueKey('guest-menu-$name'),
              tooltip: tr.moreOptions,
              icon: const AppIcon(Icons.more_vert_rounded),
              onSelected: (block) => hostOf.remove(name, block: block),
              itemBuilder: (_) => [
                PopupMenuItem(value: false, child: Text(tr.removeFromRoom)),
                PopupMenuItem(value: true, child: Text(tr.blockFromRoom)),
              ],
            ),
    );
  }

  Widget _idle(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final muted = text.bodyMedium?.copyWith(color: cs.onSurfaceVariant);
    // A Wi-Fi code needs the local network, which the web build can't reach.
    final canCode = switch (ListenTogether.modeForCode(_code.text.trim())) {
      null => false,
      ListenMode.wifi => Features.listenOnLan,
      ListenMode.internet => true,
    };
    final internet = _mode == ListenMode.internet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_session!.awaitingHost)
          _card(
            context,
            color: cs.secondaryContainer,
            children: [
              Row(
                children: [
                  const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(tr.waitingToBeLetIn, style: text.bodyLarge)),
                  TextButton(onPressed: _session!.cancelJoin, child: Text(tr.cancel)),
                ],
              ),
            ],
          ),
        _card(
          context,
          title: tr.startSession,
          children: [
            Text(tr.listenTogetherIntro, style: muted),
            const SizedBox(height: 16),
            TextField(
              controller: _name,
              focusNode: _nameFocus,
              textCapitalization: TextCapitalization.words,
              maxLength: 24,
              onChanged: (_) => setState(() => _nameMissing = false),
              onSubmitted: (_) => _saveName(),
              decoration: InputDecoration(
                labelText: tr.yourName,
                prefixIcon: const AppIcon(Icons.person_outline_rounded),
                helperText: tr.yourNameHelper,
                errorText: _nameMissing && _who.isEmpty ? tr.enterNameFirst : null,
                counterText: '',
              ),
            ),
            if (Features.listenOnLan) ...[
              const SizedBox(height: 16),
              SegmentedButton<ListenMode>(
                segments: [
                  ButtonSegment(
                    value: ListenMode.wifi,
                    icon: const AppIcon(Icons.wifi_rounded),
                    label: Text(tr.sameWifi),
                  ),
                  ButtonSegment(
                    value: ListenMode.internet,
                    icon: const AppIcon(Icons.public_rounded),
                    label: Text(tr.anywhere),
                  ),
                ],
                selected: {_mode},
                onSelectionChanged: _busy ? null : (v) => _setMode(v.first),
              ),
            ],
            const SizedBox(height: 8),
            Text(internet ? tr.anywhereNote : tr.sameWifiNote, style: muted),
            const SizedBox(height: 16),
            FilledButton.icon(
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56), shape: const StadiumBorder()),
              onPressed: _busy ? null : _start,
              icon: const AppIcon(Icons.play_arrow_rounded),
              label: Text(tr.startSession),
            ),
          ],
        ),
        _card(
          context,
          title: tr.join,
          trailing: FilledButton.tonalIcon(
            onPressed: _busy ? null : _scan,
            icon: const AppIcon(Icons.qr_code_scanner_rounded),
            label: Text(tr.scanQr),
          ),
          children: [
            if (Features.listenOnLan) ...[
              Text(tr.onThisWifi, style: text.titleSmall),
              const SizedBox(height: 4),
              if (_nearby.isEmpty)
                Row(
                  children: [
                    const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 12),
                    Expanded(child: Text(tr.lookingForSessions, style: muted)),
                  ],
                )
              else
                for (final s in _nearby)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(
                      backgroundColor: cs.secondaryContainer,
                      foregroundColor: cs.onSecondaryContainer,
                      child: const AppIcon(Icons.group_rounded),
                    ),
                    title: Text(s.hostName),
                    subtitle: Text(tr.tapToJoin),
                    trailing: const AppIcon(Icons.chevron_right_rounded),
                    enabled: !_busy,
                    onTap: () => _join(s.code),
                  ),
              const SizedBox(height: 16),
            ],
            Text(tr.haveACode, style: text.titleSmall),
            const SizedBox(height: 8),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: TextField(
                    controller: _code,
                    maxLength: 11,
                    textCapitalization: TextCapitalization.characters,
                    inputFormatters: [
                      const InvitePasteFormatter(InviteKind.listen),
                      FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9-]')),
                      _UpperCase(),
                    ],
                    style: const TextStyle(letterSpacing: 4, fontWeight: FontWeight.w600),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (_) => canCode && !_busy ? _join(_code.text.trim()) : null,
                    decoration: InputDecoration(
                      hintText: tr.sessionCodeHint,
                      prefixIcon: const AppIcon(Icons.tag_rounded),
                      counterText: '',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(88, 52), shape: const StadiumBorder()),
                  onPressed: canCode && !_busy ? () => _join(_code.text.trim()) : null,
                  child: Text(tr.join),
                ),
              ],
            ),
          ],
        ),
        _publicRooms(context),
      ],
    );
  }

  /// Rooms anyone opened to everyone, live: tap one to join it.
  Widget _publicRooms(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final muted = Theme.of(context).textTheme.bodyMedium?.copyWith(color: cs.onSurfaceVariant);
    final browser = _rooms;
    if (browser == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: browser,
      builder: (context, _) {
        final rooms = browser.rooms;
        return _card(
          context,
          title: tr.publicRooms,
          trailing: rooms.isEmpty ? null : _count(context, rooms.length),
          children: [
            Text(tr.publicRoomsHint, style: muted),
            const SizedBox(height: 8),
            if (browser.loading)
              Row(
                children: [
                  const SizedBox.square(dimension: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  const SizedBox(width: 12),
                  Expanded(child: Text(tr.lookingForPublicRooms, style: muted)),
                ],
              )
            else if (browser.unreachable)
              Text(tr.publicRoomsUnreachable, style: muted)
            else if (rooms.isEmpty)
              Text(tr.noPublicRooms, style: muted)
            else
              for (final r in rooms.take(30))
                ListTile(
                  key: ValueKey('public-room-${r.code}'),
                  contentPadding: EdgeInsets.zero,
                  leading: CircleAvatar(
                    backgroundColor: cs.primaryContainer,
                    foregroundColor: cs.onPrimaryContainer,
                    child: const AppIcon(Icons.headphones_rounded),
                  ),
                  title: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text(
                    [if (r.title.isNotEmpty) r.title, if (r.artist.isNotEmpty) r.artist].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: _joining == r.code
                      ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (r.full)
                              Text(tr.roomFullShort, style: muted)
                            else if (r.ask)
                              Tooltip(
                                message: tr.askFirstShort,
                                child: AppIcon(Icons.lock_outline_rounded, size: 16, color: cs.onSurfaceVariant),
                              ),
                            const SizedBox(width: 8),
                            const AppIcon(Icons.group_rounded, size: 16),
                            const SizedBox(width: 4),
                            Text(r.capacity > 0 ? '${r.listeners}/${r.capacity}' : '${r.listeners}', style: muted),
                          ],
                        ),
                  enabled: !_busy && !r.full,
                  onTap: () => _join(r.code),
                  onLongPress: () => _hideRoom(context, browser, r),
                ),
          ],
        );
      },
    );
  }

  /// A long press on a public room: hide it (a name nobody should have to see), on this device.
  Future<void> _hideRoom(BuildContext context, PublicRoomBrowser browser, PublicRoom r) async {
    final hide = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListTile(
          leading: const AppIcon(Icons.visibility_off_outlined),
          title: Text(tr.hideRoom),
          subtitle: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => Navigator.of(context).pop(true),
        ),
      ),
    );
    if (hide == true) await browser.hide(r);
  }

  Widget _hosting(BuildContext context, ListenTogether s) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final muted = text.bodyMedium?.copyWith(color: cs.onSurfaceVariant);
    final code = s.code ?? '';
    final internet = s.mode == ListenMode.internet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!internet) const FirewallNotice(),
        // The code is the thing to hand over: its own tonal card.
        _card(
          context,
          color: cs.secondaryContainer,
          children: [
            Row(
              children: [
                AppIcon(internet ? Icons.public_rounded : Icons.wifi_rounded, size: 18, color: cs.onSecondaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    internet ? tr.joinCodeAnywhere : tr.joinCodeWifi,
                    style: text.bodyMedium?.copyWith(color: cs.onSecondaryContainer),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: SelectableText(
                internet ? code : _spaced(code),
                maxLines: 1,
                style: text.displaySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  letterSpacing: internet ? 2 : 4,
                  color: cs.onSecondaryContainer,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.icon(
                  onPressed: code.isEmpty
                      ? null
                      : () => showDialog<void>(
                          context: context,
                          builder: (_) => ListenQrDialog(code: code),
                        ),
                  icon: const AppIcon(Icons.qr_code_rounded),
                  label: Text(tr.showQr),
                ),
                FilledButton.tonalIcon(
                  onPressed: code.isEmpty
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.maybeOf(context);
                          final link = webInviteLink(InviteKind.listen, code);
                          await Clipboard.setData(ClipboardData(text: tr.listenInviteMessage(link)));
                          messenger?.showSnackBar(SnackBar(content: Text(tr.codeInviteCopied)));
                        },
                  icon: const AppIcon(Icons.link_rounded),
                  label: Text(tr.copyInviteLink),
                ),
                FilledButton.tonalIcon(
                  onPressed: code.isEmpty
                      ? null
                      : () async {
                          final messenger = ScaffoldMessenger.maybeOf(context);
                          await Clipboard.setData(ClipboardData(text: code));
                          messenger?.showSnackBar(SnackBar(content: Text(tr.copied)));
                        },
                  icon: const AppIcon(Icons.content_copy_rounded),
                  label: Text(tr.copy),
                ),
              ],
            ),
          ],
        ),
        if (s.knocking.isNotEmpty)
          _card(
            context,
            color: cs.tertiaryContainer,
            children: [
              for (final k in s.knocking.entries)
                ListTile(
                  key: ValueKey('knock-${k.value}'),
                  contentPadding: EdgeInsets.zero,
                  title: Text(tr.nameWantsToJoin(k.value), maxLines: 1, overflow: TextOverflow.ellipsis),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextButton(onPressed: () => s.decline(k.key), child: Text(tr.decline)),
                      const SizedBox(width: 4),
                      FilledButton(onPressed: () => s.admit(k.key), child: Text(tr.letIn)),
                    ],
                  ),
                ),
            ],
          ),
        _card(
          context,
          title: tr.listening,
          trailing: s.listeners.isEmpty ? null : _count(context, s.listeners.length),
          children: [
            if (s.listeners.isEmpty)
              Text(tr.nobodyJoined, style: muted)
            else
              for (final name in s.listeners) _person(context, name, hostOf: s),
          ],
        ),
        _card(
          context,
          children: [
            if (internet)
              SwitchListTile(
                key: const ValueKey('public-room-switch'),
                contentPadding: EdgeInsets.zero,
                title: Text(tr.publicRoom),
                subtitle: Text(tr.publicRoomSubtitle),
                value: s.isPublic,
                onChanged: s.setPublic,
              ),
            SwitchListTile(
              key: const ValueKey('ask-to-join-switch'),
              contentPadding: EdgeInsets.zero,
              title: Text(tr.askToJoin),
              subtitle: Text(tr.askToJoinSubtitle),
              value: s.askToJoin,
              onChanged: s.setAskToJoin,
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr.roomLimit),
              trailing: OptionPicker<int>(
                key: const ValueKey('room-limit'),
                value: s.capacity ?? 0,
                options: [
                  (0, tr.noLimit),
                  for (final n in const [2, 4, 8, 12]) (n, tr.guestsLimit(n)),
                ],
                onChanged: (n) => s.setCapacity(n == 0 ? null : n),
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr.letFriendsAdd),
              subtitle: Text(tr.letFriendsAddSubtitle),
              value: s.suggestionsAllowed,
              onChanged: (v) => s.setSuggestionsAllowed(v),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(tr.letFriendsSeek),
              subtitle: Text(tr.letFriendsSeekSubtitle),
              value: s.seekingAllowed,
              onChanged: s.setSeekingAllowed,
            ),
            const SizedBox(height: 8),
            Text(tr.youPickSongs, style: muted),
          ],
        ),
        _leaveButton(s, tr.endSession),
      ],
    );
  }

  Widget _guest(BuildContext context, ListenTogether s) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final muted = text.bodyMedium?.copyWith(color: cs.onSurfaceVariant);
    final host = s.hostName ?? 'a friend';
    final now = s.hostTrack;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (s.mode == ListenMode.wifi) const FirewallNotice(),
        _card(
          context,
          title: tr.listeningWith(host),
          children: [
            if (now == null) Text(tr.waitingForHost(host), style: muted) else _SongTile(song: now, size: 72, big: true),
            if (s.hostPlayingUnshareable) ...[
              const SizedBox(height: 12),
              Text(tr.hostPlayingOwnFiles(host), style: muted),
            ],
            const SizedBox(height: 12),
            Text(s.suggestionsAllowed ? tr.playGoesToHostQueue(host) : tr.hostNotTakingSongs(host), style: muted),
          ],
        ),
        _card(
          context,
          title: tr.listening,
          trailing: _count(context, s.listeners.length + 1),
          children: [_person(context, host, host: true), for (final name in s.listeners) _person(context, name)],
        ),
        if (s.upNext.isNotEmpty)
          _card(
            context,
            title: tr.upNext,
            children: [for (final song in s.upNext) _SongTile(song: song, size: 44)],
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
          child: Text(s.seekingAllowed ? tr.seekForEveryone : tr.onlyHostSeeks, style: muted),
        ),
        _leaveButton(s, tr.leave),
      ],
    );
  }

  Widget _leaveButton(ListenTogether s, String label) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: OutlinedButton.icon(
      style: OutlinedButton.styleFrom(minimumSize: const Size(140, 48), shape: const StadiumBorder()),
      onPressed: () => s.leave(),
      icon: const AppIcon(Icons.logout_rounded),
      label: Text(label),
    ),
  );

  static String _spaced(String code) => code.split('').join(' ');

  Future<void> _scan() async {
    if (!_hasName()) return;
    final code = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const ListenQrScanner()));
    if (!mounted || code == null) return;
    _code.text = code;
    await _join(code);
  }
}

/// On Windows, when the firewall blocks Riflay (its question refused, maybe by a slip, and never asked again): says
/// friends on the Wi-Fi can't reach this session, and asks again, with Windows' administrator prompt.
class FirewallNotice extends StatefulWidget {
  const FirewallNotice({super.key});

  @override
  State<FirewallNotice> createState() => _FirewallNoticeState();
}

class _FirewallNoticeState extends State<FirewallNotice> {
  bool _blocked = false, _asking = false, _declined = false;

  @override
  void initState() {
    super.initState();
    if (!WindowsFirewall.supported) return;
    unawaited(
      WindowsFirewall.blocks().then((blocked) {
        if (mounted) setState(() => _blocked = blocked);
      }),
    );
  }

  Future<void> _allow() async {
    setState(() {
      _asking = true;
      _declined = false;
    });
    final allowed = await WindowsFirewall.allow();
    if (!mounted) return;
    setState(() {
      _asking = false;
      _blocked = !allowed;
      _declined = !allowed;
    });
    if (allowed) ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(tr.firewallAllowed)));
  }

  @override
  Widget build(BuildContext context) {
    if (!_blocked) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Material(
        color: scheme.errorContainer,
        borderRadius: LayoutPrefs.corner(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  AppIcon(Icons.shield_outlined, color: scheme.onErrorContainer),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _declined ? tr.firewallStillBlocked : tr.firewallBlocked,
                      style: text.bodyMedium?.copyWith(color: scheme.onErrorContainer),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FilledButton.icon(
                  onPressed: _asking ? null : _allow,
                  icon: _asking
                      ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const AppIcon(Icons.admin_panel_settings_outlined),
                  label: Text(tr.firewallAllow),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Entry card on [ListenTogetherPage] that opens the dedicated [ListenTogetherChatPage].
class _RoomChatEntry extends StatelessWidget {
  const _RoomChatEntry({required this.session});

  final ListenTogether session;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final messages = session.chat;
    final latest = messages.isEmpty ? null : messages.last;
    final preview = latest == null ? tr.roomChatEmpty : '${latest.name}: ${latest.text}';

    return Material(
      color: colors.surfaceContainer,
      borderRadius: LayoutPrefs.corner(28),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
        leading: CircleAvatar(
          backgroundColor: colors.tertiaryContainer,
          foregroundColor: colors.onTertiaryContainer,
          child: const AppIcon(Icons.chat_bubble_outline_rounded, size: 20),
        ),
        title: Text(tr.roomChat, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600)),
        subtitle: Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (messages.isNotEmpty) _count(context, messages.length),
            const SizedBox(width: 4),
            const AppIcon(Icons.chevron_right_rounded),
          ],
        ),
        onTap: () {
          final shell = ShellScope.of(context);
          unawaited(
            Navigator.of(context)
                .push(MaterialPageRoute<void>(builder: (_) => shell.wrap(ListenTogetherChatPage(session: session)))),
          );
        },
      ),
    );
  }
}

/// Dedicated full-screen chat page for an active Listen Together room.
class ListenTogetherChatPage extends StatefulWidget {
  const ListenTogetherChatPage({super.key, required this.session});

  final ListenTogether session;

  @override
  State<ListenTogetherChatPage> createState() => _ListenTogetherChatPageState();
}

class _ListenTogetherChatPageState extends State<ListenTogetherChatPage> {
  final _draft = TextEditingController();

  void _send() {
    if (_draft.text.trim().isEmpty) return;
    widget.session.sendChat(_draft.text);
    _draft.clear();
  }

  @override
  void dispose() {
    _draft.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        final messages = widget.session.chat;
        final active = widget.session.role != ListenRole.none;
        return Scaffold(
          appBar: AppBar(
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(tr.roomChat),
                if (widget.session.code case final code?)
                  Text(code, style: theme.textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant)),
              ],
            ),
          ),
          body: Column(
            children: [
              Expanded(
                child: messages.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              AppIcon(Icons.chat_bubble_outline_rounded, size: 36, color: colors.onSurfaceVariant),
                              const SizedBox(height: 10),
                              Text(tr.roomChatEmpty, textAlign: TextAlign.center),
                            ],
                          ),
                        ),
                      )
                    : SmoothWheel(
                        builder: (_, wheel) => ListView.builder(
                          controller: wheel,
                          key: const PageStorageKey('room-chat-messages'),
                          reverse: true,
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 12),
                          itemCount: messages.length,
                          itemBuilder: (context, index) {
                            final position = messages.length - index - 1;
                            final message = messages[position];
                            final previous = position == 0 ? null : messages[position - 1];
                            final sameGroup =
                                previous != null &&
                                message.sender != null &&
                                message.sender == previous.sender &&
                                message.at - previous.at < const Duration(minutes: 3).inMilliseconds;
                            return _RoomChatBubble(
                              message: message,
                              own: widget.session.isOwnChat(message),
                              startsGroup: !sameGroup,
                            );
                          },
                        ),
                      ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _draft,
                          enabled: active,
                          maxLength: 1000,
                          minLines: 1,
                          maxLines: 4,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            hintText: tr.roomChatHint,
                            fillColor: colors.surfaceContainerHigh,
                            counterText: '',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ValueListenableBuilder(
                        valueListenable: _draft,
                        builder: (context, value, _) => IconButton.filled(
                          onPressed: !active || value.text.trim().isEmpty ? null : _send,
                          tooltip: tr.roomChatSend,
                          icon: const AppIcon(Icons.send_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _RoomChatBubble extends StatelessWidget {
  const _RoomChatBubble({required this.message, required this.own, required this.startsGroup});

  final RoomChat message;
  final bool own;
  final bool startsGroup;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final date = DateTime.fromMillisecondsSinceEpoch(message.at);
    final time = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(date), alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context));
    final ink = own ? colors.onPrimaryContainer : colors.onSurface;
    return LayoutBuilder(
      builder: (context, limits) => Align(
        alignment: own ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: (limits.maxWidth * .84).clamp(0.0, 480.0)),
          child: Padding(
            padding: EdgeInsets.only(top: startsGroup ? 8 : 3),
            child: Material(
              color: own ? colors.primaryContainer : colors.surfaceContainerHigh,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadiusDirectional.only(
                  topStart: Radius.circular(own || !startsGroup ? 20 : 5),
                  topEnd: Radius.circular(!own || !startsGroup ? 20 : 5),
                  bottomStart: const Radius.circular(20),
                  bottomEnd: const Radius.circular(20),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!own && startsGroup)
                      Text(
                        message.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge?.copyWith(color: colors.primary),
                      ),
                    SelectableText(message.text, style: theme.textTheme.bodyMedium?.copyWith(color: ink)),
                    Text(time, style: theme.textTheme.labelSmall?.copyWith(color: ink.withValues(alpha: .76))),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How many, as a Material 3 badge in the primary colour (red is for errors).
Widget _count(BuildContext context, int count) {
  final cs = Theme.of(context).colorScheme;
  return Badge.count(count: count, backgroundColor: cs.primary, textColor: cs.onPrimary);
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue next) =>
      next.copyWith(text: next.text.toUpperCase());
}

class _SongTile extends StatelessWidget {
  const _SongTile({required this.song, required this.size, this.big = false});

  final SharedTrack song;
  final double size;
  final bool big;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Artwork(track: song.toTrack(), size: size, radius: 8),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (big ? text.titleMedium : text.bodyLarge)?.copyWith(fontWeight: FontWeight.w600),
                ),
                Text(
                  song.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
