import 'package:absorb/stacks/player/play_icon.dart';
import 'package:absorb/widgets/expressive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  Widget glyph({bool playing = false, bool loading = false}) => MaterialApp(
        home: PlayPauseGlyph(
          playing: playing,
          loading: loading,
          size: 24,
          color: Colors.white,
          loader: const Text('loading'),
        ),
      );

  testWidgets('the big play buttons keep the chosen play and pause icons', (tester) async {
    await tester.pumpWidget(glyph());
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    await tester.pumpWidget(glyph(playing: true));
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    await tester.pumpWidget(glyph(loading: true));
    expect(find.text('loading'), findsOneWidget);
    expect(find.byType(Icon), findsNothing);
  });

  testWidgets("Absorb's painted shape is still there to switch to", (tester) async {
    PlayPauseGlyph.chosenIcons = false;
    addTearDown(() => PlayPauseGlyph.chosenIcons = true);
    await tester.pumpWidget(glyph());
    expect(find.byType(ChosenPlayIcon), findsNothing);
    expect(find.byType(CustomPaint), findsWidgets);
  });
}
