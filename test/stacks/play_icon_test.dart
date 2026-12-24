import 'package:absorb/stacks/player/play_icon.dart';
import 'package:absorb/widgets/expressive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget glyph({bool playing = false, bool loading = false, bool still = false}) => MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: PlayPauseGlyph(
            playing: playing,
            loading: loading,
            size: 24,
            color: Colors.white,
            loader: const Text('loading'),
          ),
        ),
      );

  testWidgets('the big play buttons keep the chosen play and pause icons', (tester) async {
    await tester.pumpWidget(glyph());
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    await tester.pumpWidget(glyph(playing: true));
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    await tester.pumpWidget(glyph(loading: true));
    await tester.pumpAndSettle();
    expect(find.text('loading'), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets('one icon fades into the other', (tester) async {
    double shown(IconData icon) => tester
        .widget<FadeTransition>(find.ancestor(of: find.byIcon(icon), matching: find.byType(FadeTransition)).first)
        .opacity
        .value;

    await tester.pumpWidget(glyph());
    expect(shown(Icons.play_arrow_rounded), 1);
    await tester.pumpWidget(glyph(playing: true));
    await tester.pump(ChosenPlayIcon.fade ~/ 2);
    expect(shown(Icons.play_arrow_rounded), inExclusiveRange(0, 1));
    expect(shown(Icons.pause_rounded), inExclusiveRange(0, 1));
  });

  testWidgets('with animations off the icon changes at once', (tester) async {
    await tester.pumpWidget(glyph(still: true));
    await tester.pumpWidget(glyph(playing: true, still: true));
    await tester.pump();
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
  });

  testWidgets("Absorb's painted shape is still there to switch to", (tester) async {
    PlayPauseGlyph.chosenIcons = false;
    addTearDown(() => PlayPauseGlyph.chosenIcons = true);
    await tester.pumpWidget(glyph());
    expect(find.byType(ChosenPlayIcon), findsNothing);
    expect(find.byType(CustomPaint), findsWidgets);
  });
}
