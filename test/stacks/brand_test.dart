import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/l10n/app_localizations_en.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/screens/login_screen.dart';
import 'package:absorb/screens/settings_search_index.dart';
import 'package:absorb/widgets/auth_loading_screen.dart';
import 'package:absorb/widgets/settings_tiles.dart';
import 'package:absorb/widgets/welcome_sheet.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:absorb/services/app_icon_service.dart';
import 'package:absorb/stacks/brand/stacks_brand.dart';
import 'package:absorb/widgets/absorb_wave_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget home) => ChangeNotifierProvider(
      create: (_) => AuthProvider(),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: home,
      ),
    );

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
    // One name for the server, and "the app" where a line names both.
    expect(l.boChangePasswordSubtitle, 'Update your Athenaeum password');
    expect(l.loginMagicLinkDescription, startsWith('Sign in with an Athenaeum magic link'));
    expect(l.trustAllCertificatesInfoContent, contains('your Athenaeum server'));
    expect(l.trustAllCertificatesInfoContent, contains('the app will skip'));
    expect(l.localServerInfoContent, contains('The app will automatically switch'));
    expect(l.chapterSourceMigration, 'Imported from Audiobookshelf');
    expect(l.breqKindEbook, 'Ebook');
    expect(l.breqRequestEbook, 'Request ebook');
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

  group('screens show the logo instead of the wave', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    testWidgets('loading', (tester) async {
      await tester.pumpWidget(_app(const AuthLoadingScreen()));
      expect(find.byType(StacksLogo), findsOneWidget);
      expect(find.byType(AbsorbWaveIcon), findsNothing);
    });

    testWidgets('sign-in', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.5;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(_app(const LoginScreen()));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(StacksLogo), findsOneWidget);
      expect(find.byType(AbsorbWaveIcon), findsNothing);
    });

    testWidgets('welcome', (tester) async {
      await tester.pumpWidget(_app(Builder(builder: (context) {
        WidgetsBinding.instance.addPostFrameCallback((_) => WelcomeSheet.showIfNeeded(context));
        return const Scaffold();
      })));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
      expect(find.byType(StacksLogo), findsOneWidget);
    });
  });

  testWidgets("settings search leaves out Absorb's support entries", (tester) async {
    late List<SettingSearchEntry> entries;
    await tester.pumpWidget(_app(Builder(builder: (context) {
      entries = settingsSearchEntries(context);
      return const SizedBox();
    })));
    final titles = entries.map((e) => e.title).toList();
    expect(titles, isNot(contains('Classic wording')));
    expect(titles, isNot(contains(l.joinDiscord)));
    expect(titles, isNot(contains(l.contact)));
    expect(titles, isNot(contains(l.bugsAndFeatureRequests)));
    expect(titles, contains(l.enableLogging));
  });

  test("Settings leaves out Absorb's bug tracker, Discord, email and wording switch", () {
    const keep = SettingsTile(icon: Icons.attach_file_rounded, title: 'Send logs');
    const keepSwitch = SettingsSwitchTile(title: 'Lock rotation', value: true, onChanged: null);
    final kept = stacksWithoutAbsorbSupport(l, const [
      keep,
      SettingsTile(icon: Icons.bug_report_outlined, title: 'Bugs'),
      SettingsTile(icon: Icons.discord, title: 'Join Discord'),
      SettingsTile(icon: Icons.email_outlined, title: 'Contact'),
      SettingsSwitchTile(title: 'Classic wording', value: true, onChanged: null),
      keepSwitch,
      SizedBox(),
    ]);
    expect(kept, [keep, keepSwitch, isA<SizedBox>()]);
  });
}
