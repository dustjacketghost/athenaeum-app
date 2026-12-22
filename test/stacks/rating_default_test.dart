import 'package:absorb/stacks/rating/cawpile.dart';
import 'package:absorb/stacks/rating/cawpile_widgets.dart';
import 'package:absorb/stacks/rating/my_rating_display.dart';
import 'package:absorb/stacks/rating/personal_rating_card.dart';
import 'package:absorb/stacks/rating/rating_default.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'cawpile_test.dart' show FakeCawpile, FakeRating, controllers, scoreAll, scored;

final _sheet = find.byType(CawpileEditor);
final _number = find.byType(PersonalRatingEditor);
final _swap = find.byKey(const ValueKey('cawpile-number'));

Future<void> _pump(WidgetTester tester, FakeCawpile fake, {bool finished = false}) async {
  tester.view.physicalSize = const Size(824, 1800);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final (PersonalRatingController rating, CawpileController cawpile) =
      await tester.runAsync(() => controllers(fake)) ?? (throw StateError('load'));
  addTearDown(rating.dispose);
  addTearDown(cawpile.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => finished
              ? TextButton(
                  onPressed: () => askForRatingAfterFinish(context, rating, 'Piranesi', cawpile: cawpile),
                  child: const Text('open'),
                )
              : MyRatingPill(controller: rating, cawpile: cawpile),
        ),
      ),
    ),
  );
  await tester.tap(finished ? find.text('open') : find.byKey(const ValueKey('my-rating-pill')));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RatingDefaultPrefs.reset(true);
  });
  tearDown(RatingDefaultPrefs.reset);

  testWidgets('Rate opens CAWPILE, and the small button swaps to a number and back', (tester) async {
    await _pump(tester, FakeCawpile(FakeRating('ten')));
    expect(_sheet, findsOneWidget);
    expect(find.descendant(of: _swap, matching: find.text('/10')), findsOneWidget);

    await tester.tap(_swap);
    await tester.pumpAndSettle();
    expect(_sheet, findsNothing);
    expect(_number, findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('cawpile-chip')));
    await tester.pumpAndSettle();
    expect(_sheet, findsOneWidget);
    expect(_number, findsNothing);
  });

  testWidgets('saving the scores closes the sheet for good', (tester) async {
    final fake = FakeCawpile(FakeRating('five'));
    await _pump(tester, fake);
    expect(find.descendant(of: _swap, matching: find.text('/5')), findsOneWidget);
    await scoreAll(tester, {'c': 6, 'a': 7, 'w': 6, 'p': 6, 'i': 5, 'l': 7, 'e': 7});
    await tester.tap(find.byKey(const ValueKey('cawpile-save')));
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(fake.calls, hasLength(1));
    expect(_sheet, findsNothing);
    expect(_number, findsNothing);
  });

  testWidgets('with a number as the default, Rate opens the number', (tester) async {
    RatingDefaultPrefs.reset();
    await _pump(tester, FakeCawpile(FakeRating('ten')));
    expect(_number, findsOneWidget);
    expect(_sheet, findsNothing);
  });

  testWidgets('a book rated with a number opens on that number', (tester) async {
    await _pump(tester, FakeCawpile(FakeRating('ten', 4)));
    expect(_number, findsOneWidget);
    expect(find.byKey(const ValueKey('cawpile-chip')), findsOneWidget);
  });

  testWidgets('a scored book has no way back into CAWPILE on the number sheet', (tester) async {
    await _pump(tester, FakeCawpile(FakeRating('ten', 3), stored: scored()));
    expect(_number, findsOneWidget);
    expect(find.byKey(const ValueKey('cawpile-chip')), findsNothing);
  });

  testWidgets('CAWPILE switched off or locked falls back to the number', (tester) async {
    await _pump(tester, FakeCawpile(FakeRating('ten'), on: false));
    expect(_number, findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await _pump(tester, FakeCawpile(FakeRating('ten'), locks: ['rating']));
    expect(_number, findsOneWidget);
    expect(_sheet, findsNothing);
  });

  testWidgets('the finished prompt opens CAWPILE and keeps its question', (tester) async {
    await _pump(tester, FakeCawpile(FakeRating('ten')), finished: true);
    expect(_sheet, findsOneWidget);
    expect(find.text('Finished! How was Piranesi?'), findsOneWidget);
    await tester.tap(_swap);
    await tester.pumpAndSettle();
    expect(find.text('Finished! How was Piranesi?'), findsOneWidget);
    expect(_number, findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(_number, findsNothing);
    expect(_sheet, findsNothing);
  });

  test('the choice is remembered on the phone', () async {
    await RatingDefaultPrefs.setCawpile(true);
    expect((await SharedPreferences.getInstance()).getBool(RatingDefaultPrefs.key), isTrue);
  });
}
