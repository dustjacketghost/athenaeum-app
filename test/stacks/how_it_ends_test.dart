import 'dart:async';
import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/listening/read_aloud.dart';
import 'package:absorb/stacks/story/how_it_ends.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const chapters = [(section: 4, title: 'Low Tide'), (section: 5, title: 'The Drowned Bell'), (section: 6, title: null)];

const fresh = HowItEnds(hasEbook: true, canWrite: true, progress: 0.4, sections: chapters, stoppedIn: 5);
const going =
    HowItEnds(state: 'running', hasEbook: true, canWrite: true, progress: 0.4, sections: chapters, stoppedIn: 5, from: 5, done: 1, total: 4);
final written = HowItEnds(
  state: 'ready',
  hasEbook: true,
  canWrite: true,
  progress: 0.4,
  sections: chapters,
  stoppedIn: 5,
  from: 5,
  ending: 'The harbour master did it.',
  story: const ['Wren finds the bell.', 'Elodie confesses.'],
  done: 4,
  total: 4,
  missed: 1,
  writtenAt: DateTime(2026, 12, 22),
);

class FakeClient implements HowItEndsClient {
  final List<HowItEnds> answers;
  HowItEnds onWrite;
  Object? statusError;
  Object? writeError;
  double? Function(int? from) cost;

  /// Holds the next answer back until it completes.
  Completer<void>? hold;
  final calls = <String>[];
  FakeClient(this.answers, {this.onWrite = going, this.statusError, this.writeError, this.cost = _twoCents});

  static double? _twoCents(int? from) => 0.021;

  @override
  Future<double?> estimate(int bookId, {int? from}) async {
    calls.add('estimate $bookId from=$from');
    return cost(from);
  }

  @override
  Future<HowItEnds> status(int bookId) async {
    calls.add('status $bookId');
    if (statusError != null) throw statusError!;
    await hold?.future;
    return answers.length > 1 ? answers.removeAt(0) : answers.first;
  }

  @override
  Future<HowItEnds> write(int bookId, {int? from}) async {
    calls.add('write $bookId from=$from');
    if (writeError != null) throw writeError!;
    await hold?.future;
    return onWrite;
  }
}

class SilentSpeaker implements Speaker {
  final said = <String>[];
  @override
  Future<void> speak(String text, {required void Function() onDone}) async => said.add(text);
  @override
  Future<void> stop() async {}
}

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

/// A running summary's spinner never settles, so time is pumped by hand.
Future<void> pass(WidgetTester tester, [int seconds = 1]) async {
  for (var i = 0; i < seconds * 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  test('reads the server answer, and survives an empty one', () {
    final s = HowItEnds.fromJson({
      'state': 'ready',
      'hasEbook': true,
      'canWrite': true,
      'progress': 0.55,
      'sections': [
        {'section': 4, 'title': 'One'},
        {'section': 5, 'title': null},
      ],
      'stoppedIn': 5,
      'from': 4,
      'ending': 'It was Hope.',
      'story': ['First.', 'Then'],
      'done': 4,
      'total': 4,
      'missed': 0,
      'error': null,
      'writtenAt': '2026-12-22T14:02:04.604Z',
    });
    expect(s.ready, isTrue);
    expect(s.sections, [(section: 4, title: 'One'), (section: 5, title: null)]);
    expect(s.spoken, 'It was Hope.\nFirst.\nThen.');
    expect(s.writtenAt?.toUtc().day, 22);
    final empty = HowItEnds.fromJson({});
    expect(empty.state, 'none');
    expect(empty.worthOffering, isFalse);
  });

  test('asks only about a started book with an ebook and more to read', () {
    HowItEnds at(double? progress, {String state = 'none', bool ebook = true, bool may = true}) =>
        HowItEnds(state: state, hasEbook: ebook, canWrite: may, progress: progress);
    expect(at(0.4).worthOffering, isTrue);
    expect(at(0.4, state: 'failed').worthOffering, isTrue);
    expect(at(null).worthOffering, isFalse);
    expect(at(0).worthOffering, isFalse);
    expect(at(0.99).worthOffering, isFalse);
    expect(at(0.4, state: 'ready').worthOffering, isFalse);
    expect(at(0.4, state: 'running').worthOffering, isFalse);
    expect(at(0.4, ebook: false).worthOffering, isFalse);
    expect(at(0.4, may: false).worthOffering, isFalse);
  });

  test('calls the server routes', () async {
    final sent = <String>[];
    final client = BookOrbitHowItEndsClient(BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        sent.add('${req.method} ${req.url.toString().split('orbit.test').last} ${req.body}');
        return http.Response(jsonEncode({'state': 'running', 'cost': 0.03}), req.method == 'POST' ? 202 : 200,
            headers: {'content-type': 'application/json'});
      }),
    ));
    expect((await client.status(7)).running, isTrue);
    expect((await client.write(7)).running, isTrue);
    await client.write(7, from: 5);
    expect(await client.estimate(7), 0.03);
    await client.estimate(7, from: 5);
    expect(sent, [
      'GET /api/v1/books/7/how-it-ends ',
      'POST /api/v1/books/7/how-it-ends {}',
      'POST /api/v1/books/7/how-it-ends {"from":5}',
      'GET /api/v1/books/7/how-it-ends/estimate ',
      'GET /api/v1/books/7/how-it-ends/estimate?from=5 ',
    ]);
  });

  test('says the cost in cents while it is cents', () {
    expect(howItEndsCost(0.004), 'Costs less than 1 cent');
    expect(howItEndsCost(0.012), 'Costs about 1 cent');
    expect(howItEndsCost(0.034), 'Costs about 3 cents');
    expect(howItEndsCost(1.2), 'Costs about \$1.20');
    expect(howItEndsCost(null), 'Cost unknown');
  });

  group('the pop-up', () {
    Future<void> offer(WidgetTester tester, FakeClient client, {bool abandoned = true, String? cover}) async {
      final key = GlobalKey<NavigatorState>();
      await tester.pumpWidget(MaterialApp(navigatorKey: key, home: const Scaffold()));
      unawaited(offerHowItEnds(key.currentState, client, 7, stillAbandoned: () => abandoned, coverUrl: cover));
      await tester.pumpAndSettle();
    }

    testWidgets('Read starts writing from where the reader stopped', (tester) async {
      final client = FakeClient([fresh]);
      await offer(tester, client);
      expect(find.text('Want to know what happens?'), findsOneWidget);
      expect(find.text('Costs about 2 cents'), findsOneWidget);
      expect(client.calls, ['status 7', 'estimate 7 from=null'], reason: 'nothing is written before the answer');
      await tester.tap(find.text('Read'));
      await pass(tester);
      expect(find.textContaining('You can close this'), findsOneWidget);
      expect(client.calls, contains('write 7 from=null'));
      expect(find.text('Reading the rest · 1 of 4'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Not Now writes nothing', (tester) async {
      final client = FakeClient([fresh]);
      await offer(tester, client);
      await tester.tap(find.text('Not Now'));
      await tester.pumpAndSettle();
      expect(client.calls.where((c) => c.startsWith('write')), isEmpty);
      expect(find.byType(HowItEndsView), findsNothing);
    });

    testWidgets('Listen starts writing and promises to read it aloud', (tester) async {
      final client = FakeClient([fresh]);
      await offer(tester, client, cover: '/nowhere/cover.jpg');
      await tester.tap(find.text('Listen'));
      await pass(tester);
      expect(client.calls, contains('write 7 from=null'));
      expect(find.textContaining("start reading aloud when it's ready"), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('asks all the same when the cost cannot be worked out', (tester) async {
      await offer(tester, FakeClient([fresh], cost: (_) => throw StateError('no such route')));
      expect(find.text('Cost unknown'), findsOneWidget);
      expect(find.text('Read'), findsOneWidget);
    });

    testWidgets('stays away when there is nothing to offer', (tester) async {
      await offer(tester, FakeClient([written]));
      expect(find.byType(HowItEndsOffer), findsNothing);
      await offer(tester, FakeClient([fresh], statusError: StateError('down')));
      expect(find.byType(HowItEndsOffer), findsNothing);
      await offer(tester, FakeClient([fresh]), abandoned: false);
      expect(find.byType(HowItEndsOffer), findsNothing);
    });
  });

  group('the card', () {
    testWidgets('opens the sheet and follows what it learns', (tester) async {
      final client = FakeClient([fresh]);
      await tester.pumpWidget(host(HowItEndsCard(client: client, bookId: 7)));
      await tester.pumpAndSettle();
      expect(find.text("Get the part you didn't finish, spoilers and all"), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('how-it-ends-card')));
      await tester.pumpAndSettle();
      expect(find.byType(HowItEndsView), findsOneWidget);
      HowItEndsNews.instance.tell(8, written);
      await tester.pump();
      expect(find.text('Ready to read or listen to'), findsNothing, reason: 'that was another book');
      HowItEndsNews.instance.tell(7, written);
      await tester.pump();
      expect(find.text('Ready to read or listen to'), findsOneWidget);
    });

    testWidgets('keeps newer news over an answer that comes late', (tester) async {
      final client = FakeClient([fresh])..hold = Completer();
      await tester.pumpWidget(host(HowItEndsCard(client: client, bookId: 7)));
      HowItEndsNews.instance.tell(7, going);
      client.hold!.complete();
      await pass(tester);
      expect(find.text('Reading the rest · 1 of 4'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('hears of a summary whose sheet closed as it started', (tester) async {
      final client = FakeClient([fresh])..hold = Completer();
      await tester.pumpWidget(host(HowItEndsView(client: client, bookId: 7, status: fresh, start: true)));
      await tester.pumpWidget(const SizedBox());
      client.hold!.complete();
      await tester.pump();
      expect(HowItEndsNews.instance.latest, going);
    });

    testWidgets('checks on a running summary until it is ready', (tester) async {
      final client = FakeClient([going, written]);
      await tester.pumpWidget(host(HowItEndsCard(client: client, bookId: 7, poll: const Duration(seconds: 1))));
      await tester.pump();
      expect(find.text('Reading the rest · 1 of 4'), findsOneWidget);
      await pass(tester, 2);
      expect(find.text('Ready to read or listen to'), findsOneWidget);
      expect(client.calls.length, 2);
    });

    testWidgets('says when there is no ebook, and hides from someone who may not use it', (tester) async {
      await tester.pumpWidget(host(HowItEndsCard(client: FakeClient([const HowItEnds()]), bookId: 7)));
      await tester.pumpAndSettle();
      expect(find.text('Needs an ebook copy of this book'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('how-it-ends-card')));
      await tester.pumpAndSettle();
      expect(find.byType(HowItEndsView), findsNothing);
      await tester.pumpWidget(host(HowItEndsCard(key: UniqueKey(), client: FakeClient([const HowItEnds(hasEbook: true)]), bookId: 7)));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('how-it-ends-card')), findsNothing);
    });

    test('has a line for every state', () {
      expect(howItEndsLine(const HowItEnds(state: 'failed', hasEbook: true)), "Didn't work. Tap to try again");
      expect(howItEndsLine(const HowItEnds(state: 'running', done: 4, total: 4)), 'Writing it up...');
    });
  });

  group('the sheet', () {
    testWidgets('starts from another chapter when one is picked', (tester) async {
      final client = FakeClient([fresh], cost: (from) => from == 4 ? 0.05 : 0.02);
      await tester.pumpWidget(host(HowItEndsView(client: client, bookId: 7)));
      await tester.pumpAndSettle();
      expect(find.text('Costs about 2 cents'), findsOneWidget);
      expect(find.text('The Drowned Bell (where you stopped)'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('how-it-ends-from')));
      await tester.pumpAndSettle();
      expect(find.text('Part 3'), findsWidgets, reason: 'a chapter without a title');
      await tester.tap(find.text('Low Tide').last);
      await tester.pumpAndSettle();
      expect(find.text('Costs about 5 cents'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('how-it-ends-write')));
      await tester.pump();
      expect(client.calls.last, 'write 7 from=4');
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('shows the ending first, reads it all aloud, and can write again', (tester) async {
      final speaker = SilentSpeaker();
      final client = FakeClient([written]);
      await tester.pumpWidget(host(HowItEndsView(
        client: client,
        bookId: 7,
        readAloud: ReadAloud(speaker: speaker, audioPlaying: () => false, setAudio: (_) {}),
      )));
      await tester.pumpAndSettle();
      final ending = tester.getTopLeft(find.text('The harbour master did it.')).dy;
      expect(ending, lessThan(tester.getTopLeft(find.text('Wren finds the bell.')).dy));
      expect(find.text('From The Drowned Bell · Written Dec 22, 2026'), findsOneWidget);
      expect(find.textContaining("wouldn't read 1 of 4 parts"), findsOneWidget);
      await tester.tap(find.text('Listen'));
      await tester.pump();
      expect(speaker.said, ['The harbour master did it.\nWren finds the bell.\nElodie confesses.']);
      expect(find.byKey(const ValueKey('how-it-ends-write')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('how-it-ends-again')));
      await tester.pump();
      expect(find.byKey(const ValueKey('how-it-ends-write')), findsOneWidget);
    });

    testWidgets('Listen reads it aloud once, when it is ready, until the sheet closes', (tester) async {
      final speaker = SilentSpeaker();
      final reader = ReadAloud(speaker: speaker, audioPlaying: () => false, setAudio: (_) {});
      final client = FakeClient([fresh, written]);
      await tester.pumpWidget(
          host(HowItEndsView(client: client, bookId: 7, readAloud: reader, poll: const Duration(seconds: 1))));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('how-it-ends-listen')));
      await tester.pump();
      expect(speaker.said, isEmpty);
      await pass(tester, 3);
      expect(speaker.said, [written.spoken]);
      expect(find.text('Stop'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pump();
      expect(reader.speaking, isNull);
    });

    testWidgets('waits for the chapters of an ebook opened for the first time', (tester) async {
      final client = FakeClient([const HowItEnds(hasEbook: true, canWrite: true, progress: 0.4), fresh]);
      await tester.pumpWidget(host(HowItEndsView(client: client, bookId: 7, poll: const Duration(seconds: 1))));
      await tester.pump();
      expect(find.byKey(const ValueKey('how-it-ends-from')), findsNothing);
      await pass(tester, 2);
      expect(find.byKey(const ValueKey('how-it-ends-from')), findsOneWidget);
      expect(client.calls.where((c) => c.startsWith('status')).length, 2);
    });

    testWidgets('says why it failed, and why a start was refused', (tester) async {
      final client = FakeClient(
        [const HowItEnds(state: 'failed', hasEbook: true, canWrite: true, sections: chapters, error: 'The AI turned it down.')],
        writeError: const StacksApiException(503, 'No AI model is chosen in the AI settings', null),
      );
      await tester.pumpWidget(host(HowItEndsView(client: client, bookId: 7)));
      await tester.pumpAndSettle();
      expect(find.text('The AI turned it down.'), findsOneWidget);
      await tester.tap(find.text('Read'));
      await tester.pumpAndSettle();
      expect(find.text('No AI model is chosen in the AI settings'), findsOneWidget);
    });

    testWidgets('says when the server cannot be reached', (tester) async {
      await tester.pumpWidget(host(HowItEndsView(client: FakeClient([fresh], statusError: StateError('down')), bookId: 7)));
      await tester.pumpAndSettle();
      expect(find.text('The server could not be reached. Try again in a moment.'), findsOneWidget);
    });
  });
}
