import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../platform/features.dart';
import '../../services/connect/connect_controller.dart';
import '../../services/connect/connect_host.dart';
import '../../services/connect/connect_channel.dart';
import '../../services/cast.dart';
import '../../services/connect/connect_receiver.dart';
import '../../services/connect/connect_rtc_webrtc.dart';
import '../../services/connect/connect_share.dart';
import '../../services/language.dart';
import '../../services/web_invites.dart';
import '../widgets/invite_paste.dart';
import '../player_scope.dart';
import '../shell_scope.dart';
import '../theme.dart';
import '../widgets/menus.dart' show OptionPicker;
import '../widgets/page_scaffold.dart';
import 'connect_share_page.dart';
import 'listen_qr.dart';
import 'sound_settings.dart' show SettingTile, SettingsCard, SettingsIcon;
import '../widgets/app_icon.dart';

/// Riflay Connect: on a computer, allow other devices to control it and pair them; on any device, control a
/// paired computer. [host] and [controller] are only for tests.
class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key, this.host, this.controller, this.canHost, this.share, this.initialCode});

  /// A pairing code from an invite link, filled in to pair this device as the remote.
  final String? initialCode;

  final ConnectHost? host;
  final ConnectController? controller;
  final ConnectShare? share;

  /// Whether this device can be the one controlled; [Features.connectHost] when null.
  final bool? canHost;

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  ConnectHost? _host;
  late final ConnectController _controller = widget.controller ?? ConnectController.instance;
  ConnectShare? _share;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_host == null && (widget.canHost ?? Features.connectHost)) {
      _host = widget.host ?? ConnectHost.of(PlayerScope.read(context));
      unawaited(_host!.load());
    }
    _share ??= widget.share ?? ConnectShare.of(PlayerScope.read(context));
    _controller.share ??= _share;
    _controller.rtc ??= connectRtcOf(PlayerScope.read(context));
    unawaited(_controller.load());
  }

  @override
  Widget build(BuildContext context) {
    final compact = context.dependOnInheritedWidgetOfExactType<ShellScope>()?.compact ?? false;
    final pad = compact ? 16.0 : 24.0;
    final text = Theme.of(context).textTheme;
    return PageScaffold(
      title: tr.connectTitle,
      slivers: [
        SliverToBoxAdapter(
          child: Align(
            alignment: Alignment.topLeft,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: EdgeInsets.fromLTRB(pad, 0, pad, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(tr.connectTitle, style: text.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 8),
                    Text(tr.connectIntro, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                    const SizedBox(height: 16),
                    SettingsCard(
                      children: [
                        ListTile(
                          leading: const SettingsIcon(Icons.library_music_rounded),
                          title: Text(tr.connectShareTitle),
                          subtitle: Text(tr.connectShareSummary),
                          trailing: const AppIcon(Icons.chevron_right_rounded),
                          onTap: () {
                            final shell = ShellScope.of(context);
                            unawaited(
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(builder: (_) => shell.wrap(ConnectSharePage(share: _share))),
                              ),
                            );
                          },
                        ),
                      ],
                    ),
                    if (_host != null) ...[const SizedBox(height: 24), _HostSection(host: _host!)],
                    const SizedBox(height: 32),
                    _ControllerSection(controller: _controller, initialCode: widget.initialCode),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

TextStyle? _muted(BuildContext context) =>
    Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary);

TextStyle? _heading(BuildContext context) =>
    Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800);

class _HostSection extends StatelessWidget {
  const _HostSection({required this.host});

  final ConnectHost host;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: host,
    builder: (context, _) {
      final pending = host.pending;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr.connectThisComputer, style: _heading(context)),
          const SizedBox(height: 12),
          SettingsCard(
            children: [
              SwitchListTile(
                title: Text(tr.connectAllow),
                subtitle: Text(host.unreachable ? tr.connectUnreachable : tr.connectAllowSubtitle),
                value: host.enabled,
                onChanged: host.loaded ? (on) => unawaited(host.setEnabled(on)) : null,
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (pending != null)
            _PairRequest(host: host, request: pending)
          else if (host.pairingCode != null)
            _PairingCode(host: host)
          else
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.inverse,
                foregroundColor: AppColors.onInverse,
                minimumSize: const Size(160, 48),
              ),
              onPressed: host.loaded ? () => unawaited(host.beginPairing()) : null,
              child: Text(tr.connectPairDevice),
            ),
          const SizedBox(height: 24),
          Text(tr.connectPairedDevices, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (host.controllers.isEmpty)
            Text(tr.connectNoControllers, style: _muted(context))
          else
            SettingsCard(
              children: [
                for (final c in host.controllers)
                  ListTile(
                    leading: const AppIcon(Icons.devices_other_rounded),
                    title: Text(c.name),
                    subtitle: host.isActive(c.id) ? Text(tr.connectActiveNow) : null,
                    trailing: TextButton(onPressed: () => unawaited(host.revoke(c.id)), child: Text(tr.connectRevoke)),
                  ),
              ],
            ),
        ],
      );
    },
  );
}

/// Someone entered the code: nothing is allowed until the owner says so.
class _PairRequest extends StatelessWidget {
  const _PairRequest({required this.host, required this.request});

  final ConnectHost host;
  final ConnectPairRequest request;

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    child: Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: AppColors.elevated, borderRadius: BorderRadius.circular(20)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr.connectRequest(request.name), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.inverse,
                  foregroundColor: AppColors.onInverse,
                  minimumSize: const Size(120, 48),
                ),
                onPressed: () => unawaited(host.approve()),
                child: Text(tr.allow),
              ),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size(120, 48)),
                onPressed: host.deny,
                child: Text(tr.connectDeny),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

class _PairingCode extends StatelessWidget {
  const _PairingCode({required this.host});

  final ConnectHost host;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(tr.connectPairingCode, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: SelectableText(
            host.pairingCode!,
            maxLines: 1,
            style: text.displaySmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: 2),
          ),
        ),
        const SizedBox(height: 16),
        QrImageView(
          data: host.pairingLink.toString(),
          size: 200,
          backgroundColor: Colors.white,
          padding: const EdgeInsets.all(12),
          semanticsLabel: tr.connectPairingQrSemantics,
        ),
        const SizedBox(height: 12),
        Text(tr.connectPairingHowTo, style: _muted(context)),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            // To send to your own phone (a chat with yourself), where the link opens Riflay with the code.
            FilledButton.tonalIcon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: webInviteLink(InviteKind.connect, host.pairingCode!)));
                ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(tr.connectLinkCopied)));
              },
              icon: const AppIcon(Icons.link_rounded),
              label: Text(tr.copyInviteLink),
            ),
            OutlinedButton(onPressed: host.cancelPairing, child: Text(tr.connectCancelPairing)),
          ],
        ),
      ],
    );
  }
}

class _ControllerSection extends StatefulWidget {
  const _ControllerSection({required this.controller, this.initialCode});

  final ConnectController controller;
  final String? initialCode;

  @override
  State<_ControllerSection> createState() => _ControllerSectionState();
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(TextEditingValue old, TextEditingValue next) =>
      next.copyWith(text: next.text.toUpperCase());
}

class _ControllerSectionState extends State<_ControllerSection> {
  late final _code = TextEditingController(text: widget.initialCode);
  bool _busy = false;
  String? _error;

  ConnectController get _c => widget.controller;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _pair(String input) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await _c.pair(input);
      _code.clear();
    } on ConnectPairException catch (e) {
      if (mounted) {
        setState(
          () => _error = switch (e.problem) {
            ConnectPairProblem.badCode => tr.connectBadCode,
            ConnectPairProblem.unreachable => tr.connectPairUnreachable,
            ConnectPairProblem.notFound => tr.connectPairNotFound,
            ConnectPairProblem.denied => tr.connectPairDenied,
          },
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _scan() async {
    final code = await Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => ListenQrScanner(parse: connectCodeFrom, invalidMessage: () => tr.notAConnectQr),
      ),
    );
    if (!mounted || code == null) return;
    _code.text = code;
    await _pair(code);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _c,
    builder: (context, _) {
      final text = Theme.of(context).textTheme;
      final canCode = connectCodeFrom(_code.text) != null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(tr.connectControlTitle, style: _heading(context)),
          const SizedBox(height: 8),
          Text(tr.connectControlIntro, style: _muted(context)),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _code,
                  maxLength: 11,
                  textCapitalization: TextCapitalization.characters,
                  inputFormatters: [
                    const InvitePasteFormatter(InviteKind.connect),
                    FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9-]')),
                    _UpperCase(),
                  ],
                  style: const TextStyle(letterSpacing: 3, fontWeight: FontWeight.w700),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => canCode && !_busy ? _pair(_code.text) : null,
                  decoration: InputDecoration(labelText: tr.connectPairingCode, counterText: ''),
                ),
              ),
              const SizedBox(width: 12),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.inverse,
                  foregroundColor: AppColors.onInverse,
                  minimumSize: const Size(80, 48),
                ),
                onPressed: canCode && !_busy ? () => _pair(_code.text) : null,
                child: Text(tr.connectPair),
              ),
            ],
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _busy ? null : _scan,
            icon: const AppIcon(Icons.qr_code_scanner_rounded),
            label: Text(tr.scanQr),
          ),
          if (_busy || _error != null) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(_busy ? tr.connectWaitingConfirm : _error!, style: _muted(context)),
            ),
          ],
          if (_c.hosts.isNotEmpty) ...[
            const SizedBox(height: 24),
            Text(tr.connectYourComputers, style: text.titleMedium),
            const SizedBox(height: 8),
            SettingsCard(
              children: [
                for (final h in _c.hosts)
                  ListTile(
                    selected: _c.active?.id == h.id,
                    leading: const AppIcon(Icons.computer_rounded),
                    title: Text(h.name),
                    subtitle: _c.active?.id == h.id ? Text(_statusText()) : null,
                    onTap: _c.active?.id == h.id ? null : () => unawaited(_c.connect(h)),
                    trailing: TextButton(onPressed: () => unawaited(_c.forget(h)), child: Text(tr.connectForget)),
                  ),
              ],
            ),
          ],
          if (_c.active != null) ...[const SizedBox(height: 24), _RemotePanel(controller: _c)],
        ],
      );
    },
  );

  String _statusText() => switch (_c.state) {
    ConnectLinkState.connected => tr.connectConnected,
    ConnectLinkState.connecting => tr.connectConnecting,
    ConnectLinkState.disconnected => tr.connectDisconnected,
  };
}

/// Connected computer panel: automatically plays this device's music on the paired computer so the user
/// simply plays music in Riflay as usual, with an option to hear audio on PC only or on both PC and this device.
class _RemotePanel extends StatefulWidget {
  const _RemotePanel({required this.controller});

  final ConnectController controller;

  @override
  State<_RemotePanel> createState() => _RemotePanelState();
}

class _RemotePanelState extends State<_RemotePanel> {
  String? _autoCastHostId;

  ConnectController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_ensureDefaultSpeaker);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ensureDefaultSpeaker();
  }

  @override
  void dispose() {
    _c.removeListener(_ensureDefaultSpeaker);
    super.dispose();
  }

  /// By default, once connected to a computer, automatically route this device's playback to that computer.
  void _ensureDefaultSpeaker() {
    if (!mounted) return;
    final hostId = _c.active?.id;
    if (_c.state != ConnectLinkState.connected || hostId == null) {
      if (_c.active == null) _autoCastHostId = null;
      return;
    }
    if (_autoCastHostId == hostId) return;
    _autoCastHostId = hostId;
    final local = PlayerScope.read(context);
    if (local.cast.target is! ReceiverTarget) {
      unawaited(local.castTo(ReceiverTarget(ConnectReceiver(_c))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final connected = _c.state == ConnectLinkState.connected;
    final hostName = _c.active?.name ?? 'PC';
    final s = _c.remote;
    final local = PlayerScope.read(context);

    return Opacity(
      opacity: connected ? 1 : 0.7,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Clear Material 3 connected guidance banner
          Card.filled(
            margin: EdgeInsets.zero,
            color: connected ? cs.primaryContainer : cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: connected
                        ? cs.onPrimaryContainer.withValues(alpha: 0.14)
                        : cs.surfaceContainerHigh,
                    foregroundColor: connected ? cs.onPrimaryContainer : cs.onSurfaceVariant,
                    child: AppIcon(connected ? Icons.computer_rounded : Icons.cloud_off_rounded, size: 20),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          connected
                              ? '${tr.connectConnected} • $hostName'
                              : switch (_c.state) {
                                  ConnectLinkState.connecting => tr.connectConnecting,
                                  _ => tr.connectDisconnected,
                                },
                          style: text.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: connected ? cs.onPrimaryContainer : cs.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          connected
                              ? 'Just play music in Riflay as usual — your music will play on $hostName automatically.'
                              : 'Waiting for $hostName to come back online…',
                          style: text.bodySmall?.copyWith(
                            color: connected ? cs.onPrimaryContainer.withValues(alpha: 0.85) : cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Audio Output Mode: PC only vs PC + This device
          ListenableBuilder(
            listenable: Listenable.merge([local, local.cast]),
            builder: (context, _) {
              final both = local.castKeepLocalAudio;
              return Card.filled(
                margin: EdgeInsets.zero,
                color: cs.surfaceContainerLow,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tr.audioOutput, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                      const SizedBox(height: 4),
                      Text(
                        both ? tr.connectPlayingOnBoth(hostName) : tr.connectHostOnlyPlays(hostName),
                        style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: SegmentedButton<bool>(
                          showSelectedIcon: false,
                          segments: [
                            ButtonSegment(
                              value: false,
                              icon: const AppIcon(Icons.computer_rounded, size: 18),
                              label: Text(tr.connectHostOnly(hostName)),
                            ),
                            ButtonSegment(
                              value: true,
                              icon: AppIcon(Icons.devices_rounded, size: 18),
                              label: Text(tr.connectPcAndThisDevice),
                            ),
                          ],
                          selected: {both},
                          onSelectionChanged: connected ? (v) => unawaited(local.setCastKeepLocalAudio(v.first)) : null,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
          if (s != null &&
              (s.canSetVolume || s.outputDevices.isNotEmpty || s.eqEnabled != null || s.hasBitPerfect)) ...[
            const SizedBox(height: 12),
            SettingsCard(
              children: [
                if (s.canSetVolume)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                    child: Row(
                      children: [
                        const AppIcon(Icons.volume_up_rounded, size: 20),
                        const SizedBox(width: 12),
                        Text('$hostName volume', style: text.bodyMedium),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Slider(
                            value: s.volume.clamp(0, 1),
                            semanticFormatterCallback: (v) => '${(v * 100).round()}%',
                            onChanged: connected ? _c.setVolume : null,
                          ),
                        ),
                      ],
                    ),
                  ),
                if (s.outputDevices.isNotEmpty)
                  SettingTile(
                    icon: Icons.speaker_rounded,
                    title: Text(tr.outputDevice),
                    control: OptionPicker<String>(
                      maxWidth: 180,
                      value: s.outputDevices.any((d) => d.id == s.outputDevice)
                          ? s.outputDevice!
                          : s.outputDevices.first.id,
                      onChanged: connected ? _c.setOutputDevice : (_) {},
                      options: [for (final d in s.outputDevices) (d.id, d.label)],
                    ),
                  ),
                if (s.eqEnabled != null)
                  SettingTile(
                    icon: Icons.equalizer_rounded,
                    title: Text(tr.equalizer),
                    subtitle: s.eqPreset == null ? null : Text(s.eqPreset!, style: _muted(context)),
                    control: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (s.eqPresets.isNotEmpty)
                          OptionPicker<String>(
                            maxWidth: 120,
                            value: s.eqPresets.contains(s.eqPreset) ? s.eqPreset! : s.eqPresets.first,
                            onChanged: connected ? (p) => _c.setEq(preset: p) : (_) {},
                            options: [for (final p in s.eqPresets) (p, p)],
                          ),
                        const SizedBox(width: 4),
                        Switch(
                          value: s.eqEnabled!,
                          onChanged: connected ? (v) => _c.setEq(enabled: v) : null,
                        ),
                      ],
                    ),
                  ),
                if (s.hasBitPerfect && s.bitPerfect != null)
                  SwitchListTile(
                    secondary: const AppIcon(Icons.verified_outlined),
                    title: Text(tr.bitPerfectMode),
                    value: s.bitPerfect!,
                    onChanged: connected ? _c.setBitPerfect : null,
                  ),
              ],
            ),
          ],
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () {
              unawaited(local.castTo(null));
              _c.disconnect();
            },
            icon: const AppIcon(Icons.link_off_rounded, size: 18),
            label: Text(tr.connectStopControlling),
          ),
        ],
      ),
    );
  }
}
