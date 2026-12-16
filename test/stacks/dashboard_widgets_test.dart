import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/home/dashboard_prefs.dart';
import 'package:absorb/stacks/home/dashboard_tiles.dart';
import 'package:absorb/stacks/home/dashboard_widgets.dart';
import 'package:absorb/stacks/home/start_book.dart';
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

      final picks = (results[DashboardWidgetType.pickForMe]!.data as PickForMeData).books;
      expect(picks.map((b) => (b.book.title, b.reason, b.seriesText)), [
        ('The Final Empire', PickReason.wantToRead, 'Mistborn #1'),
        ('The Well of Ascension', PickReason.nextInSeries, 'Mistborn #2'),
      ]);
      expect(picks.first.authors, ['Brandon Sanderson']);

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

  test('Pick for Me reasons and lengths read as the website card', () {
    PickForMeBook book(Map<String, dynamic> j) => PickForMeBook.fromJson({'bookId': 1, 'title': 'X', ...j});
    expect(pickForMeReason(book({'reason': 'rated', 'rating': 4.5})), 'Rated 4.5 of 5 and still waiting');
    expect(pickForMeReason(book({'reason': 'short'})), 'Short enough for one evening');
    expect(pickForMeReason(book({'reason': 'next-in-series', 'seriesName': 'Mistborn'})), 'Next in Mistborn');
    expect(pickForMeReason(book({'reason': 'want-to-read'})), 'On your want to read list');
    expect(pickForMeReason(book({'reason': 'longest-wait', 'waitingDays': 1})), '1 day on your shelf, longer than any other');
    expect(pickForMeReason(book({'reason': 'something-new', 'waitingDays': 300})), '300 days on your shelf, longer than any other');

    expect(pickForMeLength(book({'pageCount': 541, 'secondsTotal': 54000})), '541 pages, about 15h');
    expect(pickForMeLength(book({'pageCount': 120})), '120 pages');
    expect(pickForMeLength(book({'secondsTotal': 1500})), 'About 25m');
    expect(pickForMeLength(book({'secondsTotal': 5500})), 'About 2h');
    expect(pickForMeLength(book({})), '');
    expect(book({'seriesName': 'Dune'}).seriesText, 'Dune');
  });

  test('a library item has audio when it has a length, and an ebook the app can open', () {
    expect(stacksBookFormats(null), (audio: false, ebook: false));
    expect(
      stacksBookFormats({
        'media': {'duration': 3600, 'ebookFile': {'ebookFormat': 'epub'}},
      }),
      (audio: true, ebook: true),
    );
    expect(
      stacksBookFormats({
        'media': {'duration': 0},
        'libraryFiles': [
          {'metadata': {'filename': 'cover.jpg'}},
        ],
      }),
      (audio: false, ebook: false),
    );
  });

  test('Start opens the main file, and Listen or Read the format asked for', () {
    StartWay way(String? format, {bool audio = true, bool read = true, StartWay? prefer}) =>
        stacksStartWay(fileFormat: format, hasAudio: audio, canRead: read, prefer: prefer);
    expect(way('m4b'), StartWay.listen);
    expect(way('epub'), StartWay.read);
    expect(way('M4B', audio: false), StartWay.read);
    expect(way('epub', read: false), StartWay.listen);
    expect(way(null), StartWay.listen);
    expect(way(null, audio: false, read: false), StartWay.details);
    expect(way('m4b', prefer: StartWay.read), StartWay.read);
    expect(way('epub', prefer: StartWay.listen), StartWay.listen);
    expect(way('epub', audio: false, prefer: StartWay.listen), StartWay.read);
  });

  test('a pick without a file list guesses its one format from the main file', () {
    PickForMeBook book(Map<String, dynamic> j) => PickForMeBook.fromJson({'bookId': 1, ...j});
    expect(pickForMeGuessFormats(book({'fileFormat': 'mp3'})), (audio: true, ebook: false));
    expect(pickForMeGuessFormats(book({'fileFormat': 'epub'})), (audio: false, ebook: true));
    expect(pickForMeGuessFormats(book({})), (audio: false, ebook: false));
    expect(pickForMeGuessFormats(book({'fileFormat': 'epub', 'audioFileId': 3, 'ebookFileId': null})), (audio: true, ebook: false));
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

    test('asks for Pick for Me on its own, and an older server only costs that widget', () async {
      final sent = <Object?>[];
      final mock = MockClient((req) async {
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        sent.add(body['widgets']);
        if ((body['widgets'] as List).contains('pick-for-me')) {
          return http.Response(jsonEncode({'statusCode': 400, 'message': ['each value in widgets must be one of the following values']}), 400,
              headers: {'content-type': 'application/json'});
        }
        return http.Response(jsonEncode(dashboardBatch()), 200, headers: {'content-type': 'application/json'});
      });
      final api = BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: mock);

      final results = parseDashboardWidgets(await api.stacksDashboardWidgets(['reading-streak', 'pick-for-me']));
      expect(sent, unorderedEquals([
        ['reading-streak'],
        ['pick-for-me'],
      ]));
      expect(results[DashboardWidgetType.readingStreak]!.data, isA<ReadingStreakData>());
      final pick = results[DashboardWidgetType.pickForMe]!;
      expect((pick.unsupported, pick.failed, pick.data), (true, false, null));
    });

    test('a Pick for Me request that breaks for another reason fails only that widget', () async {
      final mock = MockClient((req) async {
        if (req.body.contains('pick-for-me')) return http.Response('{}', 500, headers: {'content-type': 'application/json'});
        return http.Response(jsonEncode(dashboardBatch()), 200, headers: {'content-type': 'application/json'});
      });
      final api = BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: mock);

      final results = parseDashboardWidgets(await api.stacksDashboardWidgets(['reading-goal', 'pick-for-me']));
      expect(results[DashboardWidgetType.readingGoal]!.data, isA<ReadingGoalData>());
      expect((results[DashboardWidgetType.pickForMe]!.failed, results[DashboardWidgetType.pickForMe]!.unsupported), (true, false));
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
