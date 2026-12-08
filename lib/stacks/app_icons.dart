import 'package:flutter/material.dart';

import '../utils/app_icon_palette.dart';

/// The Athenaeum's icon colors: the gold library seal on a background that
/// darkens from the middle toward the edges. The ids reuse Absorb's launcher
/// entries, and scripts/stacks/make_icons.py draws those launcher files from
/// the same colors (its PICKABLE list), so change both together.
const stacksAppIcons = <AppIconOption>[
  AppIconOption('classic', 0xFF5E1220, 0xFF22060B, 0xFF22060B),
  AppIconOption('green', 0xFF2A5A3E, 0xFF0E2618, 0xFF0E2618),
  AppIconOption('teal', 0xFF1F6F6A, 0xFF0A2E2C, 0xFF0A2E2C),
  AppIconOption('blue', 0xFF1E3355, 0xFF0B1426, 0xFF0B1426),
  AppIconOption('pink', 0xFFE0559A, 0xFF9A2462, 0xFF9A2462),
];

const stacksSealAsset = 'assets/icon/athenaeum_seal.png';

/// The seal on [option]'s background, as the launcher shows it. The middle
/// color is [AppIconOption.background] and the edge color is its fade.
class StacksAppIconPreview extends StatelessWidget {
  final AppIconOption option;
  final double size;

  const StacksAppIconPreview({super.key, required this.option, this.size = 56});

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.225),
        child: DecoratedBox(
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: const Alignment(0, -0.16),
              radius: 0.75,
              colors: [Color(option.background), Color(option.fade)],
            ),
          ),
          child: Image.asset(stacksSealAsset, width: size, height: size, filterQuality: FilterQuality.medium),
        ),
      );
}
