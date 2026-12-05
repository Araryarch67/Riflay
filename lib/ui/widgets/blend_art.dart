import 'package:flutter/material.dart';

import '../../models/track.dart';
import '../../services/blend_session.dart';
import 'controls.dart';

String _initial(String name) {
  final t = name.trim();
  return t.isEmpty ? '?' : String.fromCharCode(t.runes.first).toUpperCase();
}

/// One person's initial in a circle: you in the theme's primary colour, your friend in its tertiary one.
class BlendAvatar extends StatelessWidget {
  const BlendAvatar({super.key, required this.name, required this.partner, this.size = 22});

  final String name;
  final bool partner;
  final double size;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: name,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: partner ? cs.tertiary : cs.primary,
          shape: BoxShape.circle,
          border: Border.all(color: cs.surface, width: size / 14),
        ),
        child: Text(
          _initial(name),
          style: TextStyle(
            color: partner ? cs.onTertiary : cs.onPrimary,
            fontSize: size * 0.46,
            fontWeight: FontWeight.w700,
            height: 1,
          ),
        ),
      ),
    );
  }
}

/// Whose taste a Blend song comes from: one avatar, or both overlapping when you both have it.
class BlendOwnerAvatars extends StatelessWidget {
  const BlendOwnerAvatars({
    super.key,
    required this.owner,
    required this.myName,
    required this.partnerName,
    this.size = 22,
  });

  final BlendOwner owner;
  final String myName;
  final String partnerName;
  final double size;

  @override
  Widget build(BuildContext context) {
    final me = BlendAvatar(name: myName, partner: false, size: size);
    final friend = BlendAvatar(name: partnerName, partner: true, size: size);
    return switch (owner) {
      BlendOwner.mine => me,
      BlendOwner.partner => friend,
      BlendOwner.both => SizedBox(
        width: size * 1.6,
        height: size,
        child: Stack(
          children: [
            me,
            Positioned(left: size * 0.6, child: friend),
          ],
        ),
      ),
    };
  }
}

/// A Blend's cover: each side's first song's artwork, half and half, with both avatars on the seam.
class BlendCover extends StatelessWidget {
  const BlendCover({
    super.key,
    required this.myName,
    required this.partnerName,
    this.myTrack,
    this.partnerTrack,
    this.size = 56,
    this.radius = 12,
  });

  final String myName;
  final String partnerName;
  final Track? myTrack;
  final Track? partnerTrack;
  final double size;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final avatar = size * 0.36;
    return SizedBox.square(
      dimension: size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius),
        child: Stack(
          fit: StackFit.expand,
          children: [
            Row(
              children: [
                for (final t in [myTrack, partnerTrack])
                  Expanded(
                    child: ClipRect(
                      child: OverflowBox(
                        maxWidth: size,
                        child: Artwork(track: t, size: size, radius: 0),
                      ),
                    ),
                  ),
              ],
            ),
            Align(
              alignment: const Alignment(0, 0.7),
              child: BlendOwnerAvatars(owner: BlendOwner.both, myName: myName, partnerName: partnerName, size: avatar),
            ),
          ],
        ),
      ),
    );
  }
}
