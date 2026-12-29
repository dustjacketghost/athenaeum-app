import 'package:absorb/stacks/scene_skip/scene_marks.dart';
import 'package:absorb/stacks/scene_skip/scene_skip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final ranges = [const SkipRange(100, 200), const SkipRange(400, 450)];

  group('SceneSkipper.ahead', () {
    test('counts down listening time to the next scene', () {
      final skipper = SceneSkipper(ranges);
      expect(skipper.ahead(50, 1), isNull);
      expect(skipper.ahead(92, 1)?.index, 0);
      expect(skipper.ahead(92, 1)?.seconds, 8);
      expect(skipper.ahead(85, 1.5)?.seconds, 10);
    });

    test('looks past a scene being heard and the one playing now', () {
      final skipper = SceneSkipper(ranges)..hear(0);
      expect(skipper.ahead(95, 1), isNull);
      expect(skipper.ahead(395, 1)?.index, 1);
      expect(SceneSkipper(ranges).ahead(150, 1), isNull);
    });
  });

  group('sceneCountdownAt', () {
    test('rounds up and buzzes once per scene', () {
      final skipper = SceneSkipper(ranges);
      final first = sceneCountdownAt(skipper, 'b1', 91.5, 1, const {});
      expect(first.countdown, const SceneCountdown('b1', 0, 9));
      expect(first.buzz, isTrue);
      expect(sceneCountdownAt(skipper, 'b1', 95, 1, const {0}).buzz, isFalse);
      expect(sceneCountdownAt(skipper, 'b1', 99.9, 1, const {0}).countdown?.seconds, 1);
      expect(sceneCountdownAt(skipper, 'b1', 20, 1, const {0}).countdown, isNull);
    });
  });

  test('SceneCountdown compares by value', () {
    expect(const SceneCountdown('a', 1, 3), const SceneCountdown('a', 1, 3));
    expect(const SceneCountdown('a', 1, 3).hashCode, const SceneCountdown('a', 1, 3).hashCode);
    expect(const SceneCountdown('a', 1, 3) == const SceneCountdown('a', 1, 4), isFalse);
  });

  group('sceneStretchesFor', () {
    const placed = [SkipRange(10, 20), null, SkipRange(15, 30)];
    test('shades the playing book once its scenes are skipped', () {
      final p = SceneSkipPlayback('b1', SceneSkipPhase.skipping, placed);
      expect(sceneStretchesFor(p, 'b1').map((r) => [r.start, r.end]), [
        [10, 30]
      ]);
      expect(sceneStretchesFor(p, 'b2'), isEmpty);
      expect(sceneStretchesFor(SceneSkipPlayback('b1', SceneSkipPhase.checking), 'b1'), isEmpty);
      expect(sceneStretchesFor(null, 'b1'), isEmpty);
    });
  });

  group('SceneStretchPainter', () {
    test('repaints only when something changed', () {
      final a = SceneStretchPainter(ranges: ranges, from: 0, span: 500, color: Colors.purple);
      expect(a.shouldRepaint(SceneStretchPainter(ranges: ranges, from: 0, span: 500, color: Colors.purple)), isFalse);
      expect(a.shouldRepaint(SceneStretchPainter(ranges: ranges, from: 100, span: 500, color: Colors.purple)), isTrue);
    });

    testWidgets('paints as a band and as a pill', (tester) async {
      SceneSkip.instance.playback.value = SceneSkipPlayback('b1', SceneSkipPhase.skipping, ranges);
      addTearDown(() => SceneSkip.instance.playback.value = null);
      await tester.pumpWidget(const Directionality(
        textDirection: TextDirection.ltr,
        child: Column(children: [
          SizedBox(width: 300, height: 30, child: SceneStretches(itemId: 'b1', from: 0, span: 500, color: Colors.purple, band: 5)),
          SizedBox(width: 300, height: 30, child: SceneStretches(itemId: 'b1', from: 90, span: 200, color: Colors.purple)),
          SizedBox(width: 300, height: 30, child: SceneStretches(itemId: 'b2', from: 0, span: 500, color: Colors.purple)),
        ]),
      ));
      expect(find.byType(CustomPaint), findsNWidgets(2));
    });
  });

  group('SceneCountdownCover', () {
    tearDown(() => SceneSkip.instance.countdown.value = null);

    testWidgets('shows the seconds and buttons only for its book', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox(width: 360, height: 360, child: SceneCountdownCover(itemId: 'b1', accent: Colors.purple)))));
      expect(find.byKey(const ValueKey('scene-countdown')), findsNothing);

      SceneSkip.instance.countdown.value = const SceneCountdown('b2', 0, 8);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('scene-countdown')), findsNothing);

      SceneSkip.instance.countdown.value = const SceneCountdown('b1', 0, 8);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('8'), findsOneWidget);
      expect(find.text('Skipping a scene'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('scene-countdown-play')));
      await tester.tap(find.byKey(const ValueKey('scene-countdown-skip')));
      await tester.pump();
    });
  });

  group('SceneCountdownRing', () {
    late double? left;
    Widget ring({int seconds = 8, bool still = false}) => MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(disableAnimations: still),
            child: SceneCountdownRing(seconds: seconds, left: () => left, accent: Colors.purple),
          ),
        );
    double share(WidgetTester tester) => tester.widget<CircularProgressIndicator>(find.bySubtype<CircularProgressIndicator>().first).value!;

    testWidgets('glides with the exact time left, not in whole seconds', (tester) async {
      left = 8;
      await tester.pumpWidget(ring());
      expect(share(tester), closeTo(0.8, 1e-9));
      for (final next in [7.9, 7.4, 7.1]) {
        left = next;
        await tester.pump(const Duration(milliseconds: 16));
        expect(share(tester), closeTo(next / 10, 1e-9));
      }
    });

    testWidgets('ignores a hair back, follows a real jump, and keeps its place once skipped', (tester) async {
      left = 5;
      await tester.pumpWidget(ring());
      left = 5.1;
      await tester.pump(const Duration(milliseconds: 16));
      expect(share(tester), closeTo(0.5, 1e-9));
      left = 9;
      await tester.pump(const Duration(milliseconds: 16));
      expect(share(tester), closeTo(0.9, 1e-9));
      left = null;
      await tester.pump(const Duration(milliseconds: 16));
      expect(share(tester), closeTo(0.9, 1e-9));
    });

    testWidgets('steps by whole seconds with animations off', (tester) async {
      left = 7.4;
      await tester.pumpWidget(ring(still: true));
      expect(share(tester), closeTo(0.8, 1e-9));
      await tester.pumpWidget(ring(seconds: 7, still: true));
      expect(share(tester), closeTo(0.7, 1e-9));
      expect(tester.binding.transientCallbackCount, 0);
      await tester.pumpWidget(ring(seconds: 7));
      await tester.pump(const Duration(milliseconds: 16));
      await tester.pumpWidget(ring(seconds: 7, still: true));
      expect(share(tester), closeTo(0.7, 1e-9));
    });
  });

  group('heard scenes', () {
    test('a scene chosen to hear can still be skipped while it plays', () {
      final c = SceneCountdowns();
      final skipper = SceneSkipper(ranges)..hear(0);
      expect(skipper.heardAt(150), 0);
      expect(skipper.heardAt(420), isNull);
      c.at(skipper, 'b1', 50, 1, true);
      expect(c.hearing.value, isNull);
      c.at(skipper, 'b1', 150, 1, false);
      expect(c.hearing.value, (itemId: 'b1', index: 0));
      expect(c.skipHeard('b2', skipper), isNull);
      expect(c.skipHeard('b1', null), isNull);
      expect(c.skipHeard('b1', skipper)?.end, ranges[0].end);
      expect(c.hearing.value, isNull);
      expect(c.skipped.value, (itemId: 'b1', index: 0));
      expect(c.skipHeard('b1', skipper), isNull);
      c.at(skipper, 'b1', 150, 1, true);
      c.clear();
      expect(c.hearing.value, isNull);
    });

    testWidgets('the cover shows Skip scene only for its book', (tester) async {
      addTearDown(() => SceneSkip.instance.hearing.value = null);
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox(width: 360, height: 360, child: SceneCountdownCover(itemId: 'b1', accent: Colors.purple)))));
      expect(find.text('Skip scene'), findsNothing);
      SceneSkip.instance.hearing.value = (itemId: 'b2', index: 0);
      await tester.pumpAndSettle();
      expect(find.text('Skip scene'), findsNothing);
      SceneSkip.instance.hearing.value = (itemId: 'b1', index: 0);
      await tester.pumpAndSettle();
      expect(find.text('Skip scene'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('scene-skip-heard-button')));
      await tester.pump();
    });
  });

  group('undo a skip', () {
    testWidgets('a skip can be undone for a while, then not', (tester) async {
      final c = SceneCountdowns();
      final skipper = SceneSkipper(ranges);
      expect(c.undoLeft, Duration.zero);
      c.justSkipped('b1', 1);
      expect(c.skipped.value, (itemId: 'b1', index: 1));
      expect(c.undoLeft, greaterThan(sceneUndoWindow - const Duration(seconds: 2)));
      expect(c.undoLeft, lessThanOrEqualTo(sceneUndoWindow));
      expect(c.undoSkip('b2', skipper), isNull);
      expect(c.undoSkip('b1', null), isNull);
      expect(c.undoSkip('b1', skipper)?.start, 400);
      expect(c.skipped.value, isNull);
      expect(skipper.onPosition(420, true), isNull);

      c.justSkipped('b1', 0);
      await tester.pump(sceneUndoWindow - const Duration(seconds: 1));
      expect(c.skipped.value, isNotNull);
      await tester.pump(const Duration(seconds: 2));
      expect(c.skipped.value, isNull);
      expect(c.undoSkip('b1', skipper), isNull);

      c.justSkipped('b1', 0);
      c.clear();
      expect(c.skipped.value, isNull);
      expect(c.undoLeft, Duration.zero);
    });

    testWidgets('the cover shows Undo skip only for its book', (tester) async {
      addTearDown(() => SceneSkip.instance.skipped.value = null);
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox(width: 360, height: 360, child: SceneCountdownCover(itemId: 'b1', accent: Colors.purple)))));
      SceneSkip.instance.skipped.value = (itemId: 'b2', index: 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Undo skip'), findsNothing);
      SceneSkip.instance.skipped.value = (itemId: 'b1', index: 0);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Undo skip'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('scene-undo-button')));
      await tester.pump(sceneUndoWindow);
    });
  });

  group('SceneCountdowns', () {
    test('shows the countdown and buzzes once per scene while playing', () {
      final c = SceneCountdowns();
      final skipper = SceneSkipper(ranges);
      expect(c.at(skipper, 'b1', 92, 1, false), isFalse);
      expect(c.showing.value, const SceneCountdown('b1', 0, 8));
      expect(c.at(skipper, 'b1', 93, 1, true), isTrue);
      expect(c.at(skipper, 'b1', 94, 1, true), isFalse);
      expect(c.at(skipper, 'b1', 20, 1, true), isFalse);
      expect(c.showing.value, isNull);
      c.at(skipper, 'b1', 95, 1, true);
      c.clear();
      expect(c.showing.value, isNull);
      expect(c.at(skipper, 'b1', 95, 1, true), isTrue);
      expect(c.at(skipper, 'b1', 395, 1, true), isTrue);
      expect(c.at(skipper, 'b1', 92, 1, true), isFalse);
    });

    test('the exact time left follows the listening speed', () {
      final c = SceneCountdowns();
      final skipper = SceneSkipper(ranges);
      expect(c.left('b1', skipper, 395, 1), isNull);
      c.at(skipper, 'b1', 394, 1.5, true);
      expect(c.left('b2', skipper, 394, 1.5), isNull);
      expect(c.left('b1', null, 394, 1.5), isNull);
      expect(c.left('b1', skipper, 394, 1.5), closeTo(4, 1e-9));
      expect(c.left('b1', skipper, 396.25, 1.5), closeTo(2.5, 1e-9));
      expect(c.left('b1', skipper, 396, 0), closeTo(4, 1e-9));
      expect(c.left('b1', skipper, 401, 1.5), 0);
    });

    test('Skip now hands back the scene to jump past', () {
      final c = SceneCountdowns();
      final skipper = SceneSkipper(ranges);
      c.at(skipper, 'b1', 395, 1, true);
      expect(c.skipNow('b2', skipper), isNull);
      expect(c.skipNow('b1', null), isNull);
      expect(c.skipNow('b1', skipper)?.end, 450);
      expect(c.showing.value, isNull);
      expect(c.skipped.value, (itemId: 'b1', index: 1));
      expect(c.undoSkip('b1', skipper)?.start, 400);
      expect(skipper.onPosition(420, true), isNull);
      expect(c.skipNow('b1', skipper), isNull);
    });

    test('Let it play leaves the scene unskipped', () {
      final c = SceneCountdowns();
      final skipper = SceneSkipper(ranges);
      c.at(skipper, 'b1', 95, 1, true);
      c.letItPlay('b2', skipper);
      expect(c.showing.value, isNotNull);
      c.letItPlay('b1', skipper);
      expect(c.showing.value, isNull);
      expect(skipper.onPosition(120, true), isNull);
    });
  });

  testWidgets('the buzz switch shows under Skip sex scenes and is saved', (tester) async {
    SharedPreferences.setMockInitialValues({SceneSkipSettings.key: true});
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SingleChildScrollView(child: SceneSkipSettingGroup()))));
    await tester.pumpAndSettle();
    expect(find.text('Buzz before a scene'), findsOneWidget);
    await tester.tap(find.text('Buzz before a scene'));
    await tester.pumpAndSettle();
    expect(await SceneSkipSettings.buzz(), isFalse);
  });

  test('skipNow and letItPlay do nothing with no countdown', () async {
    await SceneSkip.instance.skipNow('b1');
    SceneSkip.instance.letItPlay('b1');
    await SceneSkip.instance.skipHeard('b1');
    await SceneSkip.instance.skipHeardNow();
    await SceneSkip.instance.undoSkip('b1');
    await SceneSkip.instance.undoSkipNow();
    expect(SceneSkip.instance.countdown.value, isNull);
  });
}
