import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../platform/features.dart';
import '../../platform/host.dart';
import '../../services/listen_together/listen_together.dart';
import '../../services/listen_together/protocol.dart';
import '../../services/listen_together/transport.dart';
import '../../services/listen_together/windows_firewall.dart';
import '../../services/player_controller.dart';
import '../navigation.dart';
import 'listen_qr.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/controls.dart';
import '../widgets/page_scaffold.dart';
import '../../services/language.dart';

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
            icon: Icon(Icons.group_outlined, size: size),
          );
        }
        return Tooltip(
          message: label,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: ActionChip(
              visualDensity: VisualDensity.compact,
              backgroundColor: AppColors.accent.withValues(alpha: 0.18),
              side: BorderSide.none,
              avatar: Icon(Icons.group_rounded, size: 16, color: AppColors.accent),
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
  const ListenTogetherPage({super.key});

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
  ListenMode _mode = Features.listenOnLan ? ListenMode.wifi : ListenMode.internet;

  StreamSubscription<List<FoundSession>>? _search;
  List<FoundSession> _nearby = const [];
  ListenTogether? _session;

  @override
  void initState() {
    super.initState();
    _name.text = _defaultName();
    SharedPreferences.getInstance()
        .then((p) {
          final saved = p.getString('listen.name');
          if (saved != null && saved.trim().isNotEmpty && mounted) _name.text = saved;
          if (p.getString('listen.mode') == 'internet' && mounted) setState(() => _mode = ListenMode.internet);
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
    final idle = _session!.role == ListenRole.none && Features.listenOnLan;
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
    if (_hasName()) await _run(() => _session!.join(code: code, name: _who));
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
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                tr.listenTogether,
                                style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        body,
                        if (session.role != ListenRole.none) ...[
                          const SizedBox(height: 20),
                          _RoomChatEntry(session: session),
                        ],
                        if (problem != null) ...[
                          const SizedBox(height: 16),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.info_outline_rounded, size: 18, color: AppColors.textSecondary),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(problem, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                              ),
                            ],
                          ),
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

  Widget _idle(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppColors.textSecondary);
    // A Wi-Fi code needs the local network, which the web build can't reach.
    final canCode = switch (ListenTogether.modeForCode(_code.text.trim())) {
      null => false,
      ListenMode.wifi => Features.listenOnLan,
      ListenMode.internet => true,
    };
    final internet = _mode == ListenMode.internet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr.listenTogetherIntro, style: muted),
        const SizedBox(height: 20),
        TextField(
          controller: _name,
          focusNode: _nameFocus,
          textCapitalization: TextCapitalization.words,
          maxLength: 24,
          onChanged: (_) => setState(() => _nameMissing = false),
          onSubmitted: (_) => _saveName(),
          decoration: InputDecoration(
            labelText: tr.yourName,
            helperText: tr.yourNameHelper,
            errorText: _nameMissing && _who.isEmpty ? tr.enterNameFirst : null,
            counterText: '',
          ),
        ),
        if (Features.listenOnLan) ...[
          const SizedBox(height: 20),
          SizedBox(
            width: double.infinity,
            child: SegmentedButton<ListenMode>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: ListenMode.wifi, label: Text(tr.sameWifi)),
                ButtonSegment(
                  value: ListenMode.internet,
                  label: Row(mainAxisSize: MainAxisSize.min, children: [Text(tr.anywhere)]),
                ),
              ],
              selected: {_mode},
              onSelectionChanged: _busy ? null : (v) => _setMode(v.first),
            ),
          ),
        ],
        const SizedBox(height: 8),
        Text(internet ? tr.anywhereNote : tr.sameWifiNote, style: muted),
        const SizedBox(height: 20),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.inverse,
              foregroundColor: AppColors.onInverse,
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: _busy ? null : _start,
            icon: const Icon(Icons.play_arrow_rounded),
            label: Text(tr.startSession),
          ),
        ),
        const SizedBox(height: 32),
        Text(tr.join, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: _busy ? null : _scan,
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: Text(tr.scanQr),
        ),
        if (Features.listenOnLan) ...[
          const SizedBox(height: 16),
          Text(tr.onThisWifi, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (_nearby.isEmpty)
            Text(tr.lookingForSessions, style: muted)
          else
            for (final s in _nearby)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  backgroundColor: AppColors.hover,
                  child: Icon(Icons.group_rounded, color: AppColors.textPrimary),
                ),
                title: Text(s.hostName),
                subtitle: Text(tr.tapToJoin),
                enabled: !_busy,
                onTap: () => _join(s.code),
              ),
        ],
        const SizedBox(height: 16),
        Text(tr.haveACode, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _code,
                maxLength: 11,
                textCapitalization: TextCapitalization.characters,
                inputFormatters: [FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9-]')), _UpperCase()],
                style: const TextStyle(letterSpacing: 4, fontWeight: FontWeight.w700),
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => canCode && !_busy ? _join(_code.text.trim()) : null,
                decoration: InputDecoration(hintText: tr.sessionCodeHint, counterText: ''),
              ),
            ),
            const SizedBox(width: 12),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.inverse,
                foregroundColor: AppColors.onInverse,
                minimumSize: const Size(80, 48),
              ),
              onPressed: canCode && !_busy ? () => _join(_code.text.trim()) : null,
              child: Text(tr.join),
            ),
          ],
        ),
      ],
    );
  }

  Widget _hosting(BuildContext context, ListenTogether s) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppColors.textSecondary);
    final code = s.code ?? '';
    final internet = s.mode == ListenMode.internet;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!internet) const FirewallNotice(),
        Text(internet ? tr.joinCodeAnywhere : tr.joinCodeWifi, style: muted),
        const SizedBox(height: 16),
        Row(
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SelectableText(
                  internet ? code : _spaced(code),
                  maxLines: 1,
                  style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: internet ? 2 : 4),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: code.isEmpty
              ? null
              : () => showDialog<void>(
                  context: context,
                  builder: (_) => ListenQrDialog(code: code),
                ),
          icon: const Icon(Icons.qr_code_rounded),
          label: Text(tr.showQr),
        ),
        const SizedBox(height: 24),
        Text(tr.listening, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        if (s.listeners.isEmpty)
          Text(tr.nobodyJoined, style: muted)
        else
          for (final name in s.listeners)
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.person_outline_rounded),
              title: Text(name),
            ),
        const SizedBox(height: 16),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr.letFriendsAdd),
          subtitle: Text(tr.letFriendsAddSubtitle),
          value: s.suggestionsAllowed,
          onChanged: (v) => s.setSuggestionsAllowed(v),
        ),
        const SizedBox(height: 16),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(tr.letFriendsSeek),
          subtitle: Text(tr.letFriendsSeekSubtitle),
          value: s.seekingAllowed,
          onChanged: s.setSeekingAllowed,
        ),
        Text(tr.youPickSongs, style: muted),
        const SizedBox(height: 24),
        _leaveButton(s, tr.endSession),
      ],
    );
  }

  Widget _guest(BuildContext context, ListenTogether s) {
    final text = Theme.of(context).textTheme;
    final muted = text.bodyMedium?.copyWith(color: AppColors.textSecondary);
    final host = s.hostName ?? 'a friend';
    final now = s.hostTrack;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (s.mode == ListenMode.wifi) const FirewallNotice(),
        Row(
          children: [
            Flexible(
              child: Text(
                tr.listeningWith(host),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (now == null) Text(tr.waitingForHost(host), style: muted) else _SongTile(song: now, size: 72, big: true),
        if (s.hostPlayingUnshareable) ...[const SizedBox(height: 12), Text(tr.hostPlayingOwnFiles(host), style: muted)],
        const SizedBox(height: 16),
        Text(s.suggestionsAllowed ? tr.playGoesToHostQueue(host) : tr.hostNotTakingSongs(host), style: muted),
        const SizedBox(height: 24),
        Text(tr.listening, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 8),
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          leading: const Icon(Icons.headphones_rounded),
          title: Text(host),
          subtitle: Text(tr.host),
        ),
        for (final name in s.listeners)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: const Icon(Icons.person_outline_rounded),
            title: Text(name),
          ),
        if (s.upNext.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(tr.upNext, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          for (final song in s.upNext) _SongTile(song: song, size: 44),
        ],
        const SizedBox(height: 24),
        Text(s.seekingAllowed ? tr.seekForEveryone : tr.onlyHostSeeks, style: muted),
        const SizedBox(height: 16),
        _leaveButton(s, tr.leave),
      ],
    );
  }

  Widget _leaveButton(ListenTogether s, String label) => OutlinedButton(
    style: OutlinedButton.styleFrom(minimumSize: const Size(140, 48)),
    onPressed: () => s.leave(),
    child: Text(label),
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
        borderRadius: BorderRadius.circular(16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.shield_outlined, color: scheme.onErrorContainer),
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
                      : const Icon(Icons.admin_panel_settings_outlined),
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
      color: colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: const Icon(Icons.chat_bubble_outline_rounded),
        title: Text(tr.roomChat, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
        subtitle: Text(preview, maxLines: 1, overflow: TextOverflow.ellipsis),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (messages.isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: colors.primaryContainer, borderRadius: BorderRadius.circular(999)),
                child: Text(
                  '${messages.length}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            const SizedBox(width: 4),
            const Icon(Icons.chevron_right_rounded),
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
                  Text(code, style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary)),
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
                              Icon(Icons.chat_bubble_outline_rounded, size: 36, color: colors.onSurfaceVariant),
                              const SizedBox(height: 10),
                              Text(tr.roomChatEmpty, textAlign: TextAlign.center),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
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
                            filled: true,
                            fillColor: colors.surfaceContainerHigh,
                            counterText: '',
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      ValueListenableBuilder(
                        valueListenable: _draft,
                        builder: (context, value, _) => IconButton.filled(
                          onPressed: !active || value.text.trim().isEmpty ? null : _send,
                          tooltip: tr.roomChatSend,
                          icon: const Icon(Icons.send_rounded),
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
              color: own ? colors.primaryContainer : colors.surfaceContainerHighest,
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
          Artwork(track: song.toTrack(), size: size, radius: 4),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (big ? text.titleMedium : text.bodyLarge)?.copyWith(fontWeight: FontWeight.w700),
                ),
                Text(
                  song.artist,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: text.bodyMedium?.copyWith(color: AppColors.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
