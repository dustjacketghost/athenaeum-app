import 'dart:convert';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/l10n/app_localizations_en.dart';
import 'package:absorb/screens/library_screen.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/server_backend.dart';
import 'package:absorb/stacks/filters/filter_data.dart';
import 'package:absorb/stacks/filters/filter_fields.dart';
import 'package:absorb/stacks/filters/filter_panel.dart';
import 'package:absorb/stacks/filters/filter_rules.dart';
import 'package:absorb/stacks/filters/filter_sheet_tab.dart';
import 'package:absorb/stacks/filters/filter_values.dart';
import 'package:absorb/stacks/rating/cover_rating_pill.dart' show RatingMemory;
import 'package:absorb/stacks/rating/personal_rating.dart' show RatingScale;
import 'package:absorb/stacks/taxonomy/age_groups.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeData implements FilterPanelData {
  FakeData({this.cawpile = false, this.custom = const []});
  final bool cawpile;
  final List<CustomFilterField> custom;
  final searches = <String>[];
  final counted = <Map<String, dynamic>?>[];

  @override
  Future<List<String>> search(String source, String query) async {
    searches.add('$source:$query');
    return ['Urban Fantasy', 'Fantasy Romance'];
  }

  @override
  Future<int?> matchCount(Map<String, dynamic>? group) async {
    counted.add(group);
    return 1234;
  }

  @override
  Future<List<CustomFilterField>> customFields() async => custom;
  @override
  Future<bool> cawpileEnabled() async => cawpile;
  @override
  Future<List<String>> libraryNames() async => ['Books', 'Audiobooks'];
  @override
  Future<void> loadAgeGroups() async {}
}

Map<String, dynamic> rule(String field, String op, [Object? value, Object? valueTo]) => {
      'type': 'rule',
      'field': field,
      'operator': op,
      'value': ?value,
      'valueTo': ?valueTo,
    };

Map<String, dynamic> groupOf(List<Map<String, dynamic>> rules, {String join = 'AND'}) =>
    {'type': 'group', 'join': join, 'rules': rules};

final l = AppLocalizationsEn();

const ageGroups = [
  AgeGroup(id: 1, name: 'Middle Grade', ages: 'Ages 8 to 12', icon: 'tabler:lego-filled', position: 0),
  AgeGroup(id: 2, name: 'Young Adult', ages: 'Ages 12 to 18', icon: 'tabler:device-gamepad-2-filled', position: 1),
];

void main() {
  setUp(() => AgeGroupMemory.reset(ageGroups));
  tearDown(() {
    AgeGroupMemory.reset();
    ServerBackend.active = ServerBackend.audiobookshelf;
  });

  group('fields and rules', () {
    test('every website field is offered, in its group', () {
      expect(filterFields.map((f) => f.key), containsAll(['ageGroup', 'authorGender', 'storyArc', 'seriesStatus', 'lockStatus']));
      expect(filterFieldOf('ageGroup')!.group, FilterGroup.book);
      expect(filterFieldOf('cawpileE')!.group, FilterGroup.cawpile);
      expect(filterFieldOf('nope'), isNull);
      expect(filterFieldOf('custom:7', const [CustomFilterField('custom:7', 'Shelf', 'number')])!.kind, FilterKind.number);
      for (final type in ['date', 'boolean', 'url', 'text']) {
        expect(customFieldDef(CustomFilterField('custom:1', 'X', type)).group, FilterGroup.custom);
      }
      expect(filterGroupLabel(FilterGroup.library), 'Library and files');
    });

    test('a new rule starts where the website starts it', () {
      expect(defaultRule(filterFieldOf('genre')!), rule('genre', 'includesAny', <String>[]));
      expect(defaultRule(filterFieldOf('rating')!), rule('rating', 'gte', 4));
      expect(defaultRule(filterFieldOf('finishedAt')!), rule('finishedAt', 'withinLast', 30));
      expect(defaultRule(filterFieldOf('cawpileKind')!), rule('cawpileKind', 'eq', 'fiction'));
      expect(defaultRule(filterFieldOf('cawpileScore')!)['value'], 7);
      expect(defaultRule(filterFieldOf('communityRating')!)['provider'], 'any');
      expect(defaultRule(filterFieldOf('explicit')!), rule('explicit', 'isPresent'));
      expect(rankedOperators(filterFieldOf('title')!).first, 'contains');
    });

    test('a rule applies only once it has a value', () {
      expect(isRuleComplete(rule('genre', 'includesAny', <String>[])), isFalse);
      expect(isRuleComplete(rule('genre', 'includesAny', ['Fantasy'])), isTrue);
      expect(isRuleComplete(rule('pageCount', 'between', 1)), isFalse);
      expect(isRuleComplete(rule('pageCount', 'between', 1, 9)), isTrue);
      expect(isRuleComplete(rule('title', 'contains', '  ')), isFalse);
      expect(isRuleComplete(rule('cover', 'isMissing')), isTrue);
    });

    test('changing the operator carries the value across', () {
      expect(withOperator(rule('series', 'includesAny', ['Dune']), 'eq', FilterKind.list)['value'], 'Dune');
      expect(withOperator(rule('series', 'eq', 'Dune'), 'excludesAll', FilterKind.list)['value'], ['Dune']);
      expect(withOperator(rule('series', 'eq', 'Dune'), 'isEmpty', FilterKind.list).containsKey('value'), isFalse);
      expect(withOperator(rule('addedAt', 'after', '2020-01-01'), 'withinLast', FilterKind.date)['value'], 30);
      expect(withOperator(rule('addedAt', 'withinLast', 30), 'before', FilterKind.date).containsKey('value'), isFalse);
      expect(withOperator(rule('rating', 'isEmpty'), 'gte', FilterKind.rating)['value'], 4);
      expect(withOperator(rule('cawpileC', 'isEmpty'), 'gte', FilterKind.number)['value'], 8);
      expect(withOperator(rule('pageCount', 'between', 1, 9), 'gt', FilterKind.number).containsKey('valueTo'), isFalse);
      expect(withOperator(rule('series', 'includesAny', <String>[]), 'eq', FilterKind.list).containsKey('value'), isFalse);
    });

    test('site ratings are typed and read on your scale, and kept out of 5', () {
      addTearDown(RatingMemory.reset);
      expect(siteRatingStars(4), 4);
      RatingMemory.rememberScale(RatingScale.tenPoint);
      expect(siteRatingStars(7.5), 3.75);
      expect(ruleSentence(l, rule('communityRating', 'gte', 4)..['provider'] = 'goodreads'),
          'Community Rating (Goodreads) at least 8');
      expect(ruleSentence(l, rule('communityRating', 'between', 3.75, 4.5)..['provider'] = 'any'),
          endsWith('between 7.5 - 9'));
    });

    testWidgets('the site rating box shows ten points and saves stars', (tester) async {
      addTearDown(RatingMemory.reset);
      RatingMemory.rememberScale(RatingScale.tenPoint);
      Map<String, dynamic>? saved;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: FilterNumberValue(rule: rule('communityRating', 'gte', 4), onChanged: (r) => saved = r)),
      ));
      expect(find.widgetWithText(TextField, '8'), findsOneWidget);
      expect(find.text('/10'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '7.5');
      expect(saved!['value'], 3.75);
    });

    test('rules read like the website tokens', () {
      expect(ruleSentence(l, rule('ageGroup', 'includesAny', ['2'])), 'Age group is Young Adult');
      expect(ruleSentence(l, rule('ageGroup', 'excludesAll', ['1'])), 'Age group is not Middle Grade');
      expect(ruleSentence(l, rule('readStatus', 'includesAny', ['want_to_read', 'reading'])),
          'Read Status includes any of ${l.readStatusWantToRead}, ${l.readStatusReading}');
      expect(ruleSentence(l, rule('finishedAt', 'withinLast', 30)), 'Date Finished within last 30 days');
      expect(ruleSentence(l, rule('addedAt', 'moreThanAgo', 365)), 'Added Date more than 365 days ago');
      expect(ruleSentence(l, rule('fileSize', 'between', 1048576, 52428800)), 'Primary File Size between 1.0 MB - 50 MB');
      expect(ruleSentence(l, rule('cawpileScore', 'gte', 7)), 'Score at least 7.0');
      expect(ruleSentence(l, rule('communityRating', 'gte', 4)..['provider'] = 'goodreads'),
          'Community Rating (Goodreads) at least 4');
      expect(ruleSentence(l, rule('format', 'includesAny', ['epub:readalong', 'm4b'])),
          'Format includes any of Read-aloud EPUB, M4B');
      expect(ruleSentence(l, rule('authorGender', 'includesAny', ['non_binary'])), 'Author Gender is Non-binary');
      expect(ruleSentence(l, rule('cawpileKind', 'eq', 'nonfiction')), 'Kind is Non-fiction');
      expect(ruleSentence(l, rule('pageCount', 'between', 200, 400)), 'Page Count between 200 - 400');
      expect(ruleSentence(l, rule(downloadedField, 'isMissing')), 'Not on this device');
      expect(ruleSentence(l, rule('storyGuide', 'isPresent')), 'Story Guide is present');
      expect(groupLabel(groupOf([rule('cover', 'isMissing')], join: 'OR')), 'Any of 1 rule');
      expect(groupLabel(groupOf([rule('cover', 'isMissing'), rule('cover', 'isMissing')])), 'All of 2 rules');
      expect(formatName('m4b'), 'M4B audiobook');
      expect(formatName('xyz'), 'XYZ');
    });

    test('presets and CAWPILE limits', () {
      expect(matchesDatePreset(rule('startedAt', 'withinLast', 7), datePresets.first), isTrue);
      expect(matchesNumberPreset(rule('pageCount', 'between', 200, 400), numberPresets['pageCount']![1]), isTrue);
      expect(matchesNumberPreset(rule('pageCount', 'between', 200, 300), numberPresets['pageCount']![1]), isFalse);
      expect(cawpileValueOk('cawpileScore', 7.5), isTrue);
      expect(cawpileValueOk('cawpileScore', 7.55), isFalse);
      expect(cawpileValueOk('cawpileC', 7.5), isFalse);
      expect(cawpileValueOk('cawpileC', 11), isFalse);
      expect(cawpileValueOk('pageCount', 7.5), isTrue);
    });
  });

  group('the filter as the library keeps it', () {
    test('encodes and decodes a group', () {
      final g = groupOf([rule('genre', 'includesAny', ['Fantasy'])]);
      expect(decodeFilterGroup(encodeFilterGroup(g)), g);
      expect(encodeFilterGroup(emptyGroup()), isNull);
      expect(encodeFilterGroup(null), isNull);
      expect(decodeFilterGroup('not json'), isNull);
      expect(decodeFilterGroup('{"type":"rule"}'), isNull);
      expect(decodeFilterGroup(null), isNull);
    });

    test('the Downloaded rule stays on the phone', () {
      final g = groupOf([rule(downloadedField, 'isPresent'), rule('genre', 'includesAny', ['Fantasy'])]);
      expect(downloadedRule(g), isTrue);
      expect(downloadedRule(groupOf([rule(downloadedField, 'isMissing')])), isFalse);
      expect(downloadedRule(groupOf([rule('genre', 'includesAny', ['x'])])), isNull);
      expect(serverGroup(g)!['rules'], [rule('genre', 'includesAny', ['Fantasy'])]);
      expect(serverGroup(groupOf([rule(downloadedField, 'isPresent')])), isNull);
      expect(rulesFilterQuery(jsonEncode(groupOf([rule(downloadedField, 'isPresent')]))), isNull);
      final query = rulesFilterQuery(jsonEncode(g))!;
      expect(query, startsWith('rules.'));
      expect(jsonDecode(utf8.decode(base64Decode(query.substring(6))))['rules'], hasLength(1));
    });

    test('Downloaded in an any-of group moves beside it', () {
      final d = rule(downloadedField, 'isPresent');
      final a = rule('genre', 'includesAny', ['Fantasy']);
      final b = rule('cover', 'isMissing');
      expect(liftDownloaded(groupOf([d, a], join: 'OR')), groupOf([d, a]));
      expect(liftDownloaded(groupOf([d, a, b], join: 'OR')), groupOf([d, groupOf([a, b], join: 'OR')]));
      expect(liftDownloaded(groupOf([d], join: 'OR')), groupOf([d]));
      final plain = groupOf([a, b], join: 'OR');
      expect(liftDownloaded(plain), same(plain));
      final all = groupOf([d, a]);
      expect(liftDownloaded(all), same(all));
    });

    test('rated or not rated, from the group', () {
      expect(ratedRule(groupOf([rule('rating', 'isNotEmpty'), rule('genre', 'includesAny', ['x'])])), isTrue);
      expect(ratedRule(groupOf([rule('rating', 'isEmpty')], join: 'OR')), isFalse);
      expect(ratedRule(groupOf([rule('rating', 'isEmpty'), rule('cover', 'isMissing')], join: 'OR')), isNull);
      expect(ratedRule(groupOf([rule('rating', 'gte', 4)])), isNull);
      expect(ratedRule(null), isNull);
    });

    test('summary for the header chip', () {
      expect(filterGroupSummary(l, null), '');
      expect(filterGroupSummary(l, jsonEncode(groupOf([rule('ageGroup', 'includesAny', ['2'])]))), 'Age group is Young Adult');
      expect(
          filterGroupSummary(
              l, jsonEncode(groupOf([groupOf([rule('cover', 'isMissing')], join: 'OR')]))),
          'Any of 1 rule');
      expect(filterGroupSummary(l, jsonEncode(groupOf([rule('cover', 'isMissing'), rule('explicit', 'isPresent')]))),
          '2 filters');
    });

    test('a filter picked the old way shows as its rules', () {
      List<Map<String, dynamic>> r(String f, {String? genre, String? tag, String? value, String? label, String? missing}) =>
          legacyFilterRules(filter: f, genre: genre, tag: tag, value: value, label: label, missing: missing);
      expect(r('finished').single['value'], ['read', 'skimmed']);
      expect(r('inProgress').single['operator'], 'includesAny');
      expect(r('notStarted').single['value'], ['unread', 'want_to_read']);
      expect(r('notFinished').single['operator'], 'excludesAll');
      expect(r('readStatus', value: 'reading').single['value'], ['reading']);
      expect(r('readStatus'), isEmpty);
      expect(r('rated').single['operator'], 'isNotEmpty');
      expect(r('notRated').single['operator'], 'isEmpty');
      expect(r('downloaded').single['field'], downloadedField);
      expect(r('hasEbook').single['operator'], 'includesAny');
      expect(r('noEbook').single['operator'], 'excludesAll');
      expect(r('noTracks').single['value'], contains('m4b'));
      expect(r('issues').single['field'], 'fileAvailability');
      expect(r('explicit').single['field'], 'explicit');
      expect(r('genre', genre: 'Fantasy').single['value'], ['Fantasy']);
      expect(r('genre'), isEmpty);
      expect(r('tag', tag: 'Cozy').single['value'], ['Cozy']);
      expect(r('tag'), isEmpty);
      expect(r('series', value: '12', label: 'Dune').single, rule('series', 'eq', 'Dune'));
      expect(r('series', value: 'name:Dune').single['value'], 'Dune');
      expect(r('series', value: 'no-series').single['operator'], 'isEmpty');
      expect(r('series'), isEmpty);
      expect(r('author', value: '5', label: 'Ann Leckie').single['value'], ['Ann Leckie']);
      expect(r('author'), isEmpty);
      expect(r('narrator', value: 'Kate Reading').single['field'], 'narrator');
      expect(r('narrator'), isEmpty);
      expect(r('language', value: 'en').single['value'], 'en');
      expect(r('language'), isEmpty);
      expect(r('publisher', value: 'Tor').single['value'], 'Tor');
      expect(r('publisher'), isEmpty);
      expect(r('publishedDecade', value: '1990').single, rule('publishedYear', 'between', 1990, 1999));
      expect(r('publishedDecade'), isEmpty);
      expect(r('missingMetadata', missing: 'cover').single['operator'], 'isMissing');
      expect(r('missingMetadata', missing: 'genres').single, rule('genre', 'isEmpty'));
      for (final m in ['isbn', 'description', 'series', 'authors', 'publishedYear', 'publisher', 'tags', 'language']) {
        expect(r('missingMetadata', missing: m), hasLength(1));
      }
      expect(r('missingMetadata', missing: 'asin'), isEmpty);
      expect(r('none'), isEmpty);
    });

    test('the sheet starts from the right group', () {
      StacksFilterTabArgs args(String filter, {String? value, String? genre}) => StacksFilterTabArgs(
            libraryId: '1',
            currentFilter: filter,
            filterValue: value,
            genre: genre,
            onRulesChanged: (_) {},
            onDone: () {},
          );
      final g = groupOf([rule('cover', 'isMissing')]);
      expect(args('rules', value: jsonEncode(g)).initialGroup, g);
      expect(args('genre', genre: 'Fantasy').initialGroup!['rules'], [rule('genre', 'includesAny', ['Fantasy'])]);
      expect(args('none').initialGroup, isNull);
    });

    test('the library screen sends the rules', () async {
      ServerBackend.active = ServerBackend.bookorbit;
      expect(libraryFilterRequiresValue(LibraryFilter.rules), isTrue);
      expect(libraryFilterSupportedOnServer(LibraryFilter.rules), isTrue);
      final json = jsonEncode(groupOf([rule('ageGroup', 'includesAny', ['2']), rule(downloadedField, 'isPresent')]));
      expect(buildLibraryFilterQuery(LibraryFilter.rules, filterValue: json), rulesFilterQuery(json));
      ServerBackend.active = ServerBackend.audiobookshelf;
      expect(libraryFilterSupportedOnServer(LibraryFilter.rules), isFalse);
    });
  });

  group('BookOrbit requests', () {
    late List<Map<String, dynamic>> bodies;
    late List<String> paths;
    BookOrbitApiService api() {
      bodies = [];
      paths = [];
      return BookOrbitApiService(
        baseUrl: 'http://orbit.test',
        token: '',
        httpClient: MockClient((req) async {
          paths.add(req.url.path);
          if (req.body.isNotEmpty) bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response(jsonEncode({'items': [], 'total': 42}), 200);
        }),
      );
    }

    List<Object?> sentRules() => [
          for (final b in bodies)
            if (b['filter'] case {'rules': final List rules}) ...rules,
        ];

    test('an all-of filter is sent as its rules', () async {
      final a = api();
      final g = groupOf([rule('ageGroup', 'includesAny', ['2']), rule('genre', 'includesAny', ['Fantasy'])]);
      await a.getLibraryItems('1', filter: rulesFilterQuery(jsonEncode(g)));
      expect(sentRules(), g['rules']);
    });

    test('an any-of filter is sent as one group', () async {
      final a = api();
      final g = groupOf([rule('cover', 'isMissing'), rule('description', 'isEmpty')], join: 'OR');
      await a.getLibraryItems('1', filter: rulesFilterQuery(jsonEncode(g)));
      expect(sentRules(), [g]);
    });

    test('a filter whose base64 has a + arrives whole', () async {
      final a = api();
      String plain(String name) => base64Encode(utf8.encode(jsonEncode(groupOf([rule('genre', 'includesAny', [name])]))));
      var name = '~';
      for (var i = 0; !plain(name).contains('+'); i++) {
        name = '~$i';
      }
      expect(plain(name), contains('+'));
      final g = groupOf([rule('genre', 'includesAny', [name])]);
      final query = rulesFilterQuery(jsonEncode(g))!;
      expect(query.contains(RegExp('[+/]')), isFalse);
      await a.getLibraryItems('1', filter: query);
      expect(sentRules(), g['rules']);
    });

    test('a broken filter asks for nothing', () async {
      final a = api();
      final res = await a.getLibraryItems('1', filter: 'rules.${base64Encode(utf8.encode('oops'))}');
      expect(res!['total'], 0);
      expect(bodies, isEmpty);
    });

    test('the live count asks the library', () async {
      final a = api();
      final g = groupOf([rule('cover', 'isMissing')]);
      expect(await a.stacksLibraryMatchCount('7', g), 42);
      expect(paths.last, endsWith('/libraries/7/books'));
      expect(bodies.last['filter'], g);
      expect(bodies.last['pagination'], {'page': 0, 'size': 1});
      final data = BookOrbitFilterData(a, null);
      expect(await data.matchCount(g), isNull);
      expect(await BookOrbitFilterData(a, '7').matchCount(null), 42);
      expect(bodies.last.containsKey('filter'), isFalse);
    });

    test('a failed count is null', () async {
      final a = BookOrbitApiService(
        baseUrl: 'http://orbit.test',
        token: '',
        httpClient: MockClient((req) async => http.Response('nope', 500)),
      );
      expect(await a.stacksLibraryMatchCount('7', null), isNull);
      final data = BookOrbitFilterData(a, '7');
      expect(await data.cawpileEnabled(), isFalse);
      expect(await data.libraryNames(), isEmpty);
      expect(await data.customFields(), isEmpty);
      expect(await data.search('genres', 'fan'), isEmpty);
    });
  });

  group('the panel', () {
    Map<String, dynamic>? last;
    var changes = 0;
    var done = 0;

    Future<FakeData> pump(
      WidgetTester tester, {
      Map<String, dynamic>? initial,
      FakeData? data,
      bool explicit = true,
      Future<Map<String, dynamic>?> Function(Map<String, dynamic>?)? advanced,
    }) async {
      last = null;
      changes = 0;
      done = 0;
      final d = data ?? FakeData();
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: StacksFilterPanel(
            initialGroup: initial,
            data: d,
            onChanged: (g) {
              last = g;
              changes++;
            },
            onDone: () => done++,
            onAdvanced: advanced,
            showExplicit: explicit,
            suggestions: const {'genre': ['Fantasy', 'Mystery']},
          ),
        ),
      ));
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      return d;
    }

    Future<void> open(WidgetTester tester, String label) async {
      await tester.scrollUntilVisible(find.text(label).last, 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text(label).last);
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
    }

    Future<void> back(WidgetTester tester) async {
      await tester.tap(find.byTooltip('Back to fields'));
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
    }

    testWidgets('lists every group, hides CAWPILE and Explicit when off', (tester) async {
      await pump(tester, explicit: false);
      expect(find.text('BOOK'), findsOneWidget);
      expect(find.text('Age group'), findsOneWidget);
      expect(find.text('Advanced builder'), findsNothing);
      await tester.scrollUntilVisible(find.text('Lock Status'), 300,
          scrollable: find.byType(Scrollable).first);
      expect(find.text('CAWPILE'), findsNothing);
      expect(find.text('Explicit'), findsNothing);
    });

    testWidgets('CAWPILE and custom fields show when the server has them', (tester) async {
      await pump(tester, data: FakeData(cawpile: true, custom: const [CustomFilterField('custom:3', 'Shelf spot', 'text')]));
      await tester.scrollUntilVisible(find.text('Shelf spot'), 300, scrollable: find.byType(Scrollable).first);
      expect(find.text('CUSTOM FIELDS'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Enjoyment'), -300, scrollable: find.byType(Scrollable).first);
      expect(find.text('CAWPILE'), findsOneWidget);
    });

    testWidgets('picking age groups stacks a filter and counts it', (tester) async {
      final data = await pump(tester);
      await open(tester, 'Age group');
      expect(find.text('Young Adult'), findsOneWidget);
      expect(find.text('Not applied until it has a value'), findsOneWidget);
      await tester.tap(find.text('Young Adult'));
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      expect(last!['rules'], [rule('ageGroup', 'includesAny', ['2'])]);
      expect(find.text('1,234 books match'), findsOneWidget);
      expect(data.counted.last, last);
      await tester.tap(find.text('Middle Grade'));
      await tester.pumpAndSettle();
      expect((last!['rules'] as List).single['value'], ['2', '1']);
      await tester.tap(find.text('Middle Grade'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Young Adult'));
      await tester.pumpAndSettle();
      expect(last, isNull);
      await tester.tap(find.text('Young Adult'));
      await tester.pumpAndSettle();
      await back(tester);
      expect(find.text('ACTIVE'), findsOneWidget);
      expect(find.textContaining('Young Adult', findRichText: true), findsOneWidget);

      // Tapping the field again opens the same filter rather than a second.
      await open(tester, 'Genre');
      await tester.tap(find.text('Fantasy'));
      await tester.pumpAndSettle();
      await back(tester);
      expect(last!['rules'], hasLength(2));
      await tester.tap(find.byTooltip('Remove Genre'));
      await tester.pumpAndSettle();
      expect(last!['rules'], hasLength(1));

      await tester.tap(find.text('Clear all'));
      await tester.pumpAndSettle();
      expect(last, isNull);
      expect(find.text('ACTIVE'), findsNothing);
    });

    testWidgets('a checklist stops at the server limit', (tester) async {
      final many = [for (var i = 0; i < maxRuleValues; i++) 'g$i'];
      await pump(tester, initial: groupOf([rule('genre', 'includesAny', many)]));
      await tester.tap(find.textContaining('Genre', findRichText: true).first);
      await tester.pumpAndSettle(const Duration(milliseconds: 500));
      expect(find.text('Up to $maxRuleValues at once'), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Fantasy'), 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Fantasy'));
      await tester.pumpAndSettle();
      expect(changes, 0);
      await tester.scrollUntilVisible(find.text('g0'), -200, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('g0'));
      await tester.pumpAndSettle();
      expect((last!['rules'] as List).single['value'], hasLength(maxRuleValues - 1));
      expect(find.text('Up to $maxRuleValues at once'), findsNothing);
    });

    testWidgets('a list field searches the server as you type', (tester) async {
      final data = await pump(tester);
      await open(tester, 'Genre');
      expect(find.text('Mystery'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'fan');
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
      expect(data.searches, ['genres:fan']);
      expect(find.text('Urban Fantasy'), findsOneWidget);
      expect(find.text('Fantasy'), findsOneWidget);
      expect(find.text('Mystery'), findsNothing);
      await tester.tap(find.text('Urban Fantasy'));
      await tester.pumpAndSettle();
      expect((last!['rules'] as List).single['value'], ['Urban Fantasy']);
      await tester.enterText(find.byType(TextField).first, 'zzz');
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pumpAndSettle(const Duration(milliseconds: 300));
      expect(find.text('Urban Fantasy'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove this filter'));
      await tester.pumpAndSettle();
      expect(last, isNull);
      expect(find.text('ADD A FILTER'), findsNothing);
      expect(find.text('BOOK'), findsOneWidget);
    });

    testWidgets('an open-ended list with nothing yet asks to type', (tester) async {
      await pump(tester);
      await open(tester, 'Author');
      expect(find.text('Type to find more'), findsOneWidget);
    });

    testWidgets('fixed lists: format, gender, read status, libraries', (tester) async {
      await pump(tester);
      await open(tester, 'Author Gender');
      await tester.tap(find.text('Non-binary'));
      await tester.pumpAndSettle();
      await back(tester);
      await open(tester, 'Read Status');
      await tester.tap(find.text(l.readStatusWantToRead));
      await tester.pumpAndSettle();
      await back(tester);
      await open(tester, 'Library');
      await tester.tap(find.text('Audiobooks'));
      await tester.pumpAndSettle();
      await back(tester);
      await open(tester, 'Format');
      await tester.enterText(find.byType(TextField).first, 'm4b');
      await tester.pumpAndSettle();
      await tester.tap(find.text('M4B audiobook'));
      await tester.pumpAndSettle();
      expect(last!['rules'], hasLength(4));
      await tester.tap(find.text('Done'));
      expect(done, 1);
    });

    testWidgets('choices apply at once', (tester) async {
      await pump(tester);
      await open(tester, 'Explicit');
      expect(last!['rules'], [rule('explicit', 'isPresent')]);
      await tester.tap(find.text('Is missing'));
      await tester.pumpAndSettle();
      expect(last!['rules'], [rule('explicit', 'isMissing')]);
      await back(tester);
      await open(tester, 'Downloaded');
      await tester.tap(find.text('Not on this device'));
      await tester.pumpAndSettle();
      expect((last!['rules'] as List).last, rule(downloadedField, 'isMissing'));
      await back(tester);
      expect(find.text('Not on this device'), findsOneWidget);
      // The phone's own rule can't be counted by the server.
      expect(find.textContaining('books match'), findsNothing);
      await open(tester, 'Downloaded');
      expect(find.text('Not on this device'), findsOneWidget);
    });

    testWidgets('operators: presence and the operator menu', (tester) async {
      await pump(tester);
      await open(tester, 'Tag');
      await tester.tap(find.byTooltip('Change operator'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'is empty'));
      await tester.pumpAndSettle();
      expect(find.text('Books where Tag is empty.'), findsOneWidget);
      expect(last!['rules'], [rule('tag', 'isEmpty')]);
      await tester.tap(find.byTooltip('Change operator'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'is not empty'));
      await tester.pumpAndSettle();
      expect(find.text('Books where Tag has a value.'), findsOneWidget);
    });

    testWidgets('text and series values', (tester) async {
      await pump(tester);
      await open(tester, 'Title');
      await tester.enterText(find.byType(TextField).first, 'dune');
      await tester.pumpAndSettle();
      expect(last!['rules'], [rule('title', 'contains', 'dune')]);
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pumpAndSettle();
      expect(last, isNull);
      await back(tester);
      await open(tester, 'Series');
      await tester.tap(find.byTooltip('Change operator'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'is'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Dune');
      await tester.pumpAndSettle();
      expect(last!['rules'], [rule('series', 'eq', 'Dune')]);
    });

    testWidgets('dates: quick picks, custom days and dates', (tester) async {
      await pump(tester);
      await open(tester, 'Date Finished');
      expect(last!['rules'], [rule('finishedAt', 'withinLast', 30)]);
      await tester.tap(find.text('More than a year ago'));
      await tester.pumpAndSettle();
      expect(last!['rules'], [rule('finishedAt', 'moreThanAgo', 365)]);
      await tester.tap(find.text('Custom…'));
      await tester.pumpAndSettle();
      expect(last, isNull);
      expect(find.text('From'), findsOneWidget);
      await tester.tap(find.text('From'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('To'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      final r = (last!['rules'] as List).single as Map;
      expect(r['operator'], 'between');
      expect('${r['value']}', matches(RegExp(r'^\d{4}-\d\d-\d\d$')));
      await tester.tap(find.byTooltip('Change operator'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'before'));
      await tester.pumpAndSettle();
      expect(find.byType(OutlinedButton), findsOneWidget);
      expect(find.text('From'), findsNothing);
      await tester.tap(find.byTooltip('Change operator'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'within last'));
      await tester.pumpAndSettle();
      expect(find.text('Last 30 days'), findsOneWidget);
      await tester.tap(find.byTooltip('Change operator'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'more than'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Change operator'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'within last'));
      await tester.pumpAndSettle();
      expect((last!['rules'] as List).single['value'], 30);
    });

    testWidgets('custom day counts', (tester) async {
      await pump(tester, initial: groupOf([rule('addedAt', 'withinLast', 12)]));
      await tester.tap(find.textContaining('Added Date', findRichText: true).first);
      await tester.pumpAndSettle();
      expect(find.text('Days'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, '45');
      await tester.pumpAndSettle();
      expect((last!['rules'] as List).single['value'], 45);
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pumpAndSettle();
      expect(last, isNull);
    });

    testWidgets('numbers: presets, between, file size and providers', (tester) async {
      await pump(tester);
      await open(tester, 'Page Count');
      await tester.tap(find.text('200 to 400'));
      await tester.pumpAndSettle();
      expect(last!['rules'], [rule('pageCount', 'between', 200, 400)]);
      await tester.tap(find.text('Over 400'));
      await tester.pumpAndSettle();
      expect(last!['rules'], [rule('pageCount', 'gt', 400)]);
      await back(tester);
      await open(tester, 'Primary File Size');
      await tester.enterText(find.byType(TextField).first, '2');
      await tester.pumpAndSettle();
      expect((last!['rules'] as List).last['value'], 2 * 1024 * 1024);
      await tester.tap(find.byTooltip('Change operator'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, 'between'));
      await tester.pumpAndSettle();
      expect(find.text('Max'), findsOneWidget);
      await tester.enterText(find.byType(TextField).last, '5');
      await tester.pumpAndSettle();
      expect((last!['rules'] as List).last['valueTo'], 5 * 1024 * 1024);
      await tester.enterText(find.byType(TextField).first, 'x');
      await tester.pumpAndSettle();
      await back(tester);
      await open(tester, 'Community Rating');
      await tester.tap(find.text('Goodreads'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, '4');
      await tester.pumpAndSettle();
      expect((last!['rules'] as List).last['provider'], 'goodreads');
    });

    testWidgets('typing a number that matches a quick pick keeps the box focused', (tester) async {
      await pump(tester);
      await open(tester, 'Metadata Score');
      await tester.enterText(find.byType(TextField).first, '70');
      await tester.pumpAndSettle();
      expect((last!['rules'] as List).single['value'], 70);
      expect(tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, 'Good')).selected, isTrue);
      expect(tester.widget<EditableText>(find.byType(EditableText).first).focusNode.hasFocus, isTrue);
      await tester.tap(find.text('Fair'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextField, '50'), findsOneWidget);
    });

    testWidgets('CAWPILE: score limits and kind', (tester) async {
      await pump(tester, data: FakeData(cawpile: true));
      await open(tester, 'Score');
      expect(find.text('From 1 to 10, with one decimal place at most'), findsOneWidget);
      expect(last!['rules'], [rule('cawpileScore', 'gte', 7)]);
      await tester.enterText(find.byType(TextField).first, '12');
      await tester.pumpAndSettle();
      expect(last, isNull);
      await back(tester);
      await open(tester, 'Kind');
      await tester.tap(find.text('Non-fiction'));
      await tester.pumpAndSettle();
      expect((last!['rules'] as List).last, rule('cawpileKind', 'eq', 'nonfiction'));
      await back(tester);
      await open(tester, 'Writing');
      expect(find.text('A whole number from 1 to 10'), findsOneWidget);
    });

    testWidgets('rating stars', (tester) async {
      await pump(tester);
      await open(tester, 'Rating');
      expect(find.text('4 and up'), findsOneWidget);
      await tester.tap(find.byTooltip('2 stars'));
      await tester.pumpAndSettle();
      expect(find.text('2 and up'), findsOneWidget);
      for (final (op, text) in [('at most', '2 and below'), ('greater than', 'More than 2'), ('less than', 'Less than 2'), ('is', 'Exactly 2')]) {
        await tester.tap(find.byTooltip('Change operator'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(CheckedPopupMenuItem<String>, op));
        await tester.pumpAndSettle();
        expect(find.text(text), findsOneWidget);
      }
    });

    testWidgets('field search narrows the list', (tester) async {
      await pump(tester);
      await tester.enterText(find.byType(TextField).first, 'cover');
      await tester.pumpAndSettle();
      expect(find.text('Cover'), findsOneWidget);
      expect(find.text('Audiobook Cover'), findsOneWidget);
      expect(find.text('Title'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'qqq');
      await tester.pumpAndSettle();
      expect(find.text('Nothing matches "qqq".'), findsOneWidget);
    });

    testWidgets('Advanced builder edits the whole filter', (tester) async {
      Map<String, dynamic>? handed;
      final orGroup = groupOf([groupOf([rule('cover', 'isMissing'), rule('description', 'isEmpty')], join: 'OR')]);
      await pump(
        tester,
        initial: groupOf([rule('unknownField', 'eq', 'x')]),
        advanced: (g) async {
          handed = g;
          return orGroup;
        },
      );
      // A rule this version can't edit opens the builder.
      await tester.tap(find.textContaining('unknownField', findRichText: true).first);
      await tester.pumpAndSettle();
      expect(handed!['rules'], [rule('unknownField', 'eq', 'x')]);
      expect(last, orGroup);
      expect(find.textContaining('Any of 2 rules', findRichText: true), findsOneWidget);
      await tester.tap(find.text('Advanced builder'));
      await tester.pumpAndSettle();
      expect(handed, orGroup);
    });

    testWidgets('Downloaded comes out of an any-of group from the builder', (tester) async {
      final d = rule(downloadedField, 'isPresent');
      final a = rule('cover', 'isMissing');
      final b = rule('description', 'isEmpty');
      await pump(tester, advanced: (g) async => groupOf([d, a, b], join: 'OR'));
      await tester.tap(find.text('Advanced builder'));
      await tester.pumpAndSettle();
      expect(last, groupOf([d, groupOf([a, b], join: 'OR')]));
    });

    testWidgets('backing out of the builder changes nothing', (tester) async {
      await pump(tester, advanced: (g) async => null);
      await tester.tap(find.text('Advanced builder'));
      await tester.pumpAndSettle();
      expect(changes, 0);
    });

    testWidgets('no server: the panel still works', (tester) async {
      tester.view.physicalSize = const Size(420, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      Map<String, dynamic>? got;
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: StacksFilterPanel(initialGroup: null, data: null, onChanged: (g) => got = g, onDone: () {}),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Genre'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'x');
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back to fields'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(find.text('Cover'), 300, scrollable: find.byType(Scrollable).first);
      await tester.tap(find.text('Cover'));
      await tester.pumpAndSettle();
      expect(got!['rules'], [rule('cover', 'isPresent')]);
    });
  });
}
