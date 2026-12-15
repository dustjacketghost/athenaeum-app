import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// How an age group badge or a genre pill shows: its name, its icon and name,
/// or its icon alone. The website has the same three choices.
enum TaxonomyMode {
  text('text', 'Text'),
  both('both', 'Icon and text'),
  icon('icon', 'Icon');

  const TaxonomyMode(this.key, this.label);
  final String key;
  final String label;

  bool get showsIcon => this != text;
  bool get showsText => this != icon;

  static TaxonomyMode parse(String? key, TaxonomyMode fallback) =>
      values.firstWhere((mode) => mode.key == key, orElse: () => fallback);
}

/// The phone's age group badge and genre pill settings (Settings > Library).
class TaxonomyDisplay {
  TaxonomyDisplay._();

  static const ageBadgeKey = 'stacks_age_group_badge_mode';
  static const genrePillKey = 'stacks_genre_pill_mode';

  static final ValueNotifier<TaxonomyMode> ageBadge = ValueNotifier(TaxonomyMode.both);
  static final ValueNotifier<TaxonomyMode> genrePills = ValueNotifier(TaxonomyMode.both);
  static Future<void>? _loading;

  static Future<void> ensureLoaded() => _loading ??= _load();

  static Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    ageBadge.value = TaxonomyMode.parse(prefs.getString(ageBadgeKey), TaxonomyMode.both);
    genrePills.value = TaxonomyMode.parse(prefs.getString(genrePillKey), TaxonomyMode.both);
  }

  static Future<void> setAgeBadge(TaxonomyMode mode) async {
    ageBadge.value = mode;
    await (await SharedPreferences.getInstance()).setString(ageBadgeKey, mode.key);
  }

  static Future<void> setGenrePills(TaxonomyMode mode) async {
    genrePills.value = mode;
    await (await SharedPreferences.getInstance()).setString(genrePillKey, mode.key);
  }

  @visibleForTesting
  static void reset() {
    ageBadge.value = TaxonomyMode.both;
    genrePills.value = TaxonomyMode.both;
    _loading = Future.value();
  }
}
