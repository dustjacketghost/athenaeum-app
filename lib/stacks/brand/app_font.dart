import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The fonts the app can wear: the website's interface fonts under the same
/// ids (INTERFACE_FONT_IDS), made by scripts/stacks/make_ui_fonts.py. The
/// readers keep their own font settings.
enum AppFont {
  standard('default', 'Default', null),
  atkinson('atkinson', 'Atkinson', 'AppAtkinson'),
  googleSans('google-sans', 'Google Sans', 'AppGoogleSans'),
  lexend('lexend', 'Lexend', 'AppLexend'),
  manrope('manrope', 'Manrope', 'AppManrope'),
  marcellus('marcellus', 'Marcellus', 'AppMarcellus'),
  montserrat('montserrat', 'Montserrat', 'AppMontserrat'),
  nunito('nunito', 'Nunito', 'AppNunito'),
  quicksand('quicksand', 'Quicksand', 'AppQuicksand'),
  raleway('raleway', 'Raleway', 'AppRaleway'),
  ubuntu('ubuntu', 'Ubuntu', 'AppUbuntu'),
  sourceSerif('source-serif', 'Source Serif', 'AppSourceSerif');

  const AppFont(this.key, this.label, this.family);
  final String key;
  final String label;

  /// The family in pubspec.yaml, or null for the phone's own font.
  final String? family;

  static AppFont parse(String? key) => values.firstWhere((font) => font.key == key, orElse: () => standard);
}

/// The font choices of this device (Settings > Appearance > Fonts).
class AppFontPrefs {
  AppFontPrefs._();

  static const fontKey = 'stacks_app_font';
  static const titlesKey = 'stacks_titles_match_font';

  static final ValueNotifier<AppFont> font = ValueNotifier(AppFont.standard);

  /// Titles wear the app's font too, instead of Marcellus.
  static final ValueNotifier<bool> titlesMatch = ValueNotifier(false);

  static final Listenable changes = Listenable.merge([font, titlesMatch]);
  static Future<void>? _loading;

  static Future<void> ensureLoaded() => _loading ??= _load();

  static Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    font.value = AppFont.parse(prefs.getString(fontKey));
    titlesMatch.value = prefs.getBool(titlesKey) ?? false;
  }

  static Future<void> setFont(AppFont value) async {
    font.value = value;
    await (await SharedPreferences.getInstance()).setString(fontKey, value.key);
  }

  static Future<void> setTitlesMatch(bool value) async {
    titlesMatch.value = value;
    await (await SharedPreferences.getInstance()).setBool(titlesKey, value);
  }

  @visibleForTesting
  static void reset() {
    font.value = AppFont.standard;
    titlesMatch.value = false;
    _loading = Future.value();
  }
}
