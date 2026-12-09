import 'package:flutter/material.dart';

import '../utils/app_icon_palette.dart';

/// The Athenaeum's icons: paintings of a temple over an open book, Twilight
/// purple being the default. The ids reuse Absorb's launcher entries, and
/// scripts/stacks/make_icons.py draws those launcher files from the same
/// paintings (its PICTURES list), so change both together. Each option's
/// colors are its painting's rim color, for anything that needs one.
const stacksAppIcons = <AppIconOption>[
  AppIconOption('classic', 0xFF45385A, 0xFF45385A, 0xFF45385A),
  AppIconOption('light', 0xFF2E2C52, 0xFF2E2C52, 0xFF2E2C52),
  AppIconOption('purple', 0xFF543454, 0xFF543454, 0xFF543454),
  AppIconOption('sky', 0xFF143545, 0xFF143545, 0xFF143545),
  AppIconOption('yellow', 0xFF1F2A5A, 0xFF1F2A5A, 0xFF1F2A5A),
  AppIconOption('orange', 0xFF361A33, 0xFF361A33, 0xFF361A33),
];

/// Icon id to the painting's name, as in assets/icon/athenaeum_<name>.png.
const stacksIconArt = <String, String>{
  'classic': 'twilight_purple',
  'light': 'celestial_indigo',
  'purple': 'amethyst_and_rose',
  'sky': 'midnight_teal',
  'yellow': 'royal_cobalt_and_blue',
  'orange': 'cosmic_plum_and_magenta',
};

String stacksIconArtAsset(String id) => 'assets/icon/athenaeum_${stacksIconArt[id] ?? stacksIconArt['classic']}.png';

/// [option]'s painting, as the launcher shows it.
class StacksAppIconPreview extends StatelessWidget {
  final AppIconOption option;
  final double size;

  const StacksAppIconPreview({super.key, required this.option, this.size = 56});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.225),
        child: Image.asset(
          stacksIconArtAsset(option.id),
          width: size,
          height: size,
          filterQuality: FilterQuality.medium,
        ),
      );
}
