import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../platform/features.dart';
import '../services/language.dart';
import '../services/shortcuts_service.dart';
import 'theme.dart';
import 'widgets/app_dialog.dart';
import 'widgets/app_icon.dart';
import 'widgets/smooth_scroll.dart';

export '../services/shortcuts_service.dart' show AppAction, KeyCombo, ShortcutsService;

/// One shortcut: the keys that trigger it and how it's shown to people.
class AppShortcut {
  const AppShortcut(this.action, this.label, this.activators, this.keys, {this.wideLayoutOnly = false});

  final AppAction action;
  final String label;
  final List<ShortcutActivator> activators;

  /// How the keys are written in the shortcuts list and in tooltips.
  final String keys;

  /// Only bound in the wide (desktop) layout.
  final bool wideLayoutOnly;

  /// Whether this build has what the shortcut does (pasting a link downloads it, which the web build can't).
  bool get available => action != AppAction.pasteLink || Features.downloads;
}

/// Human-readable label for an [AppAction] in the active language.
String actionLabel(AppAction action) => switch (action) {
  AppAction.playPause => tr.scPlayPause,
  AppAction.next => tr.scNext,
  AppAction.previous => tr.scPrevious,
  AppAction.seekBackward => tr.scSeekBackward,
  AppAction.seekForward => tr.scSeekForward,
  AppAction.volumeUp => tr.scVolumeUp,
  AppAction.volumeDown => tr.scVolumeDown,
  AppAction.search => tr.navSearch,
  AppAction.back => tr.scBack,
  AppAction.forward => tr.scForward,
  AppAction.pasteLink => tr.scPasteLink,
  AppAction.fullScreen => tr.scFullScreen,
  AppAction.showWindow => tr.scShowWindow,
  AppAction.help => tr.scHelp,
};

/// Secondary built-in activators kept alongside default bindings (e.g. hardware media keys, macOS Cmd+V, `?` for help).
List<ShortcutActivator> _extraDefaultActivators(AppAction action) => switch (action) {
  AppAction.playPause => const [SingleActivator(LogicalKeyboardKey.mediaPlayPause)],
  AppAction.next => const [SingleActivator(LogicalKeyboardKey.mediaTrackNext)],
  AppAction.previous => const [SingleActivator(LogicalKeyboardKey.mediaTrackPrevious)],
  AppAction.pasteLink => const [SingleActivator(LogicalKeyboardKey.keyV, meta: true)],
  AppAction.help => const [CharacterActivator('?')],
  _ => const [],
};

bool get _isMacOS => defaultTargetPlatform == TargetPlatform.macOS;

String _formatDefaultKeys(AppAction action, KeyCombo combo) {
  if (action == AppAction.help && !ShortcutsService.instance.isInAppCustomized(action)) {
    return tr.scSlashOr;
  }
  return combo.format(macOS: _isMacOS, spaceLabel: tr.keySpace);
}

/// Every in-app keyboard shortcut of the app, reflecting any user customizations in [ShortcutsService].
/// The shell binds these and the "Keyboard shortcuts" dialog lists them, so the two can't drift apart.
List<AppShortcut> get appShortcuts {
  final service = ShortcutsService.instance;
  return [
    for (final action in AppAction.values)
      if (action.supportsInApp) _shortcutFor(action, service),
  ];
}

AppShortcut _shortcutFor(AppAction action, ShortcutsService service) {
  final combo = service.inAppCombo(action);
  final customized = service.isInAppCustomized(action);
  final activators = <ShortcutActivator>[
    if (combo != null) combo.toActivator(),
    if (!customized) ..._extraDefaultActivators(action),
  ];
  final keys = combo == null
      ? ''
      : (customized ? combo.format(macOS: _isMacOS, spaceLabel: tr.keySpace) : _formatDefaultKeys(action, combo));
  return AppShortcut(action, actionLabel(action), activators, keys, wideLayoutOnly: action == AppAction.fullScreen);
}

/// Whether the device has a keyboard to speak of (shortcuts are listed and named in tooltips).
bool get hasKeyboardShortcuts =>
    defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS;

/// The keys as written on this computer: ⌘ for Ctrl on a Mac, where the shortcut takes Cmd.
String _keysFor(AppShortcut s) {
  if (s.keys.isEmpty) return '';
  final cmd = _isMacOS && s.activators.any((a) => a is SingleActivator && a.meta);
  return cmd ? s.keys.replaceFirst('Ctrl+', '⌘') : s.keys;
}

/// A tooltip that names the shortcut: `Next (Ctrl+→)`. Just [label] on a phone or when unbound.
String tipWith(String label, AppAction action) {
  if (!hasKeyboardShortcuts) return label;
  final s = appShortcuts.firstWhere((s) => s.action == action);
  final keys = _keysFor(s);
  return keys.isEmpty ? label : '$label ($keys)';
}

/// The shell's key map: every shortcut's keys to its callback in [actions]
/// (the wide-layout-only ones are left out when [compact]).
Map<ShortcutActivator, VoidCallback> bindShortcuts(Map<AppAction, VoidCallback> actions, {required bool compact}) => {
  for (final s in appShortcuts)
    if (actions[s.action] case final run? when s.available && !(compact && s.wideLayoutOnly))
      for (final a in s.activators) a: run,
};

Future<void> showShortcutsDialog(BuildContext context) =>
    showDialog<void>(context: context, builder: (context) => const _ShortcutsDialog());

class _ShortcutsDialog extends StatefulWidget {
  const _ShortcutsDialog();

  @override
  State<_ShortcutsDialog> createState() => _ShortcutsDialogState();
}

class _ShortcutsDialogState extends State<_ShortcutsDialog> {
  final _service = ShortcutsService.instance;
  final _recorderFocus = FocusNode(debugLabel: 'shortcut_recorder');

  AppAction? _recordingAction;
  bool _recordingGlobal = false;
  String? _hintError;

  @override
  void initState() {
    super.initState();
    _service.addListener(_onChanged);
  }

  @override
  void dispose() {
    _stopRecording();
    _service.removeListener(_onChanged);
    _recorderFocus.dispose();
    super.dispose();
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  void _startRecording(AppAction action, {required bool global}) {
    setState(() {
      _recordingAction = action;
      _recordingGlobal = global;
      _hintError = null;
    });
    _service.setRecording(true);
    _recorderFocus.requestFocus();
  }

  void _stopRecording() {
    _service.setRecording(false);
    if (_recordingAction != null && mounted) {
      setState(() {
        _recordingAction = null;
        _recordingGlobal = false;
      });
    } else {
      _recordingAction = null;
      _recordingGlobal = false;
    }
  }

  KeyEventResult _onRecorderKey(FocusNode node, KeyEvent event) {
    if (_recordingAction == null) return KeyEventResult.ignored;
    if (event is! KeyDownEvent) return KeyEventResult.handled;

    final key = event.logicalKey;
    if (key == LogicalKeyboardKey.escape) {
      _stopRecording();
      return KeyEventResult.handled;
    }
    if (KeyCombo.isModifierKey(key)) return KeyEventResult.handled;

    final hw = HardwareKeyboard.instance;
    final combo = KeyCombo(
      key,
      control: hw.isControlPressed,
      alt: hw.isAltPressed,
      shift: hw.isShiftPressed,
      meta: hw.isMetaPressed,
    );

    final action = _recordingAction!;
    final isGlobal = _recordingGlobal;

    if (isGlobal && !combo.validForGlobal) {
      setState(() => _hintError = tr.scGlobalNeedModifier);
      return KeyEventResult.handled;
    }

    _stopRecording();
    if (isGlobal) {
      _service.setGlobalCombo(action, combo);
    } else {
      _service.setInAppCombo(action, combo);
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final globalActions = [
      for (final a in AppAction.values)
        if (a.supportsGlobal) a,
    ];
    final inAppList = [
      for (final s in appShortcuts)
        if (s.available) s,
    ];

    return Focus(
      focusNode: _recorderFocus,
      onKeyEvent: _onRecorderKey,
      child: AppDialog(
        title: Text(tr.keyboardShortcuts),
        width: DialogWidth.wide,
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 520),
          child: SmoothWheel(
            builder: (_, wheel) => SingleChildScrollView(
              controller: wheel,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(tr.scEditHint, style: text.bodySmall?.copyWith(color: AppColors.textSecondary)),
                  if (_hintError != null) ...[
                    const SizedBox(height: 8),
                    Text(_hintError!, style: text.bodySmall?.copyWith(color: cs.error)),
                  ],
                  if (Features.globalHotkeys) ...[
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(tr.scGlobalSection, style: text.titleSmall),
                              const SizedBox(height: 2),
                              Text(
                                _service.globalSupported ? tr.scGlobalSummary : tr.scGlobalUnsupported,
                                style: text.bodySmall?.copyWith(color: AppColors.textSecondary),
                              ),
                            ],
                          ),
                        ),
                        if (_service.globalSupported)
                          Switch(value: _service.globalEnabled, onChanged: (v) => _service.setGlobalEnabled(v)),
                      ],
                    ),
                    if (_service.globalSupported) ...[
                      const SizedBox(height: 8),
                      Opacity(
                        opacity: _service.globalEnabled ? 1.0 : 0.5,
                        child: Column(
                          children: [
                            for (final action in globalActions)
                              _ShortcutRow(
                                label: actionLabel(action),
                                keys:
                                    _service.globalCombo(action)?.format(macOS: _isMacOS, spaceLabel: tr.keySpace) ??
                                    '',
                                recording: _recordingAction == action && _recordingGlobal,
                                conflict: _service.globalConflicts.contains(action),
                                canClear: _service.globalCombo(action) != null,
                                canReset: false,
                                onTap: () => _startRecording(action, global: true),
                                onClear: () => _service.setGlobalCombo(action, null),
                              ),
                          ],
                        ),
                      ),
                    ],
                    const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Divider(height: 1)),
                  ] else
                    const SizedBox(height: 12),
                  Text(tr.scInAppSection, style: text.titleSmall),
                  const SizedBox(height: 8),
                  for (final s in inAppList)
                    _ShortcutRow(
                      label: s.label,
                      keys: _keysFor(s),
                      recording: _recordingAction == s.action && !_recordingGlobal,
                      conflict: false,
                      canClear: _service.inAppCombo(s.action) != null,
                      canReset: _service.isInAppCustomized(s.action),
                      onTap: () => _startRecording(s.action, global: false),
                      onClear: () => _service.setInAppCombo(s.action, null),
                      onReset: () => _service.resetInAppCombo(s.action),
                    ),
                ],
              ),
            ),
          ),
        ),
        actions: [
          if (_service.hasCustomizations) TextButton(onPressed: _service.resetAll, child: Text(tr.scResetDefaults)),
          TextButton(onPressed: () => Navigator.of(context).pop(), child: Text(tr.close)),
        ],
      ),
    );
  }
}

class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({
    required this.label,
    required this.keys,
    required this.recording,
    required this.conflict,
    required this.canClear,
    required this.canReset,
    required this.onTap,
    this.onClear,
    this.onReset,
  });

  final String label;
  final String keys;
  final bool recording;
  final bool conflict;
  final bool canClear;
  final bool canReset;
  final VoidCallback onTap;
  final VoidCallback? onClear;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final pillColor = recording
        ? cs.primaryContainer
        : conflict
        ? cs.errorContainer
        : cs.surfaceContainerHighest.withValues(alpha: 0.6);
    final pillTextColor = recording
        ? cs.onPrimaryContainer
        : conflict
        ? cs.onErrorContainer
        : keys.isEmpty
        ? AppColors.textSecondary
        : cs.onSurface;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: text.bodyMedium),
                if (conflict) Text(tr.scGlobalConflict, style: text.bodySmall?.copyWith(color: cs.error)),
              ],
            ),
          ),
          if (canReset && onReset != null)
            IconButton(
              icon: const AppIcon(Icons.undo_rounded, size: 16),
              tooltip: tr.scResetDefaults,
              visualDensity: VisualDensity.compact,
              onPressed: onReset,
            ),
          if (canClear && onClear != null)
            IconButton(
              icon: const AppIcon(Icons.close_rounded, size: 16),
              tooltip: tr.scClearShortcut,
              visualDensity: VisualDensity.compact,
              onPressed: onClear,
            ),
          const SizedBox(width: 4),
          InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(8),
            child: Container(
              constraints: const BoxConstraints(minWidth: 88),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: pillColor,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: recording
                      ? cs.primary
                      : conflict
                      ? cs.error
                      : cs.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              alignment: Alignment.center,
              child: Text(
                recording ? tr.scPressKeys : (keys.isEmpty ? tr.scClickToBind : keys),
                style: text.labelMedium?.copyWith(color: pillTextColor),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
