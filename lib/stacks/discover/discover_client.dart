import 'package:flutter/foundation.dart';

import '../../services/api_service.dart';
import '../releases/new_releases.dart';

/// What the account may do on Discover, asked when the page opens.
class DiscoverAccess {
  /// Coming soon from followed authors and series.
  final bool releases;

  /// Suggestions from outside the library: allowed, and turned on by an admin.
  final bool suggestions;

  /// The sites those come from, `audible` and `goodreads`.
  final List<String> sources;
  final bool canRequest;

  /// The reader agreed to book details being sent to the sites.
  final bool acknowledged;

  /// What one tap on Request asks for, or null when the server only decides then.
  final List<String>? defaultFormats;

  /// The server takes no other format than the default.
  final bool formatLocked;

  const DiscoverAccess({
    this.releases = false,
    this.suggestions = false,
    this.sources = const [],
    this.canRequest = false,
    this.acknowledged = false,
    this.defaultFormats,
    this.formatLocked = false,
  });

  /// Whether Coming soon can be shown at all. Without New Releases it is
  /// Discover's own list, whose dates come from Audible alone.
  bool get soon => releases || (suggestions && sources.contains('audible'));
}

/// The server calls Discover makes, so its screens can be tried with made-up answers.
abstract class DiscoverClient {
  NewReleasesClient get releases;
  Future<DiscoverAccess> access();
  Future<void> acknowledge();
  Future<Map<String, dynamic>> list(String path, Map<String, String> query);
  Future<Map<String, dynamic>> saved(int offset);
  Future<int> savedCount();
  Future<List<dynamic>> mutes();
  Future<List<dynamic>> seedExclusions();

  /// Saves a choice under `saved`, `dismissal`, `mute` or `seed-exclusion`.
  Future<void> put(String path, Map<String, dynamic> change);
  Future<Map<String, dynamic>> request(Map<String, dynamic> payload);
  Future<Map<String, dynamic>> cancelRequests(List<int> requestIds);
  Future<Map<String, dynamic>> requested(int offset);
  Future<Map<String, dynamic>> hidden(int offset);
  Future<void> restoreHidden(String key);
  Future<void> restoreAllHidden();
  Future<Map<String, dynamic>> releaseDetails(int releaseId);
  Future<List<dynamic>> availability(List<Map<String, dynamic>> items);
  Future<({List<dynamic> collections, List<dynamic> scopes})> seeds();
  Future<List<dynamic>> searchBooks(String query);
}

class BookOrbitDiscoverClient implements DiscoverClient {
  final BookOrbitApiService api;
  const BookOrbitDiscoverClient(this.api);

  @override
  NewReleasesClient get releases => BookOrbitNewReleasesClient(api);

  @override
  Future<DiscoverAccess> access() async {
    Object? unknown;
    final (releases, status, requests) = await (
      api.stacksNewReleasesAvailable(),
      api.stacksDiscoverStatus().then<Map<String, dynamic>?>((s) => s, onError: (Object e) {
        unknown = e;
        return null;
      }),
      api.bookRequestAccess(),
    ).wait;
    if (unknown case final e?) {
      debugPrint('[Stacks] discover status: $e');
      // Coming soon works without it. With nothing else to show, the page offers to try again.
      if (!releases) throw e;
    }
    final suggestions = status?['enabled'] == true;
    final (acknowledged, policy) = await (
      suggestions ? _acknowledged() : Future.value(false),
      requests.canRequest ? api.stacksRequestFormatPolicy() : Future.value(null),
    ).wait;
    return DiscoverAccess(
      releases: releases,
      suggestions: suggestions,
      sources: [for (final s in (status?['sources'] as List? ?? const [])) '$s'],
      canRequest: requests.canRequest,
      acknowledged: acknowledged,
      defaultFormats: switch (policy?.defaultFormat) {
        null => null,
        'pair' => const ['ebook', 'audiobook'],
        final one => [one],
      },
      formatLocked: policy?.defaultFormat != null && policy!.locked,
    );
  }

  /// Not knowing only means asking the reader once more.
  Future<bool> _acknowledged() async {
    try {
      return await api.stacksDiscoverAcknowledged();
    } catch (e) {
      debugPrint('[Stacks] discover notice: $e');
      return false;
    }
  }

  @override
  Future<void> acknowledge() => api.stacksAcknowledgeDiscover();
  @override
  Future<Map<String, dynamic>> list(String path, Map<String, String> query) => api.stacksDiscoverList(path, query);
  @override
  Future<Map<String, dynamic>> saved(int offset) => api.stacksDiscoverList('saved', {'offset': '$offset'});
  @override
  Future<int> savedCount() async => ((await api.stacksDiscoverGet('saved/count') as Map)['total'] as num).toInt();
  @override
  Future<List<dynamic>> mutes() async => await api.stacksDiscoverGet('mutes') as List<dynamic>;
  @override
  Future<List<dynamic>> seedExclusions() async => await api.stacksDiscoverGet('seed-exclusions') as List<dynamic>;
  @override
  Future<void> put(String path, Map<String, dynamic> change) => api.stacksDiscoverPut(path, change);
  @override
  Future<Map<String, dynamic>> request(Map<String, dynamic> payload) => api.stacksHubRequest(payload);
  @override
  Future<Map<String, dynamic>> cancelRequests(List<int> requestIds) => api.stacksHubCancel(requestIds);
  @override
  Future<Map<String, dynamic>> requested(int offset) => api.stacksHubPage('requests', offset);
  @override
  Future<Map<String, dynamic>> hidden(int offset) => api.stacksHubPage('hidden', offset);
  @override
  Future<void> restoreHidden(String key) => api.stacksHubRestoreHidden(key);
  @override
  Future<void> restoreAllHidden() => api.stacksHubRestoreAllHidden();
  @override
  Future<Map<String, dynamic>> releaseDetails(int releaseId) => api.stacksReleaseDetails(releaseId);
  @override
  Future<List<dynamic>> availability(List<Map<String, dynamic>> items) => api.stacksRequestAvailability(items);
  @override
  Future<({List<dynamic> collections, List<dynamic> scopes})> seeds() => api.stacksDiscoverSeeds();
  @override
  Future<List<dynamic>> searchBooks(String query) => api.stacksSearchBooks(query);
}
