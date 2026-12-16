import 'dart:convert';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/server_backend.dart';
import 'package:absorb/widgets/edit_metadata_sheet.dart';
import 'package:provider/provider.dart';
import 'package:absorb/stacks/taxonomy/age_group_chooser.dart';
import 'package:absorb/stacks/taxonomy/age_groups.dart';
import 'package:absorb/stacks/taxonomy/taxonomy_lists.dart';
import 'package:absorb/stacks/taxonomy/taxonomy_picker_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const _policy = {
  'enabled': true,
  'fromLists': true,
  'genres': ['Romance', 'Fantasy', 'Mystery'],
  'tags': ['Found Family', 'Dragons', 'Enemies to Lovers', 'Cozy'],
  'tagGroups': {'Dragons': 'Creatures & magic', 'Enemies to Lovers': 'Romance tropes', 'Found Family': 'Themes'},
};

class _EditorApi extends BookOrbitApiService {
  _EditorApi({required bool listsOn})
      : super(
          baseUrl: 'http://orbit.test',
          token: '',
          httpClient: MockClient((req) async {
            switch (req.url.path) {
              case '/api/v1/genre-policy':
                return http.Response(jsonEncode(listsOn ? _policy : {'enabled': false, 'genres': []}), 200);
              case '/api/v1/age-groups':
                return http.Response(
                    jsonEncode([
                      {'id': 1, 'name': 'Middle Grade', 'ages': '8-12', 'position': 0},
                      {'id': 2, 'name': 'Young Adult', 'ages': '12-18', 'position': 1},
                    ]),
                    200);
              case '/api/v1/auth/me':
                return http.Response(jsonEncode({'permissions': <String>[], 'isSuperuser': false}), 200);
            }
            return http.Response('{}', 200);
          }),
        );

  final saved = <(Map<String, dynamic>, List<String>?)>[];
  final results = <bool>[];

  @override
  Future<bool> updateItemMedia(String itemId, Map<String, dynamic> media, {List<String>? tags}) async {
    saved.add((media, tags));
    return results.isEmpty ? true : results.removeAt(0);
  }
}

class _SignedInAuth extends AuthProvider {
  _SignedInAuth(this.api);
  final ApiService api;

  @override
  ApiService? get apiService => api;
}

void main() {
  group('GenreTagLists', () {
    test('reads the policy, A to Z', () {
      final lists = GenreTagLists.fromJson(_policy);
      expect(lists.fromLists, isTrue);
      expect(lists.genres, ['Fantasy', 'Mystery', 'Romance']);
      expect(lists.tags, ['Cozy', 'Dragons', 'Enemies to Lovers', 'Found Family']);
      expect(lists.holds(' found  family '), isTrue);
      expect(lists.holds('Vampires'), isFalse);
    });

    test('lists that are off offer no picker', () {
      expect(GenreTagLists.fromJson({'enabled': true, 'genres': ['Romance']}).fromLists, isFalse);
      expect(GenreTagLists.fromJson(const {}).genres, isEmpty);
    });

    test('a new word joins its list in order', () {
      final lists = GenreTagLists.fromJson(_policy).withWord('Horror', 'genre').withWord('Ballet', 'tag');
      expect(lists.genres, ['Fantasy', 'Horror', 'Mystery', 'Romance']);
      expect(lists.tags.first, 'Ballet');
    });
  });

  group('picker helpers', () {
    test('groups tags in the website order, ungrouped last', () {
      final lists = GenreTagLists.fromJson(_policy);
      final groups = groupTags(lists.tags, lists.tagGroups);
      expect(groups.map((g) => g.name), ['Romance tropes', 'Creatures & magic', 'Themes', null]);
      expect(groups.last.tags, ['Cozy']);
    });

    test('unknown groups follow the starting ones A to Z', () {
      expect(['Zebra', 'Themes', 'Apple', 'Romance tropes']..sort(compareGroups),
          ['Romance tropes', 'Themes', 'Apple', 'Zebra']);
    });

    test('toggling ignores case and spaces', () {
      expect(toggleWord(['Romance', 'Fantasy'], 'romance'), ['Fantasy']);
      expect(toggleWord(['Fantasy'], 'Romance'), ['Fantasy', 'Romance']);
      expect(splitWords(' Romance , ,Fantasy '), ['Romance', 'Fantasy']);
      expect(joinWords(['A', 'B']), 'A, B');
    });
  });

  group('picker sheet', () {
    Future<List<(List<String>, List<String>)>> open(
      WidgetTester tester, {
      List<String> genres = const [],
      List<String> tags = const [],
      AddListWord? addWord,
    }) async {
      final changes = <(List<String>, List<String>)>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showTaxonomyPicker(
                context,
                lists: GenreTagLists.fromJson(_policy),
                genres: genres,
                tags: tags,
                onChanged: (g, t) => changes.add((g, t)),
                addWord: addWord,
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      return changes;
    }

    testWidgets('shows genres and grouped tags, and ticks go straight to the editor', (tester) async {
      final changes = await open(tester, genres: ['Romance'], tags: const []);
      expect(find.text('Genres & tags'), findsOneWidget);
      expect(find.text('ROMANCE TROPES'), findsOneWidget);
      expect(find.text('OTHER TAGS'), findsOneWidget);
      expect(find.textContaining('1 genre and 0 tags chosen'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('picker-word-Fantasy')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('picker-word-Romance')));
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('picker-word-Dragons')));
      await tester.pump();
      expect(changes.last.$1, ['Fantasy']);
      expect(changes.last.$2, ['Dragons']);
      expect(find.textContaining('1 genre and 1 tag chosen'), findsOneWidget);
    });

    testWidgets('search narrows the words', (tester) async {
      await open(tester);
      await tester.enterText(find.byKey(const Key('taxonomyPickerSearch')), 'drag');
      await tester.pump();
      expect(find.byKey(const ValueKey('picker-word-Dragons')), findsOneWidget);
      expect(find.byKey(const ValueKey('picker-word-Cozy')), findsNothing);
      expect(find.byKey(const ValueKey('picker-word-Romance')), findsNothing);
    });

    testWidgets('words not on the lists can be taken off the book', (tester) async {
      final changes = await open(tester, genres: ['Young Adult', 'Romance'], tags: ['LGBT']);
      expect(find.text('On this book, not on your lists:'), findsOneWidget);
      await tester.tap(find.byTooltip('Remove Young Adult'));
      await tester.pump();
      expect(changes.last.$1, ['Romance']);
      expect(changes.last.$2, ['LGBT']);
    });

    testWidgets('a tag word typed into Genres still counts as off the genre list', (tester) async {
      final changes = await open(tester, genres: ['Cozy']);
      await tester.tap(find.byTooltip('Remove Cozy'));
      await tester.pump();
      expect(changes.last.$1, isEmpty);
    });

    testWidgets('screen readers can toggle a word', (tester) async {
      final handle = tester.ensureSemantics();
      final changes = await open(tester);
      final node = tester.getSemantics(find.byKey(const ValueKey('picker-word-Fantasy')));
      tester.binding.pipelineOwner.semanticsOwner!.performAction(node.id, SemanticsAction.tap);
      await tester.pump();
      expect(changes.last.$1, ['Fantasy']);
      handle.dispose();
    });

    testWidgets('a new word can be added to a list and ticked', (tester) async {
      final added = <String>[];
      final changes = await open(tester, addWord: (name, kind) async {
        added.add('$kind:$name');
        return name;
      });
      await tester.enterText(find.byKey(const Key('taxonomyPickerSearch')), 'Vampires');
      await tester.pump();
      expect(find.text('"Vampires" isn\'t on your lists.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('taxonomyPickerAddTag')));
      await tester.pumpAndSettle();
      expect(added, ['tag:Vampires']);
      expect(changes.last.$2, ['Vampires']);
      expect(find.textContaining('0 genres and 1 tag chosen'), findsOneWidget);
      expect(find.text('"Vampires" isn\'t on your lists.'), findsNothing);
    });

    testWidgets('without list rights there are no add buttons', (tester) async {
      await open(tester);
      await tester.enterText(find.byKey(const Key('taxonomyPickerSearch')), 'Vampires');
      await tester.pump();
      expect(find.byKey(const Key('taxonomyPickerAddTag')), findsNothing);
    });

    testWidgets('Done closes the sheet', (tester) async {
      await open(tester);
      await tester.tap(find.byKey(const Key('taxonomyPickerDone')));
      await tester.pumpAndSettle();
      expect(find.text('Genres & tags'), findsNothing);
    });
  });

  group('age group chooser', () {
    setUp(() => AgeGroupMemory.reset(const [
          AgeGroup(id: 1, name: 'Middle Grade', ages: '8-12', position: 0),
          AgeGroup(id: 2, name: 'Young Adult', ages: '12-18', position: 1),
        ]));
    tearDown(AgeGroupMemory.reset);

    testWidgets('picks one age group or none', (tester) async {
      final picked = <int?>[];
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: AgeGroupChooser(value: 1, onChanged: picked.add)),
      ));
      expect(find.text('Middle Grade (8-12)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('age-group-choice-2')));
      await tester.tap(find.byKey(const ValueKey('age-group-choice-none')));
      expect(picked, [2, null]);
    });

    testWidgets('shows nothing before the list loads', (tester) async {
      AgeGroupMemory.reset();
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: AgeGroupChooser(value: null, onChanged: (_) {})),
      ));
      expect(find.text('Age group'), findsNothing);
    });
  });

  group('server calls', () {
    Future<List<http.Request>> edit(Map<String, dynamic> metadata, {required Object? ageGroupNow}) async {
      final sent = <http.Request>[];
      final api = BookOrbitApiService(
        baseUrl: 'http://orbit.test',
        token: '',
        httpClient: MockClient((req) async {
          if (req.method != 'GET') sent.add(req);
          if (req.method == 'GET' && req.url.path == '/api/v1/books/7') {
            return http.Response(jsonEncode({'id': 7, 'title': 'Wings', 'ageGroupId': ageGroupNow, 'files': []}), 200);
          }
          return http.Response(jsonEncode({'ageGroupId': metadata['ageGroupId']}), 200);
        }),
      );
      await api.updateItemMedia('7', metadata);
      return sent;
    }

    test('a changed age group saves through its own endpoint', () async {
      final sent = await edit({'ageGroupId': 2}, ageGroupNow: 1);
      expect(sent.map((r) => '${r.method} ${r.url.path}'), ['PUT /api/v1/books/7/age-group']);
      expect(jsonDecode(sent.single.body), {'ageGroupId': 2});
    });

    test('clearing it sends null', () async {
      final sent = await edit({'ageGroupId': null}, ageGroupNow: 3);
      expect(jsonDecode(sent.single.body), {'ageGroupId': null});
    });

    test('an unchanged or unsent age group sends nothing', () async {
      expect(await edit({'ageGroupId': 1}, ageGroupNow: 1), isEmpty);
      expect(await edit({'title': 'Wings'}, ageGroupNow: 1), isEmpty);
    });

    test('reads the lists and adds a word', () async {
      final calls = <String>[];
      final api = BookOrbitApiService(
        baseUrl: 'http://orbit.test',
        token: '',
        httpClient: MockClient((req) async {
          calls.add('${req.method} ${req.url.path} ${req.body}');
          if (req.url.path == '/api/v1/genre-policy') return http.Response(jsonEncode(_policy), 200);
          return http.Response(jsonEncode({'id': 9, 'name': 'Vampires', 'kind': 'tag'}), 201);
        }),
      );
      final lists = GenreTagLists.fromJson(await api.stacksGenrePolicy());
      expect(lists.genres, hasLength(3));
      expect(await api.stacksAddListWord('vampires', 'tag'), 'Vampires');
      expect(calls.last, 'POST /api/v1/taxonomy-lists/words {"name":"vampires","kind":"tag"}');
    });
  });

  group('metadata editor', () {
    Future<_EditorApi> pump(WidgetTester tester, {bool listsOn = true, bool dock = false}) async {
      ServerBackend.active = ServerBackend.bookorbit;
      AgeGroupMemory.reset();
      tester.view.physicalSize = const Size(400, 2600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final api = _EditorApi(listsOn: listsOn);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>(create: (_) => _SignedInAuth(api)),
          ChangeNotifierProvider<LibraryProvider>(create: (_) => LibraryProvider()),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: MetadataEditView(
              itemId: '7',
              bookTitle: 'Wings',
              metadata: const {'title': 'Wings', 'genres': ['Young Adult', 'Romance'], 'ageGroupId': 1},
              tags: const ['Dragons'],
              isBookDock: dock,
            ),
          ),
        ),
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      return api;
    }

    testWidgets('Browse opens the picker and its ticks fill the boxes', (tester) async {
      final api = await pump(tester);
      expect(find.byKey(const Key('browseGenresButton')), findsOneWidget);
      expect(find.byKey(const Key('browseTagsButton')), findsOneWidget);
      await tester.tap(find.byKey(const Key('browseGenresButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('picker-word-Fantasy')));
      await tester.tap(find.byKey(const ValueKey('picker-word-Romance')));
      await tester.tap(find.byKey(const Key('taxonomyPickerDone')));
      await tester.pumpAndSettle();
      expect(find.text('Young Adult, Fantasy'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('age-group-choice-2')));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(api.saved.single.$1['genres'], ['Young Adult', 'Fantasy']);
      expect(api.saved.single.$1['ageGroupId'], 2);
      expect(api.saved.single.$2, ['Dragons']);
    });

    testWidgets('an untouched age group is not sent', (tester) async {
      final api = await pump(tester);
      await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
      await tester.pump();
      await tester.pump(const Duration(seconds: 5));
      expect(api.saved.single.$1.containsKey('ageGroupId'), isFalse);
    });

    testWidgets('after a failed save the age group is sent again, even when switched back', (tester) async {
      final api = await pump(tester);
      Future<void> save() async {
        await tester.tap(find.widgetWithText(FilledButton, 'Save').last);
        await tester.pump();
        await tester.pump(const Duration(seconds: 5));
      }

      await tester.tap(find.byKey(const ValueKey('age-group-choice-2')));
      await tester.pump();
      api.results.add(false);
      await save();
      expect(api.saved.last.$1['ageGroupId'], 2);

      await tester.tap(find.byKey(const ValueKey('age-group-choice-1')));
      await tester.pump();
      await save();
      expect(api.saved.last.$1['ageGroupId'], 1);

      await save();
      expect(api.saved.last.$1.containsKey('ageGroupId'), isFalse);
    });

    testWidgets('no Browse while the lists are off', (tester) async {
      await pump(tester, listsOn: false);
      expect(find.byKey(const Key('browseGenresButton')), findsNothing);
      expect(find.text('Age group'), findsOneWidget);
    });

    testWidgets('Book Dock files get Browse but no age group', (tester) async {
      await pump(tester, dock: true);
      expect(find.byKey(const Key('browseGenresButton')), findsOneWidget);
      expect(find.text('Age group'), findsNothing);
    });
  });
}
