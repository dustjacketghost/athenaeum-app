part of 'api_service.dart';

/// Athenaeum: website settings changed from the app. The account's own
/// settings (rating scale, CAWPILE, requests, sharing) are shared with the
/// website, so a change here shows there too.
extension StacksAccountSettingsApi on BookOrbitApiService {
  /// The account's settings straight from the server, never the cached copy.
  Future<Map<String, dynamic>> stacksAccountSettings() => _mySettings(fresh: true);

  /// Saves only the given keys: the server merges them into the account's
  /// settings and keeps the rest.
  Future<void> stacksSaveAccountSettings(Map<String, dynamic> changes) => _stacks(() async {
    await _boPatch('/users/me/settings', {'settings': changes});
    BookOrbitApiService._recent.remove(_key('auth-me'));
    if (changes['showBookRequests'] is bool) _showBookRequests = changes['showBookRequests'] as bool;
  });

  /// Whether this account may make book requests at all, shown or hidden.
  Future<bool> stacksMayRequestBooks() => _can('book_request_access');

  /// The language new requests ask for, as a two-letter code; null for
  /// whatever the chosen edition is in.
  Future<String?> stacksRequestLanguage() => _stacks(() async {
    final res = await _boGet('/user-preferences/book-requests') as Map<String, dynamic>;
    final code = (res['settings'] as Map?)?['defaultLanguage'];
    return code is String && code.isNotEmpty ? code : null;
  });

  Future<void> stacksSetRequestLanguage(String? code) => _stacks(() async {
    await _boPut('/user-preferences/book-requests', {
      'settings': {'defaultLanguage': code},
    });
    BookOrbitApiService._recent.remove(_key('request-language'));
  });

  /// Adds the account's request language to a request that names none, as
  /// the website's request form does.
  Future<Map<String, dynamic>> _withRequestLanguage(Map<String, dynamic> body) async {
    if (body['language'] != null) return body;
    try {
      final code = await _cached('request-language', const Duration(minutes: 5), stacksRequestLanguage);
      return code == null ? body : {...body, 'language': code};
    } catch (e) {
      debugPrint('[Stacks] request language: $e');
      return body;
    }
  }

  /// `private`, `summary` or `detailed`: what admins may see of this
  /// account's reading.
  Future<String> stacksReadingSharing() => _stacks(() async {
    final res = await _boGet('/reading-insights-sharing/me') as Map<String, dynamic>;
    return '${res['sharingLevel'] ?? 'private'}';
  });

  Future<void> stacksSetReadingSharing(String level) =>
      _stacks(() async => await _boPatch('/reading-insights-sharing/me', {'sharingLevel': level}));

  /// One person's monthly AI limit and what they spent this month.
  Future<Map<String, dynamic>> stacksAdminAiAllowance(int userId) =>
      _admin(() async => await _boGet('/users/$userId/ai-allowance') as Map<String, dynamic>);

  /// Null clears the saved limit, which puts the person back at $0.
  Future<Map<String, dynamic>> stacksAdminSetAiAllowance(int userId, double? dollars) => _admin(
    () async => await _boPut('/users/$userId/ai-allowance', {'monthlyLimit': dollars}) as Map<String, dynamic>,
  );

  /// The server's AI settings: each feature's switch and limits, and the
  /// whole server's monthly budget.
  Future<Map<String, dynamic>> stacksAdminAiSettings() =>
      _admin(() async => await _boGet('/admin/ai/settings') as Map<String, dynamic>);

  Future<Map<String, dynamic>> stacksAdminSetAiFeature(String feature, Map<String, dynamic> changes) =>
      _admin(() async => await _boPut('/admin/ai/settings/features/$feature', changes) as Map<String, dynamic>);

  /// Null for no budget.
  Future<Map<String, dynamic>> stacksAdminSetAiBudget(double? dollars) =>
      _admin(() async => await _boPut('/admin/ai/settings/budget', {'monthlyBudget': dollars}) as Map<String, dynamic>);
}
