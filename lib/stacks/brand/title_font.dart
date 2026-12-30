import 'package:flutter/material.dart';

import 'app_font.dart';

/// Marcellus, as on the website, made by scripts/stacks/make_title_font.py. It
/// has one weight, so a bold title only looks larger, never heavier.
const marcellusFont = 'AthenaeumTitles';

/// The font of the titles, the big numbers and the ATHENAEUM name: Marcellus,
/// or the app's own font when Settings > Appearance > Fonts says titles match.
/// Null leaves a style in the font it already has. With Marcellus everywhere,
/// titles keep the file that Flutter doesn't thicken.
String? get stacksTitleFont => AppFontPrefs.titlesMatch.value && AppFontPrefs.font.value != AppFont.marcellus
    ? AppFontPrefs.font.value.family
    : marcellusFont;

/// Puts every large title in [stacksTitleFont]. titleMedium is left alone,
/// since buttons and drop-down lists use it too; the titles in that size ask
/// for [StacksTitleStyles.sectionTitle], and those in titleSmall for
/// [StacksTitleStyles.cardTitle].
TextTheme get stacksTitleTextTheme {
  final title = TextStyle(fontFamily: stacksTitleFont);
  return TextTheme(
    displayLarge: title,
    displayMedium: title,
    displaySmall: title,
    headlineLarge: title,
    headlineMedium: title,
    headlineSmall: title,
    titleLarge: title,
  );
}

extension StacksTitleStyles on TextTheme {
  /// titleMedium for a title: of a card, a sheet or a section.
  TextStyle? get sectionTitle => titleMedium?.copyWith(fontFamily: stacksTitleFont, letterSpacing: 0);

  /// titleSmall for the title of a small card.
  TextStyle? get cardTitle => titleSmall?.copyWith(fontFamily: stacksTitleFont, letterSpacing: 0);
}

extension StacksPlainText on TextStyle {
  /// This style in the app's own font, for text that is typed, or numbers that
  /// change while they are watched: the title font's digits differ in width.
  TextStyle plainFont(BuildContext context) =>
      copyWith(fontFamily: Theme.of(context).textTheme.bodyLarge?.fontFamily);
}
