import '../../services/api_service.dart';

/// The server calls the story features make, so screens can be tried with
/// made-up answers.
abstract class StoryClient {
  Future<Map<String, dynamic>> book(int bookId);
  Future<Map<String, dynamic>> guideStatus(int bookId);
  Future<Map<String, dynamic>> guideBuild(int bookId, int? fileId, String kind);

  /// [action] is `retry` or `cancel`.
  Future<Map<String, dynamic>> guideJob(int bookId, int? fileId, String action);
  Future<Map<String, dynamic>> guideMatch(int bookId, int? fileId, bool use);
  Future<Map<String, dynamic>> seriesRecap(int bookId);
  Future<Map<String, dynamic>> writeRecap(int bookId);
  Future<Map<String, dynamic>> writeStorySoFar(int bookId, int seriesId);
  Future<Map<String, dynamic>> guideContent(int bookId);
}

class BookOrbitStoryClient implements StoryClient {
  final BookOrbitApiService api;
  const BookOrbitStoryClient(this.api);

  @override
  Future<Map<String, dynamic>> book(int bookId) => api.stacksBook(bookId);
  @override
  Future<Map<String, dynamic>> guideStatus(int bookId) => api.stacksStoryGuideStatus(bookId);
  @override
  Future<Map<String, dynamic>> guideBuild(int bookId, int? fileId, String kind) =>
      api.stacksStoryGuideBuild(bookId, fileId, kind);
  @override
  Future<Map<String, dynamic>> guideJob(int bookId, int? fileId, String action) =>
      api.stacksStoryGuideJob(bookId, fileId, action);
  @override
  Future<Map<String, dynamic>> guideMatch(int bookId, int? fileId, bool use) =>
      api.stacksStoryGuideMatch(bookId, fileId, use);
  @override
  Future<Map<String, dynamic>> seriesRecap(int bookId) => api.stacksSeriesRecap(bookId);
  @override
  Future<Map<String, dynamic>> writeRecap(int bookId) => api.stacksWriteRecap(bookId);
  @override
  Future<Map<String, dynamic>> writeStorySoFar(int bookId, int seriesId) => api.stacksWriteStorySoFar(bookId, seriesId);
  @override
  Future<Map<String, dynamic>> guideContent(int bookId) => api.stacksStoryGuideContent(bookId);
}
