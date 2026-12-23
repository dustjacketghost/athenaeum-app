part of 'api_service.dart';

/// Athenaeum: the website's Timeline, every reading day with its sittings,
/// and changing the sessions behind them.
extension StacksTimelineApi on BookOrbitApiService {
  Future<bool> stacksTimelineAvailable() async => !AppPlatform.isTv && (await _features()).contains('reading-timeline');

  Future<TimelineCalendar> stacksTimelineCalendar(TimelineFilters filters) async =>
      TimelineCalendar.fromJson(await _boGet('/reading-timeline/calendar', filters.query) as Map<String, dynamic>);

  /// The days after [cursor], or the first ones, in the filters' order.
  Future<TimelineDays> stacksTimelineDays(TimelineFilters filters, {String? cursor, int limit = 14}) async {
    final res =
        await _boGet('/reading-timeline/days', {
              ...filters.query,
              'order': filters.order,
              'limit': limit,
              'cursor': ?cursor,
            })
            as Map<String, dynamic>;
    return (
      timezone: res['timezone'] as String? ?? 'UTC',
      days: [for (final d in (res['days'] as List).whereType<Map<String, dynamic>>()) TimelineDay.fromJson(d)],
      books: _timelineBooks(res),
      nextCursor: res['nextCursor'] as String?,
    );
  }

  /// One day with every sitting. The day is null once nothing is left on it.
  Future<({TimelineDay? day, List<TimelineBook> books})> stacksTimelineDay(TimelineFilters filters, String day) async {
    final res =
        await _boGet('/reading-timeline/days/$day', {...filters.query, 'order': filters.order}) as Map<String, dynamic>;
    final found = res['day'];
    return (day: found is Map<String, dynamic> ? TimelineDay.fromJson(found) : null, books: _timelineBooks(res));
  }

  static List<TimelineBook> _timelineBooks(Map<String, dynamic> res) => [
    for (final b in (res['books'] as List? ?? const []).whereType<Map<String, dynamic>>()) TimelineBook.fromJson(b),
  ];

  /// Books of every library, for choosing what a session was with.
  Future<List<TimelineBook>> stacksFindBooks(String text) async {
    final res =
        await _boPost('/books/query', {
              'q': text.length > 200 ? text.substring(0, 200) : text,
              'sort': [
                {'field': 'title', 'dir': 'asc'},
              ],
              'pagination': {'page': 0, 'size': 20},
            })
            as Map<String, dynamic>;
    return [for (final b in (res['items'] as List).whereType<Map<String, dynamic>>()) TimelineBook.fromJson(b)];
  }

  /// Null once saved, else why it wasn't.
  Future<String?> _changeSessions(String failed, Future<void> Function() change) async {
    try {
      await change();
      _forgetListeningStats();
      return null;
    } catch (e) {
      debugPrint('[Stacks] timeline session change: $e');
      return (e is _BoHttpError ? e.serverMessage : null) ?? failed;
    }
  }

  Future<String?> stacksAddSession(
    int bookId, {
    required DateTime startedAt,
    required int minutes,
    double? endProgress,
  }) => _changeSessions(
    "Couldn't add the session. Try again.",
    () => _boPost('/books/$bookId/sessions', {
      'startedAt': startedAt.toUtc().toIso8601String(),
      'durationMinutes': minutes,
      'endProgress': ?endProgress,
    }),
  );

  /// [changes] holds only what changed: startedAt, durationSeconds, endProgress.
  Future<String?> stacksEditSession(int bookId, int sessionId, Map<String, dynamic> changes) => _changeSessions(
    "Couldn't change the session. Try again.",
    () => _boPatch('/books/$bookId/sessions/$sessionId', changes),
  );

  /// Moves them together, so the earliest starts at [startedAt].
  Future<String?> stacksMoveSessions(int bookId, List<int> sessionIds, DateTime startedAt) => _changeSessions(
    "Couldn't move the sitting. Try again.",
    () => _boPost('/books/$bookId/sessions/move', {
      'sessionIds': sessionIds,
      'startedAt': startedAt.toUtc().toIso8601String(),
    }),
  );

  Future<String?> stacksDeleteSessions(int bookId, List<int> sessionIds) => _changeSessions(
    "Couldn't delete the sitting. Try again.",
    () => _boPost('/books/$bookId/sessions/delete', {'sessionIds': sessionIds}),
  );
}
