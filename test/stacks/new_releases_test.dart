import 'dart:async';

import 'package:absorb/stacks/releases/new_releases.dart';
import 'package:absorb/stacks/releases/new_releases_screen.dart';
import 'package:absorb/stacks/series/series_books.dart';
import 'package:absorb/stacks/site_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'series_fixture.dart';

Map<String, dynamic> release(int id, String title, String date,
        {String? ebook, String? audio, String? series, num? index, String? state, List<Map<String, Object>>? follows}) =>
    {
      'id': id,
      'title': title,
      'authors': ['Ada Lin'],
      'seriesName': series,
      'seriesIndex': index,
      'coverUrl': null,
      'ebookDate': ebook,
      'audiobookDate': audio,
      'releaseDate': date,
      'matchedFollows': follows ?? [{'id': 7, 'kind': 'author', 'name': 'Ada Lin'}],
      'state': state,
      'authorLinks': [],
      'seriesId': null,
      'providerIds': {},
      'isbn13': null,
    };

Map<String, dynamic> overview(List<Map<String, dynamic>> items, {bool sources = true, int authors = 3, int series = 2}) => {
      'items': items,
      'followCounts': {'author': authors, 'series': series},
      'sources': {'hardcover': sources, 'audible': false, 'google': false},
      'server': {'defaultFormat': 'both', 'defaultDelivery': 'suggest', 'language': 'en', 'languageStrict': false},
      'user': {'delivery': null, 'retentionDays': 30},
      'effectiveDelivery': 'suggest',
      'lastCheckedAt': '2026-12-06T10:00:00Z',
      'checking': false,
      'pendingChecks': 0,
    };

class FakeReleases implements NewReleasesClient {
  Map<String, dynamic> answer;
  final calls = <String>[];
  bool failAutoRequest = false;
  Completer<void>? holdFollows;
  Map<String, dynamic> followAllAnswer = {'added': 4, 'skipped': 0, 'skippedNames': []};
  FakeReleases(this.answer);

  @override
  Future<Map<String, dynamic>> overview({bool includeHidden = false}) async {
    calls.add('overview hidden=$includeHidden');
    return answer;
  }

  @override
  Future<Map<String, dynamic>> follows({String? kind, String? search, int offset = 0, int limit = 50}) async {
    calls.add('follows kind=$kind search=$search offset=$offset');
    final all = [
      {'id': 7, 'kind': 'author', 'name': 'Ada Lin', 'authorHint': null},
      {'id': 8, 'kind': 'series', 'name': 'Salt Road', 'authorHint': 'Ada Lin'},
    ].where((f) => kind == null || f['kind'] == kind).toList();
    await holdFollows?.future;
    return {'items': all, 'total': all.length};
  }

  @override
  Future<Map<String, dynamic>> followAll(String kind, {bool includeUnfollowed = false}) async {
    calls.add('followAll $kind again=$includeUnfollowed');
    return includeUnfollowed ? {'added': 2, 'skipped': 0, 'skippedNames': []} : followAllAnswer;
  }

  @override
  Future<void> unfollow(int followId) async => calls.add('unfollow $followId');

  @override
  Future<Map<String, dynamic>> setAutoRequest(int followId, bool autoRequest) async {
    calls.add('auto $followId $autoRequest');
    if (failAutoRequest) throw Exception('offline');
    return {'id': followId, 'kind': 'series', 'name': 'Salt Road', 'authorHint': 'Ada Lin', 'autoRequest': autoRequest};
  }

  @override
  Future<void> setHidden(int releaseId, bool hidden) async => calls.add('hide $releaseId $hidden');

  @override
  Future<Map<String, dynamic>> request(int releaseId, List<String> formats) async {
    calls.add('request $releaseId ${formats.join('+')}');
    return {'requested': formats};
  }

  @override
  Future<Map<String, dynamic>> saveSettings(Map<String, dynamic> settings) async {
    calls.add('settings $settings');
    return {'delivery': settings['delivery'], 'retentionDays': settings['retentionDays'] ?? 30};
  }
  @override
  Future<String> amazonDomain() async => 'amazon.co.uk';
}

final today = DateTime(2026, 12, 7);

Future<FakeReleases> pump(WidgetTester tester, Map<String, dynamic> answer, {Map<String, Object>? prefs, SeriesBooksClient? series}) async {
  SharedPreferences.setMockInitialValues(prefs ?? {});
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  final fake = FakeReleases(answer);
  await tester.pumpWidget(MaterialApp(home: NewReleasesScreen(client: fake, today: today, series: series)));
  await tester.pumpAndSettle();
  return fake;
}

void main() {
  group('models', () {
    test('groups by month, soonest first', () {
      final o = NewReleasesOverview.fromJson(overview([
        release(1, 'A', '2026-12-20'),
        release(2, 'B', '2026-12-28'),
        release(3, 'C', '2027-01-04'),
      ]));
      final groups = groupByMonth(o.items);
      expect(groups.map((g) => monthLabel(g.date)), ['December 2026', 'January 2027']);
      expect(groups.first.items.map((i) => i.title), ['A', 'B']);
    });

    test('series line, followed lines and out-now', () {
      final r = NewRelease.fromJson(release(1, 'A', '2026-12-07', series: 'Salt Road', index: 3));
      expect(r.seriesLine, 'Salt Road #3');
      expect(NewRelease.fromJson(release(2, 'B', '2026-12-08', series: 'S', index: 2.5)).seriesLine, 'S #2.5');
      expect(r.followedAuthorsLine, 'Author you follow: Ada Lin');
      expect(r.followedSeriesLine, isNull);
      final both = NewRelease.fromJson(release(3, 'C', '2026-12-08', follows: [
        {'id': 7, 'kind': 'author', 'name': 'Ada Lin'},
        {'id': 9, 'kind': 'author', 'name': 'Bo Park'},
        {'id': 8, 'kind': 'series', 'name': 'Salt Road'},
      ]));
      expect(both.followedAuthorsLine, 'Authors you follow: Ada Lin, Bo Park');
      expect(both.followedSeriesLine, 'Series you follow: Salt Road');
      expect(r.isOut(today), isTrue);
      expect(NewRelease.fromJson(release(2, 'B', '2026-12-08')).isOut(today), isFalse);
    });

    test('overview fields and labels', () {
      final o = NewReleasesOverview.fromJson(overview([], sources: false, authors: 1, series: 4));
      expect(o.anySource, isFalse);
      expect(o.followSummary, 'Following 1 author and 4 series');
      expect(o.defaultFormats, ['ebook', 'audiobook']);
      expect(dayLabel('2027-01-04'), 'Jan 4, 2027');
      expect(lastCheckedLabel(DateTime(2026, 12, 6, 10), DateTime(2026, 12, 7, 12)), 'Last checked 1 day ago');
    });
  });

  group('calendar models', () {
    test('day keys, full day label and month grid', () {
      expect(dayKey(DateTime(2026, 1, 5)), '2026-01-05');
      expect(fullDayLabel(DateTime(2026, 12, 8)), 'Tuesday, December 8, 2026');
      final sundayFirst = monthGrid(DateTime(2026, 12), 0);
      expect(sundayFirst.length, 5);
      expect(sundayFirst.first.first, DateTime(2026, 11, 29));
      expect(sundayFirst.last.last, DateTime(2027, 1, 2));
      final mondayFirst = monthGrid(DateTime(2026, 2), 1);
      expect(mondayFirst.first.first, DateTime(2026, 1, 26));
      expect(mondayFirst.last.last, DateTime(2026, 3, 1));
      expect(monthGrid(DateTime(2026, 11), 0).first.first, DateTime(2026, 11, 1));
    });

    test('entries per day, sharing a day when both formats match', () {
      final items = NewReleasesOverview.fromJson(
        overview([
          release(1, 'Split', '2026-12-20', ebook: '2026-12-20', audio: '2027-01-02'),
          release(2, 'Same', '2026-12-20', ebook: '2026-12-20', audio: '2026-12-20'),
          release(3, 'Undated formats', '2026-12-24'),
        ]),
      ).items;
      final byDay = calendarEntries(items);
      expect(byDay['2026-12-20']!.map((e) => '${e.item.title} ${e.formatLabel}'), [
        'Split Ebook',
        'Same Ebook and audiobook',
      ]);
      expect(byDay['2027-01-02']!.single.formatLabel, 'Audiobook');
      expect(byDay['2026-12-24']!.single.formatLabel, 'Release');
    });
  });

  group('screen', () {
    testWidgets('lists books under their month with dates and follow reason', (tester) async {
      await pump(
          tester,
          overview([
            release(1, 'The Salt Road', '2026-12-20', ebook: '2026-12-20', audio: '2027-01-02', series: 'Salt', index: 2),
            release(2, 'Glass Harbour', '2027-01-15', audio: '2027-01-15'),
          ]));
      expect(find.text('DECEMBER 2026'), findsOneWidget);
      expect(find.text('JANUARY 2027'), findsOneWidget);
      expect(find.text('Ebook Dec 20, 2026'), findsOneWidget);
      expect(find.text('Audiobook Jan 2, 2027'), findsOneWidget);
      expect(find.text('Salt #2'), findsOneWidget);
      expect(find.text('Following 3 authors and 2 series'), findsOneWidget);
      expect(find.text('Author you follow: Ada Lin'), findsNWidgets(2));
    });

    testWidgets('Request asks for the default formats and takes the book off the list', (tester) async {
      final fake = await pump(
          tester, overview([release(1, 'The Salt Road', '2026-12-20'), release(2, 'Glass Harbour', '2026-12-21')]));
      await tester.tap(find.text('Request both').first);
      await tester.pumpAndSettle();
      expect(fake.calls, contains('request 1 ebook+audiobook'));
      expect(find.text('The Salt Road'), findsNothing);
      expect(find.text('Glass Harbour'), findsOneWidget);
    });

    testWidgets('Request offers the earlier books of the series', (tester) async {
      final series = FakeSeriesClient({
        'seriesName': 'Salt Road',
        'books': [book('a', 'First Salt', 1), book('b', 'The Salt Road', 2, status: 'requested', requestId: 4)],
      });
      final fake = await pump(
          tester, overview([release(1, 'The Salt Road', '2026-12-20', series: 'Salt Road', index: 2)]),
          series: series);
      await tester.tap(find.text('Request both'));
      await tester.pumpAndSettle();
      expect(find.text('More books in Salt Road'), findsOneWidget);
      await tester.tap(find.text('Request earlier books (1)'));
      await tester.pumpAndSettle();
      expect(series.requests, [
        ['a']
      ]);
      expect(fake.calls.where((c) => c.startsWith('overview')), hasLength(2));
    });

    testWidgets('a requested book stays listed as Requested while hidden books are shown', (tester) async {
      await pump(tester, overview([release(1, 'The Salt Road', '2026-12-20')]));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Request both'));
      await tester.pumpAndSettle();
      expect(find.text('The Salt Road'), findsOneWidget);
      expect(find.text('Requested'), findsOneWidget);
      expect(find.text('Request both'), findsNothing);
    });

    testWidgets('other formats from the menu', (tester) async {
      final fake = await pump(tester, overview([release(1, 'The Salt Road', '2026-12-20')]));
      await tester.tap(find.byTooltip('Other formats for The Salt Road'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Audiobook').last);
      await tester.pumpAndSettle();
      expect(fake.calls, contains('request 1 audiobook'));
    });

    testWidgets('out-now and requested books have no Request button', (tester) async {
      await pump(
          tester,
          overview([
            release(1, 'Out', '2026-12-01'),
            release(2, 'Asked', '2026-12-20', state: 'requested'),
          ]));
      expect(find.text('Out now'), findsOneWidget);
      expect(find.text('Request both'), findsNothing);
    });

    testWidgets('Hide removes the book and Undo shows it again', (tester) async {
      final fake = await pump(tester, overview([release(1, 'The Salt Road', '2026-12-20')]));
      await tester.tap(find.byTooltip('Hide'));
      await tester.pumpAndSettle();
      expect(find.text('The Salt Road'), findsNothing);
      expect(fake.calls, contains('hide 1 true'));
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('hide 1 false'));
    });

    testWidgets('Show hidden reloads with hidden books', (tester) async {
      final fake = await pump(tester, overview([release(1, 'Gone', '2026-12-20', state: 'dismissed')]));
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('overview hidden=true'));
      expect(find.text('Hidden'), findsOneWidget);
      expect(find.byTooltip('Show again'), findsOneWidget);
    });

    testWidgets('each Unfollow button names its author or series', (tester) async {
      final fake = await pump(
          tester,
          overview([
            release(1, 'The Salt Road', '2026-12-20', follows: [
              {'id': 7, 'kind': 'author', 'name': 'Ada Lin'},
              {'id': 9, 'kind': 'author', 'name': 'Bo Park'},
              {'id': 8, 'kind': 'series', 'name': 'Salt Road'},
            ]),
          ]));
      expect(find.text('Authors you follow: Ada Lin, Bo Park'), findsOneWidget);
      expect(find.text('Series you follow: Salt Road'), findsOneWidget);
      expect(find.text('Unfollow Ada Lin'), findsOneWidget);
      expect(find.text('Unfollow Salt Road'), findsOneWidget);
      expect(find.byIcon(SiteIcons.x), findsNWidgets(3));
      await tester.tap(find.text('Unfollow Bo Park'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('unfollow 9'));
      expect(fake.calls, isNot(contains('unfollow 7')));
    });

    testWidgets('Follow all asks before re-following skipped names', (tester) async {
      final fake = await pump(tester, overview([]));
      fake.followAllAnswer = {'added': 0, 'skipped': 2, 'skippedNames': ['Ada Lin', 'Bo Park']};
      await tester.tap(find.text('Follow all authors'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Follow these again?'), findsOneWidget);
      await tester.tap(find.text('Follow again'));
      await tester.pump();
      await tester.pumpAndSettle();
      expect(fake.calls, containsAllInOrder(['followAll author again=false', 'followAll author again=true']));
    });

    testWidgets('empty states', (tester) async {
      await pump(tester, overview([], authors: 0, series: 0, sources: false));
      expect(find.text("You're not following anyone yet"), findsOneWidget);
      expect(find.textContaining('No book sites are turned on'), findsOneWidget);
    });

    testWidgets('settings save retention and delivery', (tester) async {
      final fake = await pump(tester, overview([]));
      await tester.tap(find.byTooltip('New Releases settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('60 days'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Request it for me'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('settings {retentionDays: 60}'));
      expect(fake.calls, contains('settings {delivery: request}'));
    });

    testWidgets('Following tab lists, filters and unfollows', (tester) async {
      final fake = await pump(tester, overview([]));
      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();
      expect(find.text('Salt Road'), findsOneWidget);
      expect(find.text('by Ada Lin'), findsOneWidget);
      expect(find.text('Showing 2 of 2'), findsOneWidget);
      await tester.tap(find.text('Series'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('follows kind=series search= offset=0'));
      expect(find.text('Showing 1 of 1'), findsOneWidget);
      await tester.tap(find.byTooltip('Unfollow Salt Road'));
      await tester.pumpAndSettle();
      expect(fake.calls, contains('unfollow 8'));
      expect(find.text('Salt Road'), findsNothing);
    });
    testWidgets('Following tab switches auto-request for one series', (tester) async {
      final fake = await pump(tester, overview([]));
      await tester.tap(find.text('Following'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('auto-request-7')), findsNothing);
      final toggle = find.descendant(of: find.byKey(const ValueKey('auto-request-8')), matching: find.byType(Switch));
      // Saved while the list loads again: the older answer must not switch it back.
      fake.holdFollows = Completer();
      await tester.tap(find.text('Series'));
      await tester.pump();
      await tester.tap(toggle);
      await tester.pump();
      fake.holdFollows!.complete();
      await tester.pumpAndSettle();
      expect(fake.calls, contains('auto 8 true'));
      expect(tester.widget<Switch>(toggle).value, isTrue);
      await tester.pumpAndSettle(const Duration(seconds: 5));

      fake.failAutoRequest = true;
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      expect(find.text("Couldn't change auto-request for Salt Road"), findsOneWidget);
      expect(tester.widget<Switch>(toggle).value, isTrue);
      await tester.pumpAndSettle(const Duration(seconds: 5));
    });

    testWidgets('Calendar shows counts, picks a day and can request from it', (tester) async {
      final fake = await pump(
        tester,
        overview([
          release(1, 'The Salt Road', '2026-12-20', ebook: '2026-12-20', audio: '2027-01-02'),
          release(2, 'Glass Harbour', '2026-12-20', ebook: '2026-12-20'),
        ]),
      );
      await tester.tap(find.text('Calendar'));
      await tester.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('MONDAY, DECEMBER 7, 2026'), findsOneWidget);
      expect(find.text('Nothing comes out this day.'), findsOneWidget);
      expect(find.bySemanticsLabel('Sunday, December 20, 2026, 2 books'), findsOneWidget);

      await tester.tap(find.bySemanticsLabel('Sunday, December 20, 2026, 2 books'));
      await tester.pumpAndSettle();
      expect(find.text('SUNDAY, DECEMBER 20, 2026'), findsOneWidget);
      expect(find.text('Ebook out this day'), findsNWidgets(2));
      await tester.tap(find.text('Request both').first);
      await tester.pumpAndSettle();
      expect(fake.calls, contains('request 1 ebook+audiobook'));

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('stacks.newReleases.view'), 'calendar');
    });

    testWidgets('Calendar moves between months and back to today', (tester) async {
      await pump(
        tester,
        overview([release(1, 'The Salt Road', '2027-01-02', audio: '2027-01-02')]),
        prefs: {'stacks.newReleases.view': 'calendar'},
      );
      expect(find.text('December 2026'), findsOneWidget);
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(find.text('January 2027'), findsOneWidget);
      await tester.tap(find.bySemanticsLabel('Saturday, January 2, 2027, 1 book'));
      await tester.pumpAndSettle();
      expect(find.text('Audiobook out this day'), findsOneWidget);
      await tester.tap(find.byTooltip('Previous month'));
      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('November 2026'), findsOneWidget);
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.text('December 2026'), findsOneWidget);
      expect(find.text('MONDAY, DECEMBER 7, 2026'), findsOneWidget);
    });

    testWidgets('a day from the next month opens that month', (tester) async {
      await pump(
        tester,
        overview([release(1, 'The Salt Road', '2027-01-02', audio: '2027-01-02')]),
        prefs: {'stacks.newReleases.view': 'calendar'},
      );
      await tester.tap(find.bySemanticsLabel('Saturday, January 2, 2027, 1 book'));
      await tester.pumpAndSettle();
      expect(find.text('January 2027'), findsOneWidget);
      expect(find.text('The Salt Road'), findsOneWidget);
    });

    testWidgets('List view is back after choosing it', (tester) async {
      await pump(
        tester,
        overview([release(1, 'The Salt Road', '2026-12-20')]),
        prefs: {'stacks.newReleases.view': 'calendar'},
      );
      await tester.tap(find.text('List'));
      await tester.pumpAndSettle();
      expect(find.text('DECEMBER 2026'), findsOneWidget);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('stacks.newReleases.view'), 'list');
    });
  });
}
