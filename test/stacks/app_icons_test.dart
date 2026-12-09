import 'dart:io';

import 'package:absorb/stacks/app_icons.dart';
import 'package:absorb/utils/app_icon_palette.dart';
import 'package:absorb/widgets/app_icon_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every Athenaeum icon has its own launcher entry, Twilight purple first', () {
    final launcherIds = appIconOptions.map((o) => o.id).toSet();
    expect(stacksAppIcons.first.id, 'classic');
    expect(stacksIconArt['classic'], 'twilight_purple');
    expect(stacksAppIcons.map((o) => o.id).toSet(), hasLength(stacksAppIcons.length));
    for (final o in stacksAppIcons) {
      expect(launcherIds, contains(o.id));
    }
    expect(pickableAppIcons, stacksAppIcons);
  });

  test('the launcher files are drawn from the same paintings', () {
    final script = File('scripts/stacks/make_icons.py').readAsStringSync();
    expect(stacksIconArt.keys.toSet(), stacksAppIcons.map((o) => o.id).toSet());
    for (final MapEntry(key: id, value: name) in stacksIconArt.entries) {
      expect(script, contains('"$id": "$name"'));
      expect(File('scripts/stacks/icon_art/$name.png').existsSync(), isTrue, reason: name);
      expect(File(stacksIconArtAsset(id)).existsSync(), isTrue, reason: name);
    }
  });

  test('an unknown icon id falls back to Twilight purple', () {
    expect(appIconOption('aurora').id, 'classic');
    expect(appIconOption('teal').id, 'classic');
    expect(appIconOption('yellow').id, 'yellow');
  });

  testWidgets('a painted icon previews as its painting', (tester) async {
    await tester.pumpWidget(MaterialApp(home: Center(child: AppIconPreview(option: appIconOption('classic'), size: 52))));

    final image = tester.widget<Image>(find.byType(Image));
    expect((image.image as AssetImage).assetName, 'assets/icon/athenaeum_twilight_purple.png');
    expect(image.width, 52);
  });
}
