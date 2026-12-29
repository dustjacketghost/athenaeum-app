part of 'api_service.dart';

/// Dawson's Stacks: the fork's book request extras (tracking status, whether
/// automatic downloads are on).
extension StacksRequestsApi on BookOrbitApiService {
  /// What a request sends: the account's language when it names none, and a
  /// whole series number for a server older than `book-request-decimal-series`,
  /// which refuses book 6.5.
  Future<Map<String, dynamic>> _requestBody(Map<String, dynamic> request) async {
    final body = await _withRequestLanguage(request);
    final index = body['seriesIndex'];
    if (index is! num || index == index.truncate()) return body;
    final features = await _features();
    return features.contains('book-request-decimal-series') ? body : {...body, 'seriesIndex': index.truncate()};
  }

  /// Whether the server grabs releases by itself. Unknown reads as off.
  Future<bool> stacksAutomaticDownloads() async {
    try {
      final res = await _boGet('/book-requests/source-status');
      return res is Map && res['autoGrabEnabled'] == true;
    } catch (e) {
      debugPrint('[Stacks] request source status: $e');
      return false;
    }
  }

  /// How many of the account's own requests are still waiting or on their way.
  /// Null when the server could not say.
  Future<int?> stacksOpenRequestCount() async {
    Future<int> total(String view) async {
      final res = await _boGet('/book-requests', {'view': view, 'page': '1', 'limit': '1'});
      return ((res as Map)['total'] as num).toInt();
    }

    try {
      final (waiting, moving) = await (total('needs_action'), total('in_progress')).wait;
      return waiting + moving;
    } catch (e) {
      debugPrint('[Stacks] open request count: $e');
      return null;
    }
  }

  /// Sets a request's tracking status: one of the statuses, null to clear it,
  /// or `auto` to follow the release date. Answers the request as it stands.
  Future<BookRequest?> stacksSetTrackingStatus(int id, String? choice) async {
    try {
      final res = await _boPost('/book-requests/$id/tracking-status', {'trackingStatus': choice});
      return res is Map && res['id'] is num ? BookRequest(Map<String, dynamic>.from(res)) : null;
    } catch (e) {
      debugPrint('[Stacks] tracking status for request $id: $e');
      return null;
    }
  }

  /// Asks the book sites for a request's release date now. The server waits
  /// for the slowest one, so this allows longer than other calls.
  Future<BookRequest?> stacksCheckRelease(int id) async {
    try {
      final res = await _boPost('/book-requests/$id/release-check', null, const Duration(seconds: 70));
      return res is Map && res['id'] is num ? BookRequest(Map<String, dynamic>.from(res)) : null;
    } catch (e) {
      debugPrint('[Stacks] release check for request $id: $e');
      return null;
    }
  }

  /// The server's default request format and whether it is locked. Unknown
  /// reads as no default.
  Future<RequestFormatPolicy> stacksRequestFormatPolicy() async {
    try {
      return RequestFormatPolicy.fromJson(await _boGet('/book-requests/format-policy'));
    } catch (e) {
      debugPrint('[Stacks] request format policy: $e');
      return RequestFormatPolicy.none;
    }
  }
}
