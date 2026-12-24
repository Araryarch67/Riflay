import 'dart:async';

import 'package:flutter/material.dart';

import '../platform/host.dart';
import '../services/cast.dart';
import '../services/connect/connect_controller.dart';
import '../services/connect/connect_receiver.dart';
import '../services/connect/connect_rtc_webrtc.dart';
import '../services/connect/connect_share.dart';
import '../services/connect/connect_store.dart';
import '../services/player_controller.dart';
import 'pages/connect_page.dart';
import 'shell_scope.dart';
import 'theme.dart';
import 'widgets/skeleton.dart';
import '../services/language.dart';
import 'widgets/frosted.dart';
import 'widgets/app_icon.dart';
import 'widgets/smooth_scroll.dart';

/// The "Play on" button: lights up while a TV or speaker is playing.
class CastButton extends StatelessWidget {
  const CastButton({super.key, this.size, this.color});

  final double? size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.of(context);
    final target = c.cast.target;
    return IconButton(
      tooltip: target == null ? tr.playOnDevice : tr.playingOn(c.cast.group.map((t) => t.name).join(', ')),
      color: target == null ? color : AppColors.accent,
      onPressed: () => showCastPicker(context),
      icon: AppIcon(target == null ? Icons.cast_rounded : Icons.cast_connected_rounded, size: size),
    );
  }
}

/// Lists this device and the TVs / speakers on the network; picking one moves
/// the music there. Bottom sheet on phones, dialog elsewhere.
Future<void> showCastPicker(BuildContext context) {
  final controller = PlayerScope.read(context);
  final body = PlayerScope(controller: controller, child: const _CastPicker());
  if (ShellScope.of(context).compact) {
    return showAppSheet<void>(
      context: context,
      useRootNavigator: true,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: AppColors.elevated,
      builder: (_) => SafeArea(child: body),
    );
  }
  return showDialog<void>(
    context: context,
    builder: (_) => Dialog(
      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 420), child: body),
    ),
  );
}

class _CastPicker extends StatefulWidget {
  const _CastPicker();

  @override
  State<_CastPicker> createState() => _CastPickerState();
}

class _CastPickerState extends State<_CastPicker> {
  CastTarget? _connecting;
  String? _connectingPeerId;
  bool _connectingGroup = false;

  /// Multiroom: devices ticked so far, sent to together by the button.
  bool _multi = false;
  List<CastTarget> _chosen = const [];

  @override
  void initState() {
    super.initState();
    // After this frame: the search notifies listeners, which can't happen mid-build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final c = PlayerScope.read(context);
      c.cast.search();
      final connect = ConnectController.instance;
      connect.share ??= ConnectShare.of(c);
      connect.rtc ??= connectRtcOf(c);
      unawaited(connect.load());
    });
  }

  Future<void> _pick(CastTarget? renderer) async {
    final c = PlayerScope.read(context);
    setState(() => _connecting = renderer);
    await c.castTo(renderer);
    if (!mounted) return;
    setState(() => _connecting = null);
    // Stay open after a failure: the message shows and another can be tried.
    if (c.cast.target == renderer) Navigator.of(context).pop();
  }

  Future<void> _pickConnectHost(ConnectPeer peer) async {
    final c = PlayerScope.read(context);
    final connect = ConnectController.instance;
    setState(() => _connectingPeerId = peer.id);
    try {
      if (connect.active?.id != peer.id || connect.state != ConnectLinkState.connected) {
        await connect.connect(peer);
      }
      if (!mounted) return;
      if (connect.state == ConnectLinkState.connected && connect.active?.id == peer.id) {
        await c.castTo(ReceiverTarget(ConnectReceiver(connect)));
        if (mounted && c.cast.target is ReceiverTarget) {
          Navigator.of(context).pop();
        }
      }
    } finally {
      if (mounted) setState(() => _connectingPeerId = null);
    }
  }

  Future<void> _playOnGroup() async {
    final c = PlayerScope.read(context);
    setState(() => _connectingGroup = true);
    await c.castToGroup(_chosen);
    if (!mounted) return;
    setState(() => _connectingGroup = false);
    if (CastGroup.same(c.cast.group, _chosen)) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.of(context);
    final cast = c.cast;
    final connect = ConnectController.instance;
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);
    final here = Host.isAndroid || Host.isIOS ? tr.thisPhone : tr.thisComputer;

    return ListenableBuilder(
      listenable: connect,
      builder: (context, _) {
        final busyAny = _connecting != null || _connectingGroup || _connectingPeerId != null;
        final activeConnectId = c.cast.target is ReceiverTarget ? connect.active?.id : null;

        Widget tile({
          required IconData icon,
          required String name,
          String? subtitle,
          required bool selected,
          required VoidCallback onTap,
          CastTarget? renderer,
          bool busy = false,
        }) {
          final isBusy = busy || (renderer != null && _connecting == renderer);
          return ListTile(
            leading: AppIcon(icon, color: selected ? AppColors.accent : null),
            title: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: selected ? TextStyle(color: AppColors.accent, fontWeight: FontWeight.w600) : null,
            ),
            subtitle: subtitle != null ? Text(subtitle, style: muted) : null,
            trailing: isBusy
                ? const SkeletonBox.circle(size: 18)
                : selected
                ? AppIcon(Icons.check_rounded, color: AppColors.accent)
                : null,
            onTap: busyAny || (selected && !_multi) ? null : onTap,
          );
        }

        return SmoothWheel(
          builder: (_, wheel) => SingleChildScrollView(
            controller: wheel,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
                  child: Text(tr.playOn, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                ),
                tile(
                  icon: Host.isAndroid || Host.isIOS ? Icons.smartphone_rounded : Icons.computer_rounded,
                  name: here,
                  selected: !c.casting && !_multi,
                  onTap: () => _multi ? setState(() => _multi = false) : _pick(null),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 10, 24, 2),
                  child: Text(
                    tr.connectTitle,
                    style: text.labelMedium?.copyWith(color: AppColors.textSecondary, fontWeight: FontWeight.w700),
                  ),
                ),
                for (final h in connect.hosts)
                  tile(
                    icon: Icons.devices_rounded,
                    name: h.name,
                    subtitle: activeConnectId == h.id
                        ? tr.connectConnected
                        : connect.active?.id == h.id && connect.state == ConnectLinkState.connecting
                        ? tr.connectConnecting
                        : tr.connectTitle,
                    selected: activeConnectId == h.id,
                    busy: _connectingPeerId == h.id,
                    onTap: () => _pickConnectHost(h),
                  ),
                ListTile(
                  leading: const AppIcon(Icons.qr_code_scanner_rounded),
                  title: Text(connect.hosts.isEmpty ? '${tr.connectTitle} (${tr.connectPair})' : tr.connectTitle),
                  subtitle: Text(tr.connectControlIntro, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                  trailing: const AppIcon(Icons.chevron_right_rounded),
                  onTap: busyAny
                      ? null
                      : () {
                          final shell = ShellScope.of(context);
                          Navigator.of(context).pop();
                          shell.open(const ConnectPage());
                        },
                ),
                if (cast.devices.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 10, 24, 2),
                    child: Text(
                      'Speaker & TV',
                      style: text.labelMedium?.copyWith(color: AppColors.textSecondary, fontWeight: FontWeight.w700),
                    ),
                  ),
                  for (final r in cast.devices)
                    tile(
                      icon: r is AirPlayTarget ? Icons.speaker_group_rounded : Icons.speaker_rounded,
                      name: r.name,
                      selected: _multi ? _chosen.contains(r) : cast.group.contains(r),
                      renderer: r,
                      onTap: () => _multi ? setState(() => _chosen = CastGroup.toggle(_chosen, r)) : _pick(r),
                    ),
                ],
                if (cast.devices.length > 1)
                  SwitchListTile(
                    title: Text(tr.multiroom),
                    subtitle: _multi ? Text(tr.multiroomNote) : null,
                    value: _multi,
                    onChanged: busyAny
                        ? null
                        : (on) => setState(() {
                            _multi = on;
                            _chosen = on ? [...cast.group] : const [];
                          }),
                  ),
                if (_multi)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
                    child: FilledButton(
                      onPressed: _chosen.length < 2 || _connectingGroup ? null : _playOnGroup,
                      child: Text(tr.multiroomPlayOn(_chosen.length)),
                    ),
                  ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
                  child: cast.searching
                      ? Row(
                          children: [
                            const SkeletonBox.circle(size: 14),
                            const SizedBox(width: 12),
                            Text(tr.lookingForDevices, style: muted),
                          ],
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: Text(cast.devices.isEmpty ? tr.noDevicesFound : tr.castWorksWith, style: muted),
                            ),
                            TextButton(onPressed: cast.search, child: Text(tr.searchAgain)),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
