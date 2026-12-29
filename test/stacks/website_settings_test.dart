import 'dart:async';

import 'package:absorb/stacks/account/website_settings_screen.dart';
import 'package:absorb/stacks/rating/cover_rating_pill.dart';
import 'package:absorb/stacks/rating/rating_default.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeSettings implements AccountSettingsClient {
  Map<String, dynamic> stored;
  final saves = <Map<String, dynamic>>[];
  bool failLoad;
  bool failSave = false;
  Completer<void>? holdSave;
  bool may;
  String? language;
  bool languageFails = false;
  final languageSaves = <String?>[];
  String? sharing;
  final sharingSaves = <String>[];
  FakeSettings(this.stored, {this.failLoad = false, this.may = false, this.language, this.sharing});

  @override
  Future<bool> mayRequestBooks() async => may;
  @override
  Future<String?> requestLanguage() async {
    if (languageFails) throw Exception('old server');
    return language;
  }

  @override
  Future<void> setRequestLanguage(String? code) async {
    languageSaves.add(code);
    if (failSave) throw Exception('nope');
    language = code;
  }

  @override
  Future<String> readingSharing() async {
    if (sharing == null) throw Exception('old server');
    return sharing!;
  }

  @override
  Future<void> setReadingSharing(String level) async {
    sharingSaves.add(level);
    if (failSave) throw Exception('nope');
    sharing = level;
  }

  @override
  Future<Map<String, dynamic>> load() async {
    if (failLoad) throw Exception('offline');
    return {...stored};
  }

  @override
  Future<void> save(Map<String, dynamic> changes) async {
    saves.add(changes);
    await holdSave?.future;
    if (failSave) throw Exception('nope');
    stored = {...stored, ...changes};
  }
}

Future<void> pump(WidgetTester tester, FakeSettings fake) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(home: WebsiteSettingsScreen(client: fake)));
  await tester.pumpAndSettle();
}

Set<String> selectedScale(WidgetTester tester) =>
    tester.widget<SegmentedButton<String>>(find.byType(SegmentedButton<String>)).selected;

bool cawpileOn(WidgetTester tester) =>
    tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Rate with CAWPILE')).value;

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    RatingDefaultPrefs.reset();
  });
  tearDown(RatingDefaultPrefs.reset);

  testWidgets('CAWPILE as the default turns its switch on and keeps the scale', (tester) async {
    final fake = FakeSettings({'ratingScale': 'ten'});
    await pump(tester, fake);
    await tester.tap(find.text('CAWPILE'));
    await tester.pumpAndSettle();
    expect(fake.saves, [
      {'cawpileRatings': true},
    ]);
    expect(selectedScale(tester), {'cawpile'});
    expect(RatingDefaultPrefs.cawpile.value, isTrue);
    expect(find.textContaining('stay out of 10'), findsOneWidget);

    await tester.tap(find.text('10 points'));
    await tester.pumpAndSettle();
    expect(fake.saves, hasLength(1), reason: 'the scale was already 10 points');
    expect(selectedScale(tester), {'ten'});
    expect(RatingDefaultPrefs.cawpile.value, isFalse);
  });

  testWidgets('CAWPILE turned off shows the scale as the default', (tester) async {
    RatingDefaultPrefs.reset(true);
    await pump(tester, FakeSettings({'ratingScale': 'ten', 'cawpileRatings': true}));
    expect(selectedScale(tester), {'cawpile'});
    await tester.tap(find.text('Rate with CAWPILE'));
    await tester.pumpAndSettle();
    expect(selectedScale(tester), {'ten'});
  });

  testWidgets('library covers follow the CAWPILE switch once it is saved', (tester) async {
    RatingMemory.reset();
    addTearDown(RatingMemory.reset);
    final fake = FakeSettings({'ratingScale': 'ten'})..failSave = true;
    await pump(tester, fake);
    await tester.tap(find.text('Rate with CAWPILE'));
    await tester.pumpAndSettle();
    expect(RatingMemory.cawpile.value, isFalse);
    fake.failSave = false;
    await tester.tap(find.text('Rate with CAWPILE'));
    await tester.pumpAndSettle();
    expect(RatingMemory.cawpile.value, isTrue);
  });

  testWidgets('a refused CAWPILE default falls back to the scale', (tester) async {
    await pump(tester, FakeSettings({})..failSave = true);
    await tester.tap(find.text('CAWPILE'));
    await tester.pumpAndSettle();
    expect(selectedScale(tester), {'five'});
    expect(find.text('Could not update the CAWPILE setting'), findsOneWidget);
  });

  testWidgets('shows the account settings as saved on the website', (tester) async {
    await pump(tester, FakeSettings({'ratingScale': 'ten', 'cawpileRatings': true}));
    expect(selectedScale(tester), {'ten'});
    expect(cawpileOn(tester), isTrue);
  });

  testWidgets('missing settings read as the website defaults: 5 stars, CAWPILE off', (tester) async {
    await pump(tester, FakeSettings({}));
    expect(selectedScale(tester), {'five'});
    expect(cawpileOn(tester), isFalse);
  });

  testWidgets('picking 10 points saves only the rating scale', (tester) async {
    final fake = FakeSettings({'ratingScale': 'five', 'timezone': 'America/Chicago'});
    await pump(tester, fake);
    await tester.tap(find.text('10 points'));
    await tester.pumpAndSettle();
    expect(fake.saves, [
      {'ratingScale': 'ten'},
    ]);
    expect(selectedScale(tester), {'ten'});
    expect(fake.stored['timezone'], 'America/Chicago');
  });

  testWidgets('turning CAWPILE on saves it', (tester) async {
    final fake = FakeSettings({});
    await pump(tester, fake);
    await tester.tap(find.text('Rate with CAWPILE'));
    await tester.pumpAndSettle();
    expect(fake.saves, [
      {'cawpileRatings': true},
    ]);
    expect(cawpileOn(tester), isTrue);
  });

  testWidgets('a refused save puts the old value back and says so', (tester) async {
    final fake = FakeSettings({'cawpileRatings': true})..failSave = true;
    await pump(tester, fake);
    await tester.tap(find.text('Rate with CAWPILE'));
    await tester.pumpAndSettle();
    expect(cawpileOn(tester), isTrue);
    expect(find.text('Could not update the CAWPILE setting'), findsOneWidget);
  });

  testWidgets('a refused first save of a missing setting leaves it missing', (tester) async {
    final fake = FakeSettings({})..failSave = true;
    await pump(tester, fake);
    await tester.tap(find.text('10 points'));
    await tester.pumpAndSettle();
    expect(selectedScale(tester), {'five'});
    expect(find.text('Could not change the rating scale'), findsOneWidget);
  });

  testWidgets('the switch waits while its change is saving', (tester) async {
    final fake = FakeSettings({})..holdSave = Completer<void>();
    await pump(tester, fake);
    await tester.tap(find.text('Rate with CAWPILE'));
    await tester.pump();
    final tile = tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, 'Rate with CAWPILE'));
    expect(tile.onChanged, isNull);
    fake.holdSave!.complete();
    await tester.pumpAndSettle();
    expect(fake.saves.length, 1);
    expect(cawpileOn(tester), isTrue);
  });

  testWidgets('closing the screen finishes only after its saves do', (tester) async {
    final fake = FakeSettings({})..holdSave = Completer<void>();
    var closed = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => WebsiteSettingsScreen.show(context, fake).then((_) => closed = true),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rate with CAWPILE'));
    await tester.pump();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pumpAndSettle();
    expect(closed, isFalse, reason: 'the save is still going');
    fake.holdSave!.complete();
    await tester.pumpAndSettle();
    expect(closed, isTrue);
    expect(fake.stored['cawpileRatings'], isTrue);
  });

  testWidgets('offers to try again when the settings cannot load', (tester) async {
    final fake = FakeSettings({'ratingScale': 'ten'}, failLoad: true);
    await pump(tester, fake);
    expect(find.text('Could not load your website settings'), findsOneWidget);
    fake.failLoad = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(selectedScale(tester), {'ten'});
  });

  group('book requests', () {
    testWidgets('are left out for an account that cannot request books', (tester) async {
      await pump(tester, FakeSettings({}));
      expect(find.text('Show Book Requests'), findsNothing);
      expect(find.text('Request language'), findsNothing);
    });

    testWidgets('hiding requests saves the switch and hides the language row', (tester) async {
      final fake = FakeSettings({}, may: true, language: 'en');
      await pump(tester, fake);
      expect(find.text('English'), findsOneWidget);
      await tester.tap(find.text('Show Book Requests'));
      await tester.pumpAndSettle();
      expect(fake.saves, [
        {'showBookRequests': false},
      ]);
      expect(find.text('Request language'), findsNothing);
    });

    testWidgets('picking a request language saves its code', (tester) async {
      final fake = FakeSettings({}, may: true);
      await pump(tester, fake);
      expect(find.text('Any'), findsOneWidget);
      await tester.tap(find.text('Request language'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('French'), 200, scrollable: find.byType(Scrollable).last);
      await tester.tap(find.text('French'));
      await tester.pumpAndSettle();
      expect(fake.languageSaves, ['fr']);
      expect(find.text('New requests ask for books in French'), findsOneWidget);
    });

    testWidgets('Any language clears it', (tester) async {
      final fake = FakeSettings({}, may: true, language: 'de');
      await pump(tester, fake);
      await tester.tap(find.text('Request language'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Any language'));
      await tester.pumpAndSettle();
      expect(fake.languageSaves, [null]);
      expect(find.text('Any'), findsOneWidget);
    });

    testWidgets('a server without the language setting just leaves that row out', (tester) async {
      final fake = FakeSettings({}, may: true)..languageFails = true;
      await pump(tester, fake);
      expect(find.text('Show Book Requests'), findsOneWidget);
      expect(find.text('Request language'), findsNothing);
    });
  });

  group('reading sharing', () {
    testWidgets('is left out when the server cannot say', (tester) async {
      await pump(tester, FakeSettings({}));
      expect(find.text('Privacy & sharing'.toUpperCase()), findsNothing);
    });

    testWidgets('asks first, listing what admins will see, then saves', (tester) async {
      final fake = FakeSettings({}, sharing: 'private');
      await pump(tester, fake);
      await tester.scrollUntilVisible(find.text('Share detailed insights'), 200);
      await tester.tap(find.text('Share detailed insights'));
      await tester.pumpAndSettle();
      expect(find.text('Turn on Share detailed insights?'), findsOneWidget);
      expect(find.text('•  Top narrators'), findsOneWidget);
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      expect(fake.sharingSaves, ['detailed']);
    });

    testWidgets('cancelling changes nothing', (tester) async {
      final fake = FakeSettings({}, sharing: 'summary');
      await pump(tester, fake);
      await tester.scrollUntilVisible(find.text('Private'), 200);
      await tester.tap(find.text('Private'));
      await tester.pumpAndSettle();
      expect(find.text('Stop sharing reading insights?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fake.sharingSaves, isEmpty);
      final group = tester.widget<RadioGroup<String>>(find.byType(RadioGroup<String>));
      expect(group.groupValue, 'summary');
    });

    testWidgets('a refused change goes back', (tester) async {
      final fake = FakeSettings({}, sharing: 'private')..failSave = true;
      await pump(tester, fake);
      await tester.scrollUntilVisible(find.text('Share summary'), 200);
      await tester.tap(find.text('Share summary'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share'));
      await tester.pumpAndSettle();
      final group = tester.widget<RadioGroup<String>>(find.byType(RadioGroup<String>));
      expect(group.groupValue, 'private');
      expect(find.text('Could not change what you share'), findsOneWidget);
    });
  });
}
