import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/story/series_recap.dart';
import 'package:absorb/stacks/story/series_recap_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'story_fakes.dart';

Map<String, dynamic> recapAnswer({bool canWrite = true, bool recapped = true}) => {
  'canWrite': canWrite,
  'series': [
    {
      'seriesId': 7,
      'seriesName': 'The Stormlight Archive',
      'seriesIndex': '3',
      'earlier': [
        {'bookId': 1, 'title': 'The Way of Kings', 'seriesIndex': '1', 'hasGuide': false, 'recap': null},
        {
          'bookId': 2,
          'title': 'Words of Radiance',
          'seriesIndex': '2.0',
          'hasGuide': true,
          'recap': !recapped
              ? null
              : {
                  'text':
                      'Kaladin takes up his oath.\n\nShallan reaches the Shattered Plains.\n\nWhere things stand:\n- Dalinar leads the coalition\n- Szeth serves a new master',
                  'writtenAt': '2026-12-06T12:00:00Z',
                  'outdated': false,
                },
        },
      ],
    },
  ],
};

Widget host(Widget child) => MaterialApp(
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

void main() {
  group('recapParts', () {
    test('splits story paragraphs from where things stand', () {
      final parts = recapParts('One line\ncontinues.\n\nTwo.\n\nWhere things stand:\n- First\n  carries on\n* Second');
      expect(parts.paragraphs, ['One line continues.', 'Two.']);
      expect(parts.standing, ['First carries on', 'Second']);
    });

    test('a recap without the closing list is all story', () {
      expect(recapParts('Just a story.').standing, isEmpty);
    });
  });

  test('numbers books like the web does', () {
    expect(SeriesRecapBook(bookId: 1, seriesIndex: '2.0').numberLabel, 'Book 2');
    expect(SeriesRecapBook(bookId: 1, seriesIndex: '2.5').numberLabel, 'Book 2.5');
    expect(SeriesRecapBook(bookId: 1).numberLabel, isNull);
  });

  test('chapter summaries take their chapter titles', () {
    final chapters = chapterSummaries({
      'guide': {
        'sections': [
          {'s': 3, 'title': 'Stormblessed'},
        ],
        'summaries': [
          {
            'through': {'s': 3, 'end': true},
            'text': ' Kaladin falls. ',
          },
          {
            'through': {'s': 4, 'end': true},
            'text': 'Shallan sails.',
          },
          {
            'through': {'s': 5, 'end': true},
            'text': '  ',
          },
        ],
      },
    });
    expect(chapters.map((c) => c.title), ['Stormblessed', null]);
    expect(chapters.map((c) => c.text), ['Kaladin falls.', 'Shallan sails.']);
  });

  testWidgets('shows nothing for a first book or a book in no series', (tester) async {
    await tester.pumpWidget(host(SeriesRecapCard(client: FakeStoryClient(), bookId: 3)));
    await tester.pumpAndSettle();
    expect(find.textContaining('Previously'), findsNothing);
  });

  testWidgets('opens the recap of the book just before, newest first', (tester) async {
    final client = FakeStoryClient(recaps: {3: recapAnswer()});
    await tester.pumpWidget(host(SeriesRecapCard(client: client, bookId: 3)));
    await tester.pumpAndSettle();

    expect(find.text('Previously in The Stormlight Archive'), findsOneWidget);
    expect(find.text('Kaladin takes up his oath.'), findsOneWidget);
    expect(find.text('Dalinar leads the coalition'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Words of Radiance')).dy,
      lessThan(tester.getTopLeft(find.text('The Way of Kings')).dy),
    );
    expect(find.textContaining('No story guide yet'), findsNothing);

    await tester.tap(find.text('The Way of Kings'));
    await tester.pumpAndSettle();
    expect(find.textContaining('No story guide yet'), findsOneWidget);
  });

  testWidgets('writes a missing recap and shows it', (tester) async {
    final answer = recapAnswer(recapped: false);
    final client = FakeStoryClient(recaps: {3: answer});
    await tester.pumpWidget(host(SeriesRecapCard(client: client, bookId: 3)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Write recap'));
    await tester.pumpAndSettle();
    expect(client.calls, contains('write 2'));
    expect(find.text('Fresh recap of 2.'), findsOneWidget);
  });

  testWidgets('a reader who cannot write is told who can', (tester) async {
    final answer = recapAnswer(canWrite: false, recapped: false);
    await tester.pumpWidget(host(SeriesRecapCard(client: FakeStoryClient(recaps: {3: answer}), bookId: 3)));
    await tester.pumpAndSettle();
    expect(find.text('Write recap'), findsNothing);
    expect(find.textContaining('Someone who can build story guides'), findsOneWidget);
  });

  testWidgets('a failed write shows the server reason', (tester) async {
    final answer = recapAnswer(recapped: false);
    final client = FakeStoryClient(recaps: {3: answer})
      ..writeError = const StacksApiException(503, 'No AI provider is set up.', null);
    await tester.pumpWidget(host(SeriesRecapCard(client: client, bookId: 3)));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Write recap'));
    await tester.pumpAndSettle();
    expect(find.text('No AI provider is set up.'), findsOneWidget);
  });

  testWidgets('loads chapter by chapter only when asked', (tester) async {
    final client = FakeStoryClient(
      recaps: {3: recapAnswer()},
      contents: {
        2: {
          'guide': {
            'sections': [
              {'s': 1, 'title': 'Prologue'},
            ],
            'summaries': [
              {
                'through': {'s': 1, 'end': true},
                'text': 'An assassin in white.',
              },
            ],
          },
        },
      },
    );
    await tester.pumpWidget(host(SeriesRecapCard(client: client, bookId: 3)));
    await tester.pumpAndSettle();
    expect(client.calls, isNot(contains('content 2')));

    await tester.tap(find.text('Chapter by chapter'));
    await tester.pumpAndSettle();
    expect(client.calls, contains('content 2'));
    expect(find.text('Prologue'), findsOneWidget);
    expect(find.text('An assassin in white.'), findsOneWidget);
  });
}
