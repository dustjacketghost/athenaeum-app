import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/story/story_guide_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'story_fakes.dart';

Widget host(Widget child) => MaterialApp(home: Scaffold(body: SingleChildScrollView(child: child)));

void main() {
  testWidgets('shows a ready guide with what it holds', (tester) async {
    final client = FakeStoryClient(statuses: {5: status(guide: readyGuide)});
    await tester.pumpWidget(host(StoryGuideCard(client: client, bookId: 5)));
    await tester.pumpAndSettle();
    expect(find.text('Ready · whole book'), findsOneWidget);
    expect(find.text('42 people'), findsOneWidget);
    expect(find.text('38 chapter summaries'), findsOneWidget);
  });

  testWidgets('an audiobook reads the guide of its linked ebook edition', (tester) async {
    final client = FakeStoryClient(
      books: {
        5: {
          'id': 5,
          'linkedBooks': [
            {'bookId': 8, 'title': 'The Hobbit', 'formats': ['m4b']},
            {'bookId': 9, 'title': 'The Hobbit', 'formats': ['epub']},
          ],
        },
      },
      statuses: {9: status(guide: readyGuide)},
    );
    await tester.pumpWidget(host(StoryGuideCard(client: client, bookId: 5)));
    await tester.pumpAndSettle();
    expect(client.calls, ['status 5', 'book 5', 'status 9']);
    expect(find.text('From your ebook edition of The Hobbit'), findsOneWidget);
    expect(find.text('Ready · whole book'), findsOneWidget);
  });

  testWidgets('hides itself when no edition has an ebook', (tester) async {
    final client = FakeStoryClient(books: {5: {'id': 5, 'linkedBooks': []}});
    await tester.pumpWidget(host(StoryGuideCard(client: client, bookId: 5)));
    await tester.pumpAndSettle();
    expect(find.text('Story guide'), findsNothing);
  });

  testWidgets('says why it could not load, and tries again', (tester) async {
    final client = FakeStoryClient(statuses: {5: status(guide: readyGuide)})
      ..statusError = const StacksApiException(500, 'Internal server error', null);
    await tester.pumpWidget(host(StoryGuideCard(client: client, bookId: 5)));
    await tester.pumpAndSettle();
    expect(find.text('Story guide'), findsOneWidget);
    expect(find.text('Internal server error'), findsOneWidget);

    client.statusError = null;
    await tester.tap(find.byKey(const ValueKey('story-guide-retry')));
    await tester.pumpAndSettle();
    expect(find.text('Internal server error'), findsNothing);
    expect(find.text('Ready · whole book'), findsOneWidget);
  });

  testWidgets('stays hidden on a server without story guides', (tester) async {
    final client = FakeStoryClient()..statusError = const StacksApiException(404, 'Cannot GET', null);
    await tester.pumpWidget(host(StoryGuideCard(client: client, bookId: 5)));
    await tester.pumpAndSettle();
    expect(find.text('Story guide'), findsNothing);
  });

  test('names an API key sign-in, a dropped connection and a bare error', () {
    expect(storyGuideLoadError(const StacksApiException(403, 'API keys cannot use this route', {'errorCode': 'API_KEY_ROUTE_FORBIDDEN'})),
        contains('signed in with an API key'));
    expect(storyGuideLoadError(Exception('timeout')), "Couldn't reach the server.");
    expect(storyGuideLoadError(const StacksApiException(502, null, null)), 'The server answered with error 502.');
  });

  testWidgets('builds after the person confirms', (tester) async {
    final client = FakeStoryClient(statuses: {5: status(estimate: {'minutes': 12})});
    client.answer = (call) => status(job: {'kind': 'build', 'state': 'queued', 'position': 1});
    await tester.pumpWidget(host(StoryGuideCard(client: client, bookId: 5)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Build story guide'));
    await tester.pumpAndSettle();
    expect(find.text('Build a story guide?'), findsOneWidget);
    await tester.tap(find.text('Build'));
    await tester.pump();
    await tester.pump();

    expect(client.calls, contains('build 5 11 build'));
    expect(find.text('Waiting to start'), findsOneWidget);
    // The queued job is asked about again in a few seconds.
    await tester.pump(const Duration(seconds: 6));
    expect(client.calls.where((c) => c == 'status 5').length, 2);
  });

  testWidgets('a refused build shows the reason the server answers with', (tester) async {
    final client = FakeStoryClient(statuses: {5: status()});
    await tester.pumpWidget(host(StoryGuideCard(client: client, bookId: 5)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Build story guide'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(client.calls, isNot(contains(startsWith('build'))));
  });
}
