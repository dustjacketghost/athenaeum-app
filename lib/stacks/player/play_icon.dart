import 'package:flutter/material.dart';

import '../../widgets/reduce_motion.dart';

/// The big play buttons' icon: the play and pause drawings Hads chose, which
/// the build puts in the Material font (scripts/stacks/swap_icons.py).
/// Absorb 1.16.0 paints its own play and pause shape there instead, which the
/// icon font can't reach. As Hads chose, one icon softly fades into the other.
class ChosenPlayIcon extends StatelessWidget {
  final bool playing;
  final double size;
  final Color color;

  /// Shown in the icon's place while the book loads.
  final Widget? loader;

  /// How long one icon takes to fade into the next, before the Animations
  /// setting speeds it up or turns it off.
  static const fade = Duration(milliseconds: 220);

  const ChosenPlayIcon({super.key, required this.playing, required this.size, required this.color, this.loader});

  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : paced(fade),
        switchInCurve: Curves.easeOut,
        switchOutCurve: Curves.easeIn,
        child: loader != null
            ? KeyedSubtree(key: const ValueKey('loading'), child: loader!)
            : Icon(
                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                key: ValueKey(playing),
                size: size,
                color: color,
              ),
      );
}
