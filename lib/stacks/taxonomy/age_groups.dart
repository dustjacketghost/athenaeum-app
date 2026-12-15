import 'package:flutter/foundation.dart';

import '../../services/api_service.dart';

/// One of the website's age groups (Middle Grade, Young Adult, ...).
@immutable
class AgeGroup {
  final int id;
  final String name;
  final String? ages;
  final String? icon;

  /// Place in the website's list, youngest first. Picks the badge colour.
  final int position;

  const AgeGroup({required this.id, required this.name, this.ages, this.icon, required this.position});

  static AgeGroup? fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    final name = json['name'];
    if (id is! num || name is! String || name.isEmpty) return null;
    return AgeGroup(
      id: id.toInt(),
      name: name,
      ages: json['ages'] as String?,
      icon: json['icon'] as String?,
      position: (json['position'] as num?)?.toInt() ?? 0,
    );
  }
}

/// The age group list, fetched once per account and kept for the session, so
/// a book page can show its badge without asking the server each time.
class AgeGroupMemory {
  AgeGroupMemory._();

  static final ValueNotifier<List<AgeGroup>> groups = ValueNotifier(const []);
  static Future<void>? _loading;
  static Object? _loadedFor;

  /// Loads the list for [api] unless it is already loaded or loading.
  static Future<void> ensureLoaded(ApiService? api) {
    if (api is! BookOrbitApiService) return Future.value();
    if (identical(_loadedFor, api)) return _loading ?? Future.value();
    // Another account or server: its age group ids mean something else.
    if (_loadedFor != null) groups.value = const [];
    _loadedFor = api;
    return _loading = _load(api);
  }

  /// Offline there is nothing to fetch, but the list of another account or
  /// server must not stay on show.
  static void forgetIfOther(ApiService? api) {
    if (_loadedFor == null || identical(_loadedFor, api)) return;
    groups.value = const [];
    _loadedFor = null;
    _loading = null;
  }

  static Future<void> _load(BookOrbitApiService api) async {
    try {
      final raw = await api.stacksAgeGroups();
      if (!identical(_loadedFor, api)) return;
      final list = [for (final json in raw) ?AgeGroup.fromJson(json)]
        ..sort((a, b) => a.position != b.position ? a.position.compareTo(b.position) : a.id.compareTo(b.id));
      groups.value = List.unmodifiable(list);
    } catch (e) {
      debugPrint('[Stacks] age groups: $e');
      if (identical(_loadedFor, api)) _loadedFor = null;
    } finally {
      _loading = null;
    }
  }

  /// The age group with [id], or null when the book has none or it is unknown.
  static AgeGroup? byId(Object? id) {
    if (id is! num) return null;
    for (final group in groups.value) {
      if (group.id == id.toInt()) return group;
    }
    return null;
  }

  /// The badge colour slot (0 to 3) of [group], by its place in the list.
  static int slotOf(AgeGroup group) {
    final index = groups.value.indexWhere((g) => g.id == group.id);
    return (index < 0 ? group.position : index).clamp(0, 3);
  }

  @visibleForTesting
  static void reset([List<AgeGroup> value = const []]) {
    groups.value = value;
    _loading = null;
    _loadedFor = null;
  }
}
