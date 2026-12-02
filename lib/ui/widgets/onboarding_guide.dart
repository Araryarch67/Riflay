import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../platform/host.dart';
import '../../services/appearance.dart';
import '../../services/layout_prefs.dart';
import '../pages/settings_page.dart';
import '../shell_scope.dart';
import 'app_logo.dart';

/// Interactive first-launch welcome & basic customization guide.
///
/// Asks whether the user is new to Riflay or returning, lets new users configure
/// basic appearance live, and teaches key gestures (long-press / hold, swipe, shortcuts).
abstract final class OnboardingGuide {
  static const _prefKey = 'onboarding.completed.v1';
  static bool _offered = false;

  /// Shows the onboarding dialog once for users who have not completed it yet.
  static Future<void> offerOnce(BuildContext context) async {
    if (_offered) return;
    _offered = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(_prefKey) == true) return;
    } catch (_) {
      return;
    }
    if (!context.mounted) return;
    await show(context);
  }

  /// Opens the onboarding tutorial on demand (e.g. from Settings › About).
  static Future<void> show(BuildContext context) async {
    final shell = context.findAncestorWidgetOfExactType<ShellScope>();
    await showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Welcome to Riflay',
      barrierColor: Colors.black.withValues(alpha: 0.65),
      transitionDuration: const Duration(milliseconds: 220),
      pageBuilder: (dialogContext, _, _) => _OnboardingDialog(shell: shell),
      transitionBuilder: (context, anim, _, child) {
        final ease = CurvedAnimation(parent: anim, curve: const Cubic(0.2, 0.9, 0.25, 1));
        return FadeTransition(
          opacity: ease,
          child: ScaleTransition(
            scale: Tween(begin: 0.96, end: 1.0).animate(ease),
            child: child,
          ),
        );
      },
    );
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefKey, true);
    } catch (_) {}
  }
}

class _OnboardingDialog extends StatefulWidget {
  const _OnboardingDialog({this.shell});

  final ShellScope? shell;

  @override
  State<_OnboardingDialog> createState() => _OnboardingDialogState();
}

class _OnboardingDialogState extends State<_OnboardingDialog> {
  // 0: Welcome (First time vs Returning)
  // 1: Basic Customization (Live theme / glass / corners)
  // 2: Interactive Gestures & Hold Tutorial
  // 3: Returning user quick setup
  int _step = 0;
  bool _triedHold = false;

  void _go(int next) => setState(() => _step = next);

  void _finish() => Navigator.of(context).pop();

  void _openTopic(SettingsTopic topic) {
    final shell = widget.shell;
    Navigator.of(context).pop();
    if (shell != null) {
      shell.open(SettingsTopicPage(section: topic), location: topic.location);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final size = MediaQuery.sizeOf(context);
    final maxW = size.width < 520 ? size.width - 28 : 480.0;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW, maxHeight: size.height * 0.86),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
            child: Material(
              color: cs.surfaceContainerLow.withValues(alpha: 0.92),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(28),
                side: BorderSide(color: cs.onSurface.withValues(alpha: 0.09), width: 0.8),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // Top bar: step dots + skip
                    Row(
                      children: [
                        const AppLogo(size: 24),
                        const SizedBox(width: 10),
                        Text(
                          'Riflay',
                          style: text.titleSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.2),
                        ),
                        const Spacer(),
                        if (_step > 0 && _step < 3)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              for (var i = 0; i < 3; i++)
                                AnimatedContainer(
                                  duration: const Duration(milliseconds: 180),
                                  margin: const EdgeInsets.symmetric(horizontal: 3),
                                  width: _step == i ? 18 : 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: _step == i ? cs.primary : cs.onSurface.withValues(alpha: 0.18),
                                    borderRadius: BorderRadius.circular(99),
                                  ),
                                ),
                            ],
                          ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: _finish,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            foregroundColor: cs.onSurfaceVariant,
                          ),
                          child: const Text('Lewati'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Flexible(
                      child: SingleChildScrollView(
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          switchInCurve: const Cubic(0.2, 0.9, 0.25, 1),
                          switchOutCurve: Curves.easeIn,
                          child: KeyedSubtree(
                            key: ValueKey(_step),
                            child: switch (_step) {
                              0 => _buildWelcomeStep(cs, text),
                              1 => _buildCustomizeStep(cs, text),
                              2 => _buildGesturesStep(cs, text),
                              _ => _buildReturningStep(cs, text),
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWelcomeStep(ColorScheme cs, TextTheme text) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Selamat datang di Riflay',
          style: text.headlineSmall?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.5),
        ),
        const SizedBox(height: 6),
        Text(
          'Apakah ini pertama kalinya kamu pakai Riflay? Kami bisa bantu atur tampilan dasar & kenalkan gestur pentingnya sebentar.',
          style: text.bodyMedium?.copyWith(color: cs.onSurfaceVariant, height: 1.4),
        ),
        const SizedBox(height: 20),
        _ChoiceCard(
          icon: Icons.auto_awesome_rounded,
          title: 'Ya, baru pertama kali',
          subtitle: 'Atur tema dasar & coba gestur hold / swipe (±20 detik)',
          primary: true,
          onTap: () => _go(1),
        ),
        const SizedBox(height: 10),
        _ChoiceCard(
          icon: Icons.history_rounded,
          title: 'Sudah pernah pakai sebelumnya',
          subtitle: 'Restore backup, login YouTube Music, atau langsung masuk',
          onTap: () => _go(3),
        ),
      ],
    );
  }

  Widget _buildCustomizeStep(ColorScheme cs, TextTheme text) {
    return ListenableBuilder(
      listenable: Listenable.merge([Appearance.instance, LayoutPrefs.instance]),
      builder: (context, _) {
        final app = Appearance.instance;
        final layout = LayoutPrefs.instance;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Kustomisasi Dasar',
              style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
            ),
            const SizedBox(height: 4),
            Text(
              'Semua perubahan langsung terlihat secara live. Kamu bisa ubah detail lainnya kapan saja di Settings.',
              style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.35),
            ),
            const SizedBox(height: 18),
            Text('Mode Tampilan', style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final mode in [
                  (ThemeBrightness.dark, 'Dark', Icons.dark_mode_rounded),
                  (ThemeBrightness.black, 'AMOLED', Icons.contrast_rounded),
                  (ThemeBrightness.light, 'Light', Icons.light_mode_rounded),
                  (ThemeBrightness.system, 'System', Icons.brightness_auto_rounded),
                ])
                  ChoiceChip(
                    avatar: Icon(mode.$3, size: 16),
                    label: Text(mode.$2),
                    selected: app.brightness == mode.$1,
                    onSelected: (_) => app.setBrightness(mode.$1),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Text('Sudut Kartu & Cover', style: text.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in CornerStyle.values)
                  ChoiceChip(
                    label: Text(c.label),
                    selected: layout.corners == c,
                    onSelected: (_) => layout.setCorners(c),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              decoration: BoxDecoration(
                color: cs.onSurface.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: cs.onSurface.withValues(alpha: 0.07), width: 0.75),
              ),
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 2),
                secondary: const Icon(Icons.blur_on_rounded),
                title: const Text('Efek Frosted Glass'),
                subtitle: Text(
                  'Panel tembus pandang lembut mengikuti warna sampul lagu',
                  style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                ),
                value: app.glass,
                onChanged: app.setGlass,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                TextButton(onPressed: () => _go(0), child: const Text('Kembali')),
                const Spacer(),
                FilledButton(
                  onPressed: () => _go(2),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [Text('Lanjut ke Gestur'), SizedBox(width: 6), Icon(Icons.arrow_forward_rounded, size: 18)],
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildGesturesStep(ColorScheme cs, TextTheme text) {
    final isDesktop = Host.isWindows || Host.isLinux || Host.isMacOS;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Gestur & Tips Cepat',
          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
        ),
        const SizedBox(height: 4),
        Text(
          'Riflay punya banyak aksi cepat lewat tekan-tahan (hold) dan geser biar navigasi terasa instan.',
          style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.35),
        ),
        const SizedBox(height: 14),
        // Interactive hold sandbox
        GestureDetector(
          onLongPress: () {
            HapticFeedback.mediumImpact();
            if (!_triedHold) setState(() => _triedHold = true);
          },
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: _triedHold
                  ? cs.primary.withValues(alpha: 0.14)
                  : cs.onSurface.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: _triedHold
                    ? cs.primary.withValues(alpha: 0.45)
                    : cs.onSurface.withValues(alpha: 0.09),
                width: 0.9,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: _triedHold ? cs.primary : cs.onSurface.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    _triedHold ? Icons.check_rounded : Icons.touch_app_rounded,
                    color: _triedHold ? cs.onPrimary : cs.onSurface,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _triedHold ? 'Mantap! Seperti itu cara Hold' : 'Coba Tekan & Tahan (Hold) di sini',
                        style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Tekan & tahan pada kartu lagu, playlist, atau tampilan Now Playing untuk membuka menu cepat & ganti preset player.',
                        style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),
        _TipRow(
          icon: Icons.swipe_rounded,
          title: 'Geser Mini-Player & Bottom Bar',
          subtitle: 'Geser mini-player ke atas untuk layar penuh, atau geser bottom bar untuk berpindah tab dengan mulus.',
        ),
        const SizedBox(height: 8),
        _TipRow(
          icon: isDesktop ? Icons.keyboard_rounded : Icons.headphones_rounded,
          title: isDesktop ? 'Quick Search (Ctrl + K) & Klik Kanan' : 'Kontrol TWS & Car Mode',
          subtitle: isDesktop
              ? 'Tekan Ctrl+K kapan saja untuk mencari lagu cepat, dan klik kanan lagu untuk antrean/download.'
              : 'Tombol play/next di TWS otomatis terhubung, plus ada Car Mode layar penuh untuk berkendara.',
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            TextButton(onPressed: () => _go(1), child: const Text('Kembali')),
            const Spacer(),
            FilledButton(
              onPressed: _finish,
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [Text('Mulai Pakai Riflay'), SizedBox(width: 6), Icon(Icons.check_rounded, size: 18)],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildReturningStep(ColorScheme cs, TextTheme text) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Selamat datang kembali!',
          style: text.titleLarge?.copyWith(fontWeight: FontWeight.w800, letterSpacing: -0.3),
        ),
        const SizedBox(height: 4),
        Text(
          'Mau langsung pulihkan pengaturan lama atau login akun dulu?',
          style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.35),
        ),
        const SizedBox(height: 16),
        _ChoiceCard(
          icon: Icons.settings_backup_restore_rounded,
          title: 'Restore Backup',
          subtitle: 'Pulihkan playlist, riwayat, dan semua pengaturan dari file backup',
          onTap: () => _openTopic(SettingsTopic.backup),
        ),
        const SizedBox(height: 10),
        _ChoiceCard(
          icon: Icons.person_outline_rounded,
          title: 'Login YouTube Music',
          subtitle: 'Sinkronkan Liked Songs, playlist, dan rekomendasi pribadimu',
          onTap: () => _openTopic(SettingsTopic.account),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            TextButton(onPressed: () => _go(0), child: const Text('Kembali')),
            const Spacer(),
            FilledButton(onPressed: _finish, child: const Text('Langsung Masuk')),
          ],
        ),
      ],
    );
  }
}

class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.primary = false,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool primary;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Material(
      color: primary ? cs.primary.withValues(alpha: 0.12) : cs.onSurface.withValues(alpha: 0.05),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: primary ? cs.primary.withValues(alpha: 0.35) : cs.onSurface.withValues(alpha: 0.08),
          width: 0.8,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: primary ? cs.primary : cs.onSurface.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: primary ? cs.onPrimary : cs.onSurface),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.3)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}

class _TipRow extends StatelessWidget {
  const _TipRow({required this.icon, required this.title, required this.subtitle});

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.06), width: 0.75),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: cs.onSurface.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: cs.onSurface.withValues(alpha: 0.88)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: text.labelLarge?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(subtitle, style: text.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.3)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
