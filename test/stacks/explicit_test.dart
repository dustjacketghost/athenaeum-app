import 'dart:convert';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/screens/library_screen.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/bookorbit_mapper.dart';
import 'package:absorb/services/player_settings.dart';
import 'package:absorb/services/server_backend.dart';
import 'package:absorb/stacks/explicit/explicit_title.dart';
import 'package:absorb/widgets/book_card.dart';
import 'package:absorb/widgets/edit_metadata_sheet.dart';
import 'package:absorb/widgets/library_search_results.dart';
import 'package:absorb/widgets/section_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Map<String, dynamic> _book(bool explicit) => {
      'id': '7',
      'media': {
        'metadata': {'title': 'Velvet Nights', 'authorName': 'Iris Hollow', 'explicit': explicit},
      },
    };

Widget _app(Widget child) => MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
        ChangeNotifierProvider<LibraryProvider>(create: (_) => LibraryProvider()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Center(child: SizedBox(width: 360, child: child))),
      ),
    );

class _SavingApi extends BookOrbitApiService {
  _SavingApi() : super(baseUrl: 'http://orbit.test', token: '', httpClient: MockClient((_) async => http.Response('{}', 200)));

  final saved = <Map<String, dynamic>>[];
  final results = <bool>[];

  @override
  Future<bool> updateItemMedia(String itemId, Map<String, dynamic> media, {List<String>? tags}) async {
    saved.add(media);
    return results.isEmpty ? true : results.removeAt(0);
  }
}

class _SignedInAuth extends AuthProvider {
  _SignedInAuth(this.api);
  final ApiService api;

  @override
  ApiService? get apiService => api;
}

Map<String, dynamic> _metadata(Map<String, dynamic> item) =>
    (item['media'] as Map)['metadata'] as Map<String, dynamic>;

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    ServerBackend.active = ServerBackend.audiobookshelf;
    PlayerSettings.showExplicitBadge = true;
  });

  group('mapper', () {
    test('a book card or detail carries the server explicit flag', () {
      expect(_metadata(BookOrbitMapper.item(card: {'id': 1, 'title': 'A', 'explicit': true}))['explicit'], isTrue);
      expect(_metadata(BookOrbitMapper.item(detail: {'id': 1, 'title': 'A', 'explicit': true}))['explicit'], isTrue);
      expect(_metadata(BookOrbitMapper.item(card: {'id': 1, 'title': 'A'}))['explicit'], isFalse);
      final freshCard = BookOrbitMapper.item(card: {'id': 1, 'title': 'A'}, detail: {'id': 1, 'title': 'A', 'explicit': true});
      expect(_metadata(freshCard)['explicit'], isFalse, reason: 'a fresh card wins over an older cached detail');
      final dock = BookOrbitMapper.dockItem({'id': 3, 'fileName': 'a.epub', 'selectedMetadata': {'title': 'A', 'explicit': true}});
      expect(_metadata(dock)['explicit'], isTrue);
    });

    test('people with explicit content blocked lose the Explicit filter; superusers keep it', () {
      Map perms(Map<String, dynamic> u) => BookOrbitMapper.user(u)['permissions'] as Map;
      expect(perms({'id': 2, 'permissions': <String>[]})['accessExplicitContent'], isTrue);
      expect(perms({'id': 2, 'permissions': ['explicit_content_blocked']})['accessExplicitContent'], isFalse);
      expect(
        perms({'id': 1, 'isSuperuser': true, 'permissions': ['explicit_content_blocked']})['accessExplicitContent'],
        isTrue,
      );
    });
  });

  test('the Explicit filter asks the server for flagged books', () async {
    ServerBackend.active = ServerBackend.bookorbit;
    expect(libraryFilterSupportedOnServer(LibraryFilter.explicit), isTrue);
    final bodies = <Map<String, dynamic>>[];
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        if (req.body.isNotEmpty) bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response(jsonEncode({'items': [], 'content': [], 'total': 0, 'totalElements': 0}), 200);
      }),
    );
    await api.getLibraryItems('1', filter: buildLibraryFilterQuery(LibraryFilter.explicit));
    final rules = [
      for (final b in bodies)
        if (b['filter'] case {'rules': final List rules}) ...rules,
    ];
    expect(rules, [
      {'type': 'rule', 'field': 'explicit', 'operator': 'isPresent'},
    ]);
  });

  group('editing the Explicit switch', () {
    Future<List<http.Request>> edit(Map<String, dynamic> metadata, {required bool explicitNow}) async {
      final sent = <http.Request>[];
      final api = BookOrbitApiService(
        baseUrl: 'http://orbit.test',
        token: '',
        httpClient: MockClient((req) async {
          if (req.method != 'GET') sent.add(req);
          if (req.method == 'GET' && req.url.path == '/api/v1/books/7') {
            return http.Response(jsonEncode({'id': 7, 'title': 'Velvet Nights', 'explicit': explicitNow, 'files': []}), 200);
          }
          return http.Response(jsonEncode({'explicit': metadata['explicit'], 'source': 'manual'}), 200);
        }),
      );
      await api.updateItemMedia('7', metadata);
      return sent;
    }

    test('a changed switch saves through the explicit endpoint only', () async {
      final sent = await edit({'explicit': true}, explicitNow: false);
      expect(sent.map((r) => '${r.method} ${r.url.path}'), ['PUT /api/v1/books/7/explicit']);
      expect(jsonDecode(sent.single.body), {'explicit': true});
    });

    test('an unchanged switch sends nothing', () async {
      expect(await edit({'explicit': true}, explicitNow: true), isEmpty);
    });
  });

  group('title mark', () {
    Future<void> pump(WidgetTester tester, {required bool explicit}) => tester.pumpWidget(MaterialApp(
          home: Scaffold(body: Text.rich(explicitTitleSpan('Velvet Nights', explicit: explicit, label: 'E'))),
        ));

    testWidgets('an explicit title starts with the red E', (tester) async {
      await pump(tester, explicit: true);
      expect(find.byType(ExplicitMark), findsOneWidget);
      final mark = tester.getTopLeft(find.byType(ExplicitMark));
      expect(mark.dx, lessThan(50));
    });

    testWidgets('any other title is plain', (tester) async {
      await pump(tester, explicit: false);
      expect(find.byType(ExplicitMark), findsNothing);
      expect(find.text('Velvet Nights'), findsOneWidget);
    });

    test('the Settings switch hides the mark', () {
      expect(showsExplicitMark({'explicit': true}), isTrue);
      expect(showsExplicitMark({'explicit': false}), isFalse);
      expect(showsExplicitMark(null), isFalse);
      PlayerSettings.showExplicitBadge = false;
      expect(showsExplicitMark({'explicit': true}), isFalse);
    });
  });

  group('book rows put the E before the title, not on the cover', () {
    for (final wide in [false, true]) {
      testWidgets(wide ? 'wide home card' : 'compact home card', (tester) async {
        await tester.pumpWidget(_app(SizedBox(height: wide ? 160 : 420, child: BookCard(item: _book(true), isWide: wide))));
        await tester.pump();
        expect(find.byType(ExplicitMark), findsOneWidget);
        await tester.pumpWidget(_app(SizedBox(height: wide ? 160 : 420, child: BookCard(item: _book(false), isWide: wide))));
        await tester.pump();
        expect(find.byType(ExplicitMark), findsNothing);
      });
    }

    testWidgets('home section list and grid', (tester) async {
      await tester.pumpWidget(_app(SizedBox(
        height: 600,
        child: SectionDetailSheet(title: 'Recent', icon: Icons.book, entities: [_book(true)]),
      )));
      await tester.pump();
      expect(find.byType(ExplicitMark), findsOneWidget);
      await tester.tap(find.byIcon(Icons.grid_view_rounded));
      await tester.pump();
      // The test font is wider than Roboto, so the tiny grid tile overflows; only the mark matters here.
      tester.takeException();
      expect(find.byType(ExplicitMark), findsOneWidget);
    });

    testWidgets('search result row', (tester) async {
      await tester.pumpWidget(_app(BookResultTile(item: _book(true), serverUrl: null, token: null)));
      await tester.pump();
      expect(find.byType(ExplicitMark), findsOneWidget);
    });
  });

  group('the metadata editor shows the Explicit box', () {
    Widget editor({bool dock = false}) => _app(SizedBox(
          height: 2400,
          child: MetadataEditView(
            itemId: '7',
            bookTitle: 'Velvet Nights',
            metadata: const {'title': 'Velvet Nights', 'explicit': true},
            isBookDock: dock,
          ),
        ));

    testWidgets('for BookOrbit books, and ticking it changes it', (tester) async {
      ServerBackend.active = ServerBackend.bookorbit;
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(editor());
      await tester.pump();
      final box = find.widgetWithText(InkWell, 'Explicit');
      expect(box, findsOneWidget);
      expect(tester.widget<Checkbox>(find.descendant(of: box, matching: find.byType(Checkbox))).value, isTrue);
      await tester.tap(box);
      await tester.pump();
      expect(tester.widget<Checkbox>(find.descendant(of: box, matching: find.byType(Checkbox))).value, isFalse);
    });

    testWidgets('and saves it only when it changed from what the server holds', (tester) async {
      ServerBackend.active = ServerBackend.bookorbit;
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _SavingApi();
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => _SignedInAuth(api)),
          ChangeNotifierProvider<LibraryProvider>(create: (_) => LibraryProvider()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(
            body: MetadataEditView(itemId: '7', bookTitle: 'Velvet Nights', metadata: {'title': 'Velvet Nights', 'explicit': true}),
          ),
        ),
      ));
      await tester.pump();
      Future<void> save() async {
        await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
        await tester.pump();
        await tester.pump(const Duration(seconds: 5));
      }

      await save();
      expect(api.saved.last.containsKey('explicit'), isFalse);

      await tester.tap(find.widgetWithText(InkWell, 'Explicit'));
      api.results.add(false);
      await save();
      expect(api.saved.last['explicit'], isFalse);

      await save();
      expect(api.saved.last['explicit'], isFalse, reason: 'after a failed save the app no longer knows, so it sends again');

      await save();
      expect(api.saved.last.containsKey('explicit'), isFalse);
    });

    testWidgets('but not for Book Dock files', (tester) async {
      ServerBackend.active = ServerBackend.bookorbit;
      tester.view.physicalSize = const Size(400, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(editor(dock: true));
      await tester.pump();
      expect(find.widgetWithText(InkWell, 'Explicit'), findsNothing);
    });
  });
}
