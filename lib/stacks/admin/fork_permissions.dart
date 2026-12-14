import 'package:flutter/material.dart';

/// Athenaeum: the website's own permissions that Absorb's user editor
/// doesn't know, with the website's names for them.

/// The features that spend AI money, switched per person (website group
/// "AI features").
const stacksAiPermissions = [
  'library_generate_story_guide',
  'reading_help_access',
  'vision_scan_access',
  'scene_skip_access',
];

/// Held, it hides books marked Explicit from that person everywhere. It is
/// a restriction, not an ability, so the editor shows it as an "Allow" switch
/// and the presets leave it alone.
const stacksExplicitBlocked = 'explicit_content_blocked';

String? stacksPermissionLabel(String permission) => switch (permission) {
  'library_generate_story_guide' => 'Build story guides',
  'reading_help_access' => 'Use reading help',
  'vision_scan_access' => 'Use photo scan',
  'scene_skip_access' => 'Use scene skip',
  'new_releases_access' => 'New Releases',
  _ => null,
};

String? stacksPermissionGroupLabel(String key) => switch (key) {
  'aiFeatures' => 'AI features',
  _ => null,
};

/// The website's "Content" card: whether this person sees explicit books.
class ExplicitContentSwitch extends StatelessWidget {
  final Set<String> permissions;
  final bool enabled;
  final ValueChanged<Set<String>> onChanged;
  const ExplicitContentSwitch({super.key, required this.permissions, required this.enabled, required this.onChanged});

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
    title: const Text('Allow explicit content'),
    subtitle: const Text(
      'Turned off, books marked Explicit are hidden from this person everywhere: '
      'the library, search, series, the app and their devices.',
    ),
    value: !permissions.contains(stacksExplicitBlocked),
    onChanged: enabled
        ? (allow) => onChanged(
            allow ? ({...permissions}..remove(stacksExplicitBlocked)) : {...permissions, stacksExplicitBlocked},
          )
        : null,
  );
}
