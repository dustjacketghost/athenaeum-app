import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/bookorbit_mapper.dart';
import 'package:absorb/stacks/rating/cover_rating_pill.dart';
import 'package:absorb/stacks/rating/personal_rating.dart';
import 'package:absorb/widgets/library_grid_tiles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget host(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Center(child: child)),
    );

Map<String, dynamic> book(String id, double? rating, [double? cawpile]) => {
      'id': id,
      'bookOrbit': {'rating': rating, 'cawpileScore': ?cawpile},
      'media': {
        'metadata': {'title': 'Dune', 'authorName': 'Frank Herbert'},
      },
    };

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RatingMemory.reset();
  });

  test('a cover shows the listed rating, and none for unrated or Audiobookshelf books', () {
    expect(coverRating(book('1', 4.25)), 4.25);
    expect(coverRating(book('1', null)), isNull);
    expect(coverRating({'id': '1'}), isNull);
  });

  test('a rating saved on the phone wins, including a cleared one', () {
    RatingMemory.remember('1', 3);
    expect(coverRating(book('1', 4.25)), 3);
    RatingMemory.remember('1', null);
    expect(coverRating(book('1', 4.25)), isNull);
    expect(coverRating(book('2', 4.25)), 4.25);
  });

  test('saved ratings belong to the account they were made in', () {
    RatingMemory.accountSource = () => 'a';
    RatingMemory.remember('1', 3);
    expect(coverRating(book('1', 4.25)), 3);
    RatingMemory.accountSource = () => 'b';
    expect(coverRating(book('1', 4.25)), 4.25);
    RatingMemory.remember('1', 2, account: 'a');
    expect(coverRating(book('1', 4.25)), 4.25);
  });

  test('a saved rating gives way once a list shows it, so later website changes show', () {
    RatingMemory.remember('1', 3);
    expect(coverRating(book('1', 2)), 3);
    expect(coverRating(book('1', 3)), 3);
    expect(coverRating(book('1', 4)), 4);
  });

  test('a saved rating gives way after a while even if no list caught up', () {
    var now = DateTime(2026, 12, 10, 12);
    RatingMemory.clock = () => now;
    RatingMemory.remember('1', 3);
    expect(coverRating(book('1', 2)), 3);
    now = now.add(RatingMemory.savedFor + const Duration(seconds: 1));
    expect(coverRating(book('1', 4)), 4);
  });

  test('the rating card keeps the known scale when the server cannot say', () async {
    RatingMemory.rememberScale(RatingScale.tenPoint);
    final down = BookOrbitRatingClient(BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async => http.Response('{}', 500)),
    ));
    expect(await down.scale(), 'ten');
    final up = BookOrbitRatingClient(BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async => http.Response('{"settings":{"ratingScale":"five"}}', 200)),
    ));
    expect(await up.scale(), 'five');
  });

  test('star colors follow the website by whole stars', () {
    expect(coverRatingColor(0.5), const Color(0xFFDC2626));
    expect(coverRatingColor(2), const Color(0xFFEA580C));
    expect(coverRatingColor(3.25), const Color(0xFFCA8A04));
    expect(coverRatingColor(3.75), const Color(0xFF65A30D));
    expect(coverRatingColor(5), const Color(0xFF059669));
  });

  test('the pill rises above the Finished and Saved banner', () {
    expect(coverRatingBottom(isFinished: false, isDownloaded: false), 6);
    final one = coverRatingBottom(isFinished: true, isDownloaded: false);
    final two = coverRatingBottom(isFinished: true, isDownloaded: true);
    expect(one, greaterThan(6));
    expect(two, greaterThan(one));
  });

  test('library items keep the card rating, exact first', () {
    final item = BookOrbitMapper.item(card: {'id': 7, 'title': 'Dune', 'rating': 4, 'ratingExact': 4.25, 'files': []});
    expect((item['bookOrbit'] as Map)['rating'], 4.25);
  });

  test('library items keep the CAWPILE score, from a list or the book itself', () {
    Object? score(Map<String, dynamic> item) => (item['bookOrbit'] as Map)['cawpileScore'];
    expect(score(BookOrbitMapper.item(card: {'id': 7, 'title': 'Dune', 'rating': 4, 'cawpileScore': 8.3, 'files': []})), 8.3);
    final detail = {'id': 7, 'title': 'Dune', 'rating': 4, 'cawpile': {'score': 8.3}, 'files': []};
    expect(score(BookOrbitMapper.item(detail: detail)), 8.3);
    final card = {'id': 7, 'title': 'Dune', 'rating': 4, 'files': []};
    expect(score(BookOrbitMapper.item(card: card)), isNull);
    expect(score(BookOrbitMapper.item(card: card, detail: detail)), isNull, reason: 'the list is newer');
  });

  test('a CAWPILE score saved on the phone wins until a list shows it', () {
    RatingMemory.rememberCawpile(true);
    RatingMemory.rememberScore('1', 6.6);
    expect(coverCawpileScore(book('1', 4, 8.3)), 6.6);
    expect(coverCawpileScore(book('1', 3.5, 6.6)), 6.6);
    expect(coverCawpileScore(book('1', 4, 8.3)), 8.3);
    RatingMemory.rememberScore('1', null);
    expect(coverCawpileScore(book('1', 4, 8.3)), isNull);
  });

  test('the CAWPILE switch loads with the scale', () async {
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async => http.Response('{"settings":{"cawpileRatings":true}}', 200)),
    );
    await RatingMemory.loadScale(() => api);
    expect(RatingMemory.cawpile.value, isTrue);
  });

  test('the scale loads from the server', () async {
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async => http.Response('{"settings":{"ratingScale":"ten"}}', 200)),
    );
    await RatingMemory.loadScale(() => api);
    expect(RatingMemory.scale.value.ten, isTrue);
  });

  test('the scale keeps trying while the server is away', () async {
    var calls = 0;
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        calls++;
        return calls == 1 ? http.Response('{}', 500) : http.Response('{"settings":{"ratingScale":"ten"}}', 200);
      }),
    );
    await RatingMemory.loadScale(() => api, firstPause: Duration.zero);
    expect(calls, 2);
    expect(RatingMemory.scale.value.ten, isTrue);
  });

  testWidgets('the pill shows the rating on the reader scale and follows changes', (tester) async {
    RatingMemory.rememberScale(RatingScale.tenPoint);
    await tester.pumpWidget(host(CoverRatingPill(item: book('1', 4.25))));
    expect(find.text('8.5'), findsOneWidget);

    RatingMemory.remember('1', 2.5);
    await tester.pump();
    expect(find.text('5'), findsOneWidget);

    RatingMemory.rememberScale(RatingScale.five);
    await tester.pump();
    expect(find.text('2.5'), findsOneWidget);

    RatingMemory.remember('1', null);
    await tester.pump();
    expect(find.byKey(const ValueKey('cover-rating-pill')), findsNothing);
  });

  testWidgets('the pill shows the exact CAWPILE score while CAWPILE is on', (tester) async {
    RatingMemory.rememberScale(RatingScale.tenPoint);
    await tester.pumpWidget(host(CoverRatingPill(item: book('1', 4, 8.3))));
    expect(find.text('8'), findsOneWidget);

    RatingMemory.rememberCawpile(true);
    await tester.pump();
    expect(find.text('8.3'), findsOneWidget);
    expect(find.bySemanticsLabel('My rating: 8.3/10'), findsOneWidget);

    RatingMemory.rememberScale(RatingScale.five);
    await tester.pump();
    expect(find.text('8.3'), findsOneWidget);
  });

  testWidgets('a book without CAWPILE scores keeps its stars while CAWPILE is on', (tester) async {
    RatingMemory.rememberScale(RatingScale.tenPoint);
    RatingMemory.rememberCawpile(true);
    await tester.pumpWidget(host(CoverRatingPill(item: book('1', 4.25))));
    expect(find.text('8.5'), findsOneWidget);
  });

  testWidgets('library grid covers show the pill at the bottom left', (tester) async {
    RatingMemory.rememberScale(RatingScale.tenPoint);
    await tester.pumpWidget(ChangeNotifierProvider<LibraryProvider>(
      create: (_) => LibraryProvider(),
      child: host(SizedBox(width: 160, height: 240, child: GridBookTile(item: book('1', 4)))),
    ));
    await tester.pump();
    final pill = find.byKey(const ValueKey('cover-rating-pill'));
    expect(pill, findsOneWidget);
    expect(find.text('8'), findsOneWidget);
    final tile = tester.getRect(find.byType(GridBookTile));
    final rect = tester.getRect(pill);
    expect(rect.left - tile.left, lessThan(20));
  });
  test('a saved or cleared rating moves a book out of the Rated filters', () {
    RatingMemory.reset();
    RatingMemory.accountSource = () => 'a';
    final unrated = <String, dynamic>{'id': '5', 'bookOrbit': <String, dynamic>{}};
    final rated = <String, dynamic>{'id': '6', 'bookOrbit': {'rating': 4}};
    expect(matchesRatedFilter(unrated, rated: false), isTrue);
    expect(matchesRatedFilter(rated, rated: true), isTrue);
    RatingMemory.remember('5', 3);
    RatingMemory.remember('6', null);
    expect(matchesRatedFilter(unrated, rated: false), isFalse);
    expect(matchesRatedFilter(rated, rated: true), isFalse);
    RatingMemory.reset();
  });
}
