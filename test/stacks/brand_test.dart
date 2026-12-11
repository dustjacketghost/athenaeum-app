import 'package:absorb/l10n/app_localizations_en.dart';
import 'package:absorb/services/app_icon_service.dart';
import 'package:absorb/stacks/brand/stacks_brand.dart';
import 'package:absorb/widgets/absorb_wave_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

// The build runs scripts/stacks/rebrand.py before these tests, so the
// English text checked here is the renamed one.
void main() {
  final l = AppLocalizationsEn();

  test('the English text is the Athenaeum, in plain wording', () {
    expect(l.appTitle, 'ATHENAEUM');
    expect(l.welcomeToAbsorb, 'Welcome to Athenaeum');
    expect(l.absorb, 'Play');
    expect(l.appShellAbsorbingTab, 'Now Playing');
    expect(l.fullyAbsorbed, 'Finished');
    expect(l.sectionAbsorbingCards, 'Player Cards');
    expect(l.whenAbsorbedInfoContent, isNot(matches(RegExp('absorb', caseSensitive: false))));
    expect(l.supportTheDev, 'Built on Absorb');
  },
      // The code scan workflow tests the source as committed, without the
      // build's rename step.
      skip: l.appTitle == 'A B S O R B' ? 'needs scripts/stacks/rebrand.py, which the build runs' : false);

  test('sessions named after the Athenaeum still get the app icons', () {
    expect(absorbClientOf('Athenaeum'), AbsorbClient.phone);
    expect(absorbClientOf('Athenaeum TV'), AbsorbClient.tv);
    expect(absorbClientOf('Absorb'), AbsorbClient.phone);
    expect(absorbClientOf('Web'), isNull);
  });

  testWidgets('the logo is the chosen app icon painting', (tester) async {
    AppIconService.current.value = 'classic';
    await tester.pumpWidget(const MaterialApp(home: Center(child: StacksLogo(size: 64))));
    Image image() => tester.widget<Image>(find.byType(Image));
    expect((image().image as AssetImage).assetName, 'assets/icon/athenaeum_twilight_purple.png');

    AppIconService.current.value = 'sky';
    await tester.pump();
    expect((image().image as AssetImage).assetName, 'assets/icon/athenaeum_midnight_teal.png');
    expect(tester.getSize(find.byType(StacksLogo)), const Size(64, 64));
    AppIconService.current.value = 'classic';
  });
}
