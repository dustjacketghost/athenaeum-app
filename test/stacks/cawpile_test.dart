import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/rating/cawpile.dart';
import 'package:absorb/stacks/rating/cawpile_widgets.dart';
import 'package:absorb/stacks/rating/cover_rating_pill.dart';
import 'package:absorb/stacks/rating/my_rating_display.dart';
import 'package:absorb/stacks/rating/personal_rating.dart';
import 'package:absorb/stacks/rating/personal_rating_card.dart';
import 'package:absorb/stacks/site_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeRating implements RatingClient {
  final String scaleValue;
  double? stored;
  FakeRating(this.scaleValue, [this.stored]);

  @override
  Future<double?> rating(int bookId) async => stored;
  @override
  Future<String> scale() async => scaleValue;
  @override
  Future<void> save(int bookId, double? stars) async => stored = stars;
}

const sample = {'c': 6, 'a': 7, 'w': 6, 'p': 6, 'i': 5, 'l': 7, 'e': 7};

class FakeCawpile implements CawpileClient {
  bool on;
  Map<String, dynamic>? stored;
  List<String> locks;
  bool fail = false;
  final calls = <String>[];
  final FakeRating stars;
  FakeCawpile(this.stars, {this.on = true, this.stored, this.locks = const []});

  Map<String, dynamic> get _book => {
    'id': 7,
    'rating': stars.stored?.round(),
    'ratingExact': stars.stored,
    'cawpile': stored,
    'lockedFields': locks,
  };

  @override
  Future<bool> enabled() async => on;
  @override
  Future<Map<String, dynamic>> book(int bookId) async => _book;
  @override
  Future<Map<String, dynamic>> save(int bookId, String variant, Map<String, int> scores) async {
    calls.add('save $variant ${jsonEncode(scores)}');
    if (fail) throw Exception('nope');
    final score = cawpileScore(scores);
    stored = {'variant': variant, 'scores': scores, 'score': score};
    stars.stored = cawpileStars(score);
    return _book;
  }

  @override
  Future<Map<String, dynamic>> remove(int bookId) async {
    calls.add('remove');
    if (fail) throw Exception('nope');
    stored = null;
    return _book;
  }
}

Map<String, dynamic> scored([String variant = 'fiction']) => {'variant': variant, 'scores': sample, 'score': 6.3};

Future<(PersonalRatingController, CawpileController)> controllers(FakeCawpile fake) async {
  final rating = PersonalRatingController(client: fake.stars, bookId: 7);
  await rating.load();
  final cawpile = CawpileController(client: fake, bookId: 7, rating: rating);
  await cawpile.load();
  return (rating, cawpile);
}

Future<(PersonalRatingController, CawpileController)> pumpLine(WidgetTester tester, FakeCawpile fake) async {
  tester.view.physicalSize = const Size(1000, 1800);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final (rating, cawpile) = await tester.runAsync(() => controllers(fake)) ?? (throw StateError('load'));
  addTearDown(rating.dispose);
  addTearDown(cawpile.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Column(
          children: [
            MyRatingLine(controller: rating),
            CawpileLine(controller: cawpile),
          ],
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return (rating, cawpile);
}

Future<void> scoreAll(WidgetTester tester, Map<String, int> scores) async {
  for (final e in scores.entries) {
    final step = find.byKey(ValueKey('cawpile-${e.key}-${e.value}'));
    await tester.ensureVisible(step);
    await tester.tap(step);
    await tester.pump();
  }
}

void main() {
  group('scores', () {
    test('average to one decimal and halve into stars like the website', () {
      expect(cawpileScore(sample), 6.3);
      expect(cawpileStars(6.3), 3);
      expect(cawpileStars(10), 5);
      expect(cawpileStars(9.0), 4.5);
      expect(cawpileStars(7.0), 3.5);
      expect(cawpileStars(5.6), 3);
      expect(cawpileStars(4.6), 2.5);
      expect(cawpileStars(4.4), 2);
      expect(cawpileStars(1.0), 0.5);
      for (final variant in cawpileVariants) {
        for (final slot in cawpileSlots) {
          expect(cawpileSlotNames[variant]![slot], isNotNull);
          expect(cawpileSlotInfo[variant]![slot]!.$2, startsWith('S'));
        }
      }
      expect(formatCawpileScore(10), '10');
      expect(formatCawpileScore(6.29), '6.3');
    });

    test('reads a complete rating and drops a broken one', () {
      final r = CawpileRating.fromJson(scored('nonfiction'))!;
      expect(r.variant, 'nonfiction');
      expect(r.scores['i'], 5);
      expect(r.score, 6.3);
      expect(r.stars, 3);
      expect(r.starsChangedByHand(3), isFalse);
      expect(r.starsChangedByHand(4), isTrue);
      expect(r.starsChangedByHand(null), isTrue);
      expect(CawpileRating.fromJson({'variant': 'fiction', 'scores': sample})!.score, 6.3);
      expect(CawpileRating.fromJson(null), isNull);
      expect(CawpileRating.fromJson({'variant': 'poetry', 'scores': sample}), isNull);
      expect(
        CawpileRating.fromJson({
          'variant': 'fiction',
          'scores': {...sample, 'e': 11},
        }),
        isNull,
      );
      expect(
        CawpileRating.fromJson({
          'variant': 'fiction',
          'scores': {'c': 5},
        }),
        isNull,
      );
    });
  });

  group('controller', () {
    test('stays hidden when the account switch is off', () async {
      final (rating, cawpile) = await controllers(FakeCawpile(FakeRating('ten'), on: false, stored: scored()));
      expect(cawpile.loaded, isTrue);
      expect(cawpile.enabled, isFalse);
      expect(cawpile.saved, isNull);
      rating.dispose();
    });

    test('a save sets the stars the server answers with', () async {
      final fake = FakeCawpile(FakeRating('ten'));
      final (rating, cawpile) = await controllers(fake);
      expect(await cawpile.save('fiction', sample), isTrue);
      expect(cawpile.saved!.score, 6.3);
      expect(rating.shown, 3);
      expect(cawpile.changedByHand, isFalse);
      expect(fake.calls.single, 'save fiction ${jsonEncode(sample)}');
      rating.dispose();
    });

    test('a score that gives half stars is not taken for a change by hand', () async {
      final fake = FakeCawpile(FakeRating('ten'));
      final (rating, cawpile) = await controllers(fake);
      const scores = {'c': 4, 'a': 7, 'w': 4, 'p': 4, 'i': 3, 'l': 7, 'e': 3};
      expect(await cawpile.save('fiction', scores), isTrue);
      expect(cawpile.saved!.score, 4.6);
      expect(rating.shown, 2.5);
      expect(cawpile.changedByHand, isFalse);
      rating.dispose();
    });

    test('whole stars saved under the old rule can be matched', () async {
      const scores = {'c': 4, 'a': 7, 'w': 4, 'p': 4, 'i': 3, 'l': 7, 'e': 3};
      final fake = FakeCawpile(FakeRating('ten', 3), stored: {'variant': 'fiction', 'scores': scores, 'score': 4.6});
      final (rating, cawpile) = await controllers(fake);
      expect(cawpile.changedByHand, isTrue);
      expect(await cawpile.match(), isTrue);
      expect(rating.shown, 2.5);
      expect(cawpile.changedByHand, isFalse);
      rating.dispose();
    });

    test('stars changed by hand show, and Match sets them back', () async {
      final fake = FakeCawpile(FakeRating('ten', 4), stored: scored());
      final (rating, cawpile) = await controllers(fake);
      expect(cawpile.changedByHand, isTrue);
      expect(await cawpile.match(), isTrue);
      expect(rating.shown, 3);
      expect(cawpile.changedByHand, isFalse);
      rating.dispose();
    });

    test('remove keeps the stars; a locked rating changes nothing', () async {
      final fake = FakeCawpile(FakeRating('ten', 3), stored: scored());
      final (rating, cawpile) = await controllers(fake);
      expect(await cawpile.remove(), isTrue);
      expect(cawpile.saved, isNull);
      expect(rating.shown, 3);

      final locked = FakeCawpile(FakeRating('ten', 3), stored: scored(), locks: ['rating']);
      final (rating2, cawpile2) = await controllers(locked);
      expect(cawpile2.locked, isTrue);
      expect(await cawpile2.save('fiction', sample), isFalse);
      expect(locked.calls, isEmpty);
      rating.dispose();
      rating2.dispose();
    });

    test('a failed save says so and keeps the old scores', () async {
      final fake = FakeCawpile(FakeRating('ten', 3), stored: scored())..fail = true;
      final (rating, cawpile) = await controllers(fake);
      expect(await cawpile.save('nonfiction', sample), isFalse);
      expect(cawpile.saved!.variant, 'fiction');
      expect(cawpile.busy, isNull);
      rating.dispose();
    });

    test('a failed load hides it', () async {
      final rating = PersonalRatingController(client: FakeRating('ten'), bookId: 7);
      final cawpile = CawpileController(client: _Broken(), bookId: 7, rating: rating);
      await cawpile.ready;
      expect(cawpile.enabled, isFalse);
      rating.dispose();
      cawpile.dispose();
    });
  });

  group('book page', () {
    testWidgets('unscored: the dashed chip opens the sheet, which saves all seven', (tester) async {
      final fake = FakeCawpile(FakeRating('ten'));
      await pumpLine(tester, fake);
      expect(find.byKey(const ValueKey('cawpile-chip')), findsOneWidget);
      expect(find.byKey(const ValueKey('cawpile-pill')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('cawpile-chip')));
      await tester.pumpAndSettle();
      expect(find.text('Rate with CAWPILE'), findsOneWidget);
      expect(find.text('Characters'), findsOneWidget);
      expect(find.text('Score all seven to save'), findsOneWidget);

      await scoreAll(tester, {'c': 6, 'a': 7, 'w': 6});
      expect(find.text('3/7'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.byKey(const ValueKey('cawpile-save'))).onPressed, isNull);

      await scoreAll(tester, {'p': 6, 'i': 5, 'l': 7, 'e': 7});
      expect(find.text('Score all seven to save'), findsNothing);
      final sheet = find.byType(CawpileEditor);
      expect(find.descendant(of: sheet, matching: find.textContaining('saves as')), findsNothing);
      expect(find.descendant(of: sheet, matching: find.byIcon(Icons.star_rounded)), findsNothing);
      expect(find.byKey(const ValueKey('cawpile-number')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('cawpile-save')));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();

      expect(fake.calls.single, 'save fiction ${jsonEncode(sample)}');
      expect(find.text('Rate with CAWPILE'), findsNothing);
      expect(find.byKey(const ValueKey('cawpile-pill')), findsOneWidget);
      expect(find.text('6/10'), findsOneWidget);
    });

    testWidgets('slots show the website icons, not letters', (tester) async {
      expect(cawpileSlotIcons.keys, cawpileSlots);
      expect(cawpileSlotIcons.values.toSet(), hasLength(cawpileSlots.length));
      expect(cawpileSlotIcons.values.map((icon) => icon.fontFamily), everyElement(SiteIcons.bookOpen.fontFamily));
      await pumpLine(tester, FakeCawpile(FakeRating('ten')));
      final chip = find.byKey(const ValueKey('cawpile-chip'));
      for (final icon in cawpileSlotIcons.values) {
        expect(find.descendant(of: chip, matching: find.byIcon(icon)), findsOneWidget);
      }
      expect(find.descendant(of: chip, matching: find.text('C')), findsNothing);
    });

    testWidgets('the sheet switches to non-fiction names and explains each one', (tester) async {
      await pumpLine(tester, FakeCawpile(FakeRating('five')));
      await tester.tap(find.byKey(const ValueKey('cawpile-chip')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cawpile-kind-nonfiction')));
      await tester.pump();
      expect(find.text('Credibility'), findsOneWidget);
      expect(find.text('Personal impact'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cawpile-info-c')));
      await tester.pumpAndSettle();
      expect(find.text('What Credibility means'), findsOneWidget);
      expect(find.textContaining('How far you can trust the book'), findsOneWidget);
      expect(find.text(cawpileScaleGuide), findsOneWidget);
      await tester.tap(find.text('Got it'));
      await tester.pumpAndSettle();
      expect(find.text('What Credibility means'), findsNothing);
    });

    testWidgets('scored: the pill unfolds to seven bars and Edit opens the saved scores', (tester) async {
      final fake = FakeCawpile(FakeRating('ten', 3), stored: scored());
      await pumpLine(tester, fake);
      expect(find.byKey(const ValueKey('cawpile-chip')), findsNothing);
      expect(find.text('6.3'), findsOneWidget);
      expect(find.byKey(const ValueKey('cawpile-bars')), findsNothing);
      expect(find.byKey(const ValueKey('cawpile-hand-dot')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('cawpile-pill')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cawpile-bars')), findsOneWidget);
      expect(find.text('Atmosphere'), findsOneWidget);
      expect(find.text('Fiction'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cawpile-edit')));
      await tester.pumpAndSettle();
      expect(find.text('Rate with CAWPILE'), findsOneWidget);
      expect(find.byKey(const ValueKey('cawpile-total')), findsOneWidget);
      expect(find.byKey(const ValueKey('cawpile-remove')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cawpile-remove')));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(fake.calls.single, 'remove');
      expect(find.byKey(const ValueKey('cawpile-chip')), findsOneWidget);
    });

    testWidgets('stars changed by hand get a dot and a Match button', (tester) async {
      final fake = FakeCawpile(FakeRating('ten', 4), stored: scored());
      await pumpLine(tester, fake);
      expect(find.byKey(const ValueKey('cawpile-hand-dot')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cawpile-pill')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cawpile-edit')));
      await tester.pumpAndSettle();
      expect(find.text('Stars were set to 8/10 by hand.'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('cawpile-match')));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cawpile-hand-note')), findsNothing);
      expect(find.text('Rate with CAWPILE'), findsOneWidget, reason: 'Match leaves the sheet open');
    });

    testWidgets('a failed save keeps the sheet open and says so', (tester) async {
      final fake = FakeCawpile(FakeRating('ten', 3), stored: scored())..fail = true;
      await pumpLine(tester, fake);
      await tester.tap(find.byKey(const ValueKey('cawpile-pill')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cawpile-edit')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('cawpile-save')));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(find.text('The CAWPILE rating could not be saved.'), findsOneWidget);
      expect(find.text('Rate with CAWPILE'), findsOneWidget);
    });

    testWidgets('locked: no chip before scoring, no Edit after', (tester) async {
      await pumpLine(tester, FakeCawpile(FakeRating('ten'), locks: ['rating']));
      expect(find.byKey(const ValueKey('cawpile-chip')), findsNothing);
    });

    testWidgets('locked and scored: bars show without Edit', (tester) async {
      await pumpLine(tester, FakeCawpile(FakeRating('ten', 3), stored: scored(), locks: ['rating']));
      await tester.tap(find.byKey(const ValueKey('cawpile-pill')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('cawpile-bars')), findsOneWidget);
      expect(find.byKey(const ValueKey('cawpile-edit')), findsNothing);
    });

    testWidgets('switch off: nothing shows', (tester) async {
      await pumpLine(tester, FakeCawpile(FakeRating('ten', 3), on: false, stored: scored()));
      expect(find.byKey(const ValueKey('cawpile-chip')), findsNothing);
      expect(find.byKey(const ValueKey('cawpile-pill')), findsNothing);
    });
  });

  group('finished prompt', () {
    testWidgets('offers Rate with CAWPILE, which opens the scoring sheet', (tester) async {
      tester.view.physicalSize = const Size(1000, 1800);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final fake = FakeCawpile(FakeRating('ten'));
      final (rating, cawpile) = await tester.runAsync(() => controllers(fake)) ?? (throw StateError('load'));
      addTearDown(rating.dispose);
      addTearDown(cawpile.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => askForRatingAfterFinish(context, rating, 'Piranesi', cawpile: cawpile),
                child: const Text('finish'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('finish'));
      await tester.pumpAndSettle();
      expect(find.text('Finished! How was Piranesi?'), findsOneWidget);
      expect(find.text('Rate with CAWPILE'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('cawpile-chip')));
      await tester.pumpAndSettle();
      expect(find.text('Finished! How was Piranesi?'), findsOneWidget, reason: 'the question stays over the scores');
      expect(find.byKey(const ValueKey('cawpile-save')), findsOneWidget);
    });

    testWidgets('no button when the switch is off', (tester) async {
      final fake = FakeCawpile(FakeRating('ten'), on: false);
      final (rating, cawpile) = await tester.runAsync(() => controllers(fake)) ?? (throw StateError('load'));
      addTearDown(rating.dispose);
      addTearDown(cawpile.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => askForRatingAfterFinish(context, rating, 'Piranesi', cawpile: cawpile),
                child: const Text('finish'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('finish'));
      await tester.pumpAndSettle();
      expect(find.text('Finished! How was Piranesi?'), findsOneWidget);
      expect(find.text('Rate with CAWPILE'), findsNothing);
    });

    test('BookOrbit ratings get a CAWPILE controller, others none', () {
      final api = BookOrbitApiService(baseUrl: 'http://orbit.test', token: '');
      final bo = PersonalRatingController(client: BookOrbitRatingClient(api), bookId: 3);
      final other = PersonalRatingController(client: FakeRating('ten'), bookId: 3);
      expect(cawpileFor(bo)?.bookId, 3);
      expect(cawpileFor(other), isNull);
      bo.dispose();
      other.dispose();
    });
  });

  test('library covers follow a score saved or removed here', () async {
    RatingMemory.reset();
    addTearDown(RatingMemory.reset);
    final fake = FakeCawpile(FakeRating('ten'));
    final (_, cawpile) = await controllers(fake);
    if (!cawpile.loaded) await cawpile.load();
    expect(RatingMemory.cawpile.value, isTrue);

    await cawpile.save('fiction', sample);
    expect(RatingMemory.shownScore('7', null), 6.3);
    await cawpile.remove();
    expect(RatingMemory.shownScore('7', 6.3), isNull);
  });

  group('api', () {
    test('reads the switch and saves, removes through the website routes', () async {
      final seen = <String>[];
      final api = BookOrbitApiService(
        baseUrl: 'http://orbit.test',
        token: '',
        httpClient: MockClient((req) async {
          seen.add('${req.method} ${req.url.path} ${req.body}');
          if (req.url.path.endsWith('/auth/me')) return http.Response('{"settings":{"cawpileRatings":true}}', 200);
          return http.Response('{"id":7,"rating":3,"cawpile":null}', 200);
        }),
      );
      final client = BookOrbitCawpileClient(api);
      expect(await client.enabled(), isTrue);
      expect((await client.book(7))['id'], 7);
      expect((await client.save(7, 'fiction', sample))['rating'], 3);
      expect((await client.remove(7))['id'], 7);
      expect(seen[2], 'PUT /api/v1/books/7/cawpile ${jsonEncode({'variant': 'fiction', 'scores': sample})}');
      expect(seen[3], startsWith('DELETE /api/v1/books/7/cawpile'));
    });

    test('the switch is off when settings leave it out', () async {
      final api = BookOrbitApiService(
        baseUrl: 'http://orbit.test',
        token: '',
        httpClient: MockClient((req) async => http.Response('{"settings":{}}', 200)),
      );
      expect(await api.stacksCawpileEnabled(), isFalse);
    });
  });
}

class _Broken implements CawpileClient {
  @override
  Future<bool> enabled() async => throw Exception('down');
  @override
  Future<Map<String, dynamic>> book(int bookId) async => throw Exception('down');
  @override
  Future<Map<String, dynamic>> save(int bookId, String variant, Map<String, int> scores) async => {};
  @override
  Future<Map<String, dynamic>> remove(int bookId) async => {};
}
