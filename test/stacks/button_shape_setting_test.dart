import 'package:absorb/stacks/player/button_shape_setting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hidden only when buttons are Clear and Icons only', () {
    expect(showButtonShapeSetting(buttonFill: 'clear', iconsOnly: true), isFalse);
    expect(showButtonShapeSetting(buttonFill: 'clear', iconsOnly: false), isTrue);
    expect(showButtonShapeSetting(buttonFill: 'subtle', iconsOnly: true), isTrue);
    expect(showButtonShapeSetting(buttonFill: 'solid', iconsOnly: true), isTrue);
  });
}
