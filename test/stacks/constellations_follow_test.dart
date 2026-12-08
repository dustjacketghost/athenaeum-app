import 'dart:async';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/story/constellations.dart';
import 'package:absorb/stacks/story/constellations_follow.dart';
import 'package:absorb/stacks/story/constellations_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'constellations_fixture.dart';
import 'constellations_test.dart' show MemoryProgressStore;
import 'story_fakes.dart';

class FakeFollow {
  bool on;
  ListeningSection answer;
  final List<int> asked = [];
  FakeFollow({this.on = false, this.answer = (section: 2, problem: null)});

  ListeningFollow get follow => ListeningFollow(
        find: (fileId) async {
          asked.add(fileId);
          return answer;
        },
        isOn: () async => on,
        setOn: (v) async => on = v,
      );
}

FakeStoryClient _client() => FakeStoryClient(contents: {
      5: {'bookId': 5, 'fileId': 77, 'guide': testGuide},
    });

Future<void> _pump(WidgetTester tester, MemoryProgressStore store, FakeFollow follow) async {
  await tester.pumpWidget(MaterialApp(
    home: ConstellationsScreen(client: _client(), bookId: 5, store: store, follow: follow.follow),
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('lastFinishedBefore leaves out the chapter being heard', () {
    const options = [ChapterOption(1, 'One', 1), ChapterOption(2, 'Two', 2), ChapterOption(3, 'Three', 3)];
    expect(lastFinishedBefore(options, 3)?.s, 2);
    expect(lastFinishedBefore(options, 9)?.s, 3);
    expect(lastFinishedBefore(options, 1), isNull);
  });

  test('prefs follow is kept per book', () async {
    SharedPreferences.setMockInitialValues({});
    final follow = ListeningFollow.prefs(5, (_) async => (section: 1, problem: null));
    expect(await follow.isOn(), isFalse);
    await follow.setOn(true);
    expect(await follow.isOn(), isTrue);
    expect(await ListeningFollow.prefs(6, (_) async => (section: 1, problem: null)).isOn(), isFalse);
    await follow.setOn(false);
    expect(await follow.isOn(), isFalse);
  });

  testWidgets('Follow my audiobook moves to the chapter finished before the spot', (tester) async {
    final store = MemoryProgressStore();
    final follow = FakeFollow();
    await _pump(tester, store, follow);
    expect(follow.asked, isEmpty);

    await tester.tap(find.text('Follow my audiobook'));
    await tester.pumpAndSettle();
    expect(follow.asked, [77]);
    expect(follow.on, isTrue);
    expect(store.saved[5], const StoryProgress.upTo(1));
    expect(find.text('Following your audiobook'), findsOneWidget);
    expect(find.text('the old keeper'), findsOneWidget);
    expect(find.text('Ilse Dunmore'), findsNothing);

    await tester.tap(find.text('Stop'));
    await tester.pumpAndSettle();
    expect(follow.on, isFalse);
    expect(find.text('Follow my audiobook'), findsOneWidget);
  });

  testWidgets('keeps following each time it opens, until a chapter is picked by hand', (tester) async {
    final store = MemoryProgressStore();
    final follow = FakeFollow(on: true, answer: (section: 3, problem: null));
    await _pump(tester, store, follow);
    expect(follow.asked, [77]);
    expect(store.saved[5], const StoryProgress.upTo(2));

    await tester.tap(find.byKey(const ValueKey('constellations-progress')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Chapter 1').last);
    await tester.pumpAndSettle();
    expect(follow.on, isFalse);
    expect(store.saved[5], const StoryProgress.upTo(1));
  });

  testWidgets('says why it cannot follow, and when nothing is finished yet', (tester) async {
    final store = MemoryProgressStore();
    final follow = FakeFollow(answer: (section: null, problem: 'No EPUB here.'));
    await _pump(tester, store, follow);
    await tester.tap(find.text('Follow my audiobook'));
    await tester.pumpAndSettle();
    expect(find.text('No EPUB here.'), findsOneWidget);
    expect(follow.on, isFalse);

    follow.answer = (section: 0, problem: null);
    await tester.tap(find.text('Follow my audiobook'));
    await tester.pumpAndSettle();
    expect(find.textContaining('still in the first chapter'), findsOneWidget);
    expect(follow.on, isTrue);
    expect(store.saved[5], isNull);
  });
  testWidgets('shows that it is looking while it finds the spot', (tester) async {
    final store = MemoryProgressStore();
    final found = Completer<ListeningSection>();
    final follow = ListeningFollow(find: (_) => found.future, isOn: () async => false, setOn: (_) async {});
    await tester.pumpWidget(MaterialApp(
      home: ConstellationsScreen(client: _client(), bookId: 5, store: store, follow: follow),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Follow my audiobook'));
    await tester.pump();
    expect(find.text('Finding where you are in the audiobook...'), findsOneWidget);
    found.complete((section: null, problem: 'No EPUB here.'));
    await tester.pumpAndSettle();
    expect(find.text('No EPUB here.'), findsOneWidget);
  });
  testWidgets('offers to follow the audiobook only on a BookOrbit server', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
    final ctx = tester.element(find.byType(Scaffold));
    showConstellations(ctx, null, client: _client(), bookId: 5, title: 'Harbour');
    await tester.pumpAndSettle();
    expect(find.text('Follow my audiobook'), findsNothing);

    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();
    final api = BookOrbitApiService(
        baseUrl: 'http://orbit.test', token: '', httpClient: MockClient((_) async => http.Response('{}', 404)));
    showConstellations(ctx, api, client: _client(), bookId: 5, title: 'Harbour');
    await tester.pumpAndSettle();
    expect(find.text('Follow my audiobook'), findsOneWidget);
  });
}
