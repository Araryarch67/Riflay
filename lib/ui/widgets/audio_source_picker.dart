import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/download_matches.dart';
import '../../services/language.dart';
import '../../services/manual_audio.dart';
import '../../services/player_controller.dart';
import 'frosted.dart';
import 'app_icon.dart';
import 'smooth_scroll.dart';

Future<void> showAudioSourcePicker(BuildContext context, Track track) {
  final controller = PlayerScope.read(context);
  return showAppSheet<void>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _AudioSourcePicker(controller: controller, track: track),
  );
}

class _AudioSourcePicker extends StatefulWidget {
  const _AudioSourcePicker({required this.controller, required this.track});
  final PlayerController controller;
  final Track track;

  @override
  State<_AudioSourcePicker> createState() => _AudioSourcePickerState();
}

class _AudioSourcePickerState extends State<_AudioSourcePicker> {
  String _query = '';
  bool _saving = false;
  late List<Track> _local;

  @override
  void initState() {
    super.initState();
    _local = DownloadMatches.rank(widget.track, widget.controller.library.where((t) => t.path != null).toList());
  }

  Future<void> _select(ManualAudioChoice? choice) async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await widget.controller.setAudioChoice(widget.track, choice);
      if (mounted) Navigator.of(context).pop();
    } catch (_) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(tr.audioSourceFailed)));
    }
  }

  @override
  Widget build(BuildContext context) {
    final selected = widget.controller.audioChoice(widget.track);
    final query = _query.toLowerCase().trim();
    final local = _local.where((t) => query.isEmpty || '${t.title} ${t.artist}'.toLowerCase().contains(query)).toList();
    final choices = local;
    final text = Theme.of(context).textTheme;
    Widget mode(String label, IconData icon, bool checked, VoidCallback action) => ListTile(
      leading: AppIcon(icon),
      title: Text(label),
      trailing: checked ? const AppIcon(Icons.check_rounded) : null,
      enabled: !_saving,
      onTap: action,
    );
    return SafeArea(
      child: SizedBox(
        height: math.min(680, MediaQuery.sizeOf(context).height * .85),
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: Column(
            children: [
              ListTile(
                title: Text(tr.audioSource, style: text.titleLarge),
                subtitle: Text(tr.audioSourceHint),
              ),
              if (_saving) const LinearProgressIndicator(),
              mode(tr.audioSourceAutomatic, Icons.auto_awesome_outlined, selected == null, () => _select(null)),
              mode(
                'YouTube Music',
                Icons.play_circle_outline_rounded,
                selected != null && selected.track == null,
                () => _select(const ManualAudioChoice.youtube()),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: TextField(
                  enabled: !_saving,
                  decoration: InputDecoration(
                    prefixIcon: const AppIcon(Icons.search_rounded),
                    hintText: tr.audioSourceSearch,
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              Expanded(
                child: choices.isEmpty
                    ? Center(child: Text(tr.audioSourceEmpty))
                    : SmoothWheel(
                        builder: (_, wheel) => ListView.builder(
                          controller: wheel,
                          itemCount: choices.length,
                          itemBuilder: (context, index) {
                            final track = choices[index];
                            return ListTile(
                              leading: const AppIcon(Icons.library_music_outlined),
                              title: Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                              subtitle: Text(
                                [track.artist, tr.yourLibrary, ?track.qualityLabel].join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: selected?.track?.id == track.id ? const AppIcon(Icons.check_rounded) : null,
                              enabled: !_saving,
                              onTap: () => _select(ManualAudioChoice.track(track)),
                            );
                          },
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
