import 'dart:convert';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/screens/book_requests_screen.dart';
import 'package:absorb/screens/bookmarks_screen.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/book_dock/book_dock_screen.dart';
import 'package:absorb/stacks/home/home_menu.dart';
import 'package:absorb/stacks/home/home_menu_customize.dart';
import 'package:absorb/stacks/home/home_menu_prefs.dart';
import 'package:absorb/stacks/timeline/timeline_screen.dart';
import 'package:absorb/widgets/home_customize_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends AuthProvider {
  _Auth(this.api);
  final ApiService api;
  @override
  ApiService? get apiService => api;
  @override
  bool get isBookOrbit => true;
  @override
  String? get serverUrl => 'http://orbit.test';
  @override
  String? get username => 'ann';
}

class _Library extends LibraryProvider {
  _Library(this.names, {this.offline = false});
  final List<String> names;
  final bool offline;
  @override
  bool get isOffline => offline;
  @override
  bool get isPodcastLibrary => false;
  @override
  String? get selectedLibraryId => '0';
  @override
  List<dynamic> get libraries => [
        for (final (i, name) in names.indexed) <String, dynamic>{'id': '$i', 'name': name},
      ];
}

class _Server {
  _Server({this.permissions = const ['book_request_access', 'new_releases_access', 'book_dock_access'], this.waiting = 1, this.moving = 1, this.features = const []});
  final List<String> permissions;
  final int waiting;
  final int moving;
  final List<String> features;
  final views = <String?>[];

  late final api = BookOrbitApiService(
    // What a server can do is remembered for each address.
    baseUrl: 'http://orbit${features.length}.test',
    token: '',
    httpClient: MockClient((req) async {
      Object? answer;
      if (req.url.path.endsWith('/app-info')) answer = {'features': features};
      if (req.url.path.endsWith('/auth/me')) answer = {'permissions': permissions};
      if (req.url.path.endsWith('/book-requests')) {
        final view = req.url.queryParameters['view'];
        if (view != null) views.add(view);
        answer = {'items': const [], 'total': view == 'needs_action' ? waiting : moving};
      }
      if (req.url.path.endsWith('/book-dock/summary')) answer = {'total': 3};
      return answer == null ? http.Response('{}', 404) : http.Response(jsonEncode(answer), 200);
    }),
  );
}

Finder _entry(HomeMenuEntry e) => find.byKey(Key('home-menu-${e.id}'));

Future<void> _openMenu(WidgetTester tester, _Server server, _Library lib) async {
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth(server.api)),
      ChangeNotifierProvider<LibraryProvider>(create: (_) => lib),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Align(alignment: Alignment.topRight, child: HomeMenuButton(onGoOffline: () {})),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('home-menu')));
  await tester.pumpAndSettle();
}

void main() {
  final prefs = HomeMenuPrefs.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await prefs.save(HomeMenuEntry.values, HomeMenuEntry.defaultHidden);
  });

  testWidgets('lists what the account can use, with the open requests counted', (tester) async {
    final server = _Server(waiting: 1, moving: 2);
    await _openMenu(tester, server, _Library(['The NeverEnding Shelf', 'Comics']));

    expect(find.text('The NeverEnding Shelf'), findsOneWidget);
    expect(find.text('3 open'), findsOneWidget);
    expect(find.text('3 waiting'), findsOneWidget);
    expect(tester.getTopLeft(_entry(HomeMenuEntry.bookDock)).dy, greaterThan(tester.getTopLeft(_entry(HomeMenuEntry.bookRequests)).dy));
    expect(server.views, unorderedEquals(['needs_action', 'in_progress']));
    expect(_entry(HomeMenuEntry.newReleases), findsOneWidget);
    expect(_entry(HomeMenuEntry.pickForMe), findsOneWidget);
    expect(_entry(HomeMenuEntry.bookmarks), findsNothing);
    expect(find.text('Customize'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('leaves out Library with one library, and what the account may not do', (tester) async {
    await _openMenu(tester, _Server(permissions: const []), _Library(['Shelf']));
    expect(_entry(HomeMenuEntry.library), findsNothing);
    expect(_entry(HomeMenuEntry.bookRequests), findsNothing);
    expect(_entry(HomeMenuEntry.bookDock), findsNothing);
    expect(_entry(HomeMenuEntry.newReleases), findsNothing);
    expect(_entry(HomeMenuEntry.pickForMe), findsOneWidget);
  });

  test('offline it keeps only what works without the server', () {
    List<HomeMenuEntry> entries({required bool offline, bool downloads = true, bool achievements = true}) => homeMenuEntries(
          chosen: HomeMenuEntry.values,
          website: true,
          offline: offline,
          podcasts: false,
          severalLibraries: true,
          canRequest: true,
          bookDock: true,
          timeline: true,
          newReleases: true,
          achievements: achievements,
          downloads: downloads,
        );
    expect(entries(offline: false), HomeMenuEntry.values);
    expect(entries(offline: true), [HomeMenuEntry.library, HomeMenuEntry.downloads, HomeMenuEntry.bookmarks]);
    expect(entries(offline: false, downloads: false), isNot(contains(HomeMenuEntry.goOffline)));
    expect(entries(offline: false, achievements: false), isNot(contains(HomeMenuEntry.achievements)));
  });

  testWidgets('offline there is nothing to customize, unless the menu would be empty', (tester) async {
    await prefs.save(HomeMenuEntry.values, const {});
    await _openMenu(tester, _Server(), _Library(['Shelf'], offline: true));
    expect(_entry(HomeMenuEntry.bookmarks), findsOneWidget);
    expect(find.text('Customize'), findsNothing);
    await prefs.save(HomeMenuEntry.values, {...HomeMenuEntry.values});
    await tester.pumpAndSettle();
    expect(find.text('Customize'), findsOneWidget);
  });

  testWidgets('Book Requests opens the list, and its + starts a new one', (tester) async {
    final server = _Server();
    final lib = _Library(['Shelf']);
    await _openMenu(tester, server, lib);
    await tester.tap(_entry(HomeMenuEntry.bookRequests));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<BookRequestsScreen>(find.byType(BookRequestsScreen)).openList, isTrue);

    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-menu-new-request')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(tester.widget<BookRequestsScreen>(find.byType(BookRequestsScreen)).openList, isFalse);
  });

  testWidgets('Timeline opens its page, where the server has one', (tester) async {
    await _openMenu(tester, _Server(), _Library(['Shelf']));
    expect(_entry(HomeMenuEntry.timeline), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await _openMenu(tester, _Server(features: const ['reading-timeline']), _Library(['Shelf']));
    await tester.tap(_entry(HomeMenuEntry.timeline));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(TimelineScreen), findsOneWidget);
  });

  testWidgets('Book Dock opens its page', (tester) async {
    await _openMenu(tester, _Server(), _Library(['Shelf']));
    await tester.tap(_entry(HomeMenuEntry.bookDock));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(BookDockScreen), findsOneWidget);
  });

  testWidgets('follows the chosen order, and closes on the way to an entry', (tester) async {
    final first = [HomeMenuEntry.bookmarks, HomeMenuEntry.bookRequests];
    await prefs.save(
      [...first, for (final e in HomeMenuEntry.values) if (!first.contains(e)) e],
      {HomeMenuEntry.pickForMe},
    );
    await _openMenu(tester, _Server(), _Library(['Shelf']));
    expect(_entry(HomeMenuEntry.pickForMe), findsNothing);
    expect(tester.getTopLeft(_entry(HomeMenuEntry.bookmarks)).dy, lessThan(tester.getTopLeft(_entry(HomeMenuEntry.bookRequests)).dy));
    await tester.tap(_entry(HomeMenuEntry.bookmarks));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(BookmarksScreen), findsOneWidget);
    expect(find.text('Customize'), findsNothing);
  });

  testWidgets('Customize opens the Customize Home sheet', (tester) async {
    await _openMenu(tester, _Server(), _Library(['Shelf']));
    await tester.tap(find.text('Customize'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(HomeCustomizeSheet), findsOneWidget);
    await tester.tap(find.byKey(const Key('customize-tab-2')));
    await tester.pump();
    expect(find.byType(HomeMenuCustomizeList), findsOneWidget);
  });

  testWidgets('Reset from another tab is kept for the account, without the menu opened first', (tester) async {
    const key = 'stacks_home_menu_http://orbit.test|ann';
    SharedPreferences.setMockInitialValues({key: '{"order":["downloads"],"hidden":["library"]}'});
    await prefs.load('someone|else');
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth(_Server().api)),
        ChangeNotifierProvider<LibraryProvider>(create: (_) => _Library(['Shelf'])),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: HomeCustomizeSheet()),
      ),
    ));
    await tester.pumpAndSettle();
    expect(prefs.order.first, HomeMenuEntry.downloads);
    await tester.tap(find.text('Reset'));
    await tester.pump();
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    final saved = decodeHomeMenu((await SharedPreferences.getInstance()).getString(key));
    expect(saved.order, HomeMenuEntry.values);
    expect(saved.hidden, HomeMenuEntry.defaultHidden);
  });

  testWidgets('the Menu tab hides, reorders and resets, and keeps nothing until saved', (tester) async {
    final own = HomeMenuPrefs();
    await own.load('test|ann');
    final draft = HomeMenuDraft(own);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: HomeMenuCustomizeList(draft: draft))));
    await tester.tap(find.byKey(const Key('customize-menu-eye-downloads')));
    await tester.pump();
    expect(draft.hidden, contains(HomeMenuEntry.downloads));
    expect(own.visible, contains(HomeMenuEntry.downloads));

    draft.move(1, 0);
    await draft.save();
    expect(own.order.first, HomeMenuEntry.bookRequests);
    expect(own.visible, isNot(contains(HomeMenuEntry.downloads)));

    final again = HomeMenuPrefs();
    await again.load('test|ann');
    expect(again.order, own.order);
    expect(again.hidden, own.hidden);

    draft.reset();
    await draft.save();
    expect(own.order, HomeMenuEntry.values);
    expect(own.hidden, HomeMenuEntry.defaultHidden);
  });

  test('entries added in a later version join a saved menu as they start out', () {
    final saved = decodeHomeMenu('{"order":["downloads","gone","library"],"hidden":["library"]}');
    expect(saved.order.take(2), [HomeMenuEntry.downloads, HomeMenuEntry.library]);
    expect(saved.order.toSet(), HomeMenuEntry.values.toSet());
    expect(saved.hidden, {HomeMenuEntry.library, ...HomeMenuEntry.defaultHidden});
    expect(decodeHomeMenu('nonsense').order, HomeMenuEntry.values);
  });
}
