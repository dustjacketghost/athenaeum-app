import 'dart:convert';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/l10n/app_localizations_en.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/bookorbit_mapper.dart';
import 'package:absorb/services/scoped_prefs.dart';
import 'package:absorb/services/server_notifications.dart';
import 'package:absorb/services/socket_service.dart';
import 'package:absorb/stacks/book_dock/book_dock_counts.dart';
import 'package:absorb/stacks/book_dock/book_dock_row.dart';
import 'package:absorb/stacks/book_dock/book_dock_screen.dart';
import 'package:absorb/stacks/book_dock/book_dock_search.dart';
import 'package:absorb/stacks/book_dock/book_dock_waiting.dart';
import 'package:absorb/stacks/book_dock/book_dock_waiting_builder.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> dockFile(
  int id, {
  String? title,
  String status = 'ready',
  String? hold,
  Map<String, dynamic>? detail,
  int? library = 3,
  String? error,
  num? confidence,
}) => {
  'id': id,
  'fileName': 'file$id.epub',
  'fileSize': 6396314,
  'format': 'epub',
  'status': status,
  'selectedMetadata': {
    'title': title ?? 'Book $id',
    'authors': ['Ann Author'],
  },
  'targetLibraryId': library,
  'targetFolderId': library == null ? null : 1,
  'confidence': confidence,
  'errorMessage': error,
  'holdReason': hold,
  'holdDetail': detail,
  'createdAt': '2026-12-20T10:00:00.000Z',
  'updatedAt': '2026-12-20T10:00:00.000Z',
  'unitFiles': const [],
};

Map<String, dynamic> dockCounts({int onHold = 0, int working = 0, int ready = 0, int error = 0, int merged = 0}) => {
  'total': onHold + working + ready + error,
  'working': working,
  'onHold': onHold,
  'ready': ready,
  'error': error,
  'merged': merged,
};

/// A server with [files] in its Book Dock, filtering and paging as it does.
class FakeServer {
  List<Map<String, dynamic>> files;
  bool access;
  bool down = false;
  final asked = <Uri>[];
  FakeServer(this.files, {this.access = true});

  late final api = BookOrbitApiService(
    baseUrl: 'http://orbit.test',
    token: '',
    httpClient: MockClient((req) async => _answer(req)),
  );

  List<Map<String, String>> get filesAsked => [
    for (final u in asked)
      if (u.path.endsWith('/book-dock/files')) u.queryParameters,
  ];

  http.Response _json(Object body) =>
      http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});

  bool _held(Map<String, dynamic> f) => f['status'] == 'ready' && f['holdReason'] != null;
  bool _clear(Map<String, dynamic> f) => f['status'] == 'ready' && f['holdReason'] == null;

  http.Response _answer(http.Request req) {
    asked.add(req.url);
    if (down) return http.Response('{}', 500);
    final q = req.url.queryParameters;
    switch (req.url.path) {
      case '/api/v1/auth/me':
        return _json({
          'id': 1,
          'username': 'reader',
          'permissions': [if (access) 'book_dock_access'],
        });
      case '/api/v1/libraries':
        return _json([
          {'id': 3, 'name': 'Fiction', 'folders': const []},
        ]);
      case '/api/v1/book-dock/summary':
        return _json({
          'total': files.length,
          'docks': [
            {
              'dockId': null,
              ...dockCounts(
                onHold: files.where(_held).length,
                ready: files.where(_clear).length,
                error: files.where((f) => f['status'] == 'error').length,
                working: files.where((f) => f['status'] == 'fetching').length,
              ),
            },
          ],
        });
      case '/api/v1/book-dock/files':
        final search = (q['search'] ?? '').toLowerCase();
        final found = [
          for (final f in files)
            if ((q['hold'] == null || (q['hold'] == 'held' ? _held(f) : _clear(f))) &&
                (q['status'] == null ||
                    (q['status'] == 'pending' ? f['status'] == 'fetching' : f['status'] == q['status'])) &&
                '${(f['selectedMetadata'] as Map)['title']}'.toLowerCase().contains(search))
              f,
        ];
        final limit = int.parse(q['limit']!);
        final from = (int.parse(q['page']!) - 1) * limit;
        return _json({'items': found.skip(from).take(limit).toList(), 'total': found.length});
    }
    return http.Response('{}', 404);
  }
}

class SignedIn extends AuthProvider {
  @override
  final ApiService? apiService;
  SignedIn(this.apiService);
}

Future<void> show(WidgetTester tester, ApiService api, Widget child) async {
  tester.view.physicalSize = const Size(400, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => SignedIn(api)),
        ChangeNotifierProvider<LibraryProvider>(create: (_) => LibraryProvider()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: child,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    return BookDockWaiting.refresh(null);
  });

  group('counts', () {
    test('add up the docks', () {
      final counts = BookDockCounts.fromSummary({
        'ready': 99,
        'docks': [dockCounts(onHold: 2, ready: 3), dockCounts(onHold: 1, working: 4, error: 5)],
      });
      expect(counts.total, 15);
      expect([for (final v in BookDockView.values) counts.of(v)], [15, 3, 4, 3, 5, 0]);
    });

    test('come from the overall numbers on a server without docks', () {
      final counts = BookDockCounts.fromSummary({'total': 6, 'ready': 4, 'working': 1, 'error': 1});
      expect(counts.total, 6);
      expect(counts.of(BookDockView.ready), 4);
      expect(counts.of(BookDockView.onHold), 0);
    });
  });

  group('server calls', () {
    test('Book Dock is not among the libraries', () async {
      final libraries = await FakeServer([dockFile(1)]).api.getLibraries();
      expect([for (final l in libraries) (l as Map)['name']], ['Fiction']);
    });

    test('each chip asks as the website does', () async {
      final server = FakeServer([]);
      for (final view in BookDockView.values) {
        await server.api.stacksBookDockFiles(view: view);
      }
      expect(
        [for (final q in server.filesAsked) (q['status'], q['hold'])],
        [(null, null), (null, 'held'), ('pending', null), (null, 'clear'), ('error', null), (null, 'merged')],
      );
      expect(server.filesAsked.first, {'page': '1', 'limit': '50', 'sort': 'attention', 'order': 'desc'});
    });

    test('a server that fails gives null, not an empty dock', () async {
      final server = FakeServer([dockFile(1)])..down = true;
      expect(await server.api.stacksBookDockFiles(), isNull);
      expect(await server.api.stacksBookDockCounts(), isNull);
    });
  });

  group('status line', () {
    final l = AppLocalizationsEn();
    const cs = ColorScheme.dark();
    String text(Map<String, dynamic> file) => bookDockStateOf(
      BookOrbitMapper.dockItem(file),
      cs: cs,
      l: l,
      libraryName: (id) => id == '3' ? 'Fiction' : null,
    ).text;

    test('says what each file waits for', () {
      expect(text(dockFile(1)), 'Fiction');
      expect(text(dockFile(1, status: 'fetching')), 'Looking up');
      expect(text(dockFile(1, status: 'error', error: 'Not an EPUB')), 'Not an EPUB');
      expect(text(dockFile(1, status: 'error')), 'Error');
      expect(text(dockFile(1, hold: 'low_confidence', detail: {'confidence': 61})), '61% match');
      expect(text(dockFile(1, hold: 'low_confidence')), 'Low match');
      expect(text(dockFile(1, hold: 'duplicate', detail: {'libraryName': 'Kids'})), 'Already in Kids');
      expect(
        text(dockFile(1, hold: 'duplicate', detail: {'libraryName': 'Kids', 'suspect': true})),
        'Possible match in Kids',
      );
      expect(text(dockFile(1, hold: 'destination_conflict')), 'Path taken');
      expect(text(dockFile(1, hold: 'unsupported_layout', detail: {'libraryName': 'Kids'})), "Doesn't fit Kids");
      expect(text(dockFile(1, hold: 'no_destination', library: null)), 'No destination');
      expect(text(dockFile(1, hold: 'no_folder')), 'Folder removed');
      expect(text(dockFile(1, hold: 'waiting_for_manager')), 'Waiting for a manager');
      expect(text(dockFile(1, hold: 'something_new')), 'Waiting for review');
      expect(text(dockFile(1, library: null)), 'No destination');
    });

    test('names the file, with every format of a merged one', () {
      final file = dockFile(1);
      expect(bookDockFileLine(BookOrbitMapper.dockItem(file)), 'EPUB \u00b7 6.1 MB');
      file['mergedFiles'] = [
        {'id': 2, 'fileName': 'a.m4b', 'format': 'm4b'},
      ];
      expect(bookDockFileLine(BookOrbitMapper.dockItem(file)), 'EPUB + M4B \u00b7 6.1 MB');
    });
  });

  group('page', () {
    testWidgets('shows the files, and chips only for what is there', (tester) async {
      final server = FakeServer([
        dockFile(1, title: 'Held one', hold: 'low_confidence', detail: {'confidence': 61}),
        dockFile(2, title: 'Ready one'),
      ]);
      await show(tester, server.api, const BookDockScreen());
      expect(find.text('Held one'), findsOneWidget);
      expect(find.text('61% match'), findsOneWidget);
      expect(find.text('All  2'), findsOneWidget);
      expect(find.text('Error', findRichText: true), findsNothing);
      expect(find.textContaining('Working'), findsNothing);

      await tester.tap(find.text('On hold  1'));
      await tester.pumpAndSettle();
      expect(find.text('Held one'), findsOneWidget);
      expect(find.text('Ready one'), findsNothing);
    });

    testWidgets('searches on the server, and clears', (tester) async {
      final server = FakeServer([dockFile(1, title: 'Wings'), dockFile(2, title: 'Roots')]);
      await show(tester, server.api, const BookDockScreen());
      await tester.enterText(find.byType(TextField), 'wing');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(server.filesAsked.last['search'], 'wing');
      expect(find.text('Wings'), findsOneWidget);
      expect(find.text('Roots'), findsNothing);

      await tester.tap(find.byIcon(Icons.clear_rounded));
      await tester.pumpAndSettle();
      expect(find.text('Roots'), findsOneWidget);
    });

    testWidgets('says when a search finds nothing under the chosen chip', (tester) async {
      final server = FakeServer([dockFile(1, title: 'Wings'), dockFile(2, title: 'Roots', hold: 'no_folder')]);
      await show(tester, server.api, const BookDockScreen());
      await tester.tap(find.text('On hold  1'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'wing');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.text('Nothing under On hold matches'), findsOneWidget);
    });

    testWidgets('opens on a search handed to it', (tester) async {
      final server = FakeServer([dockFile(1, title: 'Wings'), dockFile(2, title: 'Roots')]);
      await show(tester, server.api, const BookDockScreen(query: 'root'));
      expect(find.text('Roots'), findsOneWidget);
      expect(find.text('Wings'), findsNothing);
    });

    testWidgets('scrolling brings every page, none skipped after a removal', (tester) async {
      final server = FakeServer([for (var i = 1; i <= 120; i++) dockFile(i)]);
      await show(tester, server.api, const BookDockScreen());
      expect(server.filesAsked, hasLength(1));

      server.files.removeAt(0);
      SocketService().emitLocalItemRemoved({
        'id': BookOrbitMapper.dockItem(dockFile(1))['id'],
        'libraryId': ApiService.bookDockLibraryId,
      });
      await tester.pumpAndSettle();
      expect(find.text('Book 1'), findsNothing);

      for (final book in ['Book 51', 'Book 100', 'Book 120']) {
        await tester.scrollUntilVisible(
          find.text(book),
          400,
          scrollable: find.byType(Scrollable).last,
          maxScrolls: 200,
        );
        await tester.pumpAndSettle();
        expect(find.text(book), findsOneWidget);
      }
      expect(find.text('Load more'), findsNothing);
    });

    testWidgets('a file changed in its details changes in the list', (tester) async {
      final server = FakeServer([dockFile(1, title: 'Old name')]);
      await show(tester, server.api, const BookDockScreen());
      SocketService().emitLocalItemUpdated(BookOrbitMapper.dockItem(dockFile(1, title: 'New name')));
      await tester.pumpAndSettle();
      expect(find.text('New name'), findsOneWidget);
      expect(find.text('Old name'), findsNothing);
    });

    testWidgets('tells an empty dock from a server that is down', (tester) async {
      final server = FakeServer([]);
      await show(tester, server.api, const BookDockScreen());
      expect(find.text('Nothing waiting in Book Dock'), findsOneWidget);
      server.down = true;
      await tester.fling(find.text('Nothing waiting in Book Dock'), const Offset(0, 400), 1000);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't load Book Dock"), findsOneWidget);
    });
  });

  testWidgets('tapping a file opens its details, under the Book Dock icon', (tester) async {
    await show(tester, FakeServer([dockFile(1, title: 'Wings')]).api, const BookDockScreen());
    await tester.tap(find.text('Wings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('file1.epub'), findsWidgets);
    expect(find.byIcon(LucideIcons.packageOpen), findsOneWidget);
  });

  group('waiting count', () {
    Widget tile() =>
        Scaffold(body: BookDockWaitingBuilder(builder: (_, count) => Text('dock ${bookDockWaitingText(count)}')));

    testWidgets('shows for an account with Book Dock', (tester) async {
      await show(tester, FakeServer([dockFile(1), dockFile(2)]).api, tile());
      expect(find.text('dock 2 waiting'), findsOneWidget);
    });

    testWidgets('takes no room without it', (tester) async {
      final server = FakeServer([dockFile(1)], access: false);
      await show(tester, server.api, tile());
      expect(find.textContaining('dock'), findsNothing);
      expect(server.asked.where((u) => u.path.contains('book-dock')), isEmpty);
    });

    testWidgets('asks again each time its tab comes up', (tester) async {
      final server = FakeServer([dockFile(1)]);
      final tab = ValueNotifier(0);
      await show(
        tester,
        server.api,
        ValueListenableBuilder(
          valueListenable: tab,
          builder: (_, i, _) => IndexedStack(index: i, children: [const SizedBox(), tile()]),
        ),
      );
      expect(server.asked, isEmpty);
      tab.value = 1;
      await tester.pumpAndSettle();
      expect(find.text('dock 1 waiting'), findsOneWidget);
      tab.value = 0;
      await tester.pumpAndSettle();
      server.files.add(dockFile(2));
      tab.value = 1;
      await tester.pumpAndSettle();
      expect(find.text('dock 2 waiting'), findsOneWidget);
    });
  });

  group('Library search', () {
    test('finds matches, and counts those it does not show', () async {
      final search = BookDockSearch();
      final server = FakeServer([
        for (var i = 1; i <= 7; i++) dockFile(i, title: 'Wings $i'),
        dockFile(8, title: 'Roots'),
      ]);
      await search.search(server.api, 'wings');
      expect(search.items, hasLength(BookDockSearch.shown));
      expect(search.total, 7);
      search.remove(search.items.first['id'] as String);
      expect((search.items.length, search.total), (4, 6));
      search.clear();
      expect(search.items, isEmpty);
    });

    testWidgets('shows the matches under the Book Dock icon', (tester) async {
      final search = BookDockSearch();
      final server = FakeServer([for (var i = 1; i <= 7; i++) dockFile(i, title: 'Wings $i')]);
      await search.search(server.api, 'wings');
      await show(
        tester,
        server.api,
        Scaffold(
          body: SingleChildScrollView(child: BookDockSearchSection(search: search, serverUrl: null, token: null)),
        ),
      );
      expect(find.text('In Book Dock'), findsOneWidget);
      expect(find.byIcon(LucideIcons.packageOpen), findsOneWidget);
      expect(find.text('Wings 1'), findsOneWidget);
      expect(find.text('See all 7'), findsOneWidget);
    });

    test('is quiet without access, and after the search was cleared', () async {
      final search = BookDockSearch();
      final closed = FakeServer([dockFile(1, title: 'Wings')], access: false);
      await search.search(closed.api, 'wings');
      expect(search.items, isEmpty);
      expect(closed.filesAsked, isEmpty);

      final late = search.search(FakeServer([dockFile(1, title: 'Wings')]).api, 'wings');
      search.clear();
      await late;
      expect(search.items, isEmpty);
    });
  });

  test('someone last on Book Dock lands in a library, for good', () async {
    await ScopedPrefs.setString('last_selected_library', ApiService.bookDockLibraryId);
    final lib = LibraryProvider()..updateAuth(SignedIn(FakeServer([dockFile(1)]).api));
    await lib.loadLibraries();
    expect(lib.selectedLibraryId, '3');
    expect(await ScopedPrefs.getString('last_selected_library'), '3');
  });

  test("the server's Book Dock notifications lead to it", () {
    expect(NotificationLink.parse('/book-dock')?.kind, NotificationLinkKind.bookDock);
  });
}
