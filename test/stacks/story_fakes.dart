import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/story/story_client.dart';

/// Made-up server answers for the story screens.
class FakeStoryClient implements StoryClient {
  final Map<int, Map<String, dynamic>> books;
  final Map<int, Map<String, dynamic>> statuses;
  final List<String> calls = [];
  Map<String, dynamic>? Function(String call)? answer;

  Map<int, Map<String, dynamic>> recaps;
  Map<int, Map<String, dynamic>> contents;
  Object? writeError;
  final Map<int, Map<String, dynamic>> writtenRecaps = {};
  int? contentError;
  Object? statusError;

  FakeStoryClient({
    this.books = const {},
    Map<int, Map<String, dynamic>>? statuses,
    this.recaps = const {},
    this.contents = const {},
  }) : statuses = statuses ?? {};

  @override
  Future<Map<String, dynamic>> book(int bookId) async {
    calls.add('book $bookId');
    return books[bookId] ?? {'id': bookId};
  }

  @override
  Future<Map<String, dynamic>> guideStatus(int bookId) async {
    calls.add('status $bookId');
    if (statusError case final e?) throw e;
    return statuses[bookId] ?? noFile;
  }

  @override
  Future<Map<String, dynamic>> guideBuild(int bookId, int? fileId, String kind) async {
    final call = 'build $bookId $fileId $kind';
    calls.add(call);
    return answer?.call(call) ?? statuses[bookId]!;
  }

  @override
  Future<Map<String, dynamic>> guideJob(int bookId, int? fileId, String action) async {
    final call = '$action $bookId $fileId';
    calls.add(call);
    return answer?.call(call) ?? statuses[bookId]!;
  }

  @override
  Future<Map<String, dynamic>> guideMatch(int bookId, int? fileId, bool use) async {
    final call = 'match $bookId $fileId $use';
    calls.add(call);
    return answer?.call(call) ?? statuses[bookId]!;
  }

  @override
  Future<Map<String, dynamic>> seriesRecap(int bookId) async {
    calls.add('recap $bookId');
    final answer = recaps[bookId];
    if (answer == null) return {'series': [], 'canWrite': false};
    // Like the server, later answers carry the recaps written since.
    for (final series in (answer['series'] as List? ?? const []).whereType<Map>()) {
      for (final book in (series['earlier'] as List? ?? const []).whereType<Map>()) {
        final written = writtenRecaps[book['bookId']];
        if (written != null) book['recap'] = written;
      }
    }
    return answer;
  }

  @override
  Future<Map<String, dynamic>> writeRecap(int bookId) async {
    calls.add('write $bookId');
    if (writeError != null) throw writeError!;
    return writtenRecaps[bookId] = {'text': 'Fresh recap of $bookId.', 'writtenAt': '2026-12-07T05:00:00Z', 'outdated': false};
  }

  @override
  Future<Map<String, dynamic>> writeStorySoFar(int bookId, int seriesId) async {
    calls.add('so far $bookId $seriesId');
    if (writeError != null) throw writeError!;
    return {'text': 'The story so far of $seriesId.', 'writtenAt': '2026-12-10T05:00:00Z', 'outdated': false, 'bookCount': 2};
  }

  @override
  Future<Map<String, dynamic>> guideContent(int bookId) async {
    calls.add('content $bookId');
    if (contentError != null) throw StacksApiException(contentError!, 'This book has no story guide yet', null);
    return contents[bookId] ?? {'bookId': bookId, 'fileId': 1, 'guide': {'sections': [], 'summaries': []}};
  }
}

const noFile = <String, dynamic>{
  'fileId': null,
  'textKey': null,
  'canManage': true,
  'build': {'allowed': false, 'reason': 'no-text-file'},
  'guide': null,
  'job': null,
};

Map<String, dynamic> status({
  int fileId = 11,
  bool canManage = true,
  Map<String, dynamic> build = const {'allowed': true},
  Map<String, dynamic>? guide,
  Map<String, dynamic>? job,
  Map<String, dynamic>? estimate,
}) =>
    {
      'fileId': fileId,
      'textKey': 'k',
      'canManage': canManage,
      'build': build,
      'guide': guide,
      'job': job,
      'estimate': ?estimate,
    };

const readyGuide = <String, dynamic>{
  'builtAt': '2026-12-06T18:00:00Z',
  'coverage': 1,
  'format': 1,
  'outdated': false,
  'modelsChanged': false,
  'counts': {'people': 42, 'places': 12, 'terms': 9, 'ties': 61, 'summaries': 38},
};
