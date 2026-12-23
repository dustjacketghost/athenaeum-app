import 'dart:async';
import 'dart:convert';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/layout/section_order.dart';
import 'package:absorb/stacks/timeline/session_draft.dart';
import 'package:absorb/stacks/timeline/timeline_calendar.dart';
import 'package:absorb/stacks/timeline/timeline_controller.dart';
import 'package:absorb/stacks/timeline/timeline_day_card.dart';
import 'package:absorb/stacks/timeline/timeline_edits.dart';
import 'package:absorb/stacks/timeline/timeline_models.dart';
import 'package:absorb/stacks/timeline/timeline_screen.dart';
import 'package:absorb/stacks/timeline/timeline_sitting_sheet.dart';
import 'package:absorb/stacks/timeline/timeline_stats_section.dart';
import 'package:absorb/stacks/timeline/timeline_time.dart';
import 'package:absorb/stacks/timeline/timeline_widgets.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const zone = 'America/Chicago';

/// A sitting in Chicago's winter time, six hours behind UTC.
Map<String, dynamic> sit(
  String day,
  String at,
  int minutes, {
  int book = 1,
  bool audio = true,
  double? from,
  double? to,
  String? milestone,
  int id = 0,
  String device = 'android',
  int parts = 1,
}) {
  final start = DateTime.parse('${day}T$at:00Z').add(const Duration(hours: 6));
  final each = minutes ~/ parts;
  DateTime part(int i) => start.add(Duration(minutes: each * i));
  String iso(DateTime d) => d.toIso8601String();
  return {
    'key': '$day/$at/$book',
    'bookId': book,
    'medium': audio ? 'listening' : 'reading',
    'startedAt': iso(start),
    'endedAt': iso(start.add(Duration(minutes: minutes))),
    'crossesMidnight': false,
    'seconds': minutes * 60,
    'progressFrom': from,
    'progressTo': to,
    'devices': [device],
    'formats': const [],
    'sessions': [
      for (var i = 0; i < parts; i++)
        {
          'id': id + i,
          'startedAt': iso(part(i)),
          'endedAt': iso(part(i + 1)),
          'durationSeconds': each * 60,
          'secondsOnDay': each * 60,
          'progressFrom': i == 0 ? from : null,
          'progressTo': i == parts - 1 ? to : null,
          'endProgress': i == parts - 1 ? to : null,
          'device': device,
          'sessionType': null,
          'format': audio ? 'm4b' : 'epub',
        },
    ],
    'milestones': [
      if (milestone != null)
        {
          'attemptId': 1,
          'kind': milestone,
          'bookId': book,
          'title': null,
          'startedOn': addDays(day, -5),
          'endedOn': milestone == 'started' ? null : day,
          'days': milestone == 'started' ? null : 6,
          'rating': null,
          'earlierReads': 0,
        },
    ],
    'highlightCount': 0,
    'highlights': const [],
    'titleDay': null,
  };
}

Map<String, dynamic> timelineDay(
  String day,
  List<Map<String, dynamic>> sittings, [
  Map<String, dynamic> extra = const {},
]) {
  num sum(String? medium) => sittings
      .where((s) => medium == null || s['medium'] == medium)
      .fold<num>(0, (total, s) => total + (s['seconds'] as num));
  return {
    'day': day,
    'seconds': sum(null),
    'readingSeconds': sum('reading'),
    'listeningSeconds': sum('listening'),
    'removedSeconds': 0,
    'sittings': sittings,
    'more': null,
    'brief': null,
    'milestones': const [],
    'achievements': const [],
    'highlights': const [],
    'journal': const [],
    ...extra,
  };
}

/// A server with a Timeline, paging and ordering it as the real one does.
class TimelineServer {
  Map<String, Map<String, dynamic>> days;
  Map<String, Map<String, dynamic>> full;
  Map<int, String> titles;
  String today;
  List<String> features;
  bool down = false;
  int perAnswer = 31;

  /// Requests ending like this wait for their go, once each.
  final holds = <String, Completer<void>>{};
  final sent = <({String method, String path, Map<String, String> query, Object? body})>[];
  TimelineServer(
    Iterable<Map<String, dynamic>> days, {
    this.today = '2026-12-23',
    this.titles = const {1: 'The Tidewright', 2: 'Lantern Weather'},
    this.features = const ['reading-timeline'],
    this.full = const {},
  }) : days = {for (final d in days) d['day'] as String: d};

  late final api = BookOrbitApiService(
    baseUrl: 'http://orbit${features.length}.test',
    token: '',
    httpClient: MockClient((req) async {
      final held = holds.keys.where(req.url.path.endsWith).firstOrNull;
      if (held != null) await holds.remove(held)!.future;
      return _answer(req);
    }),
  );

  List<Map<String, String>> asked(String end) => [
    for (final s in sent)
      if (s.method == 'GET' && s.path.endsWith(end)) s.query,
  ];

  List<({String path, Object? body})> get changes => [
    for (final s in sent)
      if (s.method != 'GET' && !s.path.contains('/auth/') && !s.path.endsWith('/query'))
        (path: '${s.method} ${s.path}', body: s.body),
  ];

  List<Map<String, dynamic>> _books() => [
    for (final MapEntry(:key, :value) in titles.entries)
      {
        'id': key,
        'title': value,
        'authors': ['Juniper Vale'],
        'hasCover': false,
        'coverVersion': null,
        'libraryId': 1,
        'libraryName': 'Fiction',
        'pageCount': 400,
      },
  ];

  http.Response _json(Object? body, [int status = 200]) =>
      http.Response(jsonEncode(body), status, headers: {'content-type': 'application/json; charset=utf-8'});

  http.Response _answer(http.Request req) {
    final q = req.url.queryParameters;
    final path = req.url.path.replaceFirst('/api/v1', '');
    sent.add((method: req.method, path: path, query: q, body: req.body.isEmpty ? null : jsonDecode(req.body)));
    if (down) return _json(const {}, 500);
    final book = q['bookId'];
    final listed = [
      for (final d in days.values)
        if (book == null || (d['sittings'] as List).any((s) => '${s['bookId']}' == book)) d,
    ]..sort((a, b) => '${a['day']}'.compareTo('${b['day']}'));
    if (path == '/reading-timeline/calendar') {
      final months = {for (final d in listed) '${d['day']}'.substring(0, 7)};
      return _json({
        'timezone': zone,
        'timezoneSet': true,
        'today': today,
        'days': [
          for (final d in listed)
            {'day': d['day'], 'seconds': d['seconds'], 'listeningSeconds': 0, 'lines': (d['sittings'] as List).length},
        ],
        'months': [
          for (final m in months)
            if (listed.where((d) => '${d['day']}'.startsWith(m)).toList() case final inMonth)
              {
                'month': m,
                'seconds': inMonth.fold<num>(0, (sum, d) => sum + (d['seconds'] as num)),
                'daysRead': inMonth.length,
                'books': 2,
                'finished': 1,
              },
        ],
      });
    }
    if (path == '/reading-timeline/days') {
      final newest = q['order'] == 'newest';
      final cursor = q['cursor'];
      final rest = [
        for (final d in newest ? listed.reversed : listed)
          if (cursor == null || (newest ? '${d['day']}'.compareTo(cursor) < 0 : '${d['day']}'.compareTo(cursor) > 0)) d,
      ];
      final limit = int.parse(q['limit']!);
      final page = rest.take(limit < perAnswer ? limit : perAnswer).toList();
      return _json({
        'timezone': zone,
        'days': page,
        'books': _books(),
        'nextCursor': page.length < rest.length ? page.last['day'] : null,
      });
    }
    if (path.startsWith('/reading-timeline/days/')) {
      return _json({'timezone': zone, 'day': full[path.split('/').last], 'books': _books()});
    }
    if (path == '/books/query') return _json({'items': _books(), 'total': titles.length});
    if (path.contains('app-info')) return _json({'version': '3.6.0', 'features': features});
    if (path == '/auth/me') return _json({'id': 1, 'username': 'reader', 'permissions': const []});
    if (path.contains('/sessions')) return _json(const {});
    return _json(const {}, 404);
  }
}

class SignedInTo extends AuthProvider {
  @override
  final ApiService? apiService;
  SignedInTo(this.apiService);
  @override
  bool get isBookOrbit => true;
}

Widget timelineApp(ApiService api, Widget home, {ThemeData? theme}) => MultiProvider(
  providers: [
    ChangeNotifierProvider<AuthProvider>(create: (_) => SignedInTo(api)),
    ChangeNotifierProvider<LibraryProvider>(create: (_) => LibraryProvider()),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: theme,
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: home,
  ),
);

Future<void> show(WidgetTester tester, TimelineServer server, Widget home) async {
  tester.view.physicalSize = const Size(412, 892);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(timelineApp(server.api, home));
  await tester.pumpAndSettle();
}

/// Lets the toast that a change shows run out.
Future<void> settleToast(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 6));
  await tester.pumpAndSettle();
}

/// The last weeks of 2026: today, a long yesterday, and days back into October.
TimelineServer busyServer() => TimelineServer([
  timelineDay('2026-12-23', [sit('2026-12-23', '07:04', 52, from: 41, to: 48, id: 10)]),
  timelineDay('2026-12-22', [
    sit('2026-12-22', '21:41', 66, book: 2, audio: false, from: 83, to: 100, milestone: 'completed', id: 20),
    sit('2026-12-22', '17:15', 84, from: 29, to: 41, id: 30, parts: 2),
  ]),
  timelineDay('2026-12-20', [sit('2026-12-20', '08:30', 96, from: 0, to: 11, milestone: 'started', id: 40)]),
  for (var i = 0; i < 40; i++)
    if (addDays('2026-12-15', -i) case final day) timelineDay(day, [sit(day, '09:00', 30, id: 100 + i)]),
]);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('times', () {
    test('are in the account\'s zone, wherever the phone is', () {
      final clock = TimelineClock(zone);
      final start = DateTime.utc(2026, 12, 23, 1, 15);
      expect(clock.dayOf(start), '2026-12-22');
      expect(clock.span(start, DateTime.utc(2026, 12, 23, 2, 44)), '7:15 to 8:44 PM');
      expect(
        clock.span(DateTime.utc(2026, 12, 22, 17, 50), DateTime.utc(2026, 12, 22, 18, 20)),
        '11:50 AM to 12:20 PM',
      );
      expect(clock.span(start, start.add(const Duration(seconds: 20))), '7:15 PM');
      expect(TimelineClock(zone, hours24: true).span(start, DateTime.utc(2026, 12, 23, 2, 44)), '19:15 to 20:44');
      expect(clock.instant(DateTime(2026, 7, 1, 20)), DateTime.utc(2026, 7, 2, 1));
      expect(clock.wall(clock.instant(DateTime(2026, 7, 1, 20))), DateTime(2026, 7, 1, 20));
    });

    test('lengths, progress and days read like the website', () {
      expect([45, 1140, 3900, 43200].map(timelineLength), ['45s', '19m', '1h 05m', '12h']);
      expect(timelineProgress(null, null), '');
      expect(timelineProgress(0, 0.4), 'Under 1%');
      expect(timelineProgress(null, 41), 'Up to 41%');
      expect(timelineProgress(40.7, 41), 'At 41%');
      expect(timelineProgress(29.2, 41), '29 to 41%');
      expect(dayHeading('2026-12-23', '2026-12-23'), 'Today, Dec 23');
      expect(dayHeading('2026-12-22', '2026-12-23'), 'Yesterday, Dec 22');
      expect(dayHeading('2025-12-22', '2026-12-23'), 'Mon, Dec 22, 2025');
      expect(addDays('2026-03-01', -1), '2026-02-28');
      expect(diffDays('2026-03-07', '2026-03-09'), 2);
      expect(addMonths('2026-01', -1), '2025-12');
    });
  });

  group('rows', () {
    TimelineCalendar calendar(List<String> days) => TimelineCalendar.fromJson({
      'timezone': zone,
      'today': '2026-12-23',
      'days': [
        for (final d in days) {'day': d, 'seconds': 60, 'lines': 1},
      ],
      'months': const [],
    });
    List<Object> read(List<String> days, {bool oldest = false}) => [
      for (final r in timelineRows(calendar(days), oldestFirst: oldest))
        switch (r) {
          TimelineDayRow(:final day) => day.day,
          TimelineGapRow(:final days) => days,
          TimelineMonthRow(:final month) => month.month,
        },
    ];

    test('one line for a run of quiet days, and a heading where a month starts', () {
      expect(read(['2026-11-29', '2026-12-20', '2026-12-22']), [
        '2026-12-22',
        1,
        '2026-12-20',
        20,
        '2026-11',
        '2026-11-29',
      ]);
      expect(read(['2026-11-29', '2026-12-20', '2026-12-22'], oldest: true), [
        '2026-11-29',
        20,
        '2026-12',
        '2026-12-20',
        1,
        '2026-12-22',
      ]);
    });

    test('today is only quiet once it is over', () {
      expect(read(['2026-12-20']), [2, '2026-12-20']);
      expect(read(['2026-12-23']), ['2026-12-23']);
    });
  });

  group('session draft', () {
    final clock = TimelineClock(zone);
    final now = DateTime.utc(2026, 12, 23, 18, 7);
    final session = TimelineSession.fromJson({
      'id': 7,
      'startedAt': '2026-12-22T23:15:42Z',
      'endedAt': '2026-12-22T23:58:42Z',
      'durationSeconds': 2230,
      'secondsOnDay': 2230,
      'endProgress': 34.26,
      'device': 'android',
    });
    SessionDraft edit({int? pages = 400}) => SessionDraft(clock, original: session, pageCount: pages, now: () => now);

    test('a new one starts half an hour ago, or on another day in the evening', () {
      final today = SessionDraft(clock, now: () => now);
      expect(today.start, DateTime(2026, 12, 23, 11, 35));
      expect([today.hours, today.minutes, today.percent], ['0', '30', '']);
      expect(today.error, isNull);
      expect(SessionDraft(clock, day: '2026-12-20', now: () => now).start, DateTime(2026, 12, 20, 20));
    });

    test('sends only what changed, and keeps the exact rest', () {
      final d = edit();
      expect([d.start, d.minutes, d.percent, d.page], [DateTime(2026, 12, 22, 17, 15), '37', '34.3', '137']);
      expect(d.changes, isEmpty);
      expect(d.startedAt, session.startedAt);
      expect(d.endedAt, session.endedAt);
      d.minutes = '40';
      expect(d.changes, {'durationSeconds': 2400});
      d.start = DateTime(2026, 12, 22, 18);
      expect(d.changes['startedAt'], '2026-12-23T00:00:00.000Z');
    });

    test('a place can be typed as a page, and showing it in the other unit changes nothing', () {
      final d = edit()..showIn(pages: true);
      expect(d.changes, isEmpty);
      d.page = '200';
      expect(d.changes, {'endProgress': 50.0});
      d.showIn(pages: false);
      expect(d.percent, '50');
      d.percent = '';
      expect(d.changes, {'endProgress': null});
      d.percent = '40,5';
      expect(d.endProgress, 40.5);
    });

    test('says what is wrong', () {
      expect((edit()..start = DateTime(2026, 12, 23, 13)).error, contains('future'));
      expect((edit()..minutes = '0').error, contains('Time spent'));
      expect((edit()..hours = '25').error, contains('Time spent'));
      expect((edit()..hours = '2400000000').endedAt, isNull);
      expect((edit()..minutes = 'x').error, contains('Time spent'));
      expect((edit()..percent = '101').error, contains('Progress'));
      expect(
        (edit()
              ..showIn(pages: true)
              ..page = '500')
            .error,
        contains('page'),
      );
      expect(
        (edit(pages: null)
              ..showIn(pages: true)
              ..page = '5')
            .error,
        contains('page'),
      );
    });
  });

  test('a section added later goes after the one it follows', () {
    expect(mergeSectionOrder([], ['a', 'b', 'c']), ['a', 'b', 'c']);
    expect(mergeSectionOrder(['c', 'a'], ['a', 'b', 'c']), ['c', 'a', 'b']);
    expect(mergeSectionOrder(['gone', 'b'], ['a', 'b']), ['a', 'b']);
  });

  group('loading', () {
    test('pages follow the calendar, also when an answer is cut short', () async {
      final server = busyServer()..perAnswer = 5;
      final timeline = TimelineController(server.api);
      await timeline.load();
      timeline.need('2026-12-23');
      await pumpEventQueue();
      expect(timeline.days.keys, containsAll(['2026-12-23', '2026-12-05']));
      expect(timeline.days, hasLength(lessThan(20)));
      timeline.need('2026-11-10');
      await pumpEventQueue();
      expect(timeline.days.keys, contains('2026-11-10'));
      expect(server.asked('/days').every((q) => q['limit'] == '14' && q['order'] == 'newest'), isTrue);
      timeline.dispose();
    });

    test('a page that fails says so, and trying again brings it', () async {
      final server = busyServer();
      final timeline = TimelineController(server.api);
      await timeline.load();
      server.down = true;
      timeline.need('2026-11-10');
      await pumpEventQueue();
      expect(timeline.dayFailed('2026-11-10'), isTrue);
      server.down = false;
      await timeline.retry();
      timeline.need('2026-11-10');
      await pumpEventQueue();
      expect(timeline.dayFailed('2026-11-10'), isFalse);
      expect(timeline.days.keys, contains('2026-11-10'));
      timeline.dispose();
    });

    test('a refresh that finds no server keeps the list', () async {
      final server = busyServer();
      final timeline = TimelineController(server.api);
      await timeline.load();
      server.down = true;
      expect(await timeline.refresh(), isFalse);
      expect(timeline.days, isNotEmpty);
      timeline.dispose();
    });

    test('a refresh while a new filter loads keeps to the filter', () async {
      final server = busyServer();
      final timeline = TimelineController(server.api);
      await timeline.load();
      await Future.wait([timeline.load(const TimelineFilters(bookId: 2)), timeline.refresh()]);
      expect(timeline.loading, isFalse);
      expect(timeline.days.keys, ['2026-12-22']);
      timeline.dispose();
    });

    test('a page cut short by a refresh that fails can be asked for again', () async {
      final server = busyServer();
      final timeline = TimelineController(server.api);
      await timeline.load();
      final far = timeline.rows.whereType<TimelineDayRow>().last.day.day;
      final page = server.holds['/days'] = Completer<void>();
      timeline.need(far);
      server.down = true;
      expect(await timeline.refresh(), isFalse);
      server.down = false;
      page.complete();
      await pumpEventQueue();
      expect(timeline.days.containsKey(far), isFalse);
      timeline.need(far);
      await pumpEventQueue();
      expect(timeline.days.containsKey(far), isTrue);
      timeline.dispose();
    });

    test('nothing is asked by the old calendar while a new filter loads', () async {
      final server = busyServer();
      final timeline = TimelineController(server.api);
      await timeline.load();
      final calendar = server.holds['/calendar'] = Completer<void>();
      final loaded = timeline.load(const TimelineFilters(bookId: 1));
      await pumpEventQueue();
      final before = server.sent.length;
      timeline.need(timeline.rows.whereType<TimelineDayRow>().last.day.day);
      await pumpEventQueue();
      expect(server.sent.length, before);
      calendar.complete();
      await loaded;
      timeline.dispose();
    });

    test('a day that emptied loses its cover', () async {
      final server = busyServer();
      final timeline = TimelineController(server.api);
      await timeline.load();
      final gone = timeline.days.keys.first;
      server.days.remove(gone);
      await timeline.refresh();
      expect(timeline.days.containsKey(gone), isFalse);
      timeline.dispose();
    });

    test('a day folded during a refresh stays folded', () async {
      final server = busyServer();
      final timeline = TimelineController(server.api);
      await timeline.load();
      final day = timeline.days.keys.first;
      server.full = {day: server.days[day]!};
      await timeline.loadFullDay(day);
      expect(timeline.fullDays.containsKey(day), isTrue);
      final again = server.holds['/days/$day'] = Completer<void>();
      final refreshed = timeline.refresh();
      await pumpEventQueue();
      timeline.foldDay(day);
      again.complete();
      await refreshed;
      expect(timeline.fullDays, isEmpty);
      timeline.dispose();
    });

    test('only a server with a Timeline has one', () async {
      expect(await busyServer().api.stacksTimelineAvailable(), isTrue);
      expect(await TimelineServer(const [], features: const []).api.stacksTimelineAvailable(), isFalse);
    });
  });

  group('page', () {
    testWidgets('lists the days with their sittings', (tester) async {
      await show(tester, busyServer(), const TimelineScreen());
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('Today, Dec 23'), findsOneWidget);
      expect(find.text('Yesterday, Dec 22'), findsOneWidget);
      expect(find.text('2h 30m'), findsOneWidget);
      expect(find.text('83 to 100%'), findsOneWidget);
      expect(find.text('Finished'), findsOneWidget);
      expect(find.text('Started'), findsOneWidget);
      expect(find.text('1 day without reading'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the bar follows the month in view', (tester) async {
      await show(tester, busyServer(), const TimelineScreen());
      await tester.fling(find.byType(CustomScrollView), const Offset(0, -3000), 4000);
      await tester.pumpAndSettle();
      final bar = tester.widget<TimelineMonthBar>(find.byType(TimelineMonthBar));
      expect(bar.month.month, isNot('2026-12'));
      expect(tester.takeException(), isNull);
    });

    testWidgets('the calendar opens from the bar, and closing it goes to the day picked', (tester) async {
      await show(tester, busyServer(), const TimelineScreen());
      await tester.tap(find.text('December 2026'));
      await tester.pumpAndSettle();
      expect(find.byType(TimelineCalendarMonth), findsOneWidget);
      expect(find.text('finished'), findsOneWidget);
      expect(find.byType(TimelineDayCard), findsOneWidget);

      await tester.tap(find.text('22').first);
      await tester.pumpAndSettle();
      expect(find.text('Yesterday, Dec 22'), findsOneWidget);
      await tester.tap(find.text('21').first);
      await tester.pumpAndSettle();
      expect(find.text('No reading time'), findsOneWidget);

      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('Mon, Nov 30'), findsOneWidget);
      await tester.tap(find.text('10').first);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.byType(TimelineCalendarMonth), findsNothing);
      expect(find.text('Tue, Nov 10'), findsOneWidget);
      expect(tester.getTopLeft(find.text('Tue, Nov 10')).dy, lessThan(260));
      // Newer days are still above it.
      await tester.drag(find.byType(CustomScrollView), const Offset(0, 300));
      await tester.pumpAndSettle();
      expect(find.text('Wed, Nov 11'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('swiping turns the month, never past today', (tester) async {
      await show(tester, busyServer(), const TimelineScreen());
      await tester.tap(find.text('December 2026'));
      await tester.pumpAndSettle();
      await tester.fling(find.byType(TimelineCalendarMonth), const Offset(-250, 0), 1200);
      await tester.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      await tester.fling(find.byType(TimelineCalendarMonth), const Offset(250, 0), 1200);
      await tester.pumpAndSettle();
      expect(find.text('November 2026'), findsOneWidget);
    });

    testWidgets('a sitting opens with its parts, and narrows to its book', (tester) async {
      final server = busyServer();
      await show(tester, server, const TimelineScreen());
      await tester.tap(find.text('29 to 41%'));
      await tester.pumpAndSettle();
      expect(find.text('Tue, Dec 22 \u00b7 5:15 to 6:39 PM'), findsOneWidget);
      expect(find.text('5:15 to 5:57 PM'), findsOneWidget);
      expect(find.byTooltip('Edit session'), findsNWidgets(2));
      await tester.tap(find.text('Only this book'));
      await tester.pumpAndSettle();
      expect(server.asked('/calendar').last['bookId'], '1');
      expect(find.byType(InputChip), findsOneWidget);
      await tester.tap(find.byType(InputChip));
      await tester.pumpAndSettle();
      expect(server.asked('/calendar').last.containsKey('bookId'), isFalse);
    });

    testWidgets('deleting asks first, then takes every part', (tester) async {
      final server = busyServer();
      await show(tester, server, const TimelineScreen());
      final edits = timelineEdits.value;
      await tester.tap(find.text('29 to 41%'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete sitting?'), findsOneWidget);
      expect(server.changes, isEmpty);
      server.days['2026-12-22'] = timelineDay('2026-12-22', [(server.days['2026-12-22']!['sittings'] as List).first]);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pumpAndSettle();
      expect(server.changes.single.path, 'POST /books/1/sessions/delete');
      expect(server.changes.single.body, {
        'sessionIds': [30, 31],
      });
      expect(find.text('29 to 41%'), findsNothing);
      expect(timelineEdits.value, edits + 1);
      await settleToast(tester);
    });

    testWidgets('a delete that lands after its sheet was closed still counts', (tester) async {
      final server = busyServer();
      await show(tester, server, const TimelineScreen());
      final edits = timelineEdits.value;
      await tester.tap(find.text('29 to 41%'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      final answer = server.holds['/sessions/delete'] = Completer<void>();
      server.days['2026-12-22'] = timelineDay('2026-12-22', [(server.days['2026-12-22']!['sittings'] as List).first]);
      await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
      await tester.pump();
      await tester.tapAt(const Offset(20, 20));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.text('Delete sitting?'), findsNothing);
      expect(timelineEdits.value, edits);
      answer.complete();
      await tester.pumpAndSettle();
      expect(timelineEdits.value, edits + 1);
      expect(find.text('29 to 41%'), findsNothing);
    });

    testWidgets('trying again in the calendar brings the day', (tester) async {
      final server = busyServer();
      await show(tester, server, const TimelineScreen());
      server.down = true;
      await tester.tap(find.textContaining('December 2026').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.chevron_left_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsOneWidget);
      server.down = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Try again'), findsNothing);
      expect(find.byType(TimelineSittingRow), findsWidgets);
    });

    testWidgets('moving starts from the time it has', (tester) async {
      final server = busyServer();
      await show(tester, server, const TimelineScreen());
      await tester.tap(find.text('29 to 41%'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Move'));
      await tester.pumpAndSettle();
      expect(find.text('Move sitting'), findsOneWidget);
      expect(find.text('5:15 PM'), findsOneWidget);
      expect(find.textContaining('1h 24m in 2 parts'), findsOneWidget);
      await tester.tap(find.widgetWithText(FilledButton, 'Move'));
      await tester.pumpAndSettle();
      expect(server.changes, isEmpty);
    });

    testWidgets('a part can be corrected', (tester) async {
      final server = busyServer();
      await show(tester, server, const TimelineScreen());
      await tester.tap(find.text('29 to 41%'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Edit session').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Minutes'), '50');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(server.changes.single.path, 'PATCH /books/1/sessions/31');
      expect(server.changes.single.body, {'durationSeconds': 3000});
      await settleToast(tester);
    });

    testWidgets('a session is added to the day picked in the calendar', (tester) async {
      final server = busyServer();
      await show(tester, server, const TimelineScreen());
      await tester.tap(find.text('December 2026'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('21').first);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Add session'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('Choose a book first.'), findsOneWidget);
      await tester.tap(find.text('Choose a book'));
      await tester.pumpAndSettle();
      expect(find.text('Read lately'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Search books'), 'lantern');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Lantern Weather'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Add'));
      await tester.pumpAndSettle();
      expect(server.changes.single.path, 'POST /books/2/sessions');
      expect(server.changes.single.body, {'startedAt': '2026-12-22T02:00:00.000Z', 'durationMinutes': 30});
      await settleToast(tester);
    });

    testWidgets('filters and the order go to the server', (tester) async {
      final server = busyServer();
      await show(tester, server, const TimelineScreen());
      await tester.tap(find.byTooltip('Filters'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Listened'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Oldest first'));
      await tester.pumpAndSettle();
      expect(server.asked('/calendar').last, {'medium': 'listening'});
      expect(server.asked('/days').last['order'], 'oldest');
      await tester.tapAt(const Offset(200, 40));
      await tester.pumpAndSettle();
      expect(find.text('Fri, Nov 6'), findsOneWidget);
    });

    testWidgets('says when nothing is there, or the server is away', (tester) async {
      final server = TimelineServer(const []);
      await show(tester, server, const TimelineScreen());
      expect(find.text('Nothing here yet'), findsOneWidget);
      server
        ..down = true
        ..days = busyServer().days;
      await tester.pumpWidget(const SizedBox());
      await show(tester, server, const TimelineScreen(key: Key('again')));
      expect(find.text('The Timeline could not be loaded'), findsOneWidget);
      server.down = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Today, Dec 23'), findsOneWidget);
    });

    testWidgets('a day also tells what else happened on it', (tester) async {
      const day = '2026-12-22';
      final kept = sit(day, '09:00', 30, from: 10, to: 12);
      final server = TimelineServer(
        [
          timelineDay(
            day,
            [kept],
            {
              'more': {
                'sittings': 2,
                'seconds': 1200,
                'ended': 1,
                'bookIds': [2],
              },
              'removedSeconds': 600,
              'brief': {
                'books': 1,
                'seconds': 40,
                'sittings': [sit(day, '12:00', 0, book: 2, id: 70)],
              },
              'milestones': [
                for (var i = 0; i < 4; i++)
                  {
                    'attemptId': i,
                    'kind': 'completed',
                    'bookId': null,
                    'title': 'Old $i',
                    'days': 3,
                    'earlierReads': 0,
                  },
                {'attemptId': 9, 'kind': 'started', 'bookId': 2, 'earlierReads': 1},
                {'attemptId': 10, 'kind': 'something_new', 'bookId': 2},
              ],
              'achievements': [
                {'key': 'a', 'name': 'Night Owl', 'description': 'Read late', 'iconName': 'x', 'awardedAt': ''},
              ],
              'highlights': [
                {
                  'bookId': 2,
                  'highlightCount': 3,
                  'highlights': [
                    {'id': 1, 'text': 'A quiet line', 'note': 'Lovely', 'color': '#fff', 'createdAt': ''},
                  ],
                },
              ],
              'journal': [
                {'id': 1, 'bookId': 1, 'body': 'What a chapter.', 'createdAt': ''},
              ],
            },
          ),
        ],
        full: {
          day: timelineDay(day, [kept, sit(day, '13:00', 20, book: 2, from: 50, to: 60)]),
        },
      );
      await show(tester, server, const TimelineScreen());
      final card = find.byType(TimelineDayCard);
      Finder line(String text) => find.descendant(of: card, matching: find.textContaining(text, findRichText: true));
      for (final text in [
        'Show 2 more sittings, 1 finished',
        'Reading from a removed book',
        'What a chapter.',
        '3 highlights in Lantern Weather',
        'Finished 4 books',
        'Started Lantern Weather again',
        'Earned Night Owl',
        'Also opened 1 book briefly',
      ]) {
        expect(line(text), findsOneWidget, reason: text);
      }
      await tester.tap(line('Show 2 more'));
      await tester.pumpAndSettle();
      expect(find.text('50 to 60%'), findsOneWidget);
      await tester.tap(line('Show fewer'));
      await tester.pumpAndSettle();
      expect(find.text('50 to 60%'), findsNothing);
      await tester.tap(line('3 highlights'));
      await tester.pumpAndSettle();
      expect(find.text('A quiet line'), findsOneWidget);
      expect(find.text('2 more'), findsOneWidget);
      await tester.tap(line('Finished 4 books'));
      await tester.pumpAndSettle();
      expect(find.text('Old 3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('holds together with large text on a narrow phone', (tester) async {
      tester.view.physicalSize = const Size(340, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        timelineApp(
          busyServer().api,
          const MediaQuery(
            data: MediaQueryData(size: Size(340, 700), textScaler: TextScaler.linear(1.6)),
            child: TimelineScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byType(TimelineMonthBar));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  test('a milestone tells how long the read took', () {
    const read = TimelineMilestone(
      kind: TimelineMilestoneKind.completed,
      startedOn: '2026-12-03',
      endedOn: '2026-12-22',
      days: 20,
    );
    expect(timelineStory(read), 'Started Dec 3, 20 days');
  });

  group('on Stats', () {
    Widget section(Object? stats) => Scaffold(
      body: ListView(
        children: [TimelineStatsSection(title: const Text('Timeline'), stats: stats)],
      ),
    );

    testWidgets('shows the last sittings and opens the page', (tester) async {
      await show(tester, busyServer(), section(1));
      expect(find.text('Timeline'), findsOneWidget);
      expect(find.byType(TimelineSittingRow), findsNWidgets(3));
      await tester.tap(find.text('See all'));
      await tester.pumpAndSettle();
      expect(find.byType(TimelineScreen), findsOneWidget);
    });

    testWidgets('leaves no gap on a server without a Timeline', (tester) async {
      await show(tester, TimelineServer(const [], features: const []), section(1));
      expect(find.text('Timeline'), findsNothing);
    });
  });
}
