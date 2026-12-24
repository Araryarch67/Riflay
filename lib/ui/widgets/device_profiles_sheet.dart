import 'package:flutter/material.dart';

import '../../services/device_audio_profiles.dart';
import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../theme.dart';
import 'frosted.dart';
import 'app_icon.dart';
import 'smooth_scroll.dart';

/// Bottom sheet to manage Per-Device Audio Profiles (auto-switching EQ / Crossfeed / Bit-perfect per output device).
Future<void> showDeviceProfilesSheet(BuildContext context, {String? currentDeviceName}) {
  final c = PlayerScope.read(context);
  return showAppSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: AppColors.elevated,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => PlayerScope(
      controller: c,
      child: SafeArea(child: _DeviceProfilesSheet(currentDeviceName: currentDeviceName)),
    ),
  );
}

class _DeviceProfilesSheet extends StatefulWidget {
  const _DeviceProfilesSheet({this.currentDeviceName});

  final String? currentDeviceName;

  @override
  State<_DeviceProfilesSheet> createState() => _DeviceProfilesSheetState();
}

class _DeviceProfilesSheetState extends State<_DeviceProfilesSheet> {
  final _profiles = DeviceAudioProfiles.instance;

  @override
  void initState() {
    super.initState();
    _profiles.load();
  }

  @override
  Widget build(BuildContext context) {
    final audio = PlayerScope.read(context).audio;
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);

    return ListenableBuilder(
      listenable: Listenable.merge([_profiles, audio]),
      builder: (context, _) {
        final deviceId = audio.device;
        final deviceName = widget.currentDeviceName ?? (deviceId == 'auto' ? tr.systemDefault : deviceId);
        final saved = _profiles.all;

        return Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(tr.deviceProfilesTitle, style: text.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 2),
                        Text(tr.deviceProfilesSubtitle, style: muted),
                      ],
                    ),
                  ),
                  Switch(value: _profiles.autoSwitch, onChanged: _profiles.setAutoSwitch),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton.tonalIcon(
                onPressed: () async {
                  await _profiles.captureFrom(audio, deviceId: deviceId, deviceName: deviceName);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(SnackBar(content: Text(tr.deviceProfileSaved(deviceName))));
                  }
                },
                icon: const AppIcon(Icons.save_rounded, size: 18),
                label: Text(tr.deviceProfileSaveCurrent(deviceName)),
              ),
              const SizedBox(height: 16),
              if (saved.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  child: Text(tr.deviceProfilesEmpty, style: muted, textAlign: TextAlign.center),
                )
              else
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 300),
                  child: SmoothWheel(
                    builder: (_, wheel) => ListView.separated(
                      controller: wheel,
                      shrinkWrap: true,
                      itemCount: saved.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, i) {
                        final p = saved[i];
                        final isCurrent = p.deviceId == deviceId;
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: AppIcon(
                            isCurrent ? Icons.headphones_rounded : Icons.speaker_rounded,
                            color: isCurrent ? cs.primary : null,
                          ),
                          title: Text(p.deviceName, maxLines: 1, overflow: TextOverflow.ellipsis),
                          subtitle: Text(p.summary(), maxLines: 1, overflow: TextOverflow.ellipsis),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              TextButton(onPressed: () => audio.applyDeviceProfile(p), child: Text(tr.apply)),
                              IconButton(
                                icon: const AppIcon(Icons.delete_outline_rounded, size: 18),
                                tooltip: tr.delete,
                                onPressed: () => _profiles.removeProfile(p.deviceId),
                              ),
                            ],
                          ),
                        );
                      },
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
