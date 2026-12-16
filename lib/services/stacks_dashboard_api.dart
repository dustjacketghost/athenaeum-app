part of 'api_service.dart';

/// Athenaeum: the website dashboard's widget cards in one request
/// (`POST /dashboard/widgets/batch`, the route the website itself uses; the
/// single-widget routes ask for App Attest). lib/stacks/home parses the answer.
/// Widgets a server has only since its December 2026 update. An older server
/// turns down a whole batch over one id it does not know, so these are asked
/// for in a batch of their own.
const stacksNewerDashboardWidgets = {'pick-for-me'};

extension StacksDashboardApi on BookOrbitApiService {
  Future<Map<String, dynamic>> stacksDashboardWidgets(Iterable<String> widgetIds) async {
    final ids = widgetIds.toSet().toList();
    final older = [for (final id in ids) if (!stacksNewerDashboardWidgets.contains(id)) id];
    final newer = [for (final id in ids) if (stacksNewerDashboardWidgets.contains(id)) id];
    final parts = await Future.wait([_stacksWidgetBatch(older), _stacksNewerWidgetBatch(newer)]);
    return {
      'items': [...parts[0], ...parts[1]],
    };
  }

  Future<List<dynamic>> _stacksWidgetBatch(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final answer = await _stacks(() async => await _boPost('/dashboard/widgets/batch', {'widgets': ids}) as Map<String, dynamic>);
    return answer['items'] as List? ?? const [];
  }

  /// A 400 means the server does not know these widgets yet; any other
  /// failure costs only these widgets, never the older ones.
  Future<List<dynamic>> _stacksNewerWidgetBatch(List<String> ids) async {
    try {
      return await _stacksWidgetBatch(ids);
    } on StacksApiException catch (e) {
      final unsupported = e.status == 400;
      return [
        for (final id in ids) {'type': id, 'data': null, 'failed': !unsupported, 'unsupported': unsupported},
      ];
    } catch (_) {
      return [
        for (final id in ids) {'type': id, 'data': null, 'failed': true},
      ];
    }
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
