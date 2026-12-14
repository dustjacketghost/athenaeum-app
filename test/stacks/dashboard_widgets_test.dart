import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/home/dashboard_prefs.dart';
import 'package:absorb/stacks/home/dashboard_tiles.dart';
import 'package:absorb/stacks/home/dashboard_widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dashboard_fixture.dart';

void main() {
  group('batch answer', () {
    test('every website widget is read', () {
      final results = parseDashboardWidgets(dashboardBatch());
      expect(results.keys.toSet(), DashboardWidgetType.values.toSet());

      final streak = results[DashboardWidgetType.readingStreak]!.data as ReadingStreakData;
      expect((streak.currentStreak, streak.longestStreak), (23, 41));
      expect(streak.lastSevenDays, [true, true, true, false, true, true, true]);

      final reading = results[DashboardWidgetType.currentlyReading]!.data as List<CurrentlyReadingBook>;
      expect(reading.map((b) => b.book.title), ['Piranesi', 'Wolf Hall']);
      expect(reading.first.progress, 62.4);

      final goal = results[DashboardWidgetType.readingGoal]!.data as ReadingGoalData;
      expect((goal.hasGoal, goal.completedBooks, goal.year), (true, 51, 2026));
      expect(goal.fraction, closeTo(0.85, 0.001));

      final dna = results[DashboardWidgetType.readingDna]!.data as ReadingDnaData;
      expect((dna.archetype, dna.time.score, dna.time.label, dna.hasEnoughData), ('Night Owl Epic Specialist', 88, 'Night owl', true));

      final highlight = results[DashboardWidgetType.highlightOfTheDay]!.data as HighlightOfTheDayData;
      expect((highlight.book.title, highlight.book.bookId, highlight.chapterTitle), ('Piranesi', 1, 'Part 3'));

      final rhythm = results[DashboardWidgetType.readingRhythm]!.data as ReadingRhythmData;
      expect((rhythm.days.length, rhythm.maxSeconds, rhythm.consistencyPercent), (14, 8400, 86));

      final projection = results[DashboardWidgetType.yearProjection]!.data as YearProjectionData;
      expect(projection.trend, ProjectionTrend.up);

      final releases = results[DashboardWidgetType.upcomingReleases]!.data as UpcomingReleasesData;
      expect((releases.items.length, releases.moreCount), (3, 2));
      expect((releases.items[1].audiobook, releases.items[1].ebook, releases.items[1].available), (true, false, true));
    });

    test('a failed widget, an empty one and an unknown one do no harm', () {
      final results = parseDashboardWidgets({
        'items': [
          {'type': 'reading-streak', 'failed': true, 'data': null},
          {'type': 'long-wait', 'failed': false, 'data': null},
          {'type': 'from-a-newer-server', 'failed': false, 'data': {'x': 1}},
          'nonsense',
        ],
      });
      expect(results.length, 2);
      expect(results[DashboardWidgetType.readingStreak]!.failed, isTrue);
      expect(results[DashboardWidgetType.longWait]!.data, isNull);
      expect(parseDashboardWidgets({}), isEmpty);
    });

    test('no goal and too few books read as such', () {
      final results = parseDashboardWidgets(dashboardBatch(goal: null));
      final goal = results[DashboardWidgetType.readingGoal]!.data as ReadingGoalData;
      expect((goal.hasGoal, goal.fraction), (false, 0));
      expect(ReadingDnaData.fromJson({'booksAnalyzed': 4}).hasEnoughData, isFalse);
      expect(DiversityScoreData.fromJson({'booksAnalyzed': 2}).hasEnoughData, isFalse);
      expect(ReadingStreakData.fromJson({}).isEmpty, isTrue);
    });
  });

  test('greeting follows the website hours and name rule', () {
    DashboardGreeting at(int hour) => dashboardGreeting(DateTime(2026, 12, 11, hour));
    expect([at(0), at(4), at(5), at(11), at(12), at(17), at(18), at(23)], [
      DashboardGreeting.night,
      DashboardGreeting.night,
      DashboardGreeting.morning,
      DashboardGreeting.morning,
      DashboardGreeting.afternoon,
      DashboardGreeting.afternoon,
      DashboardGreeting.evening,
      DashboardGreeting.evening,
    ]);
    expect(dashboardGreetingName(name: ' Ann  Marie Writer ', username: 'annw'), 'Ann');
    expect(dashboardGreetingName(name: '  ', username: 'annw'), 'annw');
    expect(dashboardGreetingName(), isNull);
  });

  test('small formatters', () {
    expect(dashboardDuration(4320), '1h 12m');
    expect(dashboardDuration(3600), '1h');
    expect(dashboardDuration(540), '9m');
    expect(dashboardStorage(341444296704), '318 GB');
    expect(dashboardStorage(1536), '1.5 KB');
    expect(dashboardStorage(12), '12 B');
    expect(dashboardReleaseDay('2026-12-15', DateTime(2026, 12, 15, 9)), 'Today');
    expect(dashboardReleaseDay('2026-12-15', DateTime(2026, 12, 11)), 'Dec 15');
    expect(dashboardReleaseDay('nope', DateTime(2026, 12, 11)), '');
  });

  group('saved choices', () {
    test('start as the website defaults', () {
      final start = decodeDashboardPrefs(null);
      expect(start.order.first, DashboardWidgetType.readingStreak);
      expect(start.order.toSet(), DashboardWidgetType.values.toSet());
      expect(start.hidden, dashboardDefaultHidden);
      expect(decodeDashboardPrefs('not json').hidden, dashboardDefaultHidden);
    });

    test('keep the saved order, drop unknown ids and add widgets it lacks', () {
      final saved = decodeDashboardPrefs(jsonEncode({
        'order': ['reading-goal', 'gone-widget', 'reading-streak', 'reading-goal'],
        'hidden': ['reading-streak', 'gone-widget'],
      }));
      expect(saved.order.take(2), [DashboardWidgetType.readingGoal, DashboardWidgetType.readingStreak]);
      expect(saved.order.length, DashboardWidgetType.values.length);
      expect(saved.hidden, {DashboardWidgetType.readingStreak});
    });

    test('are kept per account', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = DashboardPrefs();
      await prefs.load('http://orbit.test|ann');
      await prefs.save([DashboardWidgetType.readingGoal, DashboardWidgetType.readingStreak], {DashboardWidgetType.readingDna});
      expect(prefs.visible.take(2), [DashboardWidgetType.readingGoal, DashboardWidgetType.readingStreak]);
      expect(prefs.visible, isNot(contains(DashboardWidgetType.readingDna)));

      final again = DashboardPrefs();
      await again.load('http://orbit.test|ann');
      expect(again.order.first, DashboardWidgetType.readingGoal);
      expect(again.hidden, {DashboardWidgetType.readingDna});

      final other = DashboardPrefs();
      await other.load('http://orbit.test|bob');
      expect(other.order.first, DashboardWidgetType.readingStreak);
      expect(other.hidden, dashboardDefaultHidden);
    });

    test('keep widget sizes, and drop small, the streak and unknown values', () async {
      final saved = decodeDashboardPrefs(jsonEncode({
        'order': ['reading-goal'],
        'hidden': [],
        'sizes': {'currently-reading': 'large', 'reading-goal': 'wide', 'reading-dna': 'small', 'reading-streak': 'large', 'long-wait': 'huge', 'gone': 'wide'},
      }));
      expect(saved.sizes, {DashboardWidgetType.currentlyReading: DashboardWidgetSize.large, DashboardWidgetType.readingGoal: DashboardWidgetSize.wide});
      expect(decodeDashboardPrefs(jsonEncode({'order': [], 'hidden': []})).sizes, isEmpty);

      SharedPreferences.setMockInitialValues({});
      final prefs = DashboardPrefs();
      await prefs.load('http://orbit.test|ann');
      expect(prefs.sizeOf(DashboardWidgetType.currentlyReading), DashboardWidgetSize.small);
      await prefs.setSize(DashboardWidgetType.currentlyReading, DashboardWidgetSize.large);
      await prefs.hide(DashboardWidgetType.readingDna);
      // Saving the order and hidden widgets alone keeps the sizes.
      await prefs.save(prefs.order, prefs.hidden);

      final again = DashboardPrefs();
      await again.load('http://orbit.test|ann');
      expect(again.sizeOf(DashboardWidgetType.currentlyReading), DashboardWidgetSize.large);
      expect(again.hidden, contains(DashboardWidgetType.readingDna));
      final other = DashboardPrefs();
      await other.load('http://orbit.test|bob');
      expect(other.sizes, isEmpty);
    });
  });

  group('BookOrbit client', () {
    test('asks for the widgets in one request', () async {
      final calls = <String>[];
      Object? sent;
      final mock = MockClient((req) async {
        calls.add('${req.method} ${req.url.path}');
        sent = jsonDecode(req.body);
        return http.Response(jsonEncode(dashboardBatch()), 200, headers: {'content-type': 'application/json'});
      });
      final api = BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: mock);

      final answer = await api.stacksDashboardWidgets(['reading-streak', 'reading-goal', 'reading-streak']);
      expect(calls, ['POST /api/v1/dashboard/widgets/batch']);
      expect(sent, {
        'widgets': ['reading-streak', 'reading-goal'],
      });
      expect(parseDashboardWidgets(answer), isNotEmpty);

      expect(await api.stacksDashboardWidgets(const []), {'items': <dynamic>[]});
      expect(calls, hasLength(1));
    });

    test('saves the reading goal without losing the website widget choices', () async {
      Object? patched;
      final mock = MockClient((req) async {
        if (req.method == 'PATCH') {
          patched = jsonDecode(req.body);
          return http.Response('{}', 200, headers: {'content-type': 'application/json'});
        }
        return http.Response(
          jsonEncode({
            'username': 'annw',
            'name': 'Ann Writer',
            'settings': {
              'timezone': 'UTC',
              'dashboardConfig': {
                'readingGoal': 20,
                'widgets': [
                  {'id': '1', 'type': 'reading-streak', 'enabled': true, 'order': 1},
                ],
              },
            },
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      });
      final api = BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: mock);

      final names = await api.stacksGreetingNames();
      expect((names.name, names.username), ('Ann Writer', 'annw'));

      await api.stacksSaveReadingGoal(60);
      expect(patched, {
        'settings': {
          'dashboardConfig': {
            'readingGoal': 60,
            'widgets': [
              {'id': '1', 'type': 'reading-streak', 'enabled': true, 'order': 1},
            ],
          },
        },
      });
    });
  });
}
