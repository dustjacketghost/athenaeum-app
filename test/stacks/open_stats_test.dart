import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A BookOrbit server that keeps the activity routes to its iOS app and
/// answers the web's My Reading routes instead.
BookOrbitApiService _server(List<String> asked) => BookOrbitApiService(
  baseUrl: 'http://orbit.test',
  token: '',
  httpClient: MockClient((req) async {
    final path = req.url.path.replaceFirst('/api/v1', '');
    final periodKey = req.url.queryParameters['period'];
    asked.add(periodKey == null ? path : '$path?$periodKey');
    final period = {'key': periodKey ?? '2026', 'today': '2026-12-17', 'timezone': 'America/Chicago'};
    Object? body = switch (path) {
      '/user-statistics/reading-year' => {
        'period': period,
        'availableYears': [2026, 2025],
        'finishedCount': periodKey == '2025' ? 3 : 32,
        'goalBooks': 125,
      },
      '/user-statistics/summary' => {'startedBooks': 73, 'inProgressBooks': 7, 'meanProgressPercent': 34},
      '/user-statistics/finished-books' => {
        'period': period,
        'books': [
          {'bookId': 1, 'startedOn': '2026-12-01', 'endedOn': '2026-12-10', 'listened': true},
          {'bookId': 2, 'startedOn': '2026-03-07', 'endedOn': '2026-03-09', 'listened': true},
          {'bookId': 3, 'startedOn': '2026-12-14', 'endedOn': '2026-12-15', 'listened': false},
        ],
        'months': [
          {'year': 2026, 'month': 11, 'count': 20},
          {'year': 2026, 'month': 12, 'count': 12},
        ],
      },
      '/user-statistics/session-length' => {'period': period, 'typicalSeconds': 1800},
      '/user-statistics/reading-calendar' => {
        'period': period,
        'days': periodKey == '2025'
            ? [
                {'day': '2025-03-01', 'readingSeconds': 600, 'listeningSeconds': 0, 'sessionsCount': 1},
              ]
            : [
                {'day': '2026-12-15', 'readingSeconds': 0, 'listeningSeconds': 3600, 'sessionsCount': 2},
                {'day': '2026-12-16', 'readingSeconds': 300, 'listeningSeconds': 1800, 'sessionsCount': 2},
                {'day': '2026-12-17', 'readingSeconds': 0, 'listeningSeconds': 900, 'sessionsCount': 1},
              ],
        'parts': [
          if (periodKey == '2025')
            {'day': '2025-03-01', 'device': 'kobo', 'medium': 'reading', 'format': 'epub', 'seconds': 600}
          else ...[
            {'day': '2026-12-15', 'device': 'android', 'medium': 'listening', 'format': 'm4b', 'seconds': 3600},
            {'day': '2026-12-16', 'device': 'android', 'medium': 'listening', 'format': 'm4b', 'seconds': 1800},
            {'day': '2026-12-16', 'device': 'web', 'medium': 'reading', 'format': 'epub', 'seconds': 300},
          ],
        ],
      },
      '/user-statistics/reading-rhythm' => {
        'period': period,
        'cells': [
          {'dayOfWeek': 2, 'hour': 21, 'readingSeconds': 300, 'listeningSeconds': 5400, 'sessionsCount': 4},
          {'dayOfWeek': 3, 'hour': 8, 'readingSeconds': 0, 'listeningSeconds': 900, 'sessionsCount': 1},
        ],
      },
      '/user-statistics/genre-hours' => {
        'period': period,
        'genres': [
          {
            'name': 'Fantasy',
            'seconds': periodKey == '2025' ? 600 : 6600,
            'authors': [
              {
                'name': 'A. Writer',
                'seconds': 6600,
                'books': [
                  {'bookId': 1, 'title': 'First', 'seconds': periodKey == '2025' ? 600 : 6600},
                ],
              },
            ],
          },
        ],
      },
      '/user-statistics/session-timeline' => {'items': const []},
      _ => null,
    };
    if (path.startsWith('/user-statistics/activity-'))
      return http.Response('{"message":"App attestation required"}', 403);
    return body == null ? http.Response('{}', 404) : http.Response(jsonEncode(body), 200);
  }),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('Stats come from the My Reading routes when the activity routes are locked', () async {
    final asked = <String>[];
    final stats = (await _server(asked).getListeningStats())!;
    final bo = stats['bookOrbit'] as Map<String, dynamic>;

    expect(stats['totalTime'], 3600 + 2100 + 900 + 600);
    expect((stats['days'] as Map).length, 4);
    expect(stats['today'], 900);
    expect(bo['listenDays'], {'2026-12-15': 3600, '2026-12-16': 1800, '2026-12-17': 900});
    expect(bo['readDays'], {'2026-12-16': 300, '2025-03-01': 600});
    expect(bo['timezone'], 'America/Chicago');
    expect(bo['goalBooks'], 125);
    expect(bo['started'], 73);
    expect(bo['medianSession'], 1800);
    // Mar 7 to 9 crosses the spring clock change and still counts 3 days.
    expect(bo['medianDaysToFinish'], 3);
    expect(bo['peakHour'], 21);
    expect(bo['finishedMonths'], hasLength(2));
    // Devices count every year, and the website counts as BookOrbit.
    expect({for (final s in bo['sources'] as List) s['bucket']: s['time']}, {'android': 5400, 'bookorbit': 300, 'kobo': 600});
    expect(bo['genres'], [
      {'genre': 'Fantasy', 'time': 7200},
    ]);
    expect((stats['items'] as Map)['1']['timeListening'], 7200);

    expect(asked, contains('/user-statistics/reading-calendar?2025'));
    expect(asked.where((p) => p.contains('reading-heatmap') || p.contains('completion-timeline')), isEmpty);
  });

  test('Year in Review counts finished books the way the web does', () async {
    final asked = <String>[];
    final year = (await _server(asked).getMyYearStats(2026))!;
    expect(year['numBooksFinished'], 32);
  });
}
