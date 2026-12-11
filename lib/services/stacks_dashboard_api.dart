part of 'api_service.dart';

/// Athenaeum: the website dashboard's widget cards in one request
/// (`POST /dashboard/widgets/batch`, the route the website itself uses; the
/// single-widget routes ask for App Attest). lib/stacks/home parses the answer.
extension StacksDashboardApi on BookOrbitApiService {
  Future<Map<String, dynamic>> stacksDashboardWidgets(Iterable<String> widgetIds) async {
    final ids = widgetIds.toSet().toList();
    if (ids.isEmpty) return const {'items': <dynamic>[]};
    return _stacks(() async => await _boPost('/dashboard/widgets/batch', {'widgets': ids}) as Map<String, dynamic>);
  }

  /// The signed-in person's full name and username, for the greeting.
  Future<({String? name, String? username})> stacksGreetingNames() => _stacks(() async {
        final me = await _boGet('/auth/me') as Map<String, dynamic>;
        return (name: me['name'] as String?, username: me['username'] as String?);
      });

  /// Saves the yearly reading goal where the website keeps it. The server
  /// replaces `dashboardConfig` whole, so the rest of it is read and sent back.
  Future<void> stacksSaveReadingGoal(int books) => _stacks(() async {
        final me = await _boGet('/auth/me') as Map<String, dynamic>;
        final settings = me['settings'];
        final current = settings is Map ? settings['dashboardConfig'] : null;
        final config = <String, dynamic>{if (current is Map) ...Map<String, dynamic>.from(current), 'readingGoal': books};
        await _boPatch('/users/me/settings', {
          'settings': {'dashboardConfig': config},
        });
      });
}
