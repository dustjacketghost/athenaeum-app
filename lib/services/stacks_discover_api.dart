part of 'api_service.dart';

/// Dawson's Stacks: the fork's Discover routes (suggestions from outside the
/// library, and what both of its shelves share: requests and hidden books).
/// Answers are raw JSON; lib/stacks/discover parses them.
extension StacksDiscoverApi on BookOrbitApiService {
  /// Whether the account can open any part of Discover: Coming soon has its
  /// own permission, the rest needs Discover turned on as well.
  Future<bool> stacksDiscoverAvailable() async => (await stacksDiscoverOpens()).any;

  /// Whether Discover opens at all, and whether it has Coming soon. Without
  /// New Releases that comes from Audible.
  Future<({bool any, bool soon})> stacksDiscoverOpens() async {
    if (await stacksNewReleasesAvailable()) return (any: true, soon: true);
    try {
      final status = await stacksDiscoverStatus();
      final on = status?['enabled'] == true;
      return (any: on, soon: on && (status?['sources'] as List? ?? const []).contains('audible'));
    } catch (e) {
      debugPrint('[Stacks] discover status: $e');
      return (any: false, soon: false);
    }
  }

  /// `{enabled, sources}`, or null for somebody who may not use suggestions.
  /// Throws when the server did not say.
  Future<Map<String, dynamic>?> stacksDiscoverStatus() async {
    if (!await _can('discover_external')) {
      return _permissions == null ? throw const StacksApiException(0, 'permissions not read', null) : null;
    }
    try {
      return await _stacks(() async => await _boGet('/discover/status') as Map<String, dynamic>);
    } on StacksApiException catch (e) {
      // Not allowed after all, or a server from before Discover.
      if (e.status == 403 || e.status == 404) return null;
      rethrow;
    }
  }

  /// Whether the reader has agreed to book details being sent to the sites.
  Future<bool> stacksDiscoverAcknowledged() async {
    final me = await _boGet('/auth/me');
    return ((me as Map)['settings'] as Map?)?['discoveryAcknowledged'] == true;
  }

  Future<void> stacksAcknowledgeDiscover() => _stacks(() async => await _boPatch('/users/me/settings', {
        'settings': {'discoveryAcknowledged': true}
      }));

  /// One page of suggestions. A site can take a while to answer the server.
  Future<Map<String, dynamic>> stacksDiscoverList(String path, Map<String, String> query) => _stacks(
      () async => await _boGet('/discover/$path', query, const Duration(seconds: 25)) as Map<String, dynamic>);

  Future<dynamic> stacksDiscoverGet(String path) => _stacks(() async => await _boGet('/discover/$path'));

  /// Saves one of the reader's choices: `saved`, `dismissal`, `mute` or `seed-exclusion`.
  Future<void> stacksDiscoverPut(String path, Map<String, dynamic> change) =>
      _stacks(() async => await _boPut('/discover/$path', change));

  Future<Map<String, dynamic>> stacksHubPage(String list, int offset) =>
      _stacks(() async => await _boGet('/discover-hub/$list', {'offset': '$offset'}) as Map<String, dynamic>);

  Future<Map<String, dynamic>> stacksHubRequest(Map<String, dynamic> payload) => _stacks(() async =>
      await _boPost('/discover-hub/requests', payload, const Duration(seconds: 30)) as Map<String, dynamic>);

  Future<Map<String, dynamic>> stacksHubCancel(List<int> requestIds) => _stacks(() async =>
      await _boPost('/discover-hub/requests/cancel', {'requestIds': requestIds}) as Map<String, dynamic>);

  Future<void> stacksHubRestoreHidden(String key) =>
      _stacks(() async => await _boPost('/discover-hub/hidden/restore', {'key': key}));

  Future<void> stacksHubRestoreAllHidden() => _stacks(() async => await _boDelete('/discover-hub/hidden'));

  /// The summary, narrators and length of a book on Coming soon.
  Future<Map<String, dynamic>> stacksReleaseDetails(int releaseId) => _stacks(() async =>
      await _boGet('/new-releases/$releaseId/details', null, const Duration(seconds: 25)) as Map<String, dynamic>);

  Future<List<dynamic>> stacksRequestAvailability(List<Map<String, dynamic>> items) =>
      _stacks(() async => await _boPost('/book-requests/availability', {'items': items}) as List<dynamic>);

  /// The reader's book collections and Smart Scopes by name, to start suggestions from.
  Future<({List<dynamic> collections, List<dynamic> scopes})> stacksDiscoverSeeds() => _stacks(() async {
        final (collections, scopes) = await (_boGet('/collections'), _bookScopes()).wait;
        return (
          collections: [
            for (final c in (collections as List<dynamic>).whereType<Map>())
              if ((c['mediaType'] ?? 'books') == 'books') c,
          ],
          scopes: scopes,
        );
      });

  Future<List<dynamic>> stacksSearchBooks(String query, {int limit = 20}) =>
      _stacks(() async => await _boGet('/books/search', {'q': query, 'limit': '$limit'}) as List<dynamic>);
}
