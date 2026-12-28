import 'package:flutter/material.dart';

/// The font of the titles, the big numbers and the ATHENAEUM name: Marcellus,
/// as on the website, made by scripts/stacks/make_title_font.py. It has one
/// weight, so a bold title only looks larger, never heavier.
const stacksTitleFont = 'AthenaeumTitles';

const _title = TextStyle(fontFamily: stacksTitleFont);

/// Puts every large title in [stacksTitleFont]. titleMedium is left alone,
/// since buttons and drop-down lists use it too; the titles in that size ask
/// for [StacksTitleStyles.sectionTitle], and those in titleSmall for
/// [StacksTitleStyles.cardTitle].
const stacksTitleTextTheme = TextTheme(
  displayLarge: _title,
  displayMedium: _title,
  displaySmall: _title,
  headlineLarge: _title,
  headlineMedium: _title,
  headlineSmall: _title,
  titleLarge: _title,
);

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
