import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether tapping Rate in this app opens CAWPILE first instead of a plain
/// number (Settings > Website settings > Default rating). Kept on the phone:
/// the website has no such setting.
class RatingDefaultPrefs {
  RatingDefaultPrefs._();

  static const key = 'stacks_rating_opens_cawpile';

  static final ValueNotifier<bool> cawpile = ValueNotifier(false);
  static Future<void>? _loading;

  static Future<void> ensureLoaded() => _loading ??= _load();

  static Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    cawpile.value = prefs.getBool(key) ?? false;
  }

  static Future<void> setCawpile(bool value) async {
    cawpile.value = value;
    await (await SharedPreferences.getInstance()).setBool(key, value);
  }

  @visibleForTesting
  static void reset([bool value = false]) {
    cawpile.value = value;
    _loading = Future.value();
  }
}
