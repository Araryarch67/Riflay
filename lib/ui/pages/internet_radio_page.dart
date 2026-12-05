import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/internet_radio.dart';
import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../theme.dart';
import '../widgets/page_scaffold.dart';
import '../widgets/app_icon.dart';

/// Settings › Accounts & services › Music sources › Internet Radio (Lossless FLAC & global stations).
class InternetRadioPage extends StatefulWidget {
  const InternetRadioPage({super.key});

  @override
  State<InternetRadioPage> createState() => _InternetRadioPageState();
}

class _InternetRadioPageState extends State<InternetRadioPage> {
  final _radio = RadioBrowserClient.instance;
  final _searchCtrl = TextEditingController();

  bool _losslessOnly = true;
  bool _loading = false;
  String? _error;
  List<RadioStation> _stations = const [];

  @override
  void initState() {
    super.initState();
    _radio.load().ignore();
    _fetch();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetch() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final list = await _radio.search(query: _searchCtrl.text, losslessOnly: _losslessOnly);
      if (!mounted) return;
      setState(() {
        _stations = list;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = '$e';
      });
    }
  }

  void _play(RadioStation station) {
    final c = PlayerScope.read(context);
    unawaited(c.playList([station.toTrack()], 0, from: station.name));
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);

    return PageScaffold(
      title: tr.internetRadioTitle,
      onRefresh: _fetch,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          sliver: SliverToBoxAdapter(
            child: ListenableBuilder(
              listenable: _radio,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr.internetRadioSubtitle, style: text.bodyMedium?.copyWith(color: AppColors.textSecondary)),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          decoration: InputDecoration(
                            prefixIcon: const AppIcon(Icons.search_rounded),
                            hintText: tr.internetRadioSearchHint,
                            filled: true,
                            fillColor: cs.surfaceContainerHighest.withValues(alpha: 0.45),
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(28),
                              borderSide: BorderSide.none,
                            ),
                          ),
                          textInputAction: TextInputAction.search,
                          onSubmitted: (_) => _fetch(),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        label: const Text('FLAC'),
                        selected: _losslessOnly,
                        onSelected: (v) {
                          setState(() => _losslessOnly = v);
                          _fetch();
                        },
                      ),
                    ],
                  ),
                  if (_loading)
                    const Padding(padding: EdgeInsets.symmetric(vertical: 16), child: LinearProgressIndicator()),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!, style: text.bodySmall?.copyWith(color: cs.error)),
                  ],
                  if (_radio.favorites.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text(tr.internetRadioFavorites, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    for (final s in _radio.favorites)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: const AppIcon(Icons.radio_rounded),
                        title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(s.qualityLabel, style: muted),
                        trailing: IconButton(
                          icon: AppIcon(Icons.favorite_rounded, color: cs.primary, size: 20),
                          onPressed: () => _radio.toggleFavorite(s),
                        ),
                        onTap: () => _play(s),
                      ),
                  ],
                  if (_stations.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text(tr.internetRadioStations, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    for (final s in _stations)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: AppIcon(s.isLossless ? Icons.hd_outlined : Icons.radio_outlined),
                        title: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis),
                        subtitle: Text(
                          [if (s.country.isNotEmpty) s.country, s.qualityLabel].join(' · '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: muted,
                        ),
                        trailing: IconButton(
                          icon: AppIcon(
                            _radio.isFavorite(s.id) ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                            color: _radio.isFavorite(s.id) ? cs.primary : null,
                            size: 20,
                          ),
                          onPressed: () => _radio.toggleFavorite(s),
                        ),
                        onTap: () => _play(s),
                      ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
