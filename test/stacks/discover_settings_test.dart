import 'dart:async';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/stacks/discover/discover_client.dart';
import 'package:absorb/stacks/discover/discover_env.dart';
import 'package:absorb/stacks/discover/discover_settings_screen.dart';
import 'package:absorb/stacks/discover/discover_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'discover_fixture.dart';

const everything = DiscoverAccess(
    releases: true, suggestions: true, sources: ['audible'], canRequest: true, acknowledged: true);

Future<FakeDiscover> pump(WidgetTester tester, DiscoverSection section,
    {FakeDiscover? fake, DiscoverAccess allowed = everything}) async {
  SharedPreferences.setMockInitialValues({});
  tester.view.physicalSize = const Size(824, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final client = fake ?? FakeDiscover();
  client.allowed = allowed;
  final store = DiscoverStore(client);
  addTearDown(store.dispose);
  await store.start();
  await tester.pumpWidget(MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: DiscoverSettingsScreen(
        env: DiscoverEnv(store: store, onSeed: (_) {}, today: DateTime(2026, 12, 7)), section: section),
  ));
  await tester.pumpAndSettle();
  return client;
}

Future<void> settle(WidgetTester tester) => tester.pumpAndSettle(const Duration(seconds: 12));

Map<String, dynamic> hidden(String key, String title, {String reason = 'hidden'}) => {
      'key': key,
      'workKey': 'work-$key',
      'title': title,
      'authors': ['Ada Lin'],
      'seriesName': 'Salt',
      'seriesIndex': '2',
      'coverUrl': null,
      'coverShape': 'portrait',
      'reason': reason,
      'hiddenAt': '2026-12-01T00:00:00Z',
    };

void main() {
  testWidgets('Coming soon saves retention and delivery', (tester) async {
    final fake = await pump(tester, DiscoverSection.soon);
    expect(find.text('Server default: Suggest it to me'), findsOneWidget);
    await tester.tap(find.text('60 days'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Request it for me'));
    await tester.pumpAndSettle();
    expect(fake.releases.calls, contains('settings {retentionDays: 60}'));
    expect(fake.releases.calls, contains('settings {delivery: request}'));
  });

  testWidgets('a saved setting stays picked when the page cannot be read again', (tester) async {
    final fake = await pump(tester, DiscoverSection.soon);
    fake.releases.failOverview = true;
    await tester.tap(find.text('60 days'));
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '60 days')).selected, isTrue);
  });

  group('Following', () {
    testWidgets('lists, filters and unfollows', (tester) async {
      final fake = await pump(tester, DiscoverSection.following);
      expect(find.text('by Ada Lin'), findsOneWidget);
      expect(find.text('Showing 2 of 2'), findsOneWidget);
      await tester.tap(find.text('Series'));
      await tester.pumpAndSettle();
      expect(fake.releases.calls, contains('follows kind=series search= offset=0'));
      await tester.tap(find.byTooltip('Unfollow Salt Road'));
      await tester.pumpAndSettle();
      expect(fake.releases.calls, contains('unfollow 8'));
      expect(find.text('Salt Road'), findsNothing);
      await settle(tester);
    });

    testWidgets('switches auto-request for one series', (tester) async {
      final fake = await pump(tester, DiscoverSection.following);
      expect(find.byKey(const ValueKey('auto-request-7')), findsNothing);
      final toggle = find.descendant(of: find.byKey(const ValueKey('auto-request-8')), matching: find.byType(Switch));
      // Saved while the list loads again: the older answer must not switch it back.
      fake.releases.holdFollows = Completer();
      await tester.tap(find.text('Series'));
      await tester.pump();
      await tester.tap(toggle);
      await tester.pump();
      fake.releases.holdFollows!.complete();
      await tester.pumpAndSettle();
      expect(fake.releases.calls, contains('auto 8 true'));
      expect(tester.widget<Switch>(toggle).value, isTrue);
      await settle(tester);

      fake.releases.failAutoRequest = true;
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't change auto-request for Salt Road"), findsOneWidget);
      expect(tester.widget<Switch>(toggle).value, isTrue);
      await settle(tester);
    });

    testWidgets('Follow all asks before re-following skipped names', (tester) async {
      final fake = await pump(tester, DiscoverSection.following);
      fake.releases.followAllAnswer = {'added': 0, 'skipped': 2, 'skippedNames': ['Ada Lin', 'Bo Park']};
      await tester.tap(find.text('Follow all authors'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Follow these again?'), findsOneWidget);
      await tester.tap(find.text('Follow again'));
      await tester.pumpAndSettle();
      expect(fake.releases.calls,
          containsAllInOrder(['followAll author again=false', 'followAll author again=true']));
      await settle(tester);
    });
  });

  group('Requested and hidden', () {
    testWidgets('requested books show their state and can be cancelled', (tester) async {
      final fake = FakeDiscover()
        ..requestedBooks = [
          {
            'title': 'The Salt Road',
            'authors': ['Ada Lin'],
            'seriesName': 'Salt',
            'seriesIndex': 6.5,
            'coverUrl': null,
            'requestedAt': DateTime(2026, 12, 7, 9).toUtc().toIso8601String(),
            'requests': [
              {'id': 11, 'mediaKind': 'ebook', 'status': 'pending', 'canCancel': true},
              {'id': 12, 'mediaKind': 'audiobook', 'status': 'available', 'canCancel': false},
            ],
          },
        ];
      await pump(tester, DiscoverSection.hidden, fake: fake);
      expect(find.text(' #6.5'), findsOneWidget);
      expect(find.text('Today'), findsOneWidget);
      expect(find.text('Pending'), findsOneWidget);
      expect(find.text('Available'), findsOneWidget);
      fake.requestedBooks = [];
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('cancel 11'));
      expect(find.text('No requests in the last 30 days'), findsOneWidget);
      await settle(tester);
    });

    testWidgets('restoring one book keeps the next page in step', (tester) async {
      final fake = FakeDiscover()
        ..hiddenBooks = [hidden('a', 'First'), hidden('b', 'Second', reason: 'read'), hidden('c', 'Third')];
      await pump(tester, DiscoverSection.hidden, fake: fake);
      expect(find.text('Already read'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Restore First'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('restore a'));
      expect(find.text('First'), findsNothing);
      await tester.tap(find.text('Load more'));
      await tester.pumpAndSettle();
      expect(find.text('Third'), findsOneWidget);
    });

    testWidgets('a book hidden on both shelves comes back as one', (tester) async {
      final fake = FakeDiscover()
        ..hiddenBooks = [
          hidden('a', 'First'),
          {...hidden('b', 'First'), 'workKey': 'work-a'},
        ];
      await pump(tester, DiscoverSection.hidden, fake: fake);
      await tester.tap(find.bySemanticsLabel('Restore First').first);
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Restore First'), findsNothing);
      expect(find.text('No hidden books'), findsOneWidget);
    });

    testWidgets('restoring every loaded book brings the next page', (tester) async {
      final fake = FakeDiscover()..hiddenBooks = [hidden('a', 'First'), hidden('b', 'Second'), hidden('c', 'Third')];
      await pump(tester, DiscoverSection.hidden, fake: fake);
      await tester.tap(find.bySemanticsLabel('Restore First'));
      await tester.pumpAndSettle();
      await tester.tap(find.bySemanticsLabel('Restore Second'));
      await tester.pumpAndSettle();
      expect(find.text('Third'), findsOneWidget);
      expect(find.text('No hidden books'), findsNothing);
    });

    testWidgets('hidden names that do not load can be tried again, and the rest still shows', (tester) async {
      final fake = FakeDiscover()
        ..failMutes = true
        ..mutedNames = [
          {'kind': 'author', 'name': 'Bo Park'}
        ]
        ..excluded = [
          {'bookId': 4, 'title': 'Old Tide', 'author': 'Ada Lin'}
        ];
      await pump(tester, DiscoverSection.hidden, fake: fake);
      expect(find.text('Old Tide'), findsOneWidget);
      fake.failMutes = false;
      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('Bo Park'), findsOneWidget);
    });

    testWidgets('Restore all asks first', (tester) async {
      final fake = FakeDiscover()..hiddenBooks = [hidden('a', 'First')];
      await pump(tester, DiscoverSection.hidden, fake: fake);
      await tester.tap(find.text('Restore all'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(fake.calls, isNot(contains('restore all')));
      await tester.tap(find.text('Restore all'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Restore all'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('restore all'));
      expect(find.text('No hidden books'), findsOneWidget);
    });

    testWidgets('hidden names and set-aside books can come back', (tester) async {
      final fake = FakeDiscover()
        ..mutedNames = [
          {'kind': 'author', 'name': 'Bo Park'}
        ]
        ..excluded = [
          {'bookId': 4, 'title': 'Old Tide', 'author': 'Ada Lin'}
        ];
      await pump(tester, DiscoverSection.hidden, fake: fake);
      await tester.tap(find.bySemanticsLabel('Restore Bo Park'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('put mute {kind: author, name: Bo Park, muted: false}'));
      expect(find.text('No hidden authors or series'), findsOneWidget);
      fake.failPut = true;
      await tester.tap(find.bySemanticsLabel('Use Old Tide again'));
      await tester.pumpAndSettle();
      expect(find.text('Old Tide'), findsOneWidget);
      await settle(tester);
    });

    testWidgets('without suggestions or requests only hidden books remain', (tester) async {
      await pump(tester, DiscoverSection.hidden, allowed: const DiscoverAccess(releases: true));
      expect(find.text('Hidden books'), findsOneWidget);
      expect(find.text('Requested books'), findsNothing);
      expect(find.text('Hidden authors and series'), findsNothing);
    });
  });
}
