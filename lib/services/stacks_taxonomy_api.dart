part of 'api_service.dart';

/// Athenaeum: the website's age groups (Middle Grade, Young Adult, ...).
extension StacksTaxonomyApi on BookOrbitApiService {
  /// `GET /age-groups`: every age group, youngest first, with its icon and ages.
  Future<List<Map<String, dynamic>>> stacksAgeGroups() => _stacks(() async {
        final raw = await _boGet('/age-groups');
        if (raw is! List) return const <Map<String, dynamic>>[];
        return [for (final group in raw) if (group is Map) Map<String, dynamic>.from(group)];
      });
}
