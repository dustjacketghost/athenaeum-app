import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/stacks/discover/discover_card.dart';
import 'package:absorb/stacks/discover/discover_client.dart';
import 'package:absorb/stacks/discover/discover_covers.dart';
import 'package:absorb/stacks/discover/discover_rows.dart';
import 'package:absorb/stacks/discover/discover_screen.dart';
import 'package:absorb/stacks/series/series_books.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'discover_fixture.dart';
import 'series_fixture.dart';

const everything = DiscoverAccess(
  releases: true,
  suggestions: true,
  sources: ['audible', 'goodreads'],
  canRequest: true,
  acknowledged: true,
  defaultFormats: ['ebook', 'audiobook'],
);
const releasesOnly = DiscoverAccess(releases: true, canRequest: true);

final today = DateTime(2026, 12, 7);

Future<void> pump(WidgetTester tester, FakeDiscover fake,
    {Map<String, Object> prefs = const {}, SeriesBooksClient? series, DiscoverTab? tab}) async {
  SharedPreferences.setMockInitialValues(prefs);
  tester.view.physicalSize = const Size(824, 1800);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: DiscoverScreen(client: fake, today: today, series: series, tab: tab),
  ));
  await tester.pumpAndSettle();
}

/// A book's title under its cover. A cover that has no picture shows the title as well.
Finder titled(String title) => find.byWidgetPredicate((w) => w is Text && w.data == title && w.maxLines == 1);

/// Picks how Coming soon is laid out.
Future<void> view(WidgetTester tester, String name) async {
  await tester.tap(find.byWidgetPredicate((w) => w is Tooltip && (w.message ?? '').startsWith('View: ')));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(MenuItemButton, name));
  await tester.pumpAndSettle();
}

/// Lets a message and its button go again.
Future<void> settle(WidgetTester tester) => tester.pumpAndSettle(const Duration(seconds: 12));

FakeDiscover coming(List<Map<String, dynamic>> items, {DiscoverAccess allowed = releasesOnly}) =>
    FakeDiscover(releases: FakeReleases(overview(items)), allowed: allowed);

Map<String, dynamic> page(List<Map<String, dynamic>> books, {String outcome = 'ok', String? next}) =>
    {'outcome': outcome, 'suggestions': books, 'partial': false, 'nextCursor': next};

void main() {
  group('tabs', () {
    testWidgets('follow what the account may use', (tester) async {
      await pump(tester, FakeDiscover(allowed: everything));
      for (final t in ['For you', 'Coming soon', 'Saved']) {
        expect(find.text(t), findsOneWidget);
      }
    });

    testWidgets('are left out with only Coming soon', (tester) async {
      await pump(tester, coming([release(1, 'The Salt Road', '2026-12-20')]));
      expect(find.text('For you'), findsNothing);
      expect(find.text('Saved'), findsNothing);
      expect(titled('The Salt Road'), findsOneWidget);
    });

    testWidgets('off, and a server that does not answer', (tester) async {
      final fake = FakeDiscover()..failAccess = true;
      await pump(tester, fake);
      expect(find.text("Couldn't load Discover"), findsOneWidget);
      fake.failAccess = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Discover is turned off'), findsOneWidget);
    });
  });

  group('Coming soon', () {
    testWidgets('stands under each release day, with the series on the cover', (tester) async {
      await pump(
          tester,
          coming([
            release(1, 'Out Already', '2026-12-05', ebook: '2026-12-05'),
            release(2, 'The Salt Road', '2026-12-20', ebook: '2026-12-20', audio: '2027-01-02', series: 'Salt', index: 2.5),
          ]));
      expect(find.bySemanticsLabel('Saturday, December 5, out now'), findsOneWidget);
      expect(find.bySemanticsLabel('Sunday, December 20'), findsOneWidget);
      expect(find.text('Out now'), findsOneWidget);
      expect(find.text(' #2.5'), findsOneWidget);
      // Only the format that comes out on another day names it.
      expect(find.text('Jan 2'), findsOneWidget);
      expect(find.text('Dec 20'), findsNothing);
    });

    testWidgets('one tap requests the default formats, and Undo takes it back', (tester) async {
      final fake = coming([release(1, 'The Salt Road', '2026-12-20'), release(2, 'Glass Harbour', '2026-12-21')]);
      await pump(tester, fake);
      await tester.tap(find.bySemanticsLabel('Request both: The Salt Road'));
      await tester.pumpAndSettle();
      expect(fake.releases.calls, contains('request 1 ebook+audiobook'));
      expect(titled('The Salt Road'), findsNothing);
      expect(titled('Glass Harbour'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('cancel 91'));
      expect(titled('The Salt Road'), findsOneWidget);
      await settle(tester);
    });

    testWidgets('a request offers the earlier books of the series', (tester) async {
      final series = FakeSeriesClient({
        'seriesName': 'Salt Road',
        'books': [book('a', 'First Salt', 1), book('b', 'The Salt Road', 2, status: 'requested', requestId: 4)],
      });
      await pump(tester, coming([release(1, 'The Salt Road', '2026-12-20', series: 'Salt Road', index: 2)]),
          series: series);
      await tester.tap(find.bySemanticsLabel('Request both: The Salt Road'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Request earlier books (1)'));
      await tester.pumpAndSettle();
      expect(series.requests, [
        ['a']
      ]);
      await settle(tester);
    });

    testWidgets('Not interested hides the book and Undo shows it again', (tester) async {
      final fake = coming([release(1, 'The Salt Road', '2026-12-20')]);
      await pump(tester, fake);
      await tester.tap(find.bySemanticsLabel('Not interested in The Salt Road'));
      await tester.pumpAndSettle();
      expect(titled('The Salt Road'), findsNothing);
      expect(fake.releases.calls, contains('hide 1 true'));
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(fake.releases.calls, contains('hide 1 false'));
      expect(titled('The Salt Road'), findsOneWidget);
      await settle(tester);
    });

    testWidgets('holding a cover offers one format', (tester) async {
      final fake = coming([release(1, 'The Salt Road', '2026-12-20')]);
      await pump(tester, fake);
      await tester.longPress(titled('The Salt Road'));
      await tester.pumpAndSettle();
      expect(find.text('Save for later'), findsNothing);
      await tester.tap(find.byTooltip('Request audiobook'));
      await tester.pumpAndSettle();
      expect(fake.releases.calls, contains('request 1 audiobook'));
      await settle(tester);
    });

    testWidgets('the book card has the full summary, and Unfollow with Undo', (tester) async {
      final fake = coming([
        release(1, 'The Salt Road', '2026-12-20', ebook: '2026-12-20', follows: [
          {'id': 7, 'kind': 'author', 'name': 'Ada Lin'},
          {'id': 8, 'kind': 'series', 'name': 'Salt Road'},
        ]),
      ]);
      await pump(tester, fake);
      await tester.tap(titled('The Salt Road'));
      await tester.pumpAndSettle();
      expect(find.byType(DiscoverCard), findsOneWidget);
      expect(find.textContaining('All of the summary.', findRichText: true), findsOneWidget);
      expect(find.text('9h 41m'), findsOneWidget);
      expect(find.text('Narrated by Nora Bell'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Unfollow Salt Road'));
      await tester.pumpAndSettle();
      expect(fake.releases.calls, contains('unfollow 8'));
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(fake.releases.calls, contains('follow series Salt Road author=null series=null'));
      await settle(tester);
    });

    testWidgets('nobody followed yet leads to Following', (tester) async {
      final fake = FakeDiscover(
          releases: FakeReleases(overview([], authors: 0, series: 0, sources: false)), allowed: releasesOnly);
      await pump(tester, fake);
      expect(find.textContaining('No book sites are turned on'), findsOneWidget);
      await tester.tap(find.text('Choose who to follow'));
      await tester.pumpAndSettle();
      expect(find.text('Follow all authors'), findsOneWidget);
    });

    testWidgets('the calendar shows a chosen day as covers and is remembered', (tester) async {
      final fake = coming([
        release(1, 'The Salt Road', '2026-12-20', ebook: '2026-12-20', audio: '2027-01-02'),
        release(2, 'Glass Harbour', '2026-12-20', ebook: '2026-12-20'),
      ]);
      await pump(tester, fake);
      await view(tester, 'Calendar');
      expect(find.text('Nothing comes out this day.'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Sunday, December 20, 2026, 2 books'));
      await tester.pumpAndSettle();
      expect(titled('Glass Harbour'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Request both: The Salt Road'));
      await tester.pumpAndSettle();
      expect(fake.releases.calls, contains('request 1 ebook+audiobook'));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('stacks.newReleases.view'), 'calendar');
      await settle(tester);

      await view(tester, 'Covers');
      expect(prefs.getString('stacks.newReleases.view'), 'list');
    });

    testWidgets('the list has a row per book with the same actions, and is remembered', (tester) async {
      final fake = coming([
        release(1, 'The Salt Road', '2026-12-20', ebook: '2026-12-20', audio: '2027-01-02', series: 'Salt Road', index: 2),
        release(2, 'Glass Harbour', '2026-12-21', ebook: '2026-12-21'),
      ]);
      await pump(tester, fake);
      expect(find.byType(BookListRow), findsNothing);
      await view(tester, 'List');
      expect(find.byType(BookListRow), findsNWidgets(2));
      expect(find.byType(CoverTile), findsNothing);
      expect(find.bySemanticsLabel('The Salt Road, Salt Road #2, Ada Lin, Ebook, Dec 20, Audiobook, Jan 2'), findsOneWidget);
      for (final d in ['Dec 20', 'Jan 2', 'Dec 21']) {
        expect(find.text(d), findsOneWidget);
      }
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('stacks.newReleases.view'), 'rows');

      await tester.tap(find.bySemanticsLabel('Request both: The Salt Road'));
      await tester.pumpAndSettle();
      expect(fake.releases.calls, contains('request 1 ebook+audiobook'));
      expect(find.byType(BookListRow), findsOneWidget);
      await settle(tester);
      await tester.tap(find.text('Glass Harbour'));
      await tester.pumpAndSettle();
      expect(find.byType(DiscoverCard), findsOneWidget);
      await settle(tester);
    });

    testWidgets('the list gives both formats one date, and says what is out', (tester) async {
      await pump(tester, coming([
        release(1, 'The Salt Road', '2026-12-07', ebook: '2026-12-07', audio: '2026-12-07'),
        release(2, 'Glass Harbour', '2026-12-21', ebook: '2026-12-21', audio: '2026-12-21'),
      ]), prefs: {'stacks.newReleases.view': 'rows'});
      expect(find.text('Out now'), findsOneWidget);
      expect(find.text('Dec 21'), findsOneWidget);
    });

    testWidgets('the list falls back to the one date a book has', (tester) async {
      await pump(tester, coming([release(1, 'The Salt Road', '2026-12-20')]),
          prefs: {'stacks.newReleases.view': 'rows'});
      expect(find.text('Dec 20'), findsOneWidget);
      expect(find.bySemanticsLabel('The Salt Road, Ada Lin, Dec 20'), findsOneWidget);
    });

    testWidgets('the list opens on the saved choice', (tester) async {
      await pump(tester, coming([release(1, 'The Salt Road', '2026-12-20', ebook: '2026-12-20')]),
          prefs: {'stacks.newReleases.view': 'rows'});
      expect(find.byType(BookListRow), findsOneWidget);
    });

    testWidgets('covers take the cover shape setting', (tester) async {
      Future<Size> art(Map<String, Object> prefs) async {
        await tester.pumpWidget(const SizedBox());
        await pump(tester, coming([release(1, 'The Salt Road', '2026-12-20')]), prefs: prefs);
        return tester.getSize(find.byType(DiscoverArt));
      }

      final square = await art(const {});
      expect(square.height, square.width);
      final tall = await art({'rectangleCovers': true});
      expect(tall.height, tall.width * 1.5);
    });

    testWidgets('the chosen day shows covers or a list, remembered on its own', (tester) async {
      final prefs = {'stacks.newReleases.view': 'calendar'};
      await pump(tester, coming([release(1, 'The Salt Road', '2026-12-20', ebook: '2026-12-20')]), prefs: prefs);
      expect(find.byTooltip('List'), findsNothing, reason: 'no books today');
      Future<void> pick() async {
        await tester.tap(find.bySemanticsLabel('Sunday, December 20, 2026, 1 book'));
        await tester.pumpAndSettle();
      }

      await pick();
      expect(find.byType(CoverTile), findsOneWidget);
      await tester.tap(find.byTooltip('List'));
      await tester.pumpAndSettle();
      expect(find.byType(BookListRow), findsOneWidget);
      final saved = await SharedPreferences.getInstance();
      expect(saved.getString('stacks.newReleases.view'), 'calendar');
      expect(saved.getString('stacks.newReleases.dayView'), 'rows');

      await tester.pumpWidget(const SizedBox());
      await pump(tester, coming([release(1, 'The Salt Road', '2026-12-20', ebook: '2026-12-20')]),
          prefs: {...prefs, 'stacks.newReleases.dayView': 'rows'});
      await pick();
      expect(find.byType(BookListRow), findsOneWidget);
    });

    testWidgets('the calendar moves between months and back to today', (tester) async {
      await pump(tester, coming([release(1, 'The Salt Road', '2027-01-02', audio: '2027-01-02')]),
          prefs: {'stacks.newReleases.view': 'calendar'});
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(find.text('January 2027'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Saturday, January 2, 2027, 1 book'));
      await tester.pumpAndSettle();
      expect(titled('The Salt Road'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('November 2026'), findsOneWidget);
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
    });

    testWidgets('without New Releases it is a list from Audible, with what is just out below', (tester) async {
      final fake = FakeDiscover(
          allowed: const DiscoverAccess(suggestions: true, sources: ['audible'], acknowledged: true))
        ..lists['releases'] = [
          page([
            suggestion('a', 'Later Book', date: '2027-01-05', score: 3),
            suggestion('b', 'Sooner Book', date: '2026-12-10'),
            suggestion('c', 'Fresh Book', date: '2026-12-01'),
          ]),
        ];
      await pump(tester, fake, tab: DiscoverTab.soon);
      await tester.tap(find.text('Check for new books'));
      await tester.pumpAndSettle();
      expect(find.text('Just out'), findsOneWidget);
      expect(tester.getTopLeft(titled('Sooner Book')).dy, lessThan(tester.getTopLeft(titled('Later Book')).dy));
      expect(find.text('Dec 1'), findsOneWidget);
    });
  });

  group('For you', () {
    FakeDiscover suggesting({DiscoverAccess allowed = everything}) => FakeDiscover(allowed: allowed)
      ..lists['library'] = [
        page([
          suggestion('a', 'Glass Harbour', rating: 4.6, score: 3, reason: 4),
          suggestion('b', 'Paper Moons', source: 'goodreads', rating: 3.2, series: 'Moons', index: '3', score: 2),
        ], next: 'more'),
      ];

    testWidgets('says once what is sent to the sites before the first lookup', (tester) async {
      final fake = suggesting(
          allowed: const DiscoverAccess(suggestions: true, sources: ['audible', 'goodreads']));
      fake.savedBooks = [suggestion('s', 'Kept Book')];
      await pump(tester, fake);
      expect(fake.calls, isEmpty);
      expect(find.text('Saved'), findsOneWidget);
      await tester.tap(find.text('Show suggestions'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Audible and Goodreads the title and author'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fake.calls, isEmpty);
      await tester.tap(find.text('Show suggestions'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Show suggestions').last);
      await tester.pumpAndSettle();
      expect(fake.calls.take(2), ['acknowledge', 'list library']);
      expect(find.bySemanticsLabel('Saved, 1'), findsOneWidget);
      expect(titled('Glass Harbour'), findsOneWidget);
    });

    testWidgets('asks only for saved answers by itself, then for more', (tester) async {
      final fake = suggesting();
      await pump(tester, fake);
      expect(fake.calls, ['list library cached=true']);
      await tester.tap(find.text('Show suggestions'));
      await tester.pumpAndSettle();
      expect(titled('Paper Moons'), findsOneWidget);
      fake.lists['library'] = [page([suggestion('c', 'Third Book')])];
      await tester.tap(find.text('More suggestions'));
      await tester.pumpAndSettle();
      expect(fake.calls.last, 'list library cursor=more');
      expect(titled('Third Book'), findsOneWidget);
      expect(find.text('More suggestions'), findsNothing);
    });

    testWidgets('filters narrow the covers and can be cleared', (tester) async {
      final fake = suggesting();
      await pump(tester, fake);
      await tester.tap(find.text('Show suggestions'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('All formats'));
      await tester.tap(find.text('All formats'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Books'));
      await tester.pumpAndSettle();
      expect(titled('Glass Harbour'), findsNothing);
      expect(titled('Paper Moons'), findsOneWidget);
      await tester.ensureVisible(find.text('Skip later books in a series'));
      await tester.tap(find.text('Skip later books in a series'));
      await tester.pumpAndSettle();
      expect(find.text('Nothing matches these filters'), findsOneWidget);
      await tester.tap(find.text('Clear filters'));
      await tester.pumpAndSettle();
      expect(titled('Glass Harbour'), findsOneWidget);
      expect(titled('Paper Moons'), findsOneWidget);
    });

    testWidgets('hiding every loaded book leaves the way to more', (tester) async {
      final fake = FakeDiscover(allowed: everything)
        ..lists['library'] = [page([suggestion('a', 'Glass Harbour')], next: 'more')];
      await pump(tester, fake);
      await tester.tap(find.text('Show suggestions'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Not interested in Glass Harbour'));
      await tester.pumpAndSettle();
      expect(titled('Glass Harbour'), findsNothing);
      expect(find.text('No more suggestions to show'), findsNothing);
      expect(find.text('More suggestions'), findsOneWidget);
      await settle(tester);
    });

    testWidgets('a requested book keeps its cover with a check', (tester) async {
      final fake = suggesting();
      await pump(tester, fake);
      await tester.tap(find.text('Show suggestions'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Request both: Glass Harbour'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('request Glass Harbour ebook+audiobook null'));
      expect(titled('Glass Harbour'), findsOneWidget);
      expect(find.bySemanticsLabel('Glass Harbour, Ada Lin, Requested, Rated 4.6 out of 5 on Audible'), findsOneWidget);
      expect(find.bySemanticsLabel('Request both: Glass Harbour'), findsNothing);
      await settle(tester);
    });

    testWidgets('a server with several libraries asks which one', (tester) async {
      final fake = suggesting()
        ..requestAnswer = {
          'outcome': 'choose',
          'reason': 'SUBMIT_DESTINATION_REQUIRED',
          'formats': ['ebook'],
          'libraries': [
            {'id': 5, 'name': 'Fiction'},
            {'id': 6, 'name': 'Comics'},
          ],
        };
      await pump(tester, fake);
      await tester.tap(find.text('Show suggestions'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Request both: Glass Harbour'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Comics'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('request Glass Harbour ebook+audiobook 6'));
      await settle(tester);
    });

    testWidgets('More like this looks up at once', (tester) async {
      final fake = suggesting()..lists['like/audible/audible-a'] = [page([suggestion('z', 'Harbour Lights')])];
      await pump(tester, fake);
      await tester.tap(find.text('Show suggestions'));
      await tester.pumpAndSettle();
      await tester.tap(titled('Glass Harbour'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Because you rated', findRichText: true), findsOneWidget);
      await tester.tap(find.text('More like this'));
      await tester.pumpAndSettle();
      expect(titled('Harbour Lights'), findsOneWidget);
      expect(find.text('Like Glass Harbour'), findsOneWidget);
    });

    testWidgets('hiding an author takes all their books away', (tester) async {
      final fake = suggesting();
      await pump(tester, fake);
      await tester.tap(find.text('Show suggestions'));
      await tester.pumpAndSettle();
      await tester.tap(titled('Glass Harbour'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Not interested').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hide books by Ada Lin'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('put mute {kind: author, name: Ada Lin, muted: true}'));
      expect(titled('Paper Moons'), findsNothing);
      await settle(tester);
    });

    testWidgets('starts from a collection or from chosen books', (tester) async {
      final fake = suggesting()..lists['picked/22'] = [page([suggestion('z', 'Harbour Lights')])];
      await pump(tester, fake);
      await tester.tap(find.text('Your reading'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cosy fantasy'));
      await tester.pumpAndSettle();
      expect(fake.calls.last, 'list collections/4 cached=true');
      await tester.tap(find.text('Cosy fantasy'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose books'));
      await tester.pumpAndSettle();
      fake.failSearch = true;
      await tester.enterText(find.byType(TextField), 'gla');
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      expect(find.text("Couldn't search your library"), findsOneWidget);
      fake.failSearch = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Glass House'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'glass');
      await tester.pumpAndSettle(const Duration(milliseconds: 400));
      await tester.tap(find.text('Glass House'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Use 1 book'));
      await tester.pumpAndSettle();
      expect(titled('Harbour Lights'), findsOneWidget);
      expect(find.text('1 chosen book'), findsOneWidget);
    });

    testWidgets('Saved lists kept books and drops one that is no longer kept', (tester) async {
      final fake = suggesting()..savedBooks = [suggestion('s', 'Kept Book')];
      await pump(tester, fake);
      await tester.tap(find.bySemanticsLabel('Saved, 1'));
      await tester.pumpAndSettle();
      await tester.longPress(titled('Kept Book'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Remove from Saved'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('put saved {workKey: s, saved: false}'));
      expect(find.text('No saved books'), findsOneWidget);
    });
  });
}
