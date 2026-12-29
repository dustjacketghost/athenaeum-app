part of 'api_service.dart';

/// Dawson's Stacks: personal ratings (stars out of 5 in eighth-star steps)
/// and the reader's rating scale (`five` or `ten`).
extension StacksRatingApi on BookOrbitApiService {
  /// The caller's rating of a book in stars out of 5, or null when unrated.
  Future<double?> stacksPersonalRating(int bookId) => _stacks(() async {
        final book = await _boGet('/books/$bookId') as Map<String, dynamic>;
        final value = book['ratingExact'] ?? book['rating'];
        return value is num ? value.toDouble() : null;
      });

  /// `ten` when the reader rates out of 10 on the website, otherwise `five`.
  Future<String> stacksRatingScale() async {
    try {
      final me = await _boGet('/auth/me') as Map<String, dynamic>;
      return (me['settings'] as Map?)?['ratingScale'] == 'ten' ? 'ten' : 'five';
    } catch (e) {
      debugPrint('[Stacks] rating scale: $e');
      return 'five';
    }
  }

  /// Like [stacksRatingScale], but null when the server can't be reached.
  Future<String?> stacksRatingScaleOrNull() async => (await stacksRatingSettingsOrNull())?.scale;

  /// The rating scale and the CAWPILE switch, or null when the server can't
  /// be reached.
  Future<({String scale, bool cawpile})?> stacksRatingSettingsOrNull() async {
    try {
      final me = await _boGet('/auth/me') as Map<String, dynamic>;
      final settings = me['settings'] as Map?;
      return (
        scale: settings?['ratingScale'] == 'ten' ? 'ten' : 'five',
        cawpile: settings?['cawpileRatings'] == true,
      );
    } catch (e) {
      debugPrint('[Stacks] rating scale: $e');
      return null;
    }
  }

  /// Saves [stars] (0.125 to 5 in 0.125 steps), or clears the rating with null.
  Future<void> stacksSetPersonalRating(int bookId, double? stars) =>
      _stacks(() async => await _boPatch('/books/$bookId/personal-rating', {'rating': stars}));
}

/// CAWPILE: seven 1-10 scores that set a book's stars (website feature
/// `cawpile-ratings`). Off unless the reader turned it on in the website's
/// settings.
extension StacksCawpileApi on BookOrbitApiService {
  /// Whether the reader turned on "CAWPILE ratings". Absent means off.
  Future<bool> stacksCawpileEnabled() => _stacks(() async {
        final me = await _boGet('/auth/me') as Map<String, dynamic>;
        return (me['settings'] as Map?)?['cawpileRatings'] == true;
      });

  /// Saves the scores; answers the book as `GET /books/:id` does.
  Future<Map<String, dynamic>> stacksSaveCawpile(int bookId, String variant, Map<String, int> scores) =>
      _stacks(() async => await _boPut('/books/$bookId/cawpile', {'variant': variant, 'scores': scores})
          as Map<String, dynamic>);

  /// Removes the scores and keeps the stars; answers the book.
  Future<Map<String, dynamic>> stacksRemoveCawpile(int bookId) =>
      _stacks(() async => await _boDelete('/books/$bookId/cawpile') as Map<String, dynamic>);
}
