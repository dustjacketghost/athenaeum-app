part of 'api_service.dart';

/// Athenaeum: the fork server's Year in Review (`GET /year-review/:year`,
/// upstream's mobile answer without App Attest). lib/stacks/year_review parses it.
extension StacksYearReviewApi on BookOrbitApiService {
  Future<Map<String, dynamic>> stacksYearReview(int year) =>
      _stacks(() async => await _boGet('/year-review/$year') as Map<String, dynamic>);

  /// An author's portrait, through the same media proxy as covers.
  String stacksAuthorPhotoUrl(int authorId) =>
      BookOrbitMediaProxy.instance.urlFor('/api/v1/authors/$authorId/thumbnail');
}
