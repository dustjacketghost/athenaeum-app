import 'dart:async';

import 'package:absorb/stacks/discover/discover_client.dart';
import 'package:absorb/stacks/releases/new_releases.dart';

Map<String, dynamic> release(int id, String title, String date,
        {String? ebook, String? audio, String? series, num? index, String? state, List<Map<String, Object>>? follows}) =>
    {
      'id': id,
      'title': title,
      'authors': ['Ada Lin'],
      'seriesName': series,
      'seriesIndex': index,
      'coverUrl': null,
      'ebookDate': ebook,
      'audiobookDate': audio,
      'releaseDate': date,
      'matchedFollows': follows ?? [{'id': 7, 'kind': 'author', 'name': 'Ada Lin'}],
      'state': state,
      'workKey': 'work-$id',
      'authorLinks': [],
      'seriesId': null,
      'providerIds': {},
      'isbn13': null,
    };

Map<String, dynamic> overview(List<Map<String, dynamic>> items, {bool sources = true, int authors = 3, int series = 2}) => {
      'items': items,
      'followCounts': {'author': authors, 'series': series},
      'sources': {'hardcover': sources, 'audible': false, 'google': false},
      'server': {'defaultFormat': 'both', 'defaultDelivery': 'suggest', 'language': 'en', 'languageStrict': false},
      'user': {'delivery': null, 'retentionDays': 30},
      'effectiveDelivery': 'suggest',
      'lastCheckedAt': '2026-12-06T10:00:00Z',
      'checking': false,
      'pendingChecks': 0,
    };

class FakeReleases implements NewReleasesClient {
  Map<String, dynamic> answer;
  final calls = <String>[];
  bool failAutoRequest = false;
  bool failOverview = false;
  Completer<void>? holdFollows;
  Map<String, dynamic> followAllAnswer = {'added': 4, 'skipped': 0, 'skippedNames': []};
  FakeReleases(this.answer);

  @override
  Future<Map<String, dynamic>> overview({bool includeHidden = false}) async {
    calls.add('overview hidden=$includeHidden');
    if (failOverview) throw Exception('offline');
    return answer;
  }

  @override
  Future<Map<String, dynamic>> follows({String? kind, String? search, int offset = 0, int limit = 50}) async {
    calls.add('follows kind=$kind search=$search offset=$offset');
    final all = [
      {'id': 7, 'kind': 'author', 'name': 'Ada Lin', 'authorHint': null},
      {'id': 8, 'kind': 'series', 'name': 'Salt Road', 'authorHint': 'Ada Lin'},
    ].where((f) => kind == null || f['kind'] == kind).toList();
    await holdFollows?.future;
    return {'items': all, 'total': all.length};
  }

  @override
  Future<Map<String, dynamic>> followAll(String kind, {bool includeUnfollowed = false}) async {
    calls.add('followAll $kind again=$includeUnfollowed');
    return includeUnfollowed ? {'added': 2, 'skipped': 0, 'skippedNames': []} : followAllAnswer;
  }

  @override
  Future<void> unfollow(int followId) async => calls.add('unfollow $followId');

  @override
  Future<Map<String, dynamic>> setAutoRequest(int followId, bool autoRequest) async {
    calls.add('auto $followId $autoRequest');
    if (failAutoRequest) throw Exception('offline');
    return {'id': followId, 'kind': 'series', 'name': 'Salt Road', 'authorHint': 'Ada Lin', 'autoRequest': autoRequest};
  }

  @override
  Future<void> setHidden(int releaseId, bool hidden) async => calls.add('hide $releaseId $hidden');

  @override
  Future<Map<String, dynamic>> request(int releaseId, List<String>? formats) async {
    calls.add('request $releaseId ${formats?.join('+')}');
    return {'requested': formats ?? ['ebook', 'audiobook'], 'requestIds': [90 + releaseId]};
  }

  @override
  Future<Map<String, dynamic>> saveSettings(Map<String, dynamic> settings) async {
    calls.add('settings $settings');
    return {'delivery': settings['delivery'], 'retentionDays': settings['retentionDays'] ?? 30};
  }

  @override
  Future<void> follow(String kind, String name, {int? authorId, int? seriesId}) async =>
      calls.add('follow $kind $name author=$authorId series=$seriesId');

  @override
  Future<String> amazonDomain() async => 'amazon.co.uk';
}

Map<String, dynamic> suggestion(String key, String title,
        {String source = 'audible',
        List<String> authors = const ['Ada Lin'],
        String? series,
        String? index,
        double? rating,
        double score = 1,
        int? reason,
        String? date,
        String? description}) =>
    {
      'workKey': key,
      'title': title,
      'authors': authors,
      'seriesName': series,
      'seriesIndex': index,
      'coverUrl': null,
      'coverShape': source == 'audible' ? 'square' : 'portrait',
      'links': [
        {'source': source, 'id': '$source-$key', 'url': 'https://example.test/$key'}
      ],
      'ratings': [
        if (rating != null) {'source': source, 'rating': rating, 'count': 1200}
      ],
      'reasons': [
        if (reason != null) {'bookId': reason, 'title': 'Library book $reason', 'kind': 'favorite'}
      ],
      'score': score,
      'sourceScores': {source: score},
      'releaseDate': date,
      'description': description,
    };

/// Answers Discover's calls from memory and notes each one down.
class FakeDiscover implements DiscoverClient {
  @override
  final FakeReleases releases;
  DiscoverAccess allowed;
  FakeDiscover({FakeReleases? releases, this.allowed = const DiscoverAccess()})
      : releases = releases ?? FakeReleases(overview(const []));

  final calls = <String>[];

  /// By path; a missing one answers with nothing saved.
  final lists = <String, List<Map<String, dynamic>>>{};
  Map<String, dynamic> requestAnswer = {
    'outcome': 'requested',
    'requested': ['ebook', 'audiobook'],
    'requestIds': [1, 2],
  };
  List<Map<String, dynamic>> requestedBooks = [];
  List<Map<String, dynamic>> hiddenBooks = [];
  List<Map<String, dynamic>> savedBooks = [];
  List<Map<String, dynamic>> mutedNames = [];
  List<Map<String, dynamic>> excluded = [];
  Set<String> askedFor = {};
  bool failPut = false;
  bool failAccess = false;
  bool failSearch = false;
  bool failMutes = false;
  bool failCancel = false;

  /// Holds these answers back until completed.
  Completer<void>? holdPut;
  Completer<void>? holdAvailability;

  @override
  Future<DiscoverAccess> access() async {
    if (failAccess) throw Exception('offline');
    return allowed;
  }

  @override
  Future<void> acknowledge() async => calls.add('acknowledge');

  @override
  Future<Map<String, dynamic>> list(String path, Map<String, String> query) async {
    calls.add('list $path ${query.entries.map((e) => '${e.key}=${e.value}').join('&')}'.trim());
    final pages = lists[path];
    if (query['cached'] == 'true' || pages == null || pages.isEmpty) return {'outcome': 'empty', 'suggestions': []};
    return pages.length == 1 ? pages.first : pages.removeAt(0);
  }

  @override
  Future<Map<String, dynamic>> saved(int offset) async => {'works': savedBooks, 'nextOffset': null};
  @override
  Future<int> savedCount() async => savedBooks.length;
  @override
  Future<List<dynamic>> mutes() async => failMutes ? throw Exception('offline') : mutedNames;
  @override
  Future<List<dynamic>> seedExclusions() async => excluded;

  @override
  Future<void> put(String path, Map<String, dynamic> change) async {
    calls.add('put $path ${{...change}..remove('work')}');
    final failing = failPut;
    await holdPut?.future;
    if (failing) throw Exception('offline');
  }

  @override
  Future<Map<String, dynamic>> request(Map<String, dynamic> payload) async {
    calls.add('request ${(payload['work'] as Map)['title']} ${(payload['formats'] as List?)?.join('+')} ${payload['libraryId']}');
    final answer = requestAnswer;
    if (payload['libraryId'] != null) {
      return {'outcome': 'requested', 'requested': payload['formats'], 'requestIds': [3]};
    }
    return answer;
  }

  @override
  Future<Map<String, dynamic>> cancelRequests(List<int> requestIds) async {
    calls.add('cancel ${requestIds.join(',')}');
    if (failCancel) throw Exception('offline');
    return {'cancelled': requestIds, 'failed': []};
  }

  @override
  Future<Map<String, dynamic>> requested(int offset) async =>
      {'books': requestedBooks, 'total': requestedBooks.length};
  @override
  Future<Map<String, dynamic>> hidden(int offset) async {
    calls.add('hidden $offset');
    final page = hiddenBooks.skip(offset).take(2).toList();
    return {
      'books': page,
      'total': hiddenBooks.length,
      if (offset + 2 < hiddenBooks.length) 'nextOffset': offset + 2,
    };
  }

  @override
  Future<void> restoreHidden(String key) async {
    calls.add('restore $key');
    hiddenBooks = [for (final b in hiddenBooks) if (b['key'] != key) b];
  }

  @override
  Future<void> restoreAllHidden() async {
    calls.add('restore all');
    hiddenBooks = [];
  }

  @override
  Future<Map<String, dynamic>> releaseDetails(int releaseId) async => {
        'description': '<p>All of the summary.</p>',
        'narrators': ['Nora Bell'],
        'durationSeconds': 34860,
      };

  @override
  Future<List<dynamic>> availability(List<Map<String, dynamic>> items) async {
    final answers = [
      for (final i in items)
        {
          'existingRequestId': askedFor.contains(i['title']) ? 5 : null,
          'alreadySubscribed': askedFor.contains(i['title']),
        },
    ];
    await holdAvailability?.future;
    return answers;
  }

  @override
  Future<({List<dynamic> collections, List<dynamic> scopes})> seeds() async => (
        collections: [
          {'id': 4, 'name': 'Cosy fantasy'}
        ],
        scopes: [
          {'id': 9, 'name': 'Five stars'}
        ],
      );

  @override
  Future<List<dynamic>> searchBooks(String query) async => failSearch ? throw Exception('offline') : [
        {'id': 21, 'title': 'Glass Harbour', 'libraryName': 'Shelf'},
        {'id': 22, 'title': 'Glass House', 'libraryName': 'Shelf'},
      ];
}
