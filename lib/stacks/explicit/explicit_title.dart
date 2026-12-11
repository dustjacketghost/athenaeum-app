import 'package:flutter/material.dart';

import '../../services/player_settings.dart';

/// Whether a book's red "E" shows: it is flagged explicit and the Settings
/// switch is on.
bool showsExplicitMark(Map<String, dynamic>? metadata) =>
    PlayerSettings.showExplicitBadge && metadata?['explicit'] == true;

/// The red "E" for explicit books.
class ExplicitMark extends StatelessWidget {
  const ExplicitMark({super.key, required this.label, this.fontSize = 9});

  final String label;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Explicit',
        excludeSemantics: true,
        child: Container(
          padding: EdgeInsets.symmetric(horizontal: fontSize * 0.45, vertical: 1),
          decoration: BoxDecoration(
            color: Colors.red.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(fontSize * 0.4),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: Colors.white,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
              height: 1.1,
            ),
          ),
        ),
      );
}

/// A book title with the red "E" in front of it when [explicit], for
/// `Text.rich`. The mark flows with the text, so a title that wraps or is cut
/// short keeps it on its first line. Fork: Athenaeum shows the mark beside the
/// title instead of on the cover.
InlineSpan explicitTitleSpan(
  String title, {
  required bool explicit,
  required String label,
  double fontSize = 9,
}) {
  if (!explicit) return TextSpan(text: title);
  return TextSpan(children: [
    WidgetSpan(
      alignment: PlaceholderAlignment.middle,
      child: Padding(
        padding: const EdgeInsets.only(right: 4),
        child: ExplicitMark(label: label, fontSize: fontSize),
      ),
    ),
    TextSpan(text: title),
  ]);
}
