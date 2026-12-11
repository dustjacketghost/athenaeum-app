import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../screens/settings_search_index.dart';
import '../../services/app_icon_service.dart';
import '../../widgets/settings_tiles.dart';
import '../app_icons.dart';

/// Athenaeum branding that replaces Absorb's in the app's own screens. The
/// app's text is renamed at build time by scripts/stacks/rebrand.py.
const stacksAppName = 'Athenaeum';

/// Where "Bugs and feature requests" goes: this app's own issues, since
/// problems with it shouldn't go to Absorb's developer.
const stacksIssuesUrl = 'https://github.com/dustjacketghost/athenaeum-app/issues';

/// Absorb's own Settings entries, which Settings leaves out: its Discord and
/// contact email, and the "Classic wording" switch (the wording is always the
/// plain one, see rebrand.py).
const _absorbWordingSwitch = 'Classic wording';

/// [tiles] without Absorb's Discord, contact email and wording switch.
List<Widget> stacksWithoutAbsorbSupport(List<Widget> tiles) => [
      for (final t in tiles)
        if (!(t is SettingsSwitchTile && t.title == _absorbWordingSwitch) &&
            !(t is SettingsTile && (t.icon == Icons.discord || t.icon == Icons.email_outlined)))
          t,
    ];

/// The same entries left out of the settings search.
List<SettingSearchEntry> stacksWithoutAbsorbSearch(AppLocalizations l, List<SettingSearchEntry> entries) {
  final hidden = {_absorbWordingSwitch, l.joinDiscord, l.contact};
  return [for (final e in entries) if (!hidden.contains(e.title)) e];
}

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
