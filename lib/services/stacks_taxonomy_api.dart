part of 'api_service.dart';

/// Athenaeum: the website's age groups (Middle Grade, Young Adult, ...) and
/// its genre and tag lists.
extension StacksTaxonomyApi on BookOrbitApiService {
  /// `GET /age-groups`: every age group, youngest first, with its icon and ages.
  Future<List<Map<String, dynamic>>> stacksAgeGroups() => _stacks(() async {
        final raw = await _boGet('/age-groups');
        if (raw is! List) return const <Map<String, dynamic>>[];
        return [for (final group in raw) if (group is Map) Map<String, dynamic>.from(group)];
      });

  /// `GET /genre-policy`: while the genre and tag lists are on, their genres,
  /// tags and tag groups (`fromLists: true`). Any signed-in user may read it.
  Future<Map<String, dynamic>> stacksGenrePolicy() => _stacks(() async {
        final raw = await _boGet('/genre-policy');
        return raw is Map ? Map<String, dynamic>.from(raw) : const <String, dynamic>{};
      });

  /// Whether this account may add words to the genre and tag lists.
  Future<bool> stacksCanManageLists() => _can('manage_metadata_config');

  /// `POST /taxonomy-lists/words`: adds [name] to the genre or tag list
  /// ([kind] `genre` or `tag`). Answers the word as the list keeps it.
  Future<String> stacksAddListWord(String name, String kind) => _stacks(() async {
        final raw = await _boPost('/taxonomy-lists/words', {'name': name, 'kind': kind});
        final saved = raw is Map ? raw['name'] : null;
        return saved is String && saved.isNotEmpty ? saved : name;
      });
}
