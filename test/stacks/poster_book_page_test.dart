import 'package:absorb/stacks/book_page/poster_book_page.dart';
import 'package:absorb/stacks/book_page/tabbed_book_page.dart';
import 'package:absorb/stacks/rating/cawpile_widgets.dart';
import 'package:absorb/stacks/rating/cover_rating_pill.dart' show RatingMemory;
import 'package:absorb/stacks/rating/personal_rating.dart';
import 'package:absorb/stacks/rating/personal_rating_card.dart';
import 'package:absorb/widgets/action_pill.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'book_page_test.dart' show controllers;
import 'cawpile_test.dart' show FakeCawpile, FakeRating, scored;

const _accent = Colors.purple;

class _Failing implements RatingClient {
  @override
  Future<double?> rating(int bookId) async => throw Exception('offline');
  @override
  Future<String> scale() async => 'ten';
  @override
  Future<void> save(int bookId, double? stars) async {}
}

Widget host(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

Widget poster({List<Widget> chapters = const [Text('Chapter rows')]}) => MaterialApp(
      home: Scaffold(
        body: PosterBookPage(
          bottomPadding: 0,
          accent: _accent,
          top: const [SizedBox(height: 20)],
          backdrop: const CoverBackdropImage(url: '/no/such/cover.jpg'),
          cover: const [SizedBox(key: ValueKey('cover'), width: 160, height: 240)],
          heading: const [Text('The Clockmaker of Saltmarsh')],
          ratings: const Text('Ratings strip'),
          actions: const [Text('Play button')],
          recap: const [Text('Series recap')],
          overview: const [Text('About text'), Text('Story guide'), Text('Your reading')],
          chapters: chapters,
          details: const [Text('Publisher row')],
        ),
      ),
    );

void main() {
  group('poster page', () {
    testWidgets('cover, title, ratings, buttons and recap come before the tabs', (tester) async {
      tester.view.physicalSize = const Size(412, 1400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(poster());
      double top(String text) => tester.getTopLeft(find.text(text)).dy;
      final cover = tester.getRect(find.byKey(const ValueKey('cover')));
      expect(cover.center.dx, closeTo(206, 1));
      expect(top('The Clockmaker of Saltmarsh'), greaterThanOrEqualTo(cover.bottom));
      expect(top('Ratings strip'), greaterThan(top('The Clockmaker of Saltmarsh')));
      expect(top('Play button'), greaterThan(top('Ratings strip')));
      expect(top('Series recap'), greaterThan(top('Play button')));
      expect(tester.getTopLeft(find.byKey(const ValueKey('book-tab-overview'))).dy, greaterThan(top('Series recap')));
      expect(top('Your reading'), greaterThan(top('Story guide')));
      expect(find.byType(ImageFiltered), findsOneWidget);
    });

    testWidgets('the tabs swap what shows', (tester) async {
      await tester.pumpWidget(poster());
      expect(find.text('Chapter rows'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('book-tab-chapters')));
      await tester.pump();
      expect(find.text('Chapter rows'), findsOneWidget);
      expect(find.text('About text'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('book-tab-details')));
      await tester.pump();
      expect(find.text('Publisher row'), findsOneWidget);
      expect(find.text('Series recap'), findsOneWidget);
    });

    testWidgets('no Chapters tab without chapters', (tester) async {
      await tester.pumpWidget(poster(chapters: const []));
      expect(find.byKey(const ValueKey('book-tab-chapters')), findsNothing);
    });
  });

  group('toolbar', () {
    testWidgets('one joined bar with a cell for each action', (tester) async {
      var tapped = '';
      await tester.pumpWidget(host(BookToolbar(items: [
        ActionPillData(id: 'read', icon: Icons.menu_book_rounded, label: 'Read', tint: _accent, fill: 0.4, onTap: () => tapped = 'read'),
        ActionPillData(id: 'download', icon: Icons.download_done_rounded, label: 'Downloaded', onTap: () => tapped = 'dl'),
        ActionPillData(id: 'sync', icon: Icons.sync_rounded, label: 'Sync', busy: true, enabled: false, onTap: () => tapped = 'sync'),
        ActionPillData(icon: Icons.more_horiz_rounded, label: 'More', onTap: () => tapped = 'more'),
      ])));
      expect(find.byKey(const ValueKey('book-toolbar')), findsOneWidget);
      expect(find.byType(VerticalDivider), findsNWidgets(3));
      expect(find.bySubtype<CircularProgressIndicator>(), findsOneWidget);
      final read = tester.getRect(find.byKey(const ValueKey('book-toolbar-read')));
      final more = tester.getRect(find.byKey(const ValueKey('book-toolbar-More')));
      expect(read.height, more.height);
      expect((read.width - more.width).abs(), lessThan(2));
      await tester.tap(find.text('Read'));
      expect(tapped, 'read');
      await tester.tap(find.text('Sync'));
      expect(tapped, 'read');
      await tester.tap(find.text('More'));
      expect(tapped, 'more');
    });
  });

  group('ratings strip', () {
    setUp(RatingMemory.reset);

    testWidgets('the web side opens each site and folds again', (tester) async {
      await tester.pumpWidget(host(const BookRatingsStrip(
        webRating: 4.26,
        siteCount: 3,
        sites: Text('Site chips'),
        accent: _accent,
      )));
      expect(find.text('4.3'), findsOneWidget);
      expect(find.text('/5'), findsOneWidget);
      expect(find.text('WEB \u00b7 3 SITES'), findsOneWidget);
      expect(find.text('Site chips'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('book-ratings-web')));
      await tester.pumpAndSettle();
      expect(find.text('Site chips'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('book-ratings-web')));
      await tester.pumpAndSettle();
      expect(find.text('Site chips'), findsNothing);
    });

    testWidgets('the web side follows the ten-point scale', (tester) async {
      await tester.pumpWidget(host(const BookRatingsStrip(webRating: 3.92, siteCount: 4, accent: _accent)));
      expect(find.text('3.9'), findsOneWidget);
      RatingMemory.rememberScale(RatingScale.tenPoint);
      await tester.pump();
      expect(find.text('7.8'), findsOneWidget);
      expect(find.text('/10'), findsOneWidget);
    });

    testWidgets('nothing to show without any rating', (tester) async {
      await tester.pumpWidget(host(const BookRatingsStrip(accent: _accent)));
      expect(find.byKey(const ValueKey('book-ratings-strip')), findsNothing);
    });

    testWidgets('unrated: Rate opens the stars with the way into CAWPILE', (tester) async {
      final (rating, cawpile) = await controllers(tester, FakeCawpile(FakeRating('ten')));
      await tester.pumpWidget(host(BookRatingsStrip(webRating: 4.1, siteCount: 1, rating: rating, cawpile: cawpile, accent: _accent)));
      expect(find.text('Rate'), findsOneWidget);
      expect(find.text('YOURS'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('book-ratings-mine')));
      await tester.pumpAndSettle();
      expect(find.text('Rate with CAWPILE'), findsOneWidget);
      await tester.tap(find.text('Rate with CAWPILE'));
      await tester.pumpAndSettle();
      expect(find.byType(CawpileEditor), findsOneWidget);
    });

    testWidgets('rated with stars only: the score out of ten', (tester) async {
      final (rating, cawpile) = await controllers(tester, FakeCawpile(FakeRating('ten', 3.875), on: false));
      await tester.pumpWidget(host(BookRatingsStrip(rating: rating, cawpile: cawpile, accent: _accent)));
      expect(find.text('7.75'), findsOneWidget);
      expect(find.text('/10'), findsOneWidget);
      expect(find.text('YOURS'), findsOneWidget);
    });

    testWidgets('scored: CAWPILE is the rating and opens to its seven scores', (tester) async {
      final (rating, cawpile) = await controllers(tester, FakeCawpile(FakeRating('ten', 3), stored: scored()));
      await tester.pumpWidget(host(BookRatingsStrip(webRating: 4.3, siteCount: 2, rating: rating, cawpile: cawpile, accent: _accent)));
      expect(find.text('6.3'), findsOneWidget);
      expect(find.text('YOURS \u00b7 CAWPILE'), findsOneWidget);
      expect(find.byKey(const ValueKey('book-ratings-cawpile')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('book-ratings-mine')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('book-ratings-cawpile')), findsOneWidget);
      expect(find.text('Edit CAWPILE'), findsOneWidget);
      await tester.tap(find.text('Edit CAWPILE'));
      await tester.pumpAndSettle();
      expect(find.byType(CawpileEditor), findsOneWidget);
    });

    testWidgets('scored but stars changed by hand: a dot, and Match stars sets them back', (tester) async {
      final fake = FakeCawpile(FakeRating('ten', 4.5), stored: scored());
      final (rating, cawpile) = await controllers(tester, fake);
      await tester.pumpWidget(host(BookRatingsStrip(rating: rating, cawpile: cawpile, accent: _accent)));
      expect(find.byKey(const ValueKey('cawpile-hand-dot')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('book-ratings-mine')));
      await tester.pumpAndSettle();
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const ValueKey('cawpile-match')));
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await tester.pumpAndSettle();
      expect(fake.calls, hasLength(1));
      expect(find.byKey(const ValueKey('cawpile-hand-dot')), findsNothing);
      expect(find.byKey(const ValueKey('cawpile-match')), findsNothing);
    });

    testWidgets('your rating failing to load keeps the web side, with a retry under it', (tester) async {
      final rating = PersonalRatingController(client: _Failing(), bookId: 7);
      addTearDown(rating.dispose);
      await tester.runAsync(rating.load);
      await tester.pumpWidget(host(BookRatingsStrip(webRating: 4.2, siteCount: 2, rating: rating, accent: _accent)));
      expect(find.text('4.2'), findsOneWidget);
      expect(find.byKey(const ValueKey('book-ratings-mine')), findsNothing);
      expect(find.byKey(const ValueKey('my-rating-retry')), findsOneWidget);
    });
  });
}
