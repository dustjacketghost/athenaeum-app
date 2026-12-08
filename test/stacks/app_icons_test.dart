import 'dart:io';

import 'package:absorb/stacks/app_icons.dart';
import 'package:absorb/utils/app_icon_palette.dart';
import 'package:absorb/widgets/app_icon_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every Athenaeum color has a launcher entry, Classic first', () {
    final launcherIds = appIconOptions.map((o) => o.id).toSet();
    expect(stacksAppIcons.first.id, 'classic');
    for (final o in stacksAppIcons) {
      expect(launcherIds, contains(o.id));
    }
    expect(pickableAppIcons, stacksAppIcons);
  });

  test('the launcher files are drawn from the same colors', () {
    final script = File('scripts/stacks/make_icons.py').readAsStringSync();
    String hex(int argb) => (argb & 0xFFFFFF).toRadixString(16).toUpperCase().padLeft(6, '0');
    for (final o in stacksAppIcons) {
      expect(script, contains('"${o.id}": (0x${hex(o.background)}, 0x${hex(o.fade)})'));
    }
  });

  test('an unknown icon id falls back to Classic', () {
    expect(appIconOption('yellow').id, 'classic');
    expect(appIconOption('teal').id, 'teal');
  });

  testWidgets('the preview shows the seal on the icon color', (tester) async {
    final teal = appIconOption('teal');
    await tester.pumpWidget(MaterialApp(home: Center(child: AppIconPreview(option: teal, size: 52))));

    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, stacksSealAsset);
    expect(image.width, 52);

    final box = tester.widget<DecoratedBox>(
      find.descendant(of: find.byType(StacksAppIconPreview), matching: find.byType(DecoratedBox)),
    );
    final gradient = (box.decoration as BoxDecoration).gradient! as RadialGradient;
    expect(gradient.colors, [Color(teal.background), Color(teal.fade)]);
  });
}
