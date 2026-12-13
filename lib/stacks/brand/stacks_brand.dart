import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../screens/settings_search_index.dart';
import '../../services/app_icon_service.dart';
import '../../widgets/settings_tiles.dart';
import '../app_icons.dart';

/// Athenaeum branding that replaces Absorb's in the app's own screens. The
/// app's text is renamed at build time by scripts/stacks/rebrand.py.
const stacksAppName = 'Athenaeum';

/// Absorb's own Settings entries, which Settings leaves out: its bug tracker,
/// Discord and contact email, which would send this app's problems to
/// Absorb's developer, and the "Classic wording" switch (the wording is
/// always the plain one, see rebrand.py).
const _absorbWordingSwitch = 'Classic wording';
final _absorbSupportIcons = {Icons.bug_report_outlined, Icons.discord, Icons.email_outlined};

/// [tiles] without Absorb's bug tracker, Discord, contact email and wording
/// switch.
List<Widget> stacksWithoutAbsorbSupport(List<Widget> tiles) => [
      for (final t in tiles)
        if (!(t is SettingsSwitchTile && t.title == _absorbWordingSwitch) &&
            !(t is SettingsTile && _absorbSupportIcons.contains(t.icon)))
          t,
    ];

/// The same entries left out of the settings search.
List<SettingSearchEntry> stacksWithoutAbsorbSearch(AppLocalizations l, List<SettingSearchEntry> entries) {
  final hidden = {_absorbWordingSwitch, l.bugsAndFeatureRequests, l.joinDiscord, l.contact};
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

/// Opens Flutter's list of licenses for everything the app is built from.
/// The icon families' own texts are in it: pubspec.yaml adds
/// scripts/stacks/icons/NOTICES.txt to that list.
class StacksLicensesCard extends StatelessWidget {
  const StacksLicensesCard({super.key});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Card(
      color: cs.surfaceContainerHigh,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: Icon(Icons.description_outlined, color: cs.onSurfaceVariant),
        title: const Text('Licenses'),
        subtitle: Text('The icons, fonts and code this app is built from',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        trailing: Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
        onTap: () => showLicensePage(context: context, applicationName: stacksAppName),
      ),
    );
  }
}
