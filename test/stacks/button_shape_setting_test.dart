import 'package:absorb/services/player_settings.dart';
import 'package:absorb/stacks/player/button_shape_setting.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget _gate(String fill) => MaterialApp(
      home: Scaffold(
        body: ButtonShapeGate(buttonFill: fill, child: const Text('Button shape')),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('hidden only when buttons are Clear and Icons only', () {
    expect(showButtonShapeSetting(buttonFill: 'clear', iconsOnly: true), isFalse);
    expect(showButtonShapeSetting(buttonFill: 'clear', iconsOnly: false), isTrue);
    expect(showButtonShapeSetting(buttonFill: 'subtle', iconsOnly: true), isTrue);
    expect(showButtonShapeSetting(buttonFill: 'solid', iconsOnly: true), isTrue);
  });

  testWidgets('shows the setting on Clear while names are on', (tester) async {
    await tester.pumpWidget(_gate('clear'));
    await tester.pumpAndSettle();
    expect(find.text('Button shape'), findsOneWidget);
  });

  testWidgets('hides it on Clear with Icons only, and follows the switch', (tester) async {
    await tester.runAsync(() => PlayerSettings.setCardIconsOnly(true));
    await tester.pumpWidget(_gate('clear'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text('Button shape'), findsNothing);

    await tester.runAsync(() => PlayerSettings.setCardIconsOnly(false));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text('Button shape'), findsOneWidget);
  });

  testWidgets('shows it with Icons only once the fill is Subtle', (tester) async {
    await tester.runAsync(() => PlayerSettings.setCardIconsOnly(true));
    await tester.pumpWidget(_gate('subtle'));
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
    expect(find.text('Button shape'), findsOneWidget);
  });
}
