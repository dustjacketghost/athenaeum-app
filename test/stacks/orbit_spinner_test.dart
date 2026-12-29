import 'package:absorb/stacks/brand/orbit_spinner.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Finder get _orbit => find.byWidgetPredicate((w) => w is CustomPaint && w.painter is OrbitPainter);

Widget _app(Widget child) => MaterialApp(home: Scaffold(body: Center(child: child)));

void main() {
  testWidgets('turns while waiting, at the ring\'s usual size', (tester) async {
    await tester.pumpWidget(_app(const OrbitSpinner()));
    expect(_orbit, findsOneWidget);
    expect(tester.getSize(find.byType(OrbitSpinner)), const Size(36, 36));
    final turns = tester.widget<RotationTransition>(
      find.descendant(of: find.byType(OrbitSpinner), matching: find.byType(RotationTransition)),
    );
    final before = turns.turns.value;
    await tester.pump(const Duration(milliseconds: 250));
    expect(turns.turns.value, isNot(before));
  });

  testWidgets('fills a small box and takes the color it is given', (tester) async {
    await tester.pumpWidget(
      _app(const SizedBox(width: 16, height: 16, child: OrbitSpinner(strokeWidth: 2, color: Colors.teal))),
    );
    expect(tester.getSize(_orbit), const Size(16, 16));
    expect((tester.widget<CustomPaint>(_orbit).painter! as OrbitPainter).color, Colors.teal);
  });

  testWidgets('stays the usual ring where it shows progress', (tester) async {
    await tester.pumpWidget(_app(const OrbitSpinner(value: 0.4)));
    expect(_orbit, findsNothing);
    expect(tester.widget<CircularProgressIndicator>(find.byType(CircularProgressIndicator)).value, 0.4);
    // Nothing keeps moving behind it.
    await tester.pumpAndSettle();

    await tester.pumpWidget(_app(const OrbitSpinner()));
    expect(_orbit, findsOneWidget);
  });
}
