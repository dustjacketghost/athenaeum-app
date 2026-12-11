import 'package:flutter/material.dart';

import '../../services/app_icon_service.dart';
import '../app_icons.dart';

/// Athenaeum branding that replaces Absorb's in the app's own screens. The
/// app's text is renamed at build time by scripts/stacks/rebrand.py.
const stacksAppName = 'Athenaeum';

/// Where "Bugs and feature requests" goes: this app's own issues, since
/// problems with it shouldn't go to Absorb's developer.
const stacksIssuesUrl = 'https://github.com/dustjacketghost/athenaeum-app/issues';

/// Absorb's Discord, contact email and "Classic wording" switch are Absorb's
/// own, so Settings leaves them out. The wording is always the plain one.
const stacksHideAbsorbSupport = true;

/// The chosen app icon's painting in a circle, where Absorb shows its wave.
class StacksLogo extends StatelessWidget {
  final double size;

  const StacksLogo({super.key, required this.size});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<String>(
        valueListenable: AppIconService.current,
        builder: (context, id, _) => ClipOval(
          child: Image.asset(
            stacksIconArtAsset(id),
            width: size,
            height: size,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.medium,
          ),
        ),
      );
}
