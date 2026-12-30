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

  Future<Map<String, dynamic>> stacksRequestRelease(int releaseId, List<String>? formats) => _stacks(() async =>
      await _boPost('/new-releases/$releaseId/request', {if (formats != null) 'formats': formats}) as Map<String, dynamic>);

  /// [settings] holds `retentionDays` and/or `delivery` (null follows the server default).
  Future<Map<String, dynamic>> stacksSaveReleaseSettings(Map<String, dynamic> settings) =>
      _stacks(() async => await _boPut('/new-releases/settings', settings) as Map<String, dynamic>);

  /// The server's "Amazon links" store, for Amazon badges. amazon.com when it can't be read.
  Future<String> stacksAmazonDomain() async {
    try {
      final res = await _boGet('/metadata-preferences/provider-links');
      final domain = res is Map ? res['amazonDomain'] : null;
      return domain is String && domain.trim().isNotEmpty ? domain.trim() : 'amazon.com';
    } catch (e) {
      debugPrint('[Stacks] amazon domain: $e');
      return 'amazon.com';
    }
  }

  Future<bool> stacksCanRequestBooks() async {
    try {
      return await _can('book_request_access');
    } catch (e) {
      debugPrint('[Stacks] book request access: $e');
      return false;
    }
  }

  /// Every book of a series and where each stands for this user (the series pop-up).
  /// The ids are of a book in it, for sites that name the series differently.
  Future<Map<String, dynamic>> stacksSeriesBooks(String name,
          {String? author, List<String> hardcoverIds = const [], List<String> audibleAsins = const []}) =>
      _stacks(() async => await _boGet(
          '/new-releases/series-books',
          {
            'name': name,
            if (author != null && author.isNotEmpty) 'author': author,
            if (hardcoverIds.isNotEmpty) 'hardcoverIds': hardcoverIds.join(','),
            if (audibleAsins.isNotEmpty) 'audibleAsins': audibleAsins.join(','),
          },
          const Duration(seconds: 60)) as Map<String, dynamic>);

  Future<Map<String, dynamic>> stacksRequestSeriesBooks(String name, String? author, List<String> keys,
          {List<String> hardcoverIds = const [], List<String> audibleAsins = const []}) =>
      _stacks(() async => await _boPost('/new-releases/series-books/request', {
            'name': name,
            if (author != null && author.isNotEmpty) 'author': author,
            if (hardcoverIds.isNotEmpty) 'hardcoverIds': hardcoverIds,
            if (audibleAsins.isNotEmpty) 'audibleAsins': audibleAsins,
            'keys': keys,
          }, const Duration(seconds: 60)) as Map<String, dynamic>);

  /// The follow for one author or series, or null when not followed.
  Future<Map<String, dynamic>?> stacksFindFollow(String kind, String name) => _stacks(() async {
        final res = await _boGet('/new-releases/follows/find', {'kind': kind, 'name': name}) as Map<String, dynamic>;
        return res['follow'] as Map<String, dynamic>?;
      });

  Future<Map<String, dynamic>> stacksFollow(String kind, String name,
          {int? authorId,
          int? seriesId,
          String? author,
          bool autoRequest = false,
          List<String> hardcoverIds = const [],
          List<String> audibleAsins = const []}) =>
      _stacks(() async => await _boPost('/new-releases/follows', {
            'kind': kind,
            'name': name,
            if (authorId != null) 'authorId': authorId,
            if (seriesId != null) 'seriesId': seriesId,
            if (author != null && author.isNotEmpty) 'author': author,
            if (autoRequest) 'autoRequest': true,
            if (hardcoverIds.isNotEmpty) 'hardcoverIds': hardcoverIds,
            if (audibleAsins.isNotEmpty) 'audibleAsins': audibleAsins,
          }) as Map<String, dynamic>);

  /// Whether the new books of one followed series are requested for this user.
  Future<Map<String, dynamic>> stacksSetFollowAutoRequest(int followId, bool autoRequest) => _stacks(() async =>
      await _boPut('/new-releases/follows/$followId', {'autoRequest': autoRequest}) as Map<String, dynamic>);
}
