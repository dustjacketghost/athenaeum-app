import 'dart:async';

import 'package:absorb/stacks/rating/my_rating_display.dart';
import 'package:absorb/stacks/rating/personal_rating.dart';
import 'package:absorb/stacks/rating/personal_rating_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeRating implements RatingClient {
  final String scaleValue;
  double? stored;
  final saves = <double?>[];
  bool fail = false;
  FakeRating(this.scaleValue, [this.stored]);

  @override
  Future<double?> rating(int bookId) async => stored;
  @override
  Future<String> scale() async => scaleValue;
  @override
  Future<void> save(int bookId, double? stars) async {
    if (fail) throw Exception('nope');
    saves.add(stars);
    stored = stars;
  }
}

Finder label(String value) => find.text('My rating  $value', findRichText: true);

Future<FakeRating> pump(WidgetTester tester, FakeRating fake, {bool editor = true}) async {
  tester.view.physicalSize = const Size(800, 1200);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final controller = PersonalRatingController(client: fake, bookId: 7)..load();
  addTearDown(controller.dispose);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(children: [
          MyRatingLine(controller: controller),
          if (editor) PersonalRatingEditor(controller: controller),
        ]),
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return fake;
}

void main() {
  group('typed rating', () {
    test('takes 1 to 10 in halves, like the website', () {
      expect(parseTenPointRating('8.5'), 4.25);
      expect(parseTenPointRating(' 10 '), 5);
      expect(parseTenPointRating('1'), 0.5);
      expect(parseTenPointRating('7,5'), 3.75);
      expect(parseTenPointRating('8.50'), 4.25);
      for (final bad in ['7.75', '0.5', '0', '10.5', '11', '', 'abc', '-3', '.5', '8.']) {
        expect(parseTenPointRating(bad), isNull, reason: bad);
      }
    });
  });

  group('scale', () {
    test('ten-point shows points and steps a quarter point', () {
      const s = RatingScale.tenPoint;
      expect(s.icons, 10);
      expect(s.step, 0.125);
      expect(s.label(3.875), '7.75/10');
      expect(s.label(5), '10/10');
      expect(s.label(null), 'Not rated');
    });

    test('five-star shows stars and steps a quarter star', () {
      const s = RatingScale.five;
      expect(s.icons, 5);
      expect(s.step, 0.25);
      expect(s.label(3.75), '3.75/5');
      expect(s.label(4), '4/5');
    });

    test('touch position rounds up to the next quarter icon', () {
      expect(RatingScale.tenPoint.atFraction(0.5), 2.5);
      expect(RatingScale.tenPoint.atFraction(0.51), 2.625);
      expect(RatingScale.tenPoint.atFraction(0.0), 0.125);
      expect(RatingScale.tenPoint.atFraction(1.2), 5);
      expect(RatingScale.five.atFraction(0.7), 3.5);
    });

    test('every saved value is an eighth-star step the server accepts', () {
      for (var f = 0.0; f <= 1.0; f += 0.013) {
        for (final s in [RatingScale.five, RatingScale.tenPoint]) {
          final v = s.atFraction(f);
          expect((v / 0.125) == (v / 0.125).roundToDouble(), isTrue);
          expect(v, inInclusiveRange(0.125, 5));
        }
      }
    });

    test('icon fill', () {
      expect(RatingScale.tenPoint.fillOf(7, 3.875), 0.75);
      expect(RatingScale.tenPoint.fillOf(8, 3.875), 0);
      expect(RatingScale.five.fillOf(2, 3.75), 1);
      expect(RatingScale.five.fillOf(3, 3.75), 0.75);
    });
  });

  group('editor', () {
    testWidgets('out of 10 shows a field with the saved rating instead of stars', (tester) async {
      await pump(tester, FakeRating('ten', 3.875));
      expect(label('7.75/10'), findsOneWidget);
      expect(find.byIcon(Icons.star_rounded), findsNothing);
      expect(find.widgetWithText(TextField, '7.75'), findsOneWidget);
    });

    testWidgets('typing a rating shows it, and Done saves it', (tester) async {
      final fake = await pump(tester, FakeRating('ten'));
      expect(label('Not rated'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('typed-rating')), '8.5');
      await tester.pump();
      expect(label('8.5/10'), findsOneWidget);
      expect(fake.saves, isEmpty);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(fake.saves, [4.25]);
    });

    testWidgets('a comma works as the decimal point', (tester) async {
      final fake = await pump(tester, FakeRating('ten'));
      await tester.enterText(find.byKey(const ValueKey('typed-rating')), '7,5');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(fake.saves, [3.75]);
    });

    testWidgets('numbers the website refuses are not saved', (tester) async {
      final fake = await pump(tester, FakeRating('ten', 4));
      for (final text in ['7.75', '11', '0.5', 'abc']) {
        await tester.enterText(find.byKey(const ValueKey('typed-rating')), text);
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(find.text('Use a number from 1 to 10 in steps of 0.5, like 8.5'), findsOneWidget, reason: text);
      }
      expect(fake.saves, isEmpty);
      expect(label('8/10'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('typed-rating')), '9');
      await tester.pump();
      expect(find.text('Use a number from 1 to 10 in steps of 0.5, like 8.5'), findsNothing);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(fake.saves, [4.5]);
    });

    testWidgets('emptying the field removes the rating, and Clear empties it', (tester) async {
      final fake = await pump(tester, FakeRating('ten', 4));
      await tester.enterText(find.byKey(const ValueKey('typed-rating')), '');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(fake.saves, [null]);
      expect(label('Not rated'), findsOneWidget);

      await tester.enterText(find.byKey(const ValueKey('typed-rating')), '6');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(fake.saves, [null, 3, null]);
      expect(find.widgetWithText(TextField, '6'), findsNothing);
    });

    testWidgets('Clear empties a field holding an invalid number', (tester) async {
      final fake = await pump(tester, FakeRating('ten', 4));
      await tester.enterText(find.byKey(const ValueKey('typed-rating')), '7.75');
      await tester.pump();
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(fake.saves, [null]);
      expect(find.widgetWithText(TextField, '7.75'), findsNothing);
    });

    testWidgets('closing on an invalid number keeps the saved rating', (tester) async {
      final controller = PersonalRatingController(client: FakeRating('ten', 4), bookId: 7)..load();
      addTearDown(controller.dispose);
      Widget app(bool editor) => MaterialApp(
            home: Scaffold(
              body: Column(children: [
                MyRatingLine(controller: controller),
                if (editor) PersonalRatingEditor(controller: controller),
              ]),
            ),
          );
      await tester.pumpWidget(app(true));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const ValueKey('typed-rating')), '9');
      await tester.pump();
      await tester.enterText(find.byKey(const ValueKey('typed-rating')), '9.2');
      await tester.pump();
      await tester.pumpWidget(app(false));
      await tester.pumpAndSettle();
      expect(controller.shown, 4);
      expect(controller.wanted, isNot(4.5));
    });

    testWidgets('a long number is checked whole, not cut to fit', (tester) async {
      final fake = await pump(tester, FakeRating('ten', 4));
      await tester.enterText(find.byKey(const ValueKey('typed-rating')), '10.01');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Use a number from 1 to 10 in steps of 0.5, like 8.5'), findsOneWidget);
      expect(fake.saves, isEmpty);
    });

    testWidgets('a failed save puts the old number back in the field', (tester) async {
      (await pump(tester, FakeRating('ten', 4))).fail = true;
      await tester.enterText(find.byKey(const ValueKey('typed-rating')), '9');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(label('8/10'), findsOneWidget);
      expect(find.widgetWithText(TextField, '8'), findsOneWidget);
    });

    testWidgets('out of 5, plus and minus move a quarter star, then save', (tester) async {
      final fake = await pump(tester, FakeRating('five', 2));
      await tester.tap(find.byTooltip('Raise by a quarter'));
      await tester.pump();
      expect(label('2.25/5'), findsOneWidget);
      await tester.tap(find.byTooltip('Lower by a quarter'));
      await tester.tap(find.byTooltip('Lower by a quarter'));
      await tester.pump();
      expect(label('1.75/5'), findsOneWidget);
      expect(fake.saves, isEmpty);
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();
      expect(fake.saves, [1.75]);
    });

    testWidgets('out of 5, tapping the stars saves a quarter-star rating', (tester) async {
      final fake = await pump(tester, FakeRating('five'));
      final row = tester.getRect(find.byType(RatingIcons));
      final perIcon = (tester.getSize(find.byType(RatingIcons).first).width / 5).clamp(14.0, 34.0);
      await tester.tapAt(Offset(row.left + perIcon * 3.6, row.center.dy));
      await tester.pumpAndSettle();
      expect(fake.saves, [3.75]);
    });

    testWidgets('five-star scale and Clear', (tester) async {
      final fake = await pump(tester, FakeRating('five', 3.25));
      expect(label('3.25/5'), findsOneWidget);
      expect(find.byIcon(Icons.star_rounded), findsNWidgets(10));
      await tester.tap(find.text('Clear'));
      await tester.pumpAndSettle();
      expect(fake.saves, [null]);
      expect(label('Not rated'), findsOneWidget);
    });

    testWidgets('a failed save puts the old rating back', (tester) async {
      final fake = await pump(tester, FakeRating('five', 2))..fail = true;
      await tester.tap(find.byTooltip('Raise by a quarter'));
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pumpAndSettle();
      expect(label('2/5'), findsOneWidget);
      expect(find.text("Couldn't save your rating. Try again."), findsOneWidget);
      expect(fake.saves, isEmpty);
    });
  });

  group('my rating line', () {
    testWidgets('shows the number without stars once rated', (tester) async {
      await pump(tester, FakeRating('ten', 3.875), editor: false);
      expect(find.text('My rating:'), findsOneWidget);
      expect(find.text('7.75/10'), findsOneWidget);
      expect(find.byIcon(Icons.star_rounded), findsNothing);
    });

    testWidgets('unrated says Tap to rate, and tapping opens the rating sheet', (tester) async {
      final fake = await pump(tester, FakeRating('ten'), editor: false);
      expect(find.text('Tap to rate'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('my-rating-line')));
      await tester.pumpAndSettle();
      expect(label('Not rated'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('typed-rating')), '10');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(fake.saves, [5]);
      expect(label('10/10'), findsOneWidget);
      expect(find.text('10/10'), findsOneWidget);
    });
  });

  group('finished prompt', () {
    Future<PersonalRatingController> host(WidgetTester tester, FakeRating fake) async {
      final c = PersonalRatingController(client: fake, bookId: 7);
      addTearDown(c.dispose);
      await c.load();
      await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
        return Scaffold(
          body: Center(
            child: TextButton(
                onPressed: () => askForRatingAfterFinish(context, c, 'The Mime Order'), child: const Text('finish')),
          ),
        );
      })));
      return c;
    }

    testWidgets('asks for a rating when the book has none', (tester) async {
      final fake = FakeRating('ten');
      await host(tester, fake);
      await tester.tap(find.text('finish'));
      await tester.pumpAndSettle();
      expect(find.text('Finished! How was The Mime Order?'), findsOneWidget);
      expect(find.text('Not now'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('typed-rating')), '7');
      await tester.pump();
      expect(fake.saves, isEmpty);
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Finished!'), findsNothing);
      expect(fake.saves, [3.5]);
    });

    testWidgets('stays quiet when already rated', (tester) async {
      await host(tester, FakeRating('ten', 4));
      await tester.tap(find.text('finish'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Finished!'), findsNothing);
    });
  });

  group('controller', () {
    test('a failed load can be retried', () async {
      final fake = FlakyLoad('ten', 3.5);
      final c = PersonalRatingController(client: fake, bookId: 7);
      await c.load();
      expect(c.failed, isTrue);
      expect(c.loaded, isFalse);
      await c.load();
      expect(c.failed, isFalse);
      expect(c.loaded, isTrue);
      expect(c.shown, 3.5);
      c.dispose();
    });

    test('two quick retries share one load', () async {
      final fake = FlakyLoad('ten', 3.5);
      final c = PersonalRatingController(client: fake, bookId: 7);
      await c.load();
      final a = c.load();
      final b = c.load();
      await Future.wait([a, b]);
      expect(fake.calls, 2);
      expect(c.loaded, isTrue);
      c.dispose();
    });

    test('a second rating during a slow save ends on the latest choice', () async {
      final fake = SlowSave('ten');
      final c = PersonalRatingController(client: fake, bookId: 7);
      await c.load();
      c.commit(2);
      await Future<void>.delayed(Duration.zero);
      expect(fake.started, [2]);
      c.commit(4);
      await Future<void>.delayed(Duration.zero);
      expect(fake.started, [2], reason: 'waits for the first save');
      fake.finishNext();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(fake.started, [2, 4]);
      fake.finishNext();
      await Future<void>.delayed(Duration.zero);
      expect(c.shown, 4);
      expect(c.saving, isFalse);
      c.dispose();
    });

    test('a failed older save does not undo a newer choice', () async {
      final fake = SlowSave('ten');
      final c = PersonalRatingController(client: fake, bookId: 7);
      await c.load();
      c.commit(2);
      await Future<void>.delayed(Duration.zero);
      c.commit(4);
      fake.failNext();
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      expect(c.shown, 4);
      expect(fake.started, [2, 4]);
      fake.finishNext();
      await Future<void>.delayed(Duration.zero);
      expect(c.shown, 4);
      c.dispose();
    });

    test('closing right after rating still saves it', () async {
      final fake = FakeRating('ten');
      final c = PersonalRatingController(client: fake, bookId: 7);
      await c.load();
      c.commit(3, delay: const Duration(seconds: 1));
      c.dispose();
      await Future<void>.delayed(Duration.zero);
      expect(fake.saves, [3]);
    });
  });
}

class FlakyLoad extends FakeRating {
  int calls = 0;
  FlakyLoad(super.scaleValue, [super.stored]);
  @override
  Future<String> scale() async {
    if (calls++ == 0) throw Exception('offline');
    return scaleValue;
  }
}

class SlowSave extends FakeRating {
  final started = <double?>[];
  final _pending = <Completer<void>>[];
  SlowSave(super.scaleValue);
  @override
  Future<void> save(int bookId, double? stars) {
    started.add(stars);
    final done = Completer<void>();
    _pending.add(done);
    return done.future;
  }

  void finishNext() => _pending.removeAt(0).complete();
  void failNext() => _pending.removeAt(0).completeError(Exception('nope'));
}
