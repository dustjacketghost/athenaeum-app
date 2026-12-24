import 'package:flutter/material.dart';

/// The big play buttons' icon: the play and pause drawings Hads chose, which
/// the build puts in the Material font (scripts/stacks/swap_icons.py).
/// Absorb 1.16.0 paints its own play and pause shape there instead, which the
/// icon font can't reach.
class ChosenPlayIcon extends StatelessWidget {
  final bool playing;
  final double size;
  final Color color;

  /// Shown in the icon's place while the book loads.
  final Widget? loader;

  const ChosenPlayIcon({super.key, required this.playing, required this.size, required this.color, this.loader});

  @override
  Widget build(BuildContext context) =>
      loader ?? Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded, size: size, color: color);
}
