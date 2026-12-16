// Athenaeum: which dashboard widgets the Home screen shows, in what order and
// at what size. Kept on the phone per account, apart from the website's own
// choices (the website's widgets have fixed sizes).

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dashboard_widgets.dart';

/// The website's widgets, with the fuller half switched off to start with so
/// the phone's shelves are not pushed far down the screen.
const dashboardDefaultOrder = [
  DashboardWidgetType.readingStreak,
  DashboardWidgetType.currentlyReading,
  DashboardWidgetType.readingGoal,
  DashboardWidgetType.upcomingReleases,
  DashboardWidgetType.pickForMe,
  DashboardWidgetType.monthlyChallenge,
  DashboardWidgetType.readingDna,
  DashboardWidgetType.highlightOfTheDay,
  DashboardWidgetType.neglectedGems,
  DashboardWidgetType.readingRhythm,
  DashboardWidgetType.diversityScore,
  DashboardWidgetType.libraryOverview,
  DashboardWidgetType.yearProjection,
  DashboardWidgetType.longWait,
];

const dashboardDefaultHidden = {
  DashboardWidgetType.highlightOfTheDay,
  DashboardWidgetType.neglectedGems,
  DashboardWidgetType.readingRhythm,
  DashboardWidgetType.diversityScore,
  DashboardWidgetType.libraryOverview,
  DashboardWidgetType.yearProjection,
  DashboardWidgetType.longWait,
};

/// Small is half the width, as two tiles share a row. Wide fills the row.
/// Large fills the row and shows more, such as several books.
enum DashboardWidgetSize {
  small('small', 'Small', 'Half width'),
  wide('wide', 'Wide', 'Full width'),
  large('large', 'Large', 'Full width, taller');

  final String id;
  final String label;
  final String note;
  const DashboardWidgetSize(this.id, this.label, this.note);

  static DashboardWidgetSize? fromId(Object? id) {
    for (final s in values) {
      if (s.id == id) return s;
    }
    return null;
  }
}

/// The Reading Streak is always a full-width banner.
bool dashboardWidgetResizable(DashboardWidgetType type) => type != DashboardWidgetType.readingStreak;

typedef DashboardChoices = ({
  List<DashboardWidgetType> order,
  Set<DashboardWidgetType> hidden,
  Map<DashboardWidgetType, DashboardWidgetSize> sizes,
});

class DashboardPrefs extends ChangeNotifier {
  DashboardPrefs();
  static final DashboardPrefs instance = DashboardPrefs();

  String? _scope;
  List<DashboardWidgetType> _order = [...dashboardDefaultOrder];
  Set<DashboardWidgetType> _hidden = {...dashboardDefaultHidden};
  Map<DashboardWidgetType, DashboardWidgetSize> _sizes = const {};

  List<DashboardWidgetType> get order => List.unmodifiable(_order);
  Set<DashboardWidgetType> get hidden => Set.unmodifiable(_hidden);
  Map<DashboardWidgetType, DashboardWidgetSize> get sizes => Map.unmodifiable(_sizes);
  DashboardWidgetSize sizeOf(DashboardWidgetType type) => _sizes[type] ?? DashboardWidgetSize.small;
  List<DashboardWidgetType> get visible => [for (final t in _order) if (!_hidden.contains(t)) t];

  static String _key(String scope) => 'stacks_dashboard_widgets_$scope';

  /// [scope] names the account (server and user), so two people on one phone
  /// each keep their own choices.
  Future<void> load(String scope) async {
    if (scope == _scope) return;
    _scope = scope;
    final prefs = await SharedPreferences.getInstance();
    if (scope != _scope) return;
    _apply(decodeDashboardPrefs(prefs.getString(_key(scope))));
  }

  /// Leaving out [sizes] keeps the sizes chosen before.
  Future<void> save(
    List<DashboardWidgetType> order,
    Set<DashboardWidgetType> hidden, {
    Map<DashboardWidgetType, DashboardWidgetSize>? sizes,
  }) async {
    _apply((order: completeDashboardOrder(order), hidden: {...hidden}, sizes: _cleanSizes(sizes ?? _sizes)));
    final scope = _scope;
    if (scope == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(scope),
      jsonEncode({
        'order': [for (final t in _order) t.id],
        'hidden': [for (final t in _hidden) t.id],
        'sizes': {for (final e in _sizes.entries) e.key.id: e.value.id},
      }),
    );
  }

  Future<void> setSize(DashboardWidgetType type, DashboardWidgetSize size) =>
      save(_order, _hidden, sizes: {..._sizes, type: size});

  Future<void> hide(DashboardWidgetType type) => save(_order, {..._hidden, type});

  void _apply(DashboardChoices next) {
    _order = next.order;
    _hidden = next.hidden;
    _sizes = next.sizes;
    notifyListeners();
  }
}

/// Small is the default, so only other sizes are kept.
Map<DashboardWidgetType, DashboardWidgetSize> _cleanSizes(Map<DashboardWidgetType, DashboardWidgetSize> sizes) => {
      for (final e in sizes.entries)
        if (e.value != DashboardWidgetSize.small && dashboardWidgetResizable(e.key)) e.key: e.value,
    };

/// Keeps the saved order and adds any widget it lacks at the end, so a widget
/// added in a later version still shows up.
List<DashboardWidgetType> completeDashboardOrder(Iterable<DashboardWidgetType> saved) {
  final order = <DashboardWidgetType>[];
  for (final t in saved) {
    if (!order.contains(t)) order.add(t);
  }
  for (final t in dashboardDefaultOrder) {
    if (!order.contains(t)) order.add(t);
  }
  return order;
}

DashboardChoices decodeDashboardPrefs(String? raw) {
  if (raw != null) {
    try {
      final j = jsonDecode(raw);
      if (j is Map) {
        List<DashboardWidgetType> types(Object? v) =>
            [for (final id in (v is List ? v : const [])) DashboardWidgetType.fromId(id)].nonNulls.toList();
        final rawSizes = j['sizes'];
        final sizes = <DashboardWidgetType, DashboardWidgetSize>{};
        if (rawSizes is Map) {
          for (final e in rawSizes.entries) {
            final type = DashboardWidgetType.fromId(e.key);
            final size = DashboardWidgetSize.fromId(e.value);
            if (type != null && size != null) sizes[type] = size;
          }
        }
        return (order: completeDashboardOrder(types(j['order'])), hidden: types(j['hidden']).toSet(), sizes: _cleanSizes(sizes));
      }
    } catch (_) {}
  }
  return (order: [...dashboardDefaultOrder], hidden: {...dashboardDefaultHidden}, sizes: const <DashboardWidgetType, DashboardWidgetSize>{});
}
