import 'dart:async';

import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/home/dashboard_prefs.dart';
import 'package:absorb/stacks/home/dashboard_tiles.dart';
import 'package:absorb/stacks/home/dashboard_view.dart';
import 'package:absorb/stacks/home/dashboard_widgets.dart';
import 'package:absorb/stacks/home/pick_for_me_button.dart';
import 'package:absorb/stacks/home/shelf_panel.dart';
import 'package:absorb/stacks/home/widget_customize.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'dashboard_fixture.dart';

Widget host(Widget child) => MaterialApp(
      theme: ThemeData(colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF7C6FBF), brightness: Brightness.dark)),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

class _SignedIn extends AuthProvider {
  _SignedIn(this.api);
  final ApiService api;

  @override
  ApiService? get apiService => api;
}

class FakeServer {
  final asked = <List<String>>[];
  final opened = <int>[];
  final goals = <int>[];
  final started = <(int, StartWay?)>[];
  var requestsOpened = 0;
  Map<String, dynamic> Function() answer = dashboardBatch;
  Object? error;

  DashboardSource get source => DashboardSource(
        load: (ids) async {
          asked.add(ids.toList());
          if (error != null) throw error!;
          final all = answer();
          return {
            'items': [
              for (final item in all['items'] as List)
                if (ids.contains((item as Map)['type'])) item,
            ],
          };
        },
        coverUrl: (_) => null,
        saveGoal: (books) async => goals.add(books),
        openBook: (_, id) => opened.add(id),
        startBook: (_, book, {prefer}) => started.add((book.book.bookId, prefer)),
        openRequests: (_) => requestsOpened++,
      );
}

Future<DashboardPrefs> prefsShowing(Iterable<DashboardWidgetType> shown) async {
  SharedPreferences.setMockInitialValues({});
  final prefs = DashboardPrefs();
  await prefs.load('test|ann');
  await prefs.save([...shown], DashboardWidgetType.values.toSet().difference(shown.toSet()));
  return prefs;
}

Finder tile(DashboardWidgetType type) => find.byKey(Key('dashboard-tile-${type.id}'));

Map<String, dynamic> manyBooksReading(int count) {
  final batch = dashboardBatch();
  final items = batch['items'] as List;
  final i = items.indexWhere((item) => (item as Map)['type'] == 'currently-reading');
  items[i] = {
    'type': 'currently-reading',
    'failed': false,
    'data': {
      'books': [
        for (var n = 1; n <= count; n++)
          {'bookId': n, 'title': 'Book $n', 'authors': ['Author $n'], 'progress': n * 10, 'hasCover': false, 'hasAudio': false},
      ],
    },
  };
  return batch;
}

void main() {
  test('Home widgets ask for the ebook cover, whatever cover shape the app is set to', () {
    final api = BookOrbitApiService(baseUrl: 'http://orbit.test', token: '');
    expect(Uri.parse(api.getCoverUrl('7')).queryParameters['medium'], 'audio');
    final url = Uri.parse(DashboardSource.of(api).coverUrl(7)!);
    expect(url.path, endsWith('/api/v1/books/7/thumbnail'));
    // Not strict, so a book with no ebook cover still gets its audiobook cover.
    expect(url.queryParameters, {'medium': 'ebook'});
  });

  testWidgets('the streak is a banner and the rest are tiles two to a row', (tester) async {
    final server = FakeServer();
    final prefs = await prefsShowing([
      DashboardWidgetType.readingStreak,
      DashboardWidgetType.readingGoal,
      DashboardWidgetType.monthlyChallenge,
      DashboardWidgetType.highlightOfTheDay,
    ]);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();

    expect(server.asked.single, ['reading-streak', 'reading-goal', 'monthly-challenge', 'highlight-of-the-day']);
    expect(tester.widget<Text>(find.byKey(const Key('dashboard-streak-count'))).data, '23');
    expect(find.text('days streak'), findsOneWidget);
    expect(find.text('Best: 41 days'), findsOneWidget);
    final off = tester.widget<Container>(find.byKey(const Key('dashboard-streak-day-3'))).decoration as BoxDecoration;
    final on = tester.widget<Container>(find.byKey(const Key('dashboard-streak-day-4'))).decoration as BoxDecoration;
    expect(off.color, isNot(on.color));

    expect(find.text('Reading Goal 2026'), findsOneWidget);
    expect(find.text('of 60'), findsOneWidget);
    expect(find.text('Genre Hopper'), findsOneWidget);
    expect(find.textContaining('The Beauty of the House'), findsOneWidget);

    final streak = tester.getRect(tile(DashboardWidgetType.readingStreak));
    final goal = tester.getRect(tile(DashboardWidgetType.readingGoal));
    final challenge = tester.getRect(tile(DashboardWidgetType.monthlyChallenge));
    final highlight = tester.getRect(tile(DashboardWidgetType.highlightOfTheDay));
    expect(goal.top, greaterThan(streak.bottom));
    expect(goal.top, challenge.top);
    expect(goal.height, challenge.height);
    expect(goal.width, lessThan(streak.width / 2));
    // The odd one out fills its row.
    expect(highlight.width, streak.width);
  });

  testWidgets('hidden widgets are not asked for, and showing one loads it', (tester) async {
    final server = FakeServer();
    final prefs = await prefsShowing([DashboardWidgetType.readingStreak]);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    expect(server.asked.single, ['reading-streak']);
    expect(tile(DashboardWidgetType.readingGoal), findsNothing);

    await prefs.save([DashboardWidgetType.readingStreak, DashboardWidgetType.highlightOfTheDay], DashboardWidgetType.values.toSet()
      ..removeAll([DashboardWidgetType.readingStreak, DashboardWidgetType.highlightOfTheDay]));
    await tester.pumpAndSettle();
    expect(server.asked.last, ['reading-streak', 'highlight-of-the-day']);
    expect(find.textContaining('The Beauty of the House'), findsOneWidget);

    await prefs.save(prefs.order, DashboardWidgetType.values.toSet());
    await tester.pumpAndSettle();
    expect(find.byType(DashboardTile), findsNothing);
  });

  testWidgets('a widget switched back on during a load keeps its numbers', (tester) async {
    final server = FakeServer();
    Completer<void>? gate;
    final source = DashboardSource(
      load: (ids) async {
        final answer = await server.source.load(ids);
        await gate?.future;
        return answer;
      },
      coverUrl: (_) => null,
    );
    final prefs = await prefsShowing([DashboardWidgetType.readingStreak]);
    await tester.pumpWidget(host(StacksDashboard(source: source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();

    final all = DashboardWidgetType.values.toSet();
    gate = Completer<void>();
    await prefs.save(prefs.order, all.difference({DashboardWidgetType.readingGoal}));
    await tester.pump();
    await prefs.save(prefs.order, all.difference({DashboardWidgetType.readingStreak}));
    await tester.pump();
    expect(server.asked, [
      ['reading-streak'],
      ['reading-goal'],
    ]);

    gate.complete();
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('dashboard-streak-count'))).data, '23');
  });

  testWidgets('a widget hidden through a reload loads afresh when shown again', (tester) async {
    final server = FakeServer();
    final all = DashboardWidgetType.values.toSet();
    final prefs = await prefsShowing([DashboardWidgetType.readingStreak, DashboardWidgetType.readingGoal]);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    expect(find.text('of 60'), findsOneWidget);

    server.answer = () => dashboardBatch(goal: 100);
    await prefs.save(prefs.order, all.difference({DashboardWidgetType.readingStreak, DashboardWidgetType.highlightOfTheDay}));
    await tester.pumpAndSettle();
    expect(server.asked.last, ['reading-streak', 'highlight-of-the-day']);

    await prefs.save(prefs.order, all.difference({DashboardWidgetType.readingStreak, DashboardWidgetType.readingGoal}));
    await tester.pumpAndSettle();
    expect(server.asked.last, ['reading-streak', 'reading-goal']);
    expect(find.text('of 100'), findsOneWidget);
  });

  testWidgets('a refreshed library reloads the widgets', (tester) async {
    final server = FakeServer();
    final prefs = await prefsShowing([DashboardWidgetType.readingStreak]);
    Widget at(Object signal) => host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs, refreshSignal: signal));
    final first = Object();
    await tester.pumpWidget(at(first));
    await tester.pumpAndSettle();
    await tester.pumpWidget(at(first));
    await tester.pumpAndSettle();
    expect(server.asked, hasLength(1));
  });

  testWidgets('a first open asks once, and a refresh waits out a pending or recent load', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final server = FakeServer();
    final prefs = DashboardPrefs();
    Widget at(Object signal) => host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs, refreshSignal: signal));
    await tester.pumpWidget(at(Object()));
    await tester.pumpAndSettle();
    expect(server.asked, hasLength(1));

    await tester.pumpWidget(at(Object()));
    await tester.pumpAndSettle();
    expect(server.asked, hasLength(1));
  });

  testWidgets('a refresh after a failed load tries again at once', (tester) async {
    final server = FakeServer()..error = Exception('offline');
    final prefs = await prefsShowing([DashboardWidgetType.readingStreak]);
    Widget at(Object signal) => host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs, refreshSignal: signal));
    await tester.pumpWidget(at(Object()));
    await tester.pumpAndSettle();
    expect(find.text('Could not load'), findsOneWidget);

    server.error = null;
    await tester.pumpWidget(at(Object()));
    await tester.pumpAndSettle();
    expect(server.asked, hasLength(2));
    expect(tester.widget<Text>(find.byKey(const Key('dashboard-streak-count'))).data, '23');
  });

  testWidgets('without book request access the Out Tuesday tile stays away', (tester) async {
    final server = FakeServer()..answer = () => dashboardBatch(releases: false);
    final prefs = await prefsShowing([DashboardWidgetType.readingStreak, DashboardWidgetType.upcomingReleases]);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    expect(tile(DashboardWidgetType.readingStreak), findsOneWidget);
    expect(tile(DashboardWidgetType.upcomingReleases), findsNothing);
  });

  testWidgets('a failed load and a failed widget say so', (tester) async {
    final server = FakeServer()..error = Exception('offline');
    final prefs = await prefsShowing([DashboardWidgetType.readingStreak, DashboardWidgetType.readingGoal]);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    expect(find.text('Could not load'), findsNWidgets(2));

    final one = FakeServer()
      ..answer = () => {
            'items': [
              {'type': 'reading-streak', 'failed': true, 'data': null},
              {'type': 'reading-goal', 'failed': false, 'data': {'goalBooks': null, 'completedBooks': 0, 'year': 2026}},
            ],
          };
    await tester.pumpWidget(host(StacksDashboard(key: UniqueKey(), source: one.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    expect(find.text('Could not load'), findsOneWidget);
    expect(find.text('Set a reading goal to track your progress'), findsOneWidget);
  });

  testWidgets('empty widgets use the website wording', (tester) async {
    final server = FakeServer()
      ..answer = () => {
            'items': [
              {'type': 'reading-streak', 'failed': false, 'data': {'currentStreak': 0, 'longestStreak': 0, 'lastSevenDays': []}},
              {'type': 'currently-reading', 'failed': false, 'data': {'books': []}},
              {'type': 'highlight-of-the-day', 'failed': false, 'data': null},
            ],
          };
    final prefs = await prefsShowing([
      DashboardWidgetType.readingStreak,
      DashboardWidgetType.currentlyReading,
      DashboardWidgetType.highlightOfTheDay,
    ]);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    expect(find.text('Read today to start your streak'), findsOneWidget);
    expect(find.text('No books in progress. Start reading one to see it here.'), findsOneWidget);
    expect(find.text('Highlight passages while reading to see them here'), findsOneWidget);
  });

  testWidgets('Pick for Me shows one book, Again shows the next, and Listen or Read starts it', (tester) async {
    final server = FakeServer();
    final prefs = await prefsShowing([DashboardWidgetType.pickForMe]);
    await prefs.setSize(DashboardWidgetType.pickForMe, DashboardWidgetSize.wide);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();

    expect(find.text('The Final Empire'), findsOneWidget);
    expect(find.text('Mistborn #1'), findsOneWidget);
    expect(find.text('On your want to read list'), findsOneWidget);
    expect(find.text('541 pages, about 15h'), findsOneWidget);
    expect(find.text('1 of 2'), findsOneWidget);

    expect(find.byKey(const Key('pick-for-me-start')), findsNothing);
    await tester.tap(find.byKey(const Key('pick-for-me-read')));
    await tester.pumpAndSettle();
    expect(server.started, [(7, StartWay.read)]);

    await tester.tap(find.byKey(const Key('pick-for-me-again')));
    await tester.pumpAndSettle();
    expect(find.text('The Well of Ascension'), findsOneWidget);
    expect(find.text('Next in Mistborn'), findsOneWidget);
    expect(find.text('2 of 2'), findsOneWidget);

    // An m4b with no file list from the server: Listen alone, with its headphones.
    expect(find.byKey(const Key('pick-for-me-read')), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('pick-for-me-listen')), matching: find.byIcon(LucideIcons.headphones)), findsOneWidget);
    await tester.tap(find.byKey(const Key('pick-for-me-listen')));
    await tester.pumpAndSettle();
    expect(server.started.last, (8, StartWay.listen));

    await tester.tap(find.byKey(const Key('pick-for-me-again')));
    await tester.pumpAndSettle();
    expect(find.text('The Final Empire'), findsOneWidget);
  });

  testWidgets('a small Pick for Me tile keeps Again, and its card opens the book', (tester) async {
    final server = FakeServer();
    final prefs = await prefsShowing([DashboardWidgetType.pickForMe]);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    expect(find.text('Mistborn #1'), findsNothing);
    await tester.tap(find.byKey(const Key('pick-for-me-again')));
    await tester.pumpAndSettle();
    expect(find.text('The Well of Ascension'), findsOneWidget);

    await tester.tap(find.text('The Well of Ascension'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dashboard-detail-pick-for-me')), findsOneWidget);
    await tester.tap(find.descendant(of: find.byKey(const Key('dashboard-detail-pick-for-me')), matching: find.byKey(const Key('pick-for-me-listen'))));
    await tester.pumpAndSettle();
    expect(server.started, [(7, StartWay.listen)]);
    expect(find.byKey(const Key('dashboard-detail-pick-for-me')), findsNothing);
  });

  testWidgets('without the server naming its files, Pick for Me asks the app which formats a book has', (tester) async {
    final asked = <int>[];
    final server = FakeServer()
      ..answer = () => {
            'items': [
              {
                'type': 'pick-for-me',
                'failed': false,
                'data': {
                  'books': [
                    {'bookId': 5, 'title': 'Both', 'hasCover': false, 'fileFormat': 'epub', 'reason': 'short'},
                  ],
                },
              },
            ],
          };
    final base = server.source;
    final source = DashboardSource(
      load: base.load,
      coverUrl: base.coverUrl,
      startBook: base.startBook,
      formatsOf: (id) async {
        asked.add(id);
        return (audio: true, ebook: true);
      },
    );
    final prefs = await prefsShowing([DashboardWidgetType.pickForMe]);
    await prefs.setSize(DashboardWidgetType.pickForMe, DashboardWidgetSize.wide);
    await tester.pumpWidget(host(StacksDashboard(source: source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    expect(asked, [5]);
    expect(find.byKey(const Key('pick-for-me-listen')), findsOneWidget);
    expect(find.byKey(const Key('pick-for-me-read')), findsOneWidget);
  });

  testWidgets('the Library sheet shows the same picks and starts one', (tester) async {
    final server = FakeServer();
    final started = <(int, StartWay?)>[];
    await tester.pumpWidget(host(PickForMeSheet(
      source: server.source,
      onOpen: (_) {},
      onStart: (book, prefer) => started.add((book.book.bookId, prefer)),
    )));
    await tester.pumpAndSettle();
    expect(server.asked, [
      ['pick-for-me'],
    ]);
    expect(find.text('The Final Empire'), findsOneWidget);
    await tester.tap(find.byKey(const Key('pick-for-me-listen')));
    expect(started, [(7, StartWay.listen)]);

    final failing = FakeServer()..error = Exception('offline');
    await tester.pumpWidget(host(PickForMeSheet(key: UniqueKey(), source: failing.source, onOpen: (_) {}, onStart: (_, __) {})));
    await tester.pumpAndSettle();
    expect(find.text('Could not load'), findsOneWidget);
    failing.error = null;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('The Final Empire'), findsOneWidget);
  });

  testWidgets('the Library button shows on a BookOrbit server only', (tester) async {
    Future<void> pumpWith(AuthProvider auth) => tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
          value: auth,
          child: const MaterialApp(home: Scaffold(body: StacksPickForMeButton())),
        ));
    await pumpWith(AuthProvider());
    expect(find.byKey(const Key('library-pick-for-me')), findsNothing);
    final orbit = BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: MockClient((_) async => http.Response('{}', 404)));
    await pumpWith(_SignedIn(orbit));
    expect(find.byKey(const Key('library-pick-for-me')), findsOneWidget);
    expect(find.byTooltip('Pick for Me'), findsOneWidget);
  });

  testWidgets('the Library button sheet starts the book, opens its page, and falls back to the page', (tester) async {
    final server = FakeServer();
    Future<void> openSheet(DashboardSource source) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(onPressed: () => showPickForMeSheet(context, source), child: const Text('open')),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await openSheet(server.source);
    await tester.tap(find.byKey(const Key('pick-for-me-read')));
    await tester.pumpAndSettle();
    expect(server.started, [(7, StartWay.read)]);
    expect(find.byType(PickForMeSheet), findsNothing);

    await openSheet(server.source);
    await tester.tap(find.byWidgetPredicate((w) => w.runtimeType.toString() == '_BookCover'));
    await tester.pumpAndSettle();
    expect(server.opened, [7]);

    final base = server.source;
    await openSheet(DashboardSource(load: base.load, coverUrl: base.coverUrl, openBook: base.openBook));
    await tester.tap(find.byKey(const Key('pick-for-me-listen')));
    await tester.pumpAndSettle();
    expect(server.opened, [7, 7]);
    expect(server.started, [(7, StartWay.read)]);
  });

  testWidgets('Pick for Me on an older server says it needs the website update, and an empty one says so', (tester) async {
    final server = FakeServer()
      ..answer = () => {
            'items': [
              {'type': 'pick-for-me', 'failed': false, 'unsupported': true, 'data': null},
            ],
          };
    final prefs = await prefsShowing([DashboardWidgetType.pickForMe]);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    expect(find.text('Needs the latest website update'), findsOneWidget);

    final empty = FakeServer()
      ..answer = () => {
            'items': [
              {'type': 'pick-for-me', 'failed': false, 'data': {'books': []}},
            ],
          };
    await tester.pumpWidget(host(StacksDashboard(key: UniqueKey(), source: empty.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    expect(find.text('Every book here has been opened.'), findsOneWidget);
  });

  testWidgets('wide and large widgets fill their row and show more', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final server = FakeServer();
    final prefs = await prefsShowing([
      DashboardWidgetType.readingStreak,
      DashboardWidgetType.currentlyReading,
      DashboardWidgetType.readingGoal,
      DashboardWidgetType.monthlyChallenge,
      DashboardWidgetType.upcomingReleases,
    ]);
    await prefs.setSize(DashboardWidgetType.currentlyReading, DashboardWidgetSize.large);
    await prefs.setSize(DashboardWidgetType.upcomingReleases, DashboardWidgetSize.wide);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();

    final streak = tester.getRect(tile(DashboardWidgetType.readingStreak));
    final reading = tester.getRect(tile(DashboardWidgetType.currentlyReading));
    final goal = tester.getRect(tile(DashboardWidgetType.readingGoal));
    final challenge = tester.getRect(tile(DashboardWidgetType.monthlyChallenge));
    final releases = tester.getRect(tile(DashboardWidgetType.upcomingReleases));
    expect(reading.width, streak.width);
    expect(releases.width, streak.width);
    expect(goal.top, greaterThan(reading.bottom));
    expect(goal.top, challenge.top);
    expect(goal.width, lessThan(streak.width / 2));
    expect(releases.top, greaterThan(goal.bottom));

    // Both books and their authors show on Home, and a book opens straight from the tile.
    expect(find.text('+1 more'), findsNothing);
    expect(find.text('Susanna Clarke'), findsOneWidget);
    expect(find.text('Hilary Mantel'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dashboard-book-2')));
    await tester.pumpAndSettle();
    expect(server.opened, [2]);
    expect(find.byKey(const Key('dashboard-detail-currently-reading')), findsNothing);
  });

  testWidgets('a large Currently Reading lists five books and the rest under See all', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final server = FakeServer()..answer = () => manyBooksReading(7);
    final prefs = await prefsShowing([DashboardWidgetType.currentlyReading]);
    await prefs.setSize(DashboardWidgetType.currentlyReading, DashboardWidgetSize.large);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();

    expect(find.text('Book 5'), findsOneWidget);
    expect(find.text('Book 6'), findsNothing);
    await tester.tap(find.text('See all 7'));
    await tester.pumpAndSettle();
    final sheet = find.byKey(const Key('dashboard-detail-currently-reading'));
    expect(find.descendant(of: sheet, matching: find.text('Book 7')), findsOneWidget);
    await tester.tap(find.descendant(of: sheet, matching: find.text('Book 7')));
    await tester.pumpAndSettle();
    expect(server.opened, [7]);
    expect(sheet, findsNothing);

    await prefs.setSize(DashboardWidgetType.currentlyReading, DashboardWidgetSize.wide);
    await tester.pumpAndSettle();
    expect(find.text('Book 1'), findsOneWidget);
    expect(find.text('Book 2'), findsOneWidget);
    expect(find.text('Book 3'), findsNothing);
    expect(find.text('+5 more'), findsOneWidget);
  });

  testWidgets('pressing and holding a widget changes its size or hides it', (tester) async {
    final server = FakeServer();
    final prefs = await prefsShowing([DashboardWidgetType.readingStreak, DashboardWidgetType.readingGoal, DashboardWidgetType.monthlyChallenge]);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    final full = tester.getRect(tile(DashboardWidgetType.readingStreak)).width;
    expect(tester.getRect(tile(DashboardWidgetType.readingGoal)).width, lessThan(full / 2));

    await tester.longPress(tile(DashboardWidgetType.readingGoal));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dashboard-options-reading-goal')), findsOneWidget);
    expect(find.text('Widget size'), findsOneWidget);
    await tester.tap(find.byKey(const Key('dashboard-size-wide')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('dashboard-options-reading-goal')), findsNothing);
    expect(prefs.sizeOf(DashboardWidgetType.readingGoal), DashboardWidgetSize.wide);
    expect(tester.getRect(tile(DashboardWidgetType.readingGoal)).width, full);
    expect(server.asked.length, 1);

    // The streak is always a banner, so it only offers hiding.
    await tester.longPress(tile(DashboardWidgetType.readingStreak));
    await tester.pumpAndSettle();
    expect(find.text('Widget size'), findsNothing);
    await tester.tap(find.byKey(const Key('dashboard-options-hide')));
    await tester.pumpAndSettle();
    expect(prefs.hidden, contains(DashboardWidgetType.readingStreak));
    expect(tile(DashboardWidgetType.readingStreak), findsNothing);
  });

  testWidgets('the press-and-hold sheet scrolls on a short screen with large text', (tester) async {
    tester.view.physicalSize = const Size(1080, 900);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final server = FakeServer();
    final prefs = await prefsShowing([DashboardWidgetType.readingGoal]);
    await tester.pumpWidget(MediaQuery(
      data: const MediaQueryData(textScaler: TextScaler.linear(2)),
      child: host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)),
    ));
    await tester.pumpAndSettle();
    await tester.longPress(tile(DashboardWidgetType.readingGoal));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(find.byKey(const Key('dashboard-options-hide')), 50,
        scrollable: find.descendant(of: find.byType(BottomSheet), matching: find.byType(Scrollable)).first);
    await tester.tap(find.byKey(const Key('dashboard-options-hide')));
    await tester.pumpAndSettle();
    expect(prefs.hidden, contains(DashboardWidgetType.readingGoal));
  });

  testWidgets('every widget draws at every size', (tester) async {
    tester.view.physicalSize = const Size(1080, 9000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final server = FakeServer();
    final prefs = await prefsShowing(DashboardWidgetType.values);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    for (final size in DashboardWidgetSize.values) {
      await prefs.save(prefs.order, prefs.hidden, sizes: {for (final t in DashboardWidgetType.values) t: size});
      await tester.pumpAndSettle();
      expect(find.byType(DashboardTile), findsNWidgets(DashboardWidgetType.values.length), reason: size.id);
      expect(tester.takeException(), isNull, reason: size.id);
    }
    expect(find.text('Piranesi'), findsWidgets);
  });

  testWidgets('every tile opens its fuller card', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);
    final server = FakeServer();
    final prefs = await prefsShowing(DashboardWidgetType.values);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    expect(find.byType(DashboardTile), findsNWidgets(DashboardWidgetType.values.length));

    for (final type in DashboardWidgetType.values) {
      if (type == DashboardWidgetType.readingStreak) continue;
      await tester.tap(tile(type));
      await tester.pumpAndSettle();
      expect(find.byKey(Key('dashboard-detail-${type.id}')), findsOneWidget, reason: type.id);
      await tester.tapAt(const Offset(10, 10));
      await tester.pumpAndSettle();
    }
  });

  testWidgets('a book in a card opens its details, and Out Tuesday opens Book Requests', (tester) async {
    final server = FakeServer();
    final prefs = await prefsShowing([DashboardWidgetType.currentlyReading, DashboardWidgetType.upcomingReleases]);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();

    expect(find.text('+1 more'), findsOneWidget);
    await tester.tap(tile(DashboardWidgetType.currentlyReading));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wolf Hall'));
    await tester.pumpAndSettle();
    expect(server.opened, [2]);

    await tester.tap(tile(DashboardWidgetType.upcomingReleases));
    await tester.pumpAndSettle();
    expect(find.text('In library'), findsOneWidget);
    await tester.tap(find.text('2 more on Book Requests'));
    await tester.pumpAndSettle();
    expect(server.requestsOpened, 1);
  });

  testWidgets('the reading goal is set from its card and the numbers reload', (tester) async {
    final server = FakeServer()..answer = () => dashboardBatch(goal: null);
    final prefs = await prefsShowing([DashboardWidgetType.readingGoal]);
    await tester.pumpWidget(host(StacksDashboard(source: server.source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();

    await tester.tap(tile(DashboardWidgetType.readingGoal));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('dashboard-goal-save')));
    await tester.pumpAndSettle();
    expect(find.text('Enter a number from 1 to 999'), findsOneWidget);
    expect(server.goals, isEmpty);

    server.answer = dashboardBatch;
    await tester.enterText(find.byKey(const Key('dashboard-goal-field')), '60');
    await tester.tap(find.byKey(const Key('dashboard-goal-save')));
    await tester.pumpAndSettle();
    expect(server.goals, [60]);
    expect(server.asked, hasLength(2));
    expect(find.text('of 60'), findsOneWidget);
  });

  testWidgets('the greeting uses the first name and the time of day', (tester) async {
    await tester.pumpWidget(host(StacksGreeting(
      names: () async => (name: 'Hads Dawson', username: 'hads'),
      fallbackName: 'hads',
      now: () => DateTime(2026, 12, 11, 14),
    )));
    expect(tester.widget<Text>(find.byKey(const Key('dashboard-greeting'))).textSpan!.toPlainText(), 'Good afternoon, hads');
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('dashboard-greeting'))).textSpan!.toPlainText(), 'Good afternoon, Hads');
    expect(find.text('DASHBOARD'), findsOneWidget);

    await tester.pumpWidget(host(StacksGreeting(key: UniqueKey(), names: () async => throw Exception('offline'), now: () => DateTime(2026, 12, 11, 6))));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const Key('dashboard-greeting'))).textSpan!.toPlainText(), 'Good morning, there');
  });

  testWidgets('the Widgets tab hides, reorders and resets, and keeps nothing until saved', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = DashboardPrefs();
    await prefs.load('test|ann');
    final draft = StacksWidgetDraft(prefs);
    var tab = 0;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(
          builder: (context, setState) => Column(children: [
            StacksCustomizeTabs(tab: tab, onChanged: (t) => setState(() => tab = t)),
            Expanded(child: tab == 0 ? StacksWidgetCustomizeList(draft: draft) : const Text('shelves here')),
          ]),
        ),
      ),
    ));
    expect(find.text('Reading Streak'), findsOneWidget);
    expect(find.text('Out Tuesday'), findsOneWidget);

    await tester.tap(find.byKey(const Key('customize-widget-eye-monthly-challenge')));
    await tester.pump();
    expect(draft.hidden, contains(DashboardWidgetType.monthlyChallenge));
    expect(prefs.hidden, isNot(contains(DashboardWidgetType.monthlyChallenge)));

    await tester.tap(find.byKey(const Key('customize-widget-eye-monthly-challenge')));
    await tester.pump();
    expect(draft.hidden, isNot(contains(DashboardWidgetType.monthlyChallenge)));

    draft.move(2, 0);
    draft.toggle(DashboardWidgetType.readingStreak);
    await draft.save();
    expect(prefs.order.first, DashboardWidgetType.readingGoal);
    expect(prefs.visible, isNot(contains(DashboardWidgetType.readingStreak)));

    draft.reset();
    await draft.save();
    expect(prefs.order, dashboardDefaultOrder);
    expect(prefs.hidden, dashboardDefaultHidden);

    await tester.tap(find.byKey(const Key('customize-tab-1')));
    await tester.pump();
    expect(find.text('shelves here'), findsOneWidget);
  });

  testWidgets('the Widgets tab changes sizes only when saved, and Reset puts them back', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = DashboardPrefs();
    await prefs.load('test|ann');
    final draft = StacksWidgetDraft(prefs);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StacksWidgetCustomizeList(draft: draft))));
    expect(find.byKey(const Key('customize-widget-size-reading-streak')), findsNothing);
    final chip = find.byKey(const Key('customize-widget-size-currently-reading'));
    expect(find.descendant(of: chip, matching: find.text('Small')), findsOneWidget);

    await tester.tap(chip);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('customize-size-option-large')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: chip, matching: find.text('Large')), findsOneWidget);
    expect(prefs.sizeOf(DashboardWidgetType.currentlyReading), DashboardWidgetSize.small);

    await draft.save();
    expect(prefs.sizeOf(DashboardWidgetType.currentlyReading), DashboardWidgetSize.large);

    draft.reset();
    await draft.save();
    expect(prefs.sizes, isEmpty);
  });

  testWidgets('an untouched Widgets tab follows choices read after it opened and saves nothing over them', (tester) async {
    SharedPreferences.setMockInitialValues({
      'stacks_dashboard_widgets_test|ann': '{"order":["highlight-of-the-day","reading-streak"],"hidden":["reading-streak"]}',
    });
    final prefs = DashboardPrefs();
    final draft = StacksWidgetDraft(prefs);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StacksWidgetCustomizeList(draft: draft))));
    expect(draft.order.first, DashboardWidgetType.readingStreak);

    await tester.runAsync(() => prefs.load('test|ann'));
    await tester.pump();
    expect(draft.order.first, DashboardWidgetType.highlightOfTheDay);
    expect(tester.getTopLeft(find.text('Highlight of the Day')).dy, lessThan(tester.getTopLeft(find.text('Reading Streak')).dy));

    await draft.save();
    expect(draft.changed, isFalse);
    expect(prefs.order.first, DashboardWidgetType.highlightOfTheDay);
    expect(prefs.hidden, {DashboardWidgetType.readingStreak});
  });

  testWidgets('a second goal save is ignored while the first is still going', (tester) async {
    final saves = <int>[];
    final gate = Completer<void>();
    final server = FakeServer()..answer = () => dashboardBatch(goal: null);
    final source = DashboardSource(
      load: server.source.load,
      coverUrl: (_) => null,
      saveGoal: (books) {
        saves.add(books);
        return gate.future;
      },
      openBook: (_, _) {},
      openRequests: (_) {},
    );
    final prefs = await prefsShowing([DashboardWidgetType.readingGoal]);
    await tester.pumpWidget(host(StacksDashboard(source: source, scope: 'test|ann', prefs: prefs)));
    await tester.pumpAndSettle();
    await tester.tap(tile(DashboardWidgetType.readingGoal));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('dashboard-goal-field')), '60');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    await tester.enterText(find.byKey(const Key('dashboard-goal-field')), '70');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump();
    expect(saves, [60]);

    gate.complete();
    await tester.pumpAndSettle();
  });

  testWidgets('a shelf heading shows the website icon, the count and a way in', (tester) async {
    await tester.pumpWidget(host(const StacksShelfHeading(
      icon: Icons.album_outlined,
      title: 'Recently Added',
      count: 20,
      sectionId: 'recently-added',
      tappable: true,
    )));
    expect(find.text('Recently Added'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    expect(find.byIcon(LucideIcons.sparkles), findsOneWidget);
    expect(find.byIcon(LucideIcons.chevronRight), findsOneWidget);

    expect(stacksShelfIcon('genre:Fantasy', Icons.album_outlined), LucideIcons.tag);
    expect(stacksShelfIcon('continue-listening', Icons.album_outlined), LucideIcons.headphones);
    expect(stacksShelfIcon('collection:9', Icons.collections_bookmark_rounded), Icons.collections_bookmark_rounded);
    expect(stacksShelfIcon(null, Icons.album_outlined), Icons.album_outlined);
  });

  testWidgets('a shelf sits in a bordered panel, and an empty shelf adds nothing', (tester) async {
    late List<Widget> empty;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(builder: (context) {
          empty = stacksShelfPanel(context, const []);
          return CustomScrollView(slivers: [
            ...stacksShelfPanel(context, const [
              SliverToBoxAdapter(child: Text('heading')),
              SliverToBoxAdapter(child: SizedBox(height: 100, child: Text('covers'))),
            ]),
          ]);
        }),
      ),
    ));
    expect(empty, isEmpty);
    expect(find.text('heading'), findsOneWidget);
    expect(find.text('covers'), findsOneWidget);
    expect(find.byType(DecoratedSliver), findsNWidgets(2));
    expect(tester.getTopLeft(find.text('heading')).dx, 12);
  });
}
