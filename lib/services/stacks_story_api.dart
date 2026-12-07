part of 'api_service.dart';

/// Dawson's Stacks: the fork's story guide and recap routes. Answers are raw
/// JSON; lib/stacks/story parses them.
class StacksApiException implements Exception {
  final int status;
  final String? message;
  final Object? body;
  const StacksApiException(this.status, this.message, this.body);
  @override
  String toString() => 'Story HTTP $status: ${message ?? ''}';
}

extension StacksStoryApi on BookOrbitApiService {
  Future<T> _stacks<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on _BoHttpError catch (e) {
      Object? body;
      try {
        body = jsonDecode(e.body);
      } catch (_) {}
      throw StacksApiException(e.status, e.serverMessage, body);
    }
  }

  /// `GET /books/:id`, the raw book as BookOrbit sends it.
  Future<Map<String, dynamic>> stacksBook(int bookId) =>
      _stacks(() async => await _boGet('/books/$bookId') as Map<String, dynamic>);

  Future<Map<String, dynamic>> stacksStoryGuideStatus(int bookId, {int? fileId}) => _stacks(() async =>
      await _boGet('/books/$bookId/story-guide', fileId == null ? null : {'fileId': fileId}) as Map<String, dynamic>);

  /// Build, update or rebuild. A refusal (409) still answers with the status.
  Future<Map<String, dynamic>> stacksStoryGuideBuild(int bookId, int? fileId, String kind) => _stacks(() async =>
      await _boPost('/books/$bookId/story-guide', {if (fileId != null) 'fileId': fileId, 'kind': kind})
          as Map<String, dynamic>);

  /// `retry` (Try again, Continue, Resume) or `cancel` (Cancel build, Dismiss).
  Future<Map<String, dynamic>> stacksStoryGuideJob(int bookId, int? fileId, String action) => _stacks(() async =>
      await _boPost('/books/$bookId/story-guide/$action', {if (fileId != null) 'fileId': fileId})
          as Map<String, dynamic>);

  Future<Map<String, dynamic>> stacksStoryGuideMatch(int bookId, int? fileId, bool use) => _stacks(() async =>
      await _boPost('/books/$bookId/story-guide/match', {if (fileId != null) 'fileId': fileId, 'use': use})
          as Map<String, dynamic>);

  /// `GET /books/:id/series-recap`: earlier books of each series, with recaps.
  Future<Map<String, dynamic>> stacksSeriesRecap(int bookId) =>
      _stacks(() async => await _boGet('/books/$bookId/series-recap') as Map<String, dynamic>);

  /// `POST /books/:id/story-recap`: writes the book's recap from its guide.
  Future<Map<String, dynamic>> stacksWriteRecap(int bookId) =>
      _stacks(() async => await _boPost('/books/$bookId/story-recap', const {}, const Duration(minutes: 3)) as Map<String, dynamic>);

  /// `GET /books/:id/story-guide/content`: the whole guide, from this book or a linked edition.
  Future<Map<String, dynamic>> stacksStoryGuideContent(int bookId) =>
      _stacks(() async => await _boGet('/books/$bookId/story-guide/content') as Map<String, dynamic>);
}
