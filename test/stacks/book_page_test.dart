import 'package:absorb/stacks/book_page/book_page_layout.dart';
import 'package:absorb/stacks/book_page/tabbed_book_page.dart';
import 'package:absorb/stacks/rating/cawpile.dart';
import 'package:absorb/stacks/rating/cawpile_widgets.dart';
import 'package:absorb/stacks/rating/cover_rating_pill.dart' show RatingMemory;
import 'package:absorb/stacks/rating/my_rating_display.dart';
import 'package:absorb/stacks/rating/personal_rating.dart' show RatingScale;
import 'package:absorb/stacks/rating/personal_rating_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cawpile_test.dart' show FakeCawpile, FakeRating, scored;

Widget page({List<Widget> chapters = const [Text('Chapter rows')]}) => MaterialApp(
      home: Scaffold(
        body: TabbedBookPage(
          bottomPadding: 0,
          top: const [SizedBox(height: 20)],
          cover: const SizedBox(key: ValueKey('cover'), width: 128, height: 192),
          byline: const Text('The Clockmaker of Saltmarsh'),
          header: const [Text('Series link')],
          actions: const [Text('Play button')],
          overview: const [Text('About text'), Text('Story guide'), Text('Your reading')],
          chapters: chapters,
          details: const [Text('Publisher row')],
        ),
      ),
    );

Future<(PersonalRatingController, CawpileController)> controllers(WidgetTester tester, FakeCawpile fake) async {
  final rating = PersonalRatingController(client: fake.stars, bookId: 7);
  final cawpile = CawpileController(client: fake, bookId: 7, rating: rating);
  await tester.runAsync(() async {
    await rating.load();
    await cawpile.load();
  });
  addTearDown(rating.dispose);
  addTearDown(cawpile.dispose);
  return (rating, cawpile);
}

void main() {
  group('layout setting', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('the poster is the default', () async {
      BookPageLayoutPrefs.reset();
      expect(BookPageLayoutPrefs.layout.value, BookPageLayout.poster);
      expect(BookPageLayout.parse(null), BookPageLayout.poster);
      expect(BookPageLayout.parse('something else'), BookPageLayout.poster);
      expect(BookPageLayout.parse('tabs'), BookPageLayout.tabs);
    });

    test('classic is saved and read back', () async {
      await BookPageLayoutPrefs.set(BookPageLayout.classic);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(BookPageLayoutPrefs.key), 'classic');
      expect(BookPageLayout.parse(prefs.getString(BookPageLayoutPrefs.key)), BookPageLayout.classic);
      BookPageLayoutPrefs.reset();
    });

    testWidgets('the Settings switch changes the layout', (tester) async {
      BookPageLayoutPrefs.reset();
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: BookPageLayoutSettingTile())));
      expect(find.text('Book page layout'), findsOneWidget);
      await tester.tap(find.text('Classic'));
      await tester.pump();
      expect(BookPageLayoutPrefs.layout.value, BookPageLayout.classic);
      await tester.tap(find.text('Tabs'));
      await tester.pump();
      expect(BookPageLayoutPrefs.layout.value, BookPageLayout.tabs);
      await tester.tap(find.text('Poster'));
      await tester.pump();
      expect(BookPageLayoutPrefs.layout.value, BookPageLayout.poster);
    });
  });

  group('tabbed page', () {
    testWidgets('opens on Overview with Your Reading after the story guide', (tester) async {
      await tester.pumpWidget(page());
      expect(find.text('About text'), findsOneWidget);
      expect(find.text('Chapter rows'), findsNothing);
      expect(find.text('Publisher row'), findsNothing);
      final guide = tester.getTopLeft(find.text('Story guide')).dy;
      final reading = tester.getTopLeft(find.text('Your reading')).dy;
      expect(reading, greaterThan(guide));
    });

    testWidgets('the cover sits beside the title', (tester) async {
      await tester.pumpWidget(page());
      final cover = tester.getRect(find.byKey(const ValueKey('cover')));
      final title = tester.getTopLeft(find.text('The Clockmaker of Saltmarsh'));
      expect(title.dx, greaterThan(cover.right));
      expect(title.dy, lessThan(cover.bottom));
    });

    testWidgets('Chapters and Details tabs swap what shows', (tester) async {
      await tester.pumpWidget(page());
      await tester.tap(find.byKey(const ValueKey('book-tab-chapters')));
      await tester.pump();
      expect(find.text('Chapter rows'), findsOneWidget);
      expect(find.text('About text'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('book-tab-details')));
      await tester.pump();
      expect(find.text('Publisher row'), findsOneWidget);
      expect(find.text('Chapter rows'), findsNothing);
      expect(find.text('Play button'), findsOneWidget);
    });

    testWidgets('the blurred cover sits behind the header only', (tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: TabbedBookPage(
            bottomPadding: 0,
            top: const [],
            backdrop: const CoverBackdropImage(url: '/no/such/cover.jpg'),
            byline: const Text('Title'),
            header: const [],
            actions: const [Text('Play button')],
            overview: const [Text('About text')],
            chapters: const [],
            details: const [],
          ),
        ),
      ));
      await tester.pump();
      expect(find.byType(ImageFiltered), findsOneWidget);
      expect(find.byType(CoverBackdropImage), findsOneWidget);
      final backdrop = tester.getRect(find.byType(ImageFiltered));
      expect(backdrop.bottom, lessThanOrEqualTo(tester.getTopLeft(find.text('Play button')).dy));
    });

    testWidgets('a server cover is fetched with the sign-in headers', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: CoverBackdropImage(url: 'http://orbit.test/cover.jpg', headers: {'Authorization': 'Bearer x'}),
      ));
      expect(find.byType(CoverBackdropImage), findsOneWidget);
    });

    testWidgets('no Chapters tab without chapters', (tester) async {
      await tester.pumpWidget(page(chapters: const []));
      expect(find.byKey(const ValueKey('book-tab-chapters')), findsNothing);
      expect(find.byKey(const ValueKey('book-tab-details')), findsOneWidget);
    });
  });

  group('facts line', () {
    testWidgets('joins year, length and the web rating with dots', (tester) async {
      await tester.pumpWidget(const MaterialApp(
        home: Scaffold(body: BookFactsLine(accent: Colors.purple, year: '2023', duration: 36540, webRating: 4.26)),
      ));
      final line = tester.widget<Text>(find.byKey(const ValueKey('book-facts-line'))).textSpan!.toPlainText();
      expect(line, '2023\u00a0\u00a0\u00b7  10h\u00a09m\u00a0\u00a0\u00b7  \uFFFC4.3/5');

      addTearDown(RatingMemory.reset);
      RatingMemory.rememberScale(RatingScale.tenPoint);
      await tester.pump();
      final ten = tester.widget<Text>(find.byKey(const ValueKey('book-facts-line'))).textSpan!.toPlainText();
      expect(ten, endsWith('8.5/10'));
    });

    testWidgets('shows nothing when there is nothing to say', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: BookFactsLine(accent: Colors.purple))));
      expect(find.byKey(const ValueKey('book-facts-line')), findsNothing);
    });

    test('web rating averages the rated sites only', () {
      expect(
        averageWebRating([
          {'rating': 4.0},
          {'rating': 4.5},
          {'rating': null},
          {'rating': 0},
        ]),
        4.25,
      );
      expect(averageWebRating(const []), isNull);
      expect(averageWebRating(const [], fallback: 4.6), 4.6);
    });
  });

  group('rating row', () {
    testWidgets('unrated: Rate pill and the CAWPILE chip on one row', (tester) async {
      final (rating, cawpile) = await controllers(tester, FakeCawpile(FakeRating('ten')));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CawpileLine(controller: cawpile, leading: MyRatingPill(controller: rating)),
          ]),
        ),
      ));
      await tester.pump();
      expect(find.text('Rate'), findsOneWidget);
      expect(
        tester.getSemantics(find.byKey(const ValueKey('my-rating-pill'))),
        matchesSemantics(label: 'Rate this book', isButton: true, hasTapAction: true),
      );
      final pill = tester.getRect(find.byKey(const ValueKey('my-rating-pill')));
      final chip = tester.getRect(find.byKey(const ValueKey('cawpile-chip')));
      expect(pill.left, lessThan(40));
      expect(chip.left, greaterThan(pill.right));
      expect((chip.center.dy - pill.center.dy).abs(), lessThan(4));
    });

    testWidgets('scored: rating and CAWPILE pill share a row and still unfold', (tester) async {
      final (rating, cawpile) = await controllers(tester, FakeCawpile(FakeRating('ten', 7.75), stored: scored()));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            CawpileLine(controller: cawpile, leading: MyRatingPill(controller: rating)),
          ]),
        ),
      ));
      await tester.pump();
      expect(find.text('6.3'), findsOneWidget);
      final pill = tester.getRect(find.byKey(const ValueKey('my-rating-pill')));
      final cawpilePill = tester.getRect(find.byKey(const ValueKey('cawpile-pill')));
      expect(cawpilePill.left, greaterThan(pill.right));
      await tester.tap(find.byKey(const ValueKey('cawpile-pill')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cawpile-bars')), findsOneWidget);
    });

    testWidgets('CAWPILE off: the rating pill still shows', (tester) async {
      final (rating, cawpile) = await controllers(tester, FakeCawpile(FakeRating('ten'), on: false));
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: CawpileLine(controller: cawpile, leading: MyRatingPill(controller: rating))),
      ));
      await tester.pump();
      expect(find.text('Rate'), findsOneWidget);
      expect(find.byKey(const ValueKey('cawpile-chip')), findsNothing);
    });
  });
}
