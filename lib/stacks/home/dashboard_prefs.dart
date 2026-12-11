// Athenaeum: which dashboard widgets the Home screen shows and in what order.
// Kept on the phone per account, apart from the website's own choices.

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

class DashboardPrefs extends ChangeNotifier {
  DashboardPrefs();
  static final DashboardPrefs instance = DashboardPrefs();

  String? _scope;
  List<DashboardWidgetType> _order = [...dashboardDefaultOrder];
  Set<DashboardWidgetType> _hidden = {...dashboardDefaultHidden};

  List<DashboardWidgetType> get order => List.unmodifiable(_order);
  Set<DashboardWidgetType> get hidden => Set.unmodifiable(_hidden);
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

  Future<void> save(List<DashboardWidgetType> order, Set<DashboardWidgetType> hidden) async {
    _apply((order: completeDashboardOrder(order), hidden: {...hidden}));
    final scope = _scope;
    if (scope == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key(scope),
      jsonEncode({
        'order': [for (final t in _order) t.id],
        'hidden': [for (final t in _hidden) t.id],
      }),
    );
  }

  void _apply(({List<DashboardWidgetType> order, Set<DashboardWidgetType> hidden}) next) {
    _order = next.order;
    _hidden = next.hidden;
    notifyListeners();
  }
}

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

({List<DashboardWidgetType> order, Set<DashboardWidgetType> hidden}) decodeDashboardPrefs(String? raw) {
  if (raw != null) {
    try {
      final j = jsonDecode(raw);
      if (j is Map) {
        List<DashboardWidgetType> types(Object? v) =>
            [for (final id in (v is List ? v : const [])) DashboardWidgetType.fromId(id)].nonNulls.toList();
        return (order: completeDashboardOrder(types(j['order'])), hidden: types(j['hidden']).toSet());
      }
    } catch (_) {}
  }
  return (order: [...dashboardDefaultOrder], hidden: {...dashboardDefaultHidden});
}
