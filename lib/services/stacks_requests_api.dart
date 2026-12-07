part of 'api_service.dart';

/// Dawson's Stacks: the fork's book request extras (tracking status, whether
/// automatic downloads are on).
extension StacksRequestsApi on BookOrbitApiService {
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
