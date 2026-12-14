import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/services/bookorbit_admin.dart';
import 'package:absorb/stacks/admin/ai_allowance_section.dart';
import 'package:absorb/stacks/admin/ai_settings_screen.dart';
import 'package:absorb/stacks/admin/fork_permissions.dart';
import 'package:absorb/widgets/bookorbit_pickers.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> pumpApp(WidgetTester tester, Widget child) async {
  tester.view.physicalSize = const Size(900, 3200);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );
  await tester.pumpAndSettle();
}

class FakeAllowance implements AiAllowanceClient {
  Map<String, dynamic> state;
  final saves = <double?>[];
  FakeAllowance(this.state);

  @override
  Future<Map<String, dynamic>> load(int userId) async => state;

  @override
  Future<Map<String, dynamic>> save(int userId, double? dollars) async {
    saves.add(dollars);
    return state = {...state, 'monthlyLimit': dollars ?? 0};
  }
}

Map<String, dynamic> feature(String id, {bool on = false, bool confirmed = true, List<String> missing = const []}) => {
  'id': id,
  'settings': {'enabled': on, 'limits': {}, 'monthlyBudget': null, 'buildsPerMonth': null},
  'privacy': confirmed ? {'userId': 1, 'username': 'hads', 'at': '2026-12-01T00:00:00Z'} : null,
  'missingSlots': missing,
};

class FakeAi implements AiSettingsClient {
  Map<String, dynamic> settings;
  final featureSaves = <(String, Map<String, dynamic>)>[];
  final budgetSaves = <double?>[];
  FakeAi(this.settings);

  @override
  Future<Map<String, dynamic>> load() async => settings;

  @override
  Future<Map<String, dynamic>> setFeature(String id, Map<String, dynamic> changes) async {
    featureSaves.add((id, changes));
    final features = [
      for (final f in settings['features'] as List)
        if ((f as Map)['id'] == id)
          {
            ...f,
            'settings': {
              ...(f['settings'] as Map),
              if (changes.containsKey('enabled')) 'enabled': changes['enabled'],
              if (changes.containsKey('monthlyBudget')) 'monthlyBudget': changes['monthlyBudget'],
            },
          }
        else
          f,
    ];
    return settings = {...settings, 'features': features};
  }

  @override
  Future<Map<String, dynamic>> setServerBudget(double? dollars) async {
    budgetSaves.add(dollars);
    return settings = {
      ...settings,
      'budget': {'monthlyBudget': dollars, 'buildsPerMonth': null},
    };
  }
}

void expectSave((String, Map<String, dynamic>) save, String id, Map<String, dynamic> changes) {
  expect(save.$1, id);
  expect(save.$2, changes);
}

void main() {
  group('dollars', () {
    test('take whole dollars or cents, empty for none', () {
      expect(parseAiDollars('2'), 2.0);
      expect(parseAiDollars(' 5.50 '), 5.5);
      expect(parseAiDollars('\$3'), 3.0);
      expect(parseAiDollars(''), isNull);
      for (final bad in ['abc', '-1', '1.234', '10001', '1,5', '\$', ' \$ ']) {
        expect(parseAiDollars(bad), isFalse, reason: bad);
      }
      expect(parseAiDollars('50000', max: 1000000), 50000.0);
    });

    test('show cents, and a little as under a cent', () {
      expect(formatAiDollars(2), '\$2.00');
      expect(formatAiDollars(0.004), 'under \$0.01');
      expect(formatAiDollars(0), '\$0.00');
    });
  });

  group('permissions', () {
    test('the AI features group and New Releases are in the editor', () {
      expect(boAllPermissions, containsAll([...stacksAiPermissions, 'new_releases_access']));
      expect(boAllPermissions, isNot(contains(stacksExplicitBlocked)));
    });

    testWidgets('use the website names', (tester) async {
      await pumpApp(tester, BoPermissionPicker(selected: const {}, onChanged: (_) {}));
      expect(find.text('AI features'), findsOneWidget);
      expect(find.text('Build story guides'), findsOneWidget);
      expect(find.text('Use photo scan'), findsOneWidget);
      expect(find.text('New Releases'), findsOneWidget);
    });

    testWidgets('a preset keeps the explicit-content block', (tester) async {
      Set<String>? picked;
      await pumpApp(
        tester,
        BoPermissionPicker(selected: const {'library_download', stacksExplicitBlocked}, onChanged: (p) => picked = p),
      );
      final l = await AppLocalizations.delegate.load(const Locale('en'));
      await tester.tap(find.text(l.boUserPresetNone));
      expect(picked, {stacksExplicitBlocked});
    });

    testWidgets('Allow explicit content switches the block off and on', (tester) async {
      Set<String>? picked;
      await pumpApp(
        tester,
        ExplicitContentSwitch(permissions: const {'kobo_sync'}, enabled: true, onChanged: (p) => picked = p),
      );
      expect(tester.widget<SwitchListTile>(find.byType(SwitchListTile)).value, isTrue);
      await tester.tap(find.text('Allow explicit content'));
      expect(picked, {'kobo_sync', stacksExplicitBlocked});

      await pumpApp(
        tester,
        ExplicitContentSwitch(
          permissions: const {'kobo_sync', stacksExplicitBlocked},
          enabled: true,
          onChanged: (p) => picked = p,
        ),
      );
      await tester.tap(find.text('Allow explicit content'));
      expect(picked, {'kobo_sync'});
    });
  });

  group('monthly AI limit', () {
    Map<String, dynamic> state({double? limit = 2, int spent = 420000, bool exempt = false, bool usedUp = false}) => {
      'month': '2026-12',
      'monthlyLimit': limit,
      'spentMicros': spent,
      'exempt': exempt,
      'usedUp': usedUp,
    };

    testWidgets('shows the month so far and saves a new limit', (tester) async {
      final fake = FakeAllowance(state());
      await pumpApp(tester, AiAllowanceSection(userId: 4, client: fake, permissions: const {}));
      expect(find.text('Spent this month: \$0.42 of \$2.00'), findsOneWidget);
      final save = find.widgetWithText(FilledButton, 'Save limit');
      expect(tester.widget<FilledButton>(save).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '5.50');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(fake.saves, [5.5]);
      expect(find.text('Spent this month: \$0.42 of \$5.50'), findsOneWidget);
    });

    testWidgets('refuses an amount that is not dollars', (tester) async {
      await pumpApp(tester, AiAllowanceSection(userId: 4, client: FakeAllowance(state()), permissions: const {}));
      await tester.enterText(find.byType(TextField), 'lots');
      await tester.pump();
      expect(find.text('Enter an amount in dollars, such as 2 or 5.50.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save limit')).onPressed, isNull);
    });

    testWidgets('warns at \$0 only when an AI feature is on', (tester) async {
      const warning =
          'AI features are switched on for this person, but their limit is \$0, '
          'so AI will not run for them until you raise it.';
      await pumpApp(
        tester,
        AiAllowanceSection(userId: 4, client: FakeAllowance(state(limit: 0)), permissions: const {}),
      );
      expect(find.text(warning), findsNothing);
      await pumpApp(
        tester,
        AiAllowanceSection(
          key: const ValueKey('on'),
          userId: 4,
          client: FakeAllowance(state(limit: 0)),
          permissions: const {'reading_help_access'},
        ),
      );
      expect(find.text(warning), findsOneWidget);
    });

    testWidgets('says superusers are never limited', (tester) async {
      await pumpApp(
        tester,
        AiAllowanceSection(userId: 1, client: FakeAllowance(state(limit: null, exempt: true)), permissions: const {}),
      );
      expect(find.text('Superusers are never limited.'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });

    testWidgets('marks a used-up month', (tester) async {
      await pumpApp(
        tester,
        AiAllowanceSection(
          userId: 4,
          client: FakeAllowance(state(spent: 2000000, usedUp: true)),
          permissions: const {},
        ),
      );
      expect(find.text('USED UP'), findsOneWidget);
    });
  });

  group('AI settings', () {
    Future<FakeAi> open(WidgetTester tester, Map<String, dynamic> settings) async {
      tester.view.physicalSize = const Size(900, 3200);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final fake = FakeAi(settings);
      await tester.pumpWidget(MaterialApp(home: AiSettingsScreen(client: fake)));
      await tester.pumpAndSettle();
      return fake;
    }

    Map<String, dynamic> settings(List<Map<String, dynamic>> features, {double? budget = 10}) => {
      'features': features,
      'budget': {'monthlyBudget': budget, 'buildsPerMonth': null},
    };

    bool switchOf(WidgetTester tester, String name) =>
        tester.widget<SwitchListTile>(find.widgetWithText(SwitchListTile, name)).value;

    testWidgets('turns a confirmed feature off and on without asking', (tester) async {
      final fake = await open(tester, settings([feature('story-guides', on: true)]));
      await tester.tap(find.text('Story guides'));
      await tester.pumpAndSettle();
      expectSave(fake.featureSaves.single, 'story-guides', {'enabled': false});
      expect(switchOf(tester, 'Story guides'), isFalse);
      await tester.tap(find.text('Story guides'));
      await tester.pumpAndSettle();
      expectSave(fake.featureSaves.last, 'story-guides', {'enabled': true});
    });

    testWidgets('the first time on, says what is sent and confirms it', (tester) async {
      final fake = await open(tester, settings([feature('scene-skip', confirmed: false)]));
      await tester.tap(find.text('Scene skip'));
      await tester.pumpAndSettle();
      expect(find.text('Turn on Scene skip?'), findsOneWidget);
      expect(find.textContaining('to find its sex scenes'), findsOneWidget);
      await tester.tap(find.text('Turn on'));
      await tester.pumpAndSettle();
      expectSave(fake.featureSaves.single, 'scene-skip', {'enabled': true, 'confirmPrivacy': true});
    });

    testWidgets('cancelling the first-time question changes nothing', (tester) async {
      final fake = await open(tester, settings([feature('vision-scan', confirmed: false)]));
      await tester.tap(find.text('Photo scans'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fake.featureSaves, isEmpty);
      expect(switchOf(tester, 'Photo scans'), isFalse);
    });

    testWidgets('says which model slot is missing', (tester) async {
      await open(
        tester,
        settings([
          feature('reading-help', missing: ['fast']),
        ]),
      );
      expect(find.text("Can't run until the fast slot has a model. Choose one on the website."), findsOneWidget);
    });

    testWidgets('sets a feature limit, and empty shares the server one', (tester) async {
      final fake = await open(tester, settings([feature('reading-help')]));
      expect(find.text("Shares the server's \$10.00"), findsOneWidget);
      await tester.tap(find.text('Monthly limit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '3');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expectSave(fake.featureSaves.single, 'reading-help', {'monthlyBudget': 3.0});
      expect(find.text('\$3.00 a month'), findsOneWidget);
    });

    testWidgets('a limit that is not dollars cannot be saved', (tester) async {
      await open(tester, settings([feature('story-guides')]));
      await tester.tap(find.text('Whole server'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'ten');
      await tester.pump();
      expect(find.text('Enter an amount in dollars up to 1000000, or leave it empty.'), findsOneWidget);
      expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Save')).onPressed, isNull);
    });

    testWidgets('sets and clears the whole server budget', (tester) async {
      final fake = await open(tester, settings([feature('story-guides')], budget: null));
      expect(find.text('No limit'), findsOneWidget);
      await tester.tap(find.text('Whole server'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '25');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(fake.budgetSaves, [25.0]);
      expect(find.text('\$25.00 a month'), findsOneWidget);
      await tester.tap(find.text('Whole server'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(fake.budgetSaves, [25.0, null]);
      expect(find.text('No limit'), findsOneWidget);
    });
  });
}
