import 'dart:convert';
import 'dart:io';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/book_page/book_page_layout.dart';
import 'package:absorb/stacks/book_page/poster_book_page.dart';
import 'package:absorb/stacks/book_page/tabbed_book_page.dart';
import 'package:absorb/stacks/rating/cover_rating_pill.dart' show RatingMemory;
import 'package:absorb/widgets/action_pill.dart';
import 'package:absorb/widgets/book_detail_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _SignedIn extends AuthProvider {
  _SignedIn(this.api);
  final ApiService api;
  @override
  ApiService? get apiService => api;
  @override
  bool get isBookOrbit => true;
  @override
  bool get bookOrbitMayScanScenes => true;
}

/// Gives the page nothing for its own load, so it keeps the copy it opened with.
class _KeepsOpenedCopy extends BookOrbitApiService {
  _KeepsOpenedCopy({required super.baseUrl, required super.token, super.httpClient});
  @override
  Future<Map<String, dynamic>?> getLibraryItem(String itemId) async => null;
}

class _Online extends LibraryProvider {
  _Online([this.cover]);
  final String? cover;
  @override
  bool get isOffline => false;
  @override
  String? getCoverUrl(String? itemId, {int width = 400}) => cover;
}

Map<String, dynamic> book() => {
      'id': '42',
      'libraryId': '1',
      'mediaType': 'book',
      'media': {
        'duration': 36540,
        'tags': ['Found Family'],
        'chapters': [
          {'id': 0, 'start': 0, 'end': 1500, 'title': 'The Tide Clock'},
          {'id': 1, 'start': 1500, 'end': 36540, 'title': 'High Water'},
        ],
        'metadata': {
          'title': 'The Clockmaker of Saltmarsh',
          'authorName': 'Mara Quill',
          'authors': [
            {'id': 'a1', 'name': 'Mara Quill'},
          ],
          'narratorName': 'Imogen Hale',
          'series': [
            {'id': 's1', 'name': 'Saltmarsh Tales', 'sequence': '2'},
          ],
          'genres': ['Fantasy'],
          'publishedYear': '2023',
          'publisher': 'Lantern House',
          'ageGroupId': 3,
          'description': '<p>A clock shop on the edge of the marsh.</p>',
        },
      },
    };

final _answers = <String, Object>{
  '/api/v1/books/42/how-it-ends': {
    'state': 'none',
    'hasEbook': true,
    'canWrite': true,
    'progress': 0.4,
    'sections': [
      {'section': 1, 'title': 'High Water'},
    ],
    'stoppedIn': 1,
  },
  '/api/v1/auth/me': {
    'id': 1,
    'settings': {'ratingScale': 'ten', 'cawpileRatings': true},
  },
  '/api/v1/age-groups': [
    {'id': 3, 'name': 'Adult', 'position': 3},
  ],
  '/api/v1/books/42/series-recap': {
    'canWrite': false,
    'series': [
      {
        'seriesId': 7,
        'seriesName': 'Saltmarsh Tales',
        'seriesIndex': '2',
        'earlier': [
          {
            'bookId': 41,
            'title': 'The Lighthouse Ledger',
            'seriesIndex': '1',
            'hasGuide': false,
            'recap': {'text': 'Wren arrives.', 'writtenAt': '2026-12-06T12:00:00Z', 'outdated': false},
          },
        ],
      },
    ],
  },
  '/api/v1/books/42/story-guide': {
    'fileId': 11,
    'textKey': 'k',
    'canManage': false,
    'build': {'allowed': false, 'reason': 'no-permission'},
    'guide': {
      'builtAt': '2026-12-06T18:00:00Z',
      'coverage': 1,
      'format': 1,
      'outdated': false,
      'modelsChanged': false,
      'counts': {'people': 4, 'places': 2, 'terms': 1, 'ties': 3, 'summaries': 2},
    },
    'job': null,
  },
  '/api/v1/books/42/scene-skip': {'state': 'none', 'fileId': 11, 'matchesRule': true},
};

Future<void> openBook(WidgetTester tester,
    {bool withItem = true, String? savedCover, String? status, List<Map<String, dynamic>>? siteRatings}) async {
  tester.view.physicalSize = const Size(412 * 3, 1400 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  final api = _KeepsOpenedCopy(
    baseUrl: 'http://orbit.test',
    token: '',
    httpClient: MockClient((req) async {
      final path = req.url.path;
      Object? body = _answers[path];
      if (path == '/api/v1/books/42') {
        body = {'id': 42, 'ratingExact': 3.875, 'cawpile': null, 'lockedFields': []};
      }
      return body == null
          ? http.Response('{"message":"nope"}', 404)
          : http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    }),
  );
  late BuildContext ctx;
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: _SignedIn(api)),
      ChangeNotifierProvider<LibraryProvider>.value(value: _Online(savedCover)),
    ],
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Builder(builder: (c) {
        ctx = c;
        return const SizedBox.expand();
      })),
    ),
  ));
  showBookDetailSheet(ctx, '42', item: withItem
      ? {
          ...book(),
          if (status != null || siteRatings != null)
            'bookOrbit': {
              if (status != null) 'readStatus': {'status': status},
              if (siteRatings != null) ...{'providerIds': const {}, 'communityRatings': siteRatings},
            },
        }
      : null);
  for (var i = 0; i < 10; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 60)));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 3; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
    await tester.pump(const Duration(milliseconds: 200));
  }
}

Future<void> close(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await settle(tester);
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the tabbed page: cover header, rating row, tabs, Your Reading after the story guide', (tester) async {
    BookPageLayoutPrefs.reset(BookPageLayout.tabs);
    await openBook(tester);

    expect(find.byType(TabbedBookPage), findsOneWidget);
    expect(find.text('The Clockmaker of Saltmarsh'), findsOneWidget);
    expect(find.byType(SeriesLinks), findsOneWidget);
    expect(find.byKey(const ValueKey('book-facts-line')), findsOneWidget);
    expect(find.byKey(const ValueKey('my-rating-pill')), findsOneWidget);
    expect(find.text('7.75/10'), findsOneWidget);
    expect(find.byKey(const ValueKey('cawpile-chip')), findsOneWidget);

    final guide = find.text('Story guide');
    final reading = find.text('YOUR READING');
    final recap = find.textContaining('Saltmarsh Tales').last;
    expect(guide, findsOneWidget);
    expect(reading, findsOneWidget);
    expect(tester.getTopLeft(reading).dy, greaterThan(tester.getTopLeft(guide).dy));
    expect(tester.getTopLeft(guide).dy, greaterThan(tester.getTopLeft(recap).dy));
    final scenes = find.byKey(const ValueKey('scene-scan-card'));
    expect(tester.getTopLeft(scenes).dy, greaterThan(tester.getTopLeft(guide).dy));
    expect(tester.getTopLeft(reading).dy, greaterThan(tester.getTopLeft(scenes).dy));
    expect(find.text('High Water'), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('book-tab-chapters')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('book-tab-chapters')));
    await settle(tester);
    // The sheet opens shorter than the screen, so the list's second row
    // starts below it.
    await tester.ensureVisible(find.text('High Water', skipOffstage: false));
    await settle(tester);
    expect(find.text('High Water'), findsOneWidget);
    expect(find.text('YOUR READING'), findsNothing);

    await tester.ensureVisible(find.byKey(const ValueKey('book-tab-details')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('book-tab-details')));
    await settle(tester);
    expect(find.text('Lantern House'), findsOneWidget);
    expect(find.text('High Water'), findsNothing);
    expect(scenes, findsNothing);

    await close(tester);
    BookPageLayoutPrefs.reset();
  });

  testWidgets('the poster page: ratings strip, Play over one toolbar, recap, then tabs', (tester) async {
    BookPageLayoutPrefs.reset();
    await openBook(tester);

    expect(find.byType(PosterBookPage), findsOneWidget);
    expect(find.text('The Clockmaker of Saltmarsh'), findsOneWidget);
    expect(find.byType(SeriesLinks), findsOneWidget);
    expect(find.byKey(const ValueKey('book-ratings-strip')), findsOneWidget);
    expect(find.text('7.75'), findsOneWidget);
    expect(find.text('YOURS'), findsOneWidget);
    expect(find.byKey(const ValueKey('book-toolbar')), findsOneWidget);
    expect(find.byKey(const ValueKey('book-toolbar-finish')), findsOneWidget);
    expect(find.byKey(const ValueKey('book-toolbar-More')), findsOneWidget);
    // The old rating rows and tile grid are gone from this page.
    expect(find.byKey(const ValueKey('my-rating-pill')), findsNothing);
    expect(find.byType(ActionTileRows), findsNothing);

    double top(Finder f) => tester.getTopLeft(f).dy;
    final strip = find.byKey(const ValueKey('book-ratings-strip'));
    final toolbar = find.byKey(const ValueKey('book-toolbar'));
    expect(top(toolbar), greaterThan(top(strip)));
    await tester.ensureVisible(find.byKey(const ValueKey('book-tab-overview')));
    await settle(tester);
    final recap = find.textContaining('Saltmarsh Tales').last;
    expect(top(recap), greaterThan(top(toolbar)));
    expect(top(find.byKey(const ValueKey('book-tab-overview'))), greaterThan(top(recap)));
    // Scene skip sits right under the story guide on Overview, not on Details.
    final scenes = find.byKey(const ValueKey('scene-scan-card'));
    expect(top(scenes), greaterThan(top(find.text('Story guide'))));
    expect(top(find.text('YOUR READING')), greaterThan(top(scenes)));

    await tester.tap(find.byKey(const ValueKey('book-tab-chapters')));
    await settle(tester);
    await tester.ensureVisible(find.text('High Water', skipOffstage: false));
    await settle(tester);
    expect(find.text('High Water'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const ValueKey('book-tab-details')));
    await settle(tester);
    await tester.tap(find.byKey(const ValueKey('book-tab-details')));
    await settle(tester);
    await tester.ensureVisible(find.text('Lantern House', skipOffstage: false));
    expect(find.text('Lantern House'), findsOneWidget);
    expect(scenes, findsNothing);

    await close(tester);
  });

  testWidgets('site ratings read out of 10 beside a rating out of 10', (tester) async {
    BookPageLayoutPrefs.reset();
    addTearDown(RatingMemory.reset);
    // Made-up sites, which have no logo to download.
    await openBook(tester, siteRatings: [
      {'provider': 'onesite', 'rating': 4.0, 'ratingCount': 120},
      {'provider': 'twosite', 'rating': 4.2, 'ratingCount': null},
    ]);

    expect(find.text('8.2'), findsOneWidget);
    expect(find.text('/10'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('book-ratings-web')));
    await settle(tester);
    expect(find.text('8'), findsOneWidget);
    expect(find.text('8.4'), findsOneWidget);
    expect(find.byTooltip('twosite 8.4/10'), findsOneWidget);

    await close(tester);
  });

  testWidgets('Classic keeps the old page', (tester) async {
    BookPageLayoutPrefs.reset(BookPageLayout.classic);
    await openBook(tester);

    expect(find.byType(TabbedBookPage), findsNothing);
    expect(find.byKey(const ValueKey('book-tab-chapters')), findsNothing);
    expect(find.text('The Clockmaker of Saltmarsh'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('High Water'),
      300,
      scrollable: find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down).first,
    );
    expect(find.text('High Water'), findsOneWidget);
    expect(find.byKey(const ValueKey('my-rating-line'), skipOffstage: false), findsOneWidget);

    await close(tester);
    BookPageLayoutPrefs.reset();
  });

  testWidgets('an Abandoned book can tell how it ends, in every layout', (tester) async {
    for (final layout in BookPageLayout.values) {
      BookPageLayoutPrefs.reset(layout);
      await openBook(tester, status: 'abandoned');
      expect(find.byKey(const ValueKey('how-it-ends-card'), skipOffstage: false), findsOneWidget, reason: '$layout');
      await close(tester);
    }
    BookPageLayoutPrefs.reset();
    await openBook(tester, status: 'reading');
    expect(find.byKey(const ValueKey('how-it-ends-card'), skipOffstage: false), findsNothing);
    await close(tester);
  });

  testWidgets('opens as a slide-up sheet, also with only the book id', (tester) async {
    BookPageLayoutPrefs.reset();
    await openBook(tester, withItem: false);

    expect(find.byType(DraggableScrollableSheet), findsOneWidget);

    await close(tester);
  });

  testWidgets("shows an older download's saved cover from the phone", (tester) async {
    BookPageLayoutPrefs.reset(BookPageLayout.classic);
    final dir = Directory.systemTemp.createTempSync('cover');
    addTearDown(() => dir.deleteSync(recursive: true));
    final cover = File('${dir.path}/cover.jpg')..writeAsBytesSync(const [0]);
    await openBook(tester, savedCover: cover.path);

    expect(
      find.byWidgetPredicate((w) => w is Image && w.image is FileImage && (w.image as FileImage).file.path == cover.path),
      findsWidgets,
    );

    await close(tester);
    // The cover colour lookup gives up after 15 seconds.
    await tester.pump(const Duration(seconds: 20));
    BookPageLayoutPrefs.reset();
  });
}
