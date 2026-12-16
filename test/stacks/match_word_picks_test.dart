import 'dart:convert';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/bookorbit_mapper.dart';
import 'package:absorb/services/bookorbit_match.dart';
import 'package:absorb/stacks/taxonomy/age_groups.dart';
import 'package:absorb/stacks/taxonomy/match_word_picks.dart';
import 'package:absorb/stacks/taxonomy/taxonomy_lists.dart';
import 'package:absorb/widgets/bookorbit_match_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

MatchCandidate _result(String provider, String id, {List<String> genres = const [], List<String> tags = const []}) =>
    MatchCandidate({
      'provider': provider,
      'providerId': id,
      'title': 'The Hollow Crown',
      'authors': ['Ada Vale'],
      'isbn13': '9780000000001',
      'genres': genres,
      'tags': tags,
    });

const _policy = GenreTagLists(
  fromLists: true,
  genres: ['Fantasy', 'Romance'],
  tags: ['Dragons', 'Found Family'],
);

WordLanding _byPolicy(String word, WordKind row) =>
    classifyWord(word, row, policy: _policy, ageGroups: const ['Young Adult', 'Adult']);

void main() {
  group('word bank', () {
    final hardcover = _result('hardcover', '1', genres: ['Fantasy', 'Dragons', 'Young Adult', 'Vampires']);
    final goodreads = _result('goodreads', '2', genres: ['fantasy', 'Romance', 'Dragons']);

    test('sorts words by where the lists send them and by agreement', () {
      final bank = buildWordBank([hardcover, goodreads], WordKind.genre, (w) => _byPolicy(w, WordKind.genre));
      expect([for (final w in bank.words) '${w.kind.name}:${w.name}:${w.providers.length}'], [
        'tag:Dragons:2',
        'genre:Fantasy:2',
        'genre:Romance:1',
        'age:Young Adult:1',
      ]);
      expect(bank.words.firstWhere((w) => w.name == 'Fantasy').from, isEmpty);
      expect([for (final w in bank.unknown) w.word], ['Vampires']);
    });

    test('the same result counted once', () {
      final bank = buildWordBank([hardcover, hardcover], WordKind.genre, (w) => _byPolicy(w, WordKind.genre));
      expect(bank.words.every((w) => w.providers.length == 1), isTrue);
    });

    test('agreed words leave out age groups', () {
      final twice = _result('google', '3', genres: ['Young Adult', 'Fantasy']);
      final bank = buildWordBank([hardcover, twice], WordKind.genre, (w) => _byPolicy(w, WordKind.genre));
      expect([for (final w in agreedWords(bank)) w.name], ['Fantasy']);
      final picked = addWords(const [], agreedWords(bank));
      expect([for (final p in picked) p.word], ['Fantasy']);
      expect(addWords(picked, agreedWords(bank)), hasLength(1));
    });

    test('tags come from the tags list of a result', () {
      final c = _result('hardcover', '1', tags: ['Found Family', 'Cozy']);
      final bank = buildWordBank([c], WordKind.tag, (w) => _byPolicy(w, WordKind.tag));
      expect([for (final w in bank.words) w.name], ['Found Family']);
      expect([for (final w in bank.unknown) w.word], ['Cozy']);
    });
  });

  group('classify', () {
    final overview = TaxonomyOverview.fromJson({
      'ageGroups': ['Young Adult'],
      'words': [
        {'id': 1, 'name': 'Fantasy', 'kind': 'genre'},
        {'id': 2, 'name': 'Vampires', 'kind': 'tag'},
      ],
      'translations': [
        {'id': 1, 'word': 'Sci-Fi', 'action': 'same', 'targets': ['Fantasy', 'Vampires']},
        {'id': 2, 'word': 'Fiction', 'action': 'drop', 'targets': []},
        {'id': 3, 'word': 'Teen', 'action': 'pick', 'targets': ['Young Adult', 'Fantasy']},
      ],
    });

    WordLanding classify(String word) => classifyWord(word, WordKind.genre, policy: _policy, overview: overview);

    test('list words, translations and new words', () {
      expect(classify('vampires').targets, [const WordTarget('Vampires', WordKind.tag)]);
      expect(classify('Sci-Fi').state, LandingState.listed);
      expect(classify('Sci-Fi').targets, [
        const WordTarget('Fantasy', WordKind.genre),
        const WordTarget('Vampires', WordKind.tag),
      ]);
      expect(classify('Fiction').state, LandingState.drop);
      expect(classify('Teen').state, LandingState.pick);
      expect(classify('Teen').targets.first, const WordTarget('Young Adult', WordKind.age));
      expect(classify('Cozy').state, LandingState.unknown);
    });

    test('with the lists off a word stays in its row', () {
      final off = classifyWord('Cozy', WordKind.tag, policy: GenreTagLists.off);
      expect(off.targets, [const WordTarget('Cozy', WordKind.tag)]);
    });

    test('a decision updates the overview', () {
      final added = overview.withWord('Cozy', WordKind.tag);
      expect(classifyWord('cozy', WordKind.genre, policy: _policy, overview: added).targets,
          [const WordTarget('Cozy', WordKind.tag)]);
      final dropped = overview.withTranslation({'id': 9, 'word': 'Cozy', 'action': 'drop', 'targets': []});
      expect(classifyWord('Cozy', WordKind.genre, policy: _policy, overview: dropped).state, LandingState.drop);
    });
  });

  group('picks', () {
    final c = _result('hardcover', '1');

    test('a book keeps one age group', () {
      var picks = togglePick(const [], const WordTarget('Young Adult', WordKind.age), [c]);
      picks = togglePick(picks, const WordTarget('Fantasy', WordKind.genre), [c]);
      picks = togglePick(picks, const WordTarget('Adult', WordKind.age), [c]);
      expect([for (final p in picks) p.word], ['Fantasy', 'Adult']);
      expect(togglePick(picks, const WordTarget('fantasy', WordKind.genre), [c]), hasLength(1));
    });

    test('a whole list shows as its list words', () {
      final picks = picksFromList(['Fantasy', 'Vampires', 'Dragons'], c, (w) => _byPolicy(w, WordKind.genre));
      expect([for (final p in picks) '${p.kind.name}:${p.word}'], ['genre:Fantasy', 'tag:Dragons']);
    });

    test('merge adds to the book, replace starts over, other rows only add', () {
      final picks = {
        WordKind.genre: [
          MatchWordPick('Romance', WordKind.genre, [c]),
          MatchWordPick('Dragons', WordKind.tag, [c]),
          MatchWordPick('Young Adult', WordKind.age, [c]),
        ],
      };
      final merged = applyWordPicks(
        picks: picks,
        currentGenres: ['Fantasy'],
        currentTags: ['Cozy'],
        mergeGenres: true,
        mergeTags: false,
      );
      expect(merged.genres, ['Fantasy', 'Romance']);
      expect(merged.tags, ['Cozy', 'Dragons']);
      expect(merged.ageGroup, 'Young Adult');
      expect(merged.used.single.key, c.key);

      final replaced = applyWordPicks(
        picks: picks,
        currentGenres: ['Fantasy'],
        currentTags: ['Cozy'],
        mergeGenres: false,
        mergeTags: false,
      );
      expect(replaced.genres, ['Romance']);
      expect(replaced.tags, ['Cozy', 'Dragons']);
    });

    test('words go on top of a whole pick', () {
      final edit = applyWordPicks(
        picks: {
          WordKind.tag: [MatchWordPick('Romance', WordKind.genre, [c])],
        },
        currentGenres: ['Fantasy'],
        currentTags: const [],
        wholeGenres: ['Horror'],
        mergeGenres: false,
        mergeTags: true,
      );
      expect(edit.genres, ['Horror', 'Romance']);
      expect(edit.tags, isNull);
    });

    test('only sources the book is not linked to are linked', () {
      const book = MatchCurrent(providerIds: {'goodreads': '9'});
      final links = providerIdLinks(book, [c, _result('goodreads', '2'), _result('nowhere', '3')]);
      expect(links, {'hardcover': '1'});
    });
  });

  group('compare view', () {
    setUp(() => AgeGroupMemory.reset());

    testWidgets('picks single words from every result and applies them', (tester) async {
      _tallScreen(tester);
      final api = _MatchApi();
      final applied = <MatchUpdate>[];
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: BookOrbitMatchView(
            api: api,
            itemId: 'bo-7',
            current: const MatchCurrent(
              title: 'The Hollow Crown',
              authors: ['Ada Vale'],
              isbn: '9780000000001',
              genres: ['Fantasy'],
            ),
            currentTags: const ['Cozy'],
            onApply: (update) async {
              applied.add(update);
              return true;
            },
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hardcover').first);
      await tester.pumpAndSettle();

      final box = find.byKey(const Key('matchWordBox-genre'));
      expect(find.descendant(of: box, matching: find.text('Romance')), findsOneWidget);
      expect(find.descendant(of: box, matching: find.text('NOT ON YOUR LISTS')), findsOneWidget);

      // Romance and Dragons are offered by both sites.
      await tester.tap(find.descendant(of: box, matching: find.byKey(const Key('matchWordAgree'))));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<Semantics>(find
                .descendant(of: find.byKey(const ValueKey('matchWord-genre-romance')), matching: find.byType(Semantics))
                .first)
            .properties
            .selected,
        isTrue,
      );

      // Vampires is not on the lists: add it as a tag.
      await tester.tap(find.byKey(const ValueKey('matchWordUnknown-vampires')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wordDecideTag')));
      await tester.pumpAndSettle();
      expect(api.added, [('Vampires', 'tag')]);
      expect(find.byKey(const ValueKey('matchWordUnknown-vampires')), findsNothing);

      // The age group.
      await tester.tap(find.byKey(const ValueKey('matchWord-age-young adult')));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();
      final metadata = applied.single.metadata;
      expect(metadata['genres'], ['Fantasy', 'Romance']);
      expect(metadata['tags'], ['Cozy', 'Dragons', 'Vampires']);
      expect(metadata['ageGroupId'], 2);
      expect(metadata['bookOrbitProviderIds'], {'hardcover': 'hc-1', 'goodreads': 'gr-1'});
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });

    testWidgets('the Tags row takes a result whole', (tester) async {
      _tallScreen(tester);
      final api = _MatchApi();
      final applied = <MatchUpdate>[];
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: BookOrbitMatchView(
            api: api,
            itemId: 'bo-7',
            current: const MatchCurrent(title: 'The Hollow Crown', authors: ['Ada Vale'], isbn: '9780000000001'),
            currentTags: const ['Cozy'],
            onApply: (update) async {
              applied.add(update);
              return true;
            },
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hardcover').first);
      await tester.pumpAndSettle();
      final card = find.byKey(const Key('matchTagsCard'));
      await tester.tap(find.descendant(of: card, matching: find.text('Replace')));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();
      expect(applied.single.metadata['tags'], ['Found Family']);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    });
  });

  group('deciding words', () {
    setUp(() => AgeGroupMemory.reset());

    Future<List<MatchUpdate>> open(WidgetTester tester, _MatchApi api, {List<String> tags = const ['Cozy']}) async {
      _tallScreen(tester);
      final applied = <MatchUpdate>[];
      await tester.pumpWidget(MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: BookOrbitMatchView(
            api: api,
            itemId: 'bo-7',
            current: const MatchCurrent(
              title: 'The Hollow Crown',
              authors: ['Ada Vale'],
              isbn: '9780000000001',
              genres: ['Fantasy'],
            ),
            currentTags: tags,
            onApply: (update) async {
              applied.add(update);
              return true;
            },
          ),
        ),
      ));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hardcover').first);
      await tester.pumpAndSettle();
      return applied;
    }

    Future<void> settleToasts(WidgetTester tester) async {
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
    }

    testWidgets('pick one, same as, exclude and left-out words', (tester) async {
      final api = _MatchApi(
        results: [
          _result('hardcover', 'hc-1', genres: ['Teen', 'Fiction', 'Paranormal', 'Spicy', 'Romance']),
        ],
        translations: [
          {'id': 1, 'word': 'Teen', 'action': 'pick', 'targets': ['Young Adult', 'Romance']},
          {'id': 2, 'word': 'Fiction', 'action': 'drop', 'targets': []},
        ],
      );
      final applied = await open(tester, api);

      expect(find.text('Fiction'), findsOneWidget);
      expect(find.text('PICK ONE'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('matchWordPick-teen')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('matchWordChoice-young adult')));
      await tester.pumpAndSettle();
      expect(find.text('Teen: Young Adult'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('matchWordUnknown-paranormal')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wordDecideSame')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('wordDecideSearch')), 'drag');
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('wordDecideTarget-romance')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('wordDecideTarget-dragons')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wordDecideSave')));
      await tester.pumpAndSettle();
      expect(api.savedTranslations.single, {
        'word': 'Paranormal',
        'action': 'same',
        'targets': ['Dragons'],
      });
      expect(find.byKey(const ValueKey('matchWordUnknown-paranormal')), findsNothing);
      await settleToasts(tester);

      await tester.tap(find.byKey(const ValueKey('matchWordUnknown-spicy')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wordDecideExclude')));
      await tester.pumpAndSettle();
      expect(api.savedTranslations.last['action'], 'drop');
      expect(find.text('Spicy'), findsOneWidget);
      expect(find.byKey(const ValueKey('matchWordUnknown-spicy')), findsNothing);
      await settleToasts(tester);

      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();
      final metadata = applied.single.metadata;
      expect(metadata['ageGroupId'], 2);
      expect(metadata['tags'], ['Cozy', 'Dragons']);
      await settleToasts(tester);
    });

    testWidgets('a refused decision changes nothing', (tester) async {
      final api = _MatchApi(failAdd: true);
      await open(tester, api);
      await tester.tap(find.byKey(const ValueKey('matchWordUnknown-vampires')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('wordDecideGenre')));
      await tester.pumpAndSettle();
      expect(find.text('Already on a list'), findsOneWidget);
      expect(find.byKey(const ValueKey('matchWordUnknown-vampires')), findsOneWidget);
      await settleToasts(tester);
    });

    testWidgets('Keep, Merge and Replace on picked words, Take all and Fill empty', (tester) async {
      final api = _MatchApi();
      final applied = await open(tester, api, tags: const []);
      final genres = find.byKey(const Key('matchWordBox-genre'));
      await tester.tap(find.descendant(of: genres, matching: find.byKey(const ValueKey('matchWord-genre-romance'))));
      await tester.pumpAndSettle();
      expect(find.text('Your picks'), findsOneWidget);

      await tester.tap(find.text('Replace').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Keep').first);
      await tester.pumpAndSettle();
      expect(find.text('Your picks'), findsNothing);

      await tester.tap(find.text('Fill empty'));
      await tester.pumpAndSettle();
      final tagsCard = find.byKey(const Key('matchTagsCard'));
      await tester.tap(find.descendant(of: tagsCard, matching: find.text('Keep')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take all'));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(of: tagsCard, matching: find.text('Merge')));
      await tester.pumpAndSettle();

      await tester.tap(find.byType(FilledButton).last);
      await tester.pumpAndSettle();
      expect(applied.single.metadata['tags'], ['Found Family']);
      expect(applied.single.metadata['genres'], ['Fantasy', 'Romance', 'Dragons', 'Young Adult', 'Vampires']);
      await settleToasts(tester);
    });
  });

  test('targets put age groups first, then genres and tags A to Z', () {
    final overview = TaxonomyOverview.fromJson({
      'ageGroups': ['Adult'],
      'words': [
        {'name': 'Zombies', 'kind': 'tag'},
        {'name': 'Romance', 'kind': 'genre'},
        {'name': 'Cozy', 'kind': 'tag'},
      ],
    });
    expect([for (final t in overview.targets) t.name], ['Adult', 'Romance', 'Cozy', 'Zombies']);
    expect({const WordTarget('Cozy', WordKind.tag), const WordTarget('cozy', WordKind.tag)}, hasLength(1));
  });

  test('a book keeps one age group across both rows', () {
    final c = _result('hardcover', '1');
    final words = MatchWordPicks(null);
    words.setPicks(WordKind.genre, [
      MatchWordPick('Romance', WordKind.genre, [c]),
      MatchWordPick('Young Adult', WordKind.age, [c]),
    ]);
    words.setPicks(WordKind.tag, [MatchWordPick('Adult', WordKind.age, [c])]);
    expect([for (final p in words.picksFor(WordKind.genre)!) p.word], ['Romance']);
    words.setPicks(WordKind.genre, [MatchWordPick('Teen', WordKind.age, [c])]);
    expect(words.picksFor(WordKind.tag), isNull);
    words.dispose();
  });

  test('a Book Dock item shows its tags', () {
    final item = BookOrbitMapper.dockItem({
      'id': 4,
      'fileName': 'a.epub',
      'selectedMetadata': {
        'title': 'A',
        'tags': ['Dragons'],
      },
    });
    expect((item['media'] as Map)['tags'], ['Dragons']);
  });

  test('a Book Dock file keeps a match\'s tags and age group', () {
    final next = BookOrbitMapper.dockMetadataPatch(
      {'title': 'A', 'tags': ['Old']},
      {
        'tags': ['Dragons'],
        'ageGroupId': 2,
      },
    );
    expect(next['tags'], ['Dragons']);
    expect(next['ageGroupId'], 2);
    expect(BookOrbitMapper.dockMetadataPatch({'tags': ['Old']}, {'title': 'B'})['tags'], ['Old']);
  });
}

void _tallScreen(WidgetTester tester) {
  tester.view.physicalSize = const Size(1200, 5000);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
}

class _MatchApi extends BookOrbitApiService {
  _MatchApi({this.results, this.translations = const [], this.failAdd = false})
      : super(baseUrl: 'http://orbit.test', token: '', httpClient: MockClient(_handle)) {
    _current = this;
  }

  final List<MatchCandidate>? results;
  final List<Map<String, dynamic>> translations;
  final bool failAdd;
  final added = <(String, String)>[];
  final savedTranslations = <Map<String, dynamic>>[];
  static _MatchApi? _current;

  static Future<http.Response> _handle(http.Request req) async {
    final api = _current!;
    switch ((req.method, req.url.path)) {
      case ('GET', '/api/v1/genre-policy'):
        return http.Response(
            jsonEncode({
              'enabled': true,
              'fromLists': true,
              'genres': ['Fantasy', 'Romance'],
              'tags': ['Dragons', 'Found Family', 'Cozy'],
            }),
            200);
      case ('GET', '/api/v1/auth/me'):
        return http.Response(
            jsonEncode({
              'permissions': ['manage_metadata_config'],
              'isSuperuser': false,
            }),
            200);
      case ('GET', '/api/v1/age-groups'):
        return http.Response(
            jsonEncode([
              {'id': 1, 'name': 'Middle Grade', 'position': 0},
              {'id': 2, 'name': 'Young Adult', 'position': 1},
            ]),
            200);
      case ('GET', '/api/v1/taxonomy-lists'):
        return http.Response(
            jsonEncode({
              'enabled': true,
              'ageGroups': ['Middle Grade', 'Young Adult'],
              'words': [
                {'id': 1, 'name': 'Fantasy', 'kind': 'genre'},
                {'id': 2, 'name': 'Romance', 'kind': 'genre'},
                {'id': 3, 'name': 'Dragons', 'kind': 'tag'},
                {'id': 4, 'name': 'Found Family', 'kind': 'tag'},
                {'id': 5, 'name': 'Cozy', 'kind': 'tag'},
              ],
              'translations': api.translations,
            }),
            200);
      case ('POST', '/api/v1/taxonomy-lists/words'):
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        if (api.failAdd) return http.Response(jsonEncode({'message': 'Already on a list'}), 409);
        api.added.add((body['name'] as String, body['kind'] as String));
        return http.Response(jsonEncode({'id': 9, 'name': body['name'], 'kind': body['kind']}), 201);
      case ('PUT', '/api/v1/taxonomy-lists/translations'):
        final body = jsonDecode(req.body) as Map<String, dynamic>;
        api.savedTranslations.add(body);
        return http.Response(jsonEncode({'id': 20 + api.savedTranslations.length, ...body}), 200);
    }
    return http.Response('{}', 200);
  }

  @override
  Future<List<Map<String, String>>?> bookMatchProviders() async => [
        {'key': 'hardcover', 'label': 'Hardcover'},
        {'key': 'goodreads', 'label': 'Goodreads'},
      ];

  @override
  Stream<MatchSearchEvent> searchMatches(
    String itemId, {
    String? title,
    String? author,
    String? isbn,
    bool? isAudiobook,
    String? mediaKind,
    List<String>? mediaKinds,
  }) {
    final own = results;
    if (own != null) return Stream.fromIterable([for (final c in own) MatchSearchEvent.result(c)]);
    return Stream.fromIterable([
      MatchSearchEvent.result(_result('hardcover', 'hc-1',
          genres: ['Fantasy', 'Romance', 'Dragons', 'Young Adult', 'Vampires'], tags: ['Found Family'])),
      MatchSearchEvent.result(_result('goodreads', 'gr-1', genres: ['Romance', 'Dragons'])),
    ]);
  }
}
