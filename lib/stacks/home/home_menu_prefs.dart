// Athenaeum: which entries the Home menu shows and in what order. Kept on the
// phone per account, like the dashboard widgets.

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../site_icons.dart';

enum HomeMenuEntry {
  library('library', 'Library', Icons.library_books_outlined),
  bookRequests('book-requests', 'Book Requests', SiteIcons.bookPlus),
  bookDock('book-dock', 'Book Dock', LucideIcons.packageOpen),
  timeline('timeline', 'Timeline', LucideIcons.calendarDays),
  /// Saved under the name it had before it became Discover.
  discover('new-releases', 'Discover', LucideIcons.compass),
  pickForMe('pick-for-me', 'Pick for Me', LucideIcons.dices),
  downloads('downloads', 'Downloads', Icons.download_rounded),
  bookmarks('bookmarks', 'Bookmarks', Icons.bookmarks_rounded, startsHidden: true),
  achievements('achievements', 'Achievements', Icons.emoji_events_rounded, startsHidden: true),
  yearInReview('year-in-review', 'Year in Review', Icons.bar_chart_rounded, startsHidden: true),
  goOffline('go-offline', 'Go Offline', Icons.cloud_off_rounded, startsHidden: true);

  final String id;
  final String label;
  final IconData icon;
  final bool startsHidden;
  const HomeMenuEntry(this.id, this.label, this.icon, {this.startsHidden = false});

  static HomeMenuEntry? fromId(Object? id) {
    for (final e in values) {
      if (e.id == id) return e;
    }
    return null;
  }

  static Set<HomeMenuEntry> get defaultHidden => {for (final e in values) if (e.startsHidden) e};
}

typedef HomeMenuChoices = ({List<HomeMenuEntry> order, Set<HomeMenuEntry> hidden});

HomeMenuChoices get _defaults => (order: [...HomeMenuEntry.values], hidden: HomeMenuEntry.defaultHidden);

class HomeMenuPrefs extends ChangeNotifier {
  HomeMenuPrefs();
  static final HomeMenuPrefs instance = HomeMenuPrefs();

  String? _scope;
  HomeMenuChoices _choices = _defaults;

  List<HomeMenuEntry> get order => List.unmodifiable(_choices.order);
  Set<HomeMenuEntry> get hidden => Set.unmodifiable(_choices.hidden);
  List<HomeMenuEntry> get visible => [for (final e in _choices.order) if (!_choices.hidden.contains(e)) e];

  static String _key(String scope) => 'stacks_home_menu_$scope';

  /// [scope] names the account (server and user).
  Future<void> load(String scope) async {
    if (scope == _scope) return;
    _scope = scope;
    final prefs = await SharedPreferences.getInstance();
    if (scope != _scope) return;
    _choices = decodeHomeMenu(prefs.getString(_key(scope)));
    notifyListeners();
  }

  Future<void> save(List<HomeMenuEntry> order, Set<HomeMenuEntry> hidden) async {
    _choices = (order: [...order], hidden: {...hidden});
    notifyListeners();
    final scope = _scope;
    if (scope == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(scope),
      jsonEncode({
        'order': [for (final e in order) e.id],
        'hidden': [for (final e in hidden) e.id],
      }),
    );
  }
}

/// An entry added in a later version is missing from the saved order: it goes
/// at the end, shown or hidden as it starts out.
HomeMenuChoices decodeHomeMenu(String? raw) {
  if (raw == null) return _defaults;
  try {
    final j = jsonDecode(raw);
    if (j is! Map) return _defaults;
    Set<HomeMenuEntry> entries(Object? v) =>
        {for (final id in (v is List ? v : const [])) HomeMenuEntry.fromId(id)}.nonNulls.toSet();
    final saved = entries(j['order']);
    final added = [for (final e in HomeMenuEntry.values) if (!saved.contains(e)) e];
    return (
      order: [...saved, ...added],
      hidden: {...entries(j['hidden']), for (final e in added) if (e.startsHidden) e},
    );
  } catch (_) {
    return _defaults;
  }
}

/// The choices while the Customize sheet is open; nothing is kept until
/// [save]. Until the first change it follows the saved choices.
class HomeMenuDraft {
  final HomeMenuPrefs prefs;
  List<HomeMenuEntry>? _order;
  Set<HomeMenuEntry>? _hidden;

  HomeMenuDraft([HomeMenuPrefs? prefs]) : prefs = prefs ?? HomeMenuPrefs.instance;

  List<HomeMenuEntry> get order => List.unmodifiable(_order ?? prefs.order);
  Set<HomeMenuEntry> get hidden => Set.unmodifiable(_hidden ?? prefs.hidden);

  void _begin() {
    _order ??= [...prefs.order];
    _hidden ??= {...prefs.hidden};
  }

  void move(int from, int to) {
    _begin();
    _order!.insert(to, _order!.removeAt(from));
  }

  void toggle(HomeMenuEntry entry) {
    _begin();
    if (!_hidden!.remove(entry)) _hidden!.add(entry);
  }

  void reset() {
    _order = _defaults.order;
    _hidden = _defaults.hidden;
  }

  Future<void> save() async {
    if (_order != null) await prefs.save(_order!, _hidden!);
  }
}
