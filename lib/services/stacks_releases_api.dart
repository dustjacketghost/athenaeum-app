part of 'api_service.dart';

/// Dawson's Stacks: the fork's New Releases routes (books not out yet from
/// followed authors and series). Answers are raw JSON; lib/stacks/releases
/// parses them.
extension StacksReleasesApi on BookOrbitApiService {
  Future<bool> stacksNewReleasesAvailable() async {
    try {
      return await _can('new_releases_access');
    } catch (e) {
      debugPrint('[Stacks] new releases access: $e');
      return false;
    }
  }

  Future<Map<String, dynamic>> stacksNewReleases({bool includeHidden = false}) => _stacks(() async =>
      await _boGet('/new-releases', includeHidden ? {'hidden': 'true'} : null) as Map<String, dynamic>);

  Future<Map<String, dynamic>> stacksReleaseFollows(
          {String? kind, String? search, int offset = 0, int limit = 50}) =>
      _stacks(() async => await _boGet('/new-releases/follows', {
            if (kind != null) 'kind': kind,
            if (search != null && search.isNotEmpty) 'search': search,
            if (offset > 0) 'offset': '$offset',
            'limit': '$limit',
          }) as Map<String, dynamic>);

  Future<Map<String, dynamic>> stacksFollowAll(String kind, {bool includeUnfollowed = false}) =>
      _stacks(() async => await _boPost('/new-releases/follows/all',
          {'kind': kind, if (includeUnfollowed) 'includeUnfollowed': true}) as Map<String, dynamic>);

  Future<void> stacksUnfollowRelease(int followId) =>
      _stacks(() async => await _boDelete('/new-releases/follows/$followId'));

  Future<void> stacksSetReleaseHidden(int releaseId, bool hidden) =>
      _stacks(() async => await _boPut('/new-releases/$releaseId/state', {'state': hidden ? 'dismissed' : null}));

  Future<Map<String, dynamic>> stacksRequestRelease(int releaseId, List<String> formats) => _stacks(() async =>
      await _boPost('/new-releases/$releaseId/request', {'formats': formats}) as Map<String, dynamic>);

  /// [settings] holds `retentionDays` and/or `delivery` (null follows the server default).
  Future<Map<String, dynamic>> stacksSaveReleaseSettings(Map<String, dynamic> settings) =>
      _stacks(() async => await _boPut('/new-releases/settings', settings) as Map<String, dynamic>);
}
