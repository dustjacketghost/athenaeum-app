import 'package:absorb/services/player_settings.dart';
import 'package:absorb/widgets/card_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _button({required bool round}) {
  const button = CardWideButton(
    icon: Icons.info_outline_rounded,
    label: 'Details',
    accent: Colors.blue,
    isActive: true,
    iconsOnly: true,
  );
  return MaterialApp(
    home: Scaffold(
      body: Center(
        child: SizedBox(
          width: 48,
          height: 48,
          child: round ? const RoundButtonSlot(names: false, child: button) : button,
        ),
      ),
    ),
  );
}

double _edgeAlpha(WidgetTester tester) {
  final box = tester.widget<Container>(
    find.descendant(of: find.byType(CardWideButton), matching: find.byType(Container)).first,
  );
  final border = (box.decoration! as BoxDecoration).border! as Border;
  return border.top.color.a;
}

void main() {
  late String savedFill;
  setUp(() => savedFill = PlayerSettings.cardButtonFill);
  tearDown(() => PlayerSettings.cardButtonFill = savedFill);

  testWidgets('on Clear a round button keeps a ring and a pill stays bare', (tester) async {
    PlayerSettings.cardButtonFill = 'clear';

    await tester.pumpWidget(_button(round: false));
    expect(_edgeAlpha(tester), 0);

    await tester.pumpWidget(_button(round: true));
    expect(_edgeAlpha(tester), greaterThan(0.1));
  });

  testWidgets('on Subtle both shapes keep their usual edge', (tester) async {
    PlayerSettings.cardButtonFill = 'subtle';

    await tester.pumpWidget(_button(round: false));
    final pill = _edgeAlpha(tester);
    await tester.pumpWidget(_button(round: true));

    expect(pill, greaterThan(0));
    expect(_edgeAlpha(tester), pill);
  });
}
