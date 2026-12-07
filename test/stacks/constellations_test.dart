import 'package:absorb/stacks/story/constellations.dart';
import 'package:absorb/stacks/story/constellations_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'constellations_fixture.dart';
import 'story_fakes.dart';

class MemoryProgressStore implements StoryProgressStore {
  final Map<int, StoryProgress?> saved = {};
  MemoryProgressStore([Map<int, StoryProgress?> initial = const {}]) {
    saved.addAll(initial);
  }
  @override
  Future<StoryProgress?> read(int bookId) async => saved[bookId];
  @override
  Future<void> write(int bookId, StoryProgress? progress) async => saved[bookId] = progress;
}

Connection _connection(String type, bool outgoing, String other, {bool symmetric = false}) => Connection(
  key: 'k',
  otherKey: 'o',
  otherName: other,
  type: type,
  outgoing: outgoing,
  symmetric: symmetric,
  label: type.replaceAll('_', ' '),
  count: 1,
  groupOrder: 0,
);

EntityView _named(String name, [List<String> aliases = const []]) => EntityView(
  key: name,
  name: name,
  kind: 'character',
  aliases: aliases,
  note: null,
  lines: const [],
  firstAt: 0,
  weight: 0,
);

void main() {
  test('offers titled sections and numbers them', () {
    final options = chapterOptions(testGuide);
    expect(options.map((o) => (o.s, o.title, o.number)), [
      (1, 'Chapter 1', 1),
      (2, 'Chapter 2', 2),
      (3, 'Chapter 3', 3),
    ]);
  });

  group('constellationAt', () {
    test('shows only what the reader has met after chapter 1', () {
      final view = constellationAt(testGuide, const StoryProgress.upTo(1));
      expect(view.characters.map((c) => c.name).toList()..sort(), ['Mara Vell', 'the Ferryman', 'the old keeper']);
      final mara = view.characters.firstWhere((c) => c.key == 'mara');
      expect(mara.note, 'Mara left home.');
      expect(mara.lines, ['A farm girl']);
      expect(mara.connections.map((c) => (c.type, c.otherName, c.outgoing)), [('teaches', 'the old keeper', false)]);
      expect(view.others.map((g) => g.$1), ['place']);
      expect(view.others.single.$2.map((e) => e.name), ['Corrin']);
      expect(view.chapters.map((c) => c.text), ['Mara arrives.']);
    });

    test('reveals a real name once the reader reaches it, keeping the earlier one as another name', () {
      final ilse = constellationAt(
        testGuide,
        const StoryProgress.upTo(2),
      ).characters.firstWhere((c) => c.key == 'ilse');
      expect(ilse.name, 'Ilse Dunmore');
      expect(ilse.aliases, ['the old keeper']);
    });

    test('keeps a disguise separate until the book merges it', () {
      expect(
        constellationAt(testGuide, const StoryProgress.upTo(2)).characters.map((c) => c.key),
        contains('ferryman'),
      );
      final after = constellationAt(testGuide, const StoryProgress.upTo(3)).characters;
      expect(after.map((c) => c.key), isNot(contains('ferryman')));
      expect(after.firstWhere((c) => c.key == 'tomas').aliases, ['the Ferryman']);
    });

    test('shows everything for the whole book and puts the most connected first', () {
      final view = constellationAt(testGuide, const StoryProgress.all());
      expect(view.characters.first.key, 'mara');
      expect(view.chapters, hasLength(3));
      expect(view.characters.first.connections.map((c) => c.type), ['friend_of', 'teaches', 'lives_at']);
    });
  });

  test('finds a character by any name they go by, ignoring case and accents', () {
    expect(matchesName(_named('Ilse Dunmore', ['the old keeper']), 'OLD'), isTrue);
    expect(matchesName(_named('Zoë'), 'zoe'), isTrue);
    expect(matchesName(_named('Mara'), 'tom'), isFalse);
  });

  test('places connected characters inside the frame, once per pair, the same every time', () {
    final characters = constellationAt(testGuide, const StoryProgress.all()).characters;
    final map = constellationMap(characters);
    expect(map.nodes.map((n) => n.key).toList()..sort(), ['ilse', 'mara', 'tomas']);
    expect(map.edges, hasLength(2));
    for (final node in map.nodes) {
      expect(node.x, inInclusiveRange(60, 580));
      expect(node.y, inInclusiveRange(30, 390));
    }
    final again = constellationMap(characters);
    expect(again.nodes.map((n) => (n.x, n.y)), map.nodes.map((n) => (n.x, n.y)));
  });

  test('reads ties from each side', () {
    expect(_connection('teaches', true, 'Mara').text, 'Teaches Mara');
    expect(_connection('teaches', false, 'Ilse').text, 'Taught by Ilse');
    expect(_connection('friend_of', false, 'Tomas', symmetric: true).text, 'Friend of Tomas');
    expect(_connection('sworn_to', true, 'the Crown').text, 'Sworn to the Crown');
    expect(_connection('sworn_to', false, 'Oren').text, 'Oren: sworn to');
  });

  group('screen', () {
    FakeStoryClient client() => FakeStoryClient(
      contents: {
        5: {'bookId': 5, 'fileId': 1, 'guide': testGuide},
      },
    );

    testWidgets('asks for a chapter first, then shows only what was met by then', (tester) async {
      final store = MemoryProgressStore();
      await tester.pumpWidget(
        MaterialApp(
          home: ConstellationsScreen(client: client(), bookId: 5, store: store),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('Pick the last chapter'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('constellations-progress')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chapter 1').last);
      await tester.pumpAndSettle();

      expect(store.saved[5], const StoryProgress.upTo(1));
      expect(find.text('the old keeper'), findsOneWidget);
      expect(find.text('Ilse Dunmore'), findsNothing);
      expect(find.text('Tomas Reed'), findsNothing);
    });

    testWidgets('remembers the chapter and searches by name', (tester) async {
      final store = MemoryProgressStore({5: const StoryProgress.all()});
      await tester.pumpWidget(
        MaterialApp(
          home: ConstellationsScreen(client: client(), bookId: 5, store: store),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('The whole book (spoilers)'), findsOneWidget);
      expect(find.text('Mara Vell'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'ferry');
      await tester.pumpAndSettle();
      expect(find.text('Tomas Reed'), findsOneWidget);
      expect(find.text('Mara Vell'), findsNothing);
    });

    testWidgets('shows chapters and places in their tabs', (tester) async {
      final store = MemoryProgressStore({5: const StoryProgress.upTo(2)});
      await tester.pumpWidget(
        MaterialApp(
          home: ConstellationsScreen(client: client(), bookId: 5, store: store),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Chapters'));
      await tester.pumpAndSettle();
      expect(find.text('She meets Tomas.'), findsOneWidget);
      expect(find.text('Ilse is lost.'), findsNothing);
      await tester.tap(find.text('Places & more'));
      await tester.pumpAndSettle();
      expect(find.text('Corrin'), findsOneWidget);
    });

    testWidgets('a tap on a star shows who it is', (tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final store = MemoryProgressStore({5: const StoryProgress.all()});
      await tester.pumpWidget(
        MaterialApp(
          home: ConstellationsScreen(client: client(), bookId: 5, store: store),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('Map'));
      await tester.pumpAndSettle();

      final map = constellationMap(
        constellationAt(testGuide, const StoryProgress.all()).characters,
        width: 640,
        height: 520,
      );
      final mara = map.nodes.firstWhere((n) => n.key == 'mara');
      final box = tester.getRect(find.byKey(const ValueKey('constellations-map')));
      final scale = box.width / 640;
      await tester.tapAt(box.topLeft + Offset(mara.x, mara.y) * scale);
      await tester.pumpAndSettle();
      expect(find.text('Mara held the light.'), findsOneWidget);
    });

    testWidgets('a book with no guide says so', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: ConstellationsScreen(
            client: FakeStoryClient()..contentError = 404,
            bookId: 9,
            store: MemoryProgressStore(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('no story guide yet'), findsOneWidget);
    });
  });
}
