import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/custom_smart_playlists.dart';
import '../../services/language.dart';
import '../../services/player_controller.dart';
import '../theme.dart';
import '../widgets/menus.dart' show OptionPicker;
import '../widgets/page_scaffold.dart';
import '../widgets/app_icon.dart';

/// Settings › Library › Custom smart playlists: create rule-based playlists visually and play matches directly.
class SmartPlaylistBuilderPage extends StatefulWidget {
  const SmartPlaylistBuilderPage({super.key});

  @override
  State<SmartPlaylistBuilderPage> createState() => _SmartPlaylistBuilderPageState();
}

class _SmartPlaylistBuilderPageState extends State<SmartPlaylistBuilderPage> {
  final _store = CustomSmartPlaylists.instance;
  final _nameCtrl = TextEditingController();
  final _valueCtrl = TextEditingController();

  SmartRuleField _field = SmartRuleField.lossless;
  SmartRuleOp _op = SmartRuleOp.contains;
  bool _matchAll = true;
  final List<SmartRule> _draftRules = [];

  @override
  void initState() {
    super.initState();
    _store.load().ignore();
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _valueCtrl.dispose();
    super.dispose();
  }

  void _addRule() {
    final val = _field == SmartRuleField.lossless
        ? (_valueCtrl.text.trim().isEmpty ? 'true' : _valueCtrl.text.trim())
        : _valueCtrl.text.trim();
    if (val.isEmpty) return;
    setState(() {
      _draftRules.add(SmartRule(field: _field, op: _op, value: val));
      _valueCtrl.clear();
    });
  }

  Future<void> _savePlaylist() async {
    final name = _nameCtrl.text.trim();
    if (name.isEmpty || _draftRules.isEmpty) return;
    await _store.save(
      CustomSmartPlaylist(
        id: 'csp:${DateTime.now().millisecondsSinceEpoch}',
        name: name,
        rules: List<SmartRule>.from(_draftRules),
        matchAll: _matchAll,
      ),
    );
    setState(() {
      _nameCtrl.clear();
      _draftRules.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final c = PlayerScope.read(context);
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: AppColors.textSecondary);

    return PageScaffold(
      title: tr.customSmartPlaylistsTitle,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 32),
          sliver: SliverToBoxAdapter(
            child: ListenableBuilder(
              listenable: _store,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr.customSmartPlaylistsSubtitle, style: muted),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _nameCtrl,
                    decoration: InputDecoration(labelText: tr.playlistName, border: const OutlineInputBorder()),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      OptionPicker<SmartRuleField>(
                        value: _field,
                        onChanged: (v) => setState(() => _field = v),
                        options: [for (final f in SmartRuleField.values) (f, f.name)],
                      ),
                      OptionPicker<SmartRuleOp>(
                        value: _op,
                        onChanged: (v) => setState(() => _op = v),
                        options: [for (final o in SmartRuleOp.values) (o, o.name)],
                      ),
                      SizedBox(
                        width: 160,
                        child: TextField(
                          controller: _valueCtrl,
                          decoration: InputDecoration(
                            hintText: _field == SmartRuleField.lossless ? 'true' : tr.smartRuleValueHint,
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      ),
                      FilledButton.tonal(onPressed: _addRule, child: Text(tr.add)),
                    ],
                  ),
                  if (_draftRules.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (var i = 0; i < _draftRules.length; i++)
                          InputChip(
                            label: Text(
                              '${_draftRules[i].field.name} ${_draftRules[i].op.name} ${_draftRules[i].value}',
                            ),
                            onDeleted: () => setState(() => _draftRules.removeAt(i)),
                          ),
                      ],
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(tr.smartRuleMatchAll),
                      value: _matchAll,
                      onChanged: (v) => setState(() => _matchAll = v),
                    ),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: FilledButton(
                        onPressed: _nameCtrl.text.trim().isEmpty ? null : _savePlaylist,
                        child: Text(tr.save),
                      ),
                    ),
                  ],
                  const Padding(padding: EdgeInsets.symmetric(vertical: 20), child: Divider(height: 1)),
                  for (final pl in _store.all)
                    Builder(
                      builder: (context) {
                        final matched = pl.evaluate(c.library);
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: const AppIcon(Icons.auto_awesome_rounded),
                          title: Text(pl.name),
                          subtitle: Text('${matched.length} · ${pl.rules.length} rules', style: muted),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              IconButton(
                                icon: const AppIcon(Icons.play_arrow_rounded),
                                onPressed: matched.isEmpty
                                    ? null
                                    : () => unawaited(c.playList(matched, 0, from: pl.name)),
                              ),
                              IconButton(
                                icon: const AppIcon(Icons.delete_outline_rounded, size: 18),
                                onPressed: () => _store.remove(pl.id),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
