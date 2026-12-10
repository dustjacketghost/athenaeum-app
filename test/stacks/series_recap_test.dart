import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/story/series_recap.dart';
import 'package:absorb/stacks/story/series_recap_card.dart';
import 'package:flutter/gestures.dart';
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

  group('tappable names', () {
    SeriesRecapBook castBook(int id, String index, List<StoryCastMember> cast) =>
        SeriesRecapBook(bookId: id, seriesIndex: index, cast: cast);
    const tie = StoryCastTie(type: 'parent_of', outgoing: true, symmetric: false, label: 'parent of', otherName: 'Wren');

    test('merges a person across books, newest note, first book per tie', () {
      final people = mergeCasts([
        castBook(1, '1', [const StoryCastMember(name: 'Oren Hale', kind: 'character', aliases: ['Oren'], note: 'A captain', ties: [tie])]),
        castBook(2, '2', [
          const StoryCastMember(name: 'Oren', kind: 'character', note: 'A traitor', ties: [
            tie,
            StoryCastTie(type: 'enemy_of', outgoing: true, symmetric: true, label: 'enemy of', otherName: 'Mara'),
          ]),
        ]),
      ]);
      expect(people, hasLength(1));
      expect(people.single.note, 'A traitor');
      expect(people.single.bookId, 2);
      expect(people.single.ties.map((t) => '${t.text} ${t.bookNumber}'), ['Parent of Wren 1', 'Enemy of Mara 2']);
    });

    test('keeps a note with its own book and counts a tie once across merged names', () {
      final people = mergeCasts([
        castBook(1, '1', [
          const StoryCastMember(name: 'Oren', kind: 'character', note: 'A captain', ties: [tie]),
          const StoryCastMember(name: 'Wren', kind: 'character'),
        ]),
        castBook(2, '2', [
          const StoryCastMember(name: 'Oren', kind: 'character', ties: [
            StoryCastTie(type: 'parent_of', outgoing: true, symmetric: false, label: 'parent of', otherName: 'Wren Hale'),
          ]),
          const StoryCastMember(name: 'Wren Hale', kind: 'character', aliases: ['Wren']),
        ]),
      ]);
      final oren = people.firstWhere((p) => p.name == 'Oren');
      expect(oren.note, 'A captain');
      expect(oren.bookNumber, '1');
      expect(oren.latestBookNumber, '2');
      expect(oren.ties.map((t) => '${t.tie.otherName} ${t.bookNumber}'), ['Wren 1']);
    });

    test('keeps ties to two people who share a name apart', () {
      final people = mergeCasts([
        castBook(1, '1', const [
          StoryCastMember(name: 'Oren', kind: 'character', ties: [
            StoryCastTie(type: 'parent_of', outgoing: true, symmetric: false, label: 'parent of', otherName: 'Wren Hale'),
            StoryCastTie(type: 'parent_of', outgoing: true, symmetric: false, label: 'parent of', otherName: 'Wren'),
          ]),
          StoryCastMember(name: 'Wren Hale', kind: 'character', aliases: ['Wren']),
          StoryCastMember(name: 'Wren', kind: 'character'),
        ]),
      ]);
      final oren = people.firstWhere((p) => p.name == 'Oren');
      expect(oren.ties.map((t) => t.tie.otherName), ['Wren Hale', 'Wren']);
    });

    test('finds whole names, longest first, and leaves shared or short ones plain', () {
      final people = mergeCasts([
        castBook(1, '1', const [
          StoryCastMember(name: 'Oren Hale', kind: 'character', aliases: ['Oren', 'Al']),
          StoryCastMember(name: 'Mara', kind: 'character'),
          StoryCastMember(name: 'Wren', kind: 'character', aliases: ['Oren']),
        ]),
      ]);
      final segments = recapSegments("Mara's captain Oren Hale fled. Maraton, Oren and Al stayed.", people);
      expect(segments.where((s) => s.person != null).map((s) => s.text), ['Mara', 'Oren Hale']);
      expect(segments.map((s) => s.text).join(), "Mara's captain Oren Hale fled. Maraton, Oren and Al stayed.");
    });
  });

  group('the story so far', () {
    Map<String, dynamic> soFarAnswer({Map<String, dynamic>? storySoFar}) => {
          'canWrite': true,
          'series': [
            {
              'seriesId': 7,
              'seriesName': 'The Lantern Road',
              'seriesIndex': '3',
              'storySoFar': storySoFar,
              'earlier': [
                {
                  'bookId': 1,
                  'title': 'The Lantern Keeper',
                  'seriesIndex': '1',
                  'hasGuide': true,
                  'recap': {'text': 'Mara kept the light.', 'writtenAt': '2026-12-06T12:00:00Z', 'outdated': false},
                  'cast': [
                    {
                      'name': 'Mara',
                      'kind': 'character',
                      'aliases': [],
                      'note': 'Keeper of the last lighthouse.',
                      'ties': [
                        {'type': 'friend_of', 'outgoing': true, 'symmetric': true, 'label': 'friend of', 'otherName': 'Tomas'},
                      ],
                    },
                  ],
                },
                {'bookId': 2, 'title': 'The Salt Bridge', 'seriesIndex': '2', 'hasGuide': true, 'recap': null, 'cast': []},
              ],
            },
          ],
        };

    testWidgets('writes the missing book recap first, then the story so far', (tester) async {
      final client = FakeStoryClient(recaps: {3: soFarAnswer()});
      await tester.pumpWidget(host(SeriesRecapCard(client: client, bookId: 3)));
      await tester.pumpAndSettle();

      expect(find.text('BOOKS 1 TO 2'), findsOneWidget);
      await tester.tap(find.text('Write the story so far'));
      await tester.pumpAndSettle();

      expect(client.calls, containsAllInOrder(['write 2', 'so far 3 7']));
    });

    testWidgets('an old server shows no story so far', (tester) async {
      final answer = soFarAnswer();
      (answer['series'] as List).cast<Map<String, dynamic>>().single.remove('storySoFar');
      await tester.pumpWidget(host(SeriesRecapCard(client: FakeStoryClient(recaps: {3: answer}), bookId: 3)));
      await tester.pumpAndSettle();
      expect(find.text('The story so far'), findsNothing);
    });

    testWidgets('a name in the story so far opens who they are', (tester) async {
      final client = FakeStoryClient(recaps: {
        3: soFarAnswer(storySoFar: {
          'text': 'In The Lantern Keeper, Mara kept the light.\n\nWhere things stand:\n- Mara is heading north.',
          'writtenAt': '2026-12-10T10:00:00Z',
          'outdated': false,
          'bookCount': 2,
        }),
      });
      await tester.pumpWidget(host(SeriesRecapCard(client: client, bookId: 3)));
      await tester.pumpAndSettle();

      expect(find.textContaining('from 2 book recaps'), findsOneWidget);
      final story = find.textContaining('In The Lantern Keeper', findRichText: true);
      expect(story, findsOneWidget);
      TextSpan? mara;
      tester.widget<RichText>(story).text.visitChildren((span) {
        if (span is TextSpan && span.text == 'Mara') mara = span;
        return mara == null;
      });
      (mara!.recognizer! as TapGestureRecognizer).onTap!();
      await tester.pumpAndSettle();
      expect(find.text('Keeper of the last lighthouse.'), findsOneWidget);
      expect(find.text('Friend of Tomas'), findsOneWidget);
    });
  });
}
