import 'dart:async';
import 'dart:typed_data';

import 'package:absorb/stacks/listening/read_aloud.dart' show Speaker, spokenRecap;
import 'package:absorb/main.dart' show rootNavigatorKey;
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/stacks/story/previously.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeClient implements PreviouslyClient {
  PreviouslyInfo answer;
  PreviouslyInfo? afterWrite;
  bool audioFails = false;
  final written = <int>[];
  int audioCalls = 0;
  FakeClient(this.answer);

  @override
  Future<PreviouslyInfo> info(int bookId) async => answer;

  @override
  Future<Uint8List> audio(int bookId) async {
    audioCalls++;
    if (audioFails) throw Exception('provider down');
    return Uint8List.fromList([1, 2, 3]);
  }

  @override
  Future<void> writeRecap(int bookId) async {
    written.add(bookId);
    answer = afterWrite ?? answer;
  }
}

class FakePlayer implements RecapPlayer {
  void Function()? done;
  Uint8List? played;
  bool stopped = false;
  bool fails = false;
  @override
  Future<void> play(Uint8List mp3, {required void Function() onDone}) async {
    played = mp3;
    done = onDone;
    if (fails) throw Exception('no audio output');
  }

  @override
  Future<void> stop() async => stopped = true;
}

class FakeSpeaker implements Speaker {
  String? said;
  void Function()? done;
  @override
  Future<void> speak(String text, {required void Function() onDone}) async {
    said = text;
    done = onDone;
  }

  @override
  Future<void> stop() async {}
}

const recap = PreviouslyInfo(seriesName: 'The Saga', bookTitle: 'Book 1', text: 'Ada left home.\n- Bo waits', voiceReady: true);

void main() {
  test('reads the server answer', () {
    final info = PreviouslyInfo.fromJson({
      'recap': {'seriesName': 'The Saga', 'bookTitle': null, 'text': 'All of it.'},
      'writable': null,
      'voiceReady': true,
      'audioReady': false,
    });
    expect(info.hasRecap, isTrue);
    expect(info.bookTitle, isNull);
    expect(info.spoken, 'Previously in The Saga.\nAll of it.');

    final none = PreviouslyInfo.fromJson({
      'recap': null,
      'writable': {'bookId': 4, 'title': 'Book 1'},
      'voiceReady': false,
    });
    expect(none.hasRecap, isFalse);
    expect(none.writable, (bookId: 4, title: 'Book 1'));
  });

  test('speaks like the server', () {
    expect(spokenRecap('Ada left **home**.\n\nWhere things stand:\n- Ada is lost\n* Bo waits!', seriesName: 'S'),
        'Previously in S.\nAda left home.\nWhere things stand:\nAda is lost.\nBo waits!');
  });

  group('in the app', () {
    testWidgets('nothing is offered for a podcast, with no screen, or off screen', (tester) async {
      expect(await Previously.offer('show-episode'), isTrue, reason: 'not a book: nothing to offer, ever');
      expect(await Previously.offer('7'), isFalse, reason: 'no screen yet: try again later');

      await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(),
        child: MaterialApp(navigatorKey: rootNavigatorKey, home: const SizedBox()),
      ));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      expect(await Previously.offer('7', late: true), isFalse, reason: 'off screen: try again later');
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      expect(await Previously.offer('7', late: true), isTrue, reason: 'not signed in to a server with recaps');
    });

    testWidgets('coming back to the app with nothing missed offers nothing', (tester) async {
      Previously.instance.start();
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byType(PreviouslySheet), findsNothing);
    });
  });

  group('tracker', () {
    late Set<String> seen;
    late List<String> offered;
    late List<String> offeredLate;
    late bool on;
    late bool shown;

    PreviouslyTracker tracker() => PreviouslyTracker(
          enabled: () async => on,
          seen: (id) async => seen.contains(id),
          markSeen: (id) async => seen.add(id),
          offer: (id) async {
            offered.add(id);
            return shown;
          },
          lateOffer: (id) async {
            offeredLate.add(id);
            return true;
          },
        );

    setUp(() {
      seen = {};
      offered = [];
      offeredLate = [];
      on = true;
      shown = true;
    });

    test('a start missed off screen is offered once when the app is opened', () async {
      final t = tracker();
      shown = false;
      await t.onPlayer('7', true, 2);
      await t.onResumed('7', 600);
      expect(offeredLate, ['7']);
      expect(seen, {'7'});
      expect(t.onResumed('7', 700), isNull);
      expect(offeredLate, ['7']);
    });

    test('no late offer far into the book, for another book, or when off', () async {
      shown = false;
      var t = tracker();
      await t.onPlayer('7', true, 2);
      expect(t.onResumed('7', previouslyLateWindow), isNull);
      expect(t.onResumed('7', 60), isNull, reason: 'the chance has passed');

      t = tracker();
      await t.onPlayer('7', true, 2);
      expect(t.onResumed('8', 60), isNull);
      expect(t.onResumed(null, 0), isNull);

      t = tracker();
      await t.onPlayer('7', true, 2);
      on = false;
      await t.onResumed('7', 60);
      expect(offeredLate, isEmpty);
      expect(seen, isEmpty);
    });

    test('a late answer for a book the player left does not take the current book\'s chance', () async {
      final answers = <String, Completer<bool>>{'7': Completer(), '8': Completer()};
      final t = PreviouslyTracker(
        enabled: () async => true,
        seen: (id) async => seen.contains(id),
        markSeen: (id) async => seen.add(id),
        offer: (id) => answers[id]!.future,
        lateOffer: (id) async {
          offeredLate.add(id);
          return true;
        },
      );
      final first = t.onPlayer('7', true, 2);
      final second = t.onPlayer('8', true, 2);
      answers['8']!.complete(false);
      await second;
      answers['7']!.complete(false);
      await first;
      await t.onResumed('8', 60);
      expect(offeredLate, ['8']);
    });

    test('nothing late for a book whose recap was offered at the start', () async {
      final t = tracker();
      await t.onPlayer('7', true, 2);
      expect(t.onResumed('7', 60), isNull);
      expect(offeredLate, isEmpty);
    });

    test('tries again when the offer could not be shown', () async {
      final t = tracker();
      shown = false;
      await t.onPlayer('7', true, 2);
      expect(seen, isEmpty);
      t.onPlayer('7', false, 3);
      shown = true;
      await t.onPlayer('7', true, 3);
      expect(offered, ['7', '7']);
      expect(seen, {'7'});
    });

    test('offers once when a book starts near the beginning', () async {
      final t = tracker();
      await t.onPlayer('7', true, 2);
      t.onPlayer('7', false, 3);
      await t.onPlayer('7', true, 3);
      expect(offered, ['7']);
    });

    test('stays quiet mid-book, when off, and for podcasts', () async {
      final t = tracker();
      expect(t.onPlayer('7', true, 600), isNull);
      expect(t.onPlayer(null, true, 0), isNull);
      on = false;
      await t.onPlayer('8', true, 0);
      expect(offered, isEmpty);
      expect(seen, isEmpty);
    });
  });

  group('sheet', () {
    late List<bool> audio;
    late bool playing;
    late FakePlayer player;
    late FakeSpeaker speaker;

    setUp(() {
      SharedPreferences.setMockInitialValues({});
      audio = [];
      playing = true;
      player = FakePlayer();
      speaker = FakeSpeaker();
    });

    Future<BuildContext> app(WidgetTester tester) async {
      late BuildContext ctx;
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
        ctx = c;
        return const SizedBox.expand();
      }))));
      return ctx;
    }

    Future<void> offer(WidgetTester tester, FakeClient client) async {
      final ctx = await app(tester);
      final offering = offerPreviously(
        bookId: 9,
        client: client,
        context: () => ctx,
        audioPlaying: () => playing,
        setAudio: (play) async {
          playing = play;
          audio.add(play);
        },
        player: player,
        speaker: speaker,
      );
      await tester.pumpAndSettle();
      // Keeps the future from being dropped while the sheet is open.
      offering.ignore();
    }

    testWidgets('pauses the book, plays the server recording, then carries on', (tester) async {
      await offer(tester, FakeClient(recap));
      expect(audio, [false]);
      expect(find.text('Previously in The Saga'), findsOneWidget);
      expect(find.text('A recap of Book 1'), findsOneWidget);
      expect(player.played, isNotNull);
      expect(find.text("Read by your server's voice"), findsOneWidget);

      player.done!();
      await tester.pumpAndSettle();
      expect(find.text('Previously in The Saga'), findsNothing);
      expect(audio, [false, true]);
      expect(player.stopped, isTrue);
    });

    testWidgets('Skip goes straight to the book', (tester) async {
      await offer(tester, FakeClient(recap));
      await tester.tap(find.byKey(const Key('previously-skip')));
      await tester.pumpAndSettle();
      expect(find.text('Previously in The Saga'), findsNothing);
      expect(audio, [false, true]);
    });

    testWidgets("uses the phone's voice without a server voice or when it fails", (tester) async {
      final client = FakeClient(recap)..audioFails = true;
      await offer(tester, client);
      expect(client.audioCalls, 1);
      expect(speaker.said, 'Previously in The Saga.\nAda left home.\nBo waits.');
      expect(find.text("Read by the phone's voice"), findsOneWidget);
      speaker.done!();
      await tester.pumpAndSettle();
      expect(audio, [false, true]);
    });

    testWidgets("uses the phone's voice when the recording won't start", (tester) async {
      player.fails = true;
      await offer(tester, FakeClient(recap));
      expect(player.played, isNotNull);
      expect(player.stopped, isTrue);
      expect(speaker.said, isNotNull);
      expect(find.text("Read by the phone's voice"), findsOneWidget);
    });

    testWidgets('nothing opens when recaps were turned off meanwhile', (tester) async {
      final ctx = await app(tester);
      final shown = await offerPreviously(
        bookId: 9,
        client: FakeClient(recap),
        context: () => ctx,
        stillWanted: () async => false,
        audioPlaying: () => playing,
        setAudio: (play) async => audio.add(play),
        player: player,
        speaker: speaker,
      );
      await tester.pumpAndSettle();
      expect(shown, isFalse);
      expect(find.byType(PreviouslySheet), findsNothing);
      expect(audio, isEmpty);
    });

    testWidgets("Don't play these turns it off", (tester) async {
      await offer(tester, FakeClient(recap));
      await tester.tap(find.byKey(const Key('previously-off')));
      await tester.pumpAndSettle();
      expect(await PreviouslySettings.enabled(), isFalse);
      expect(audio, [false, true]);
    });

    testWidgets('without a recap it asks first, then writes one and plays it', (tester) async {
      final client = FakeClient(const PreviouslyInfo(writable: (bookId: 4, title: 'Book 1'), voiceReady: true))
        ..afterWrite = recap;
      await offer(tester, client);
      expect(audio, isEmpty, reason: 'asking does not pause the book');
      expect(find.text('Tap to hear a recap of Book 1 first'), findsOneWidget);
      await tester.tap(find.text('Tap to hear a recap of Book 1 first'));
      await tester.pumpAndSettle();
      expect(client.written, [4]);
      expect(audio, [false]);
      expect(player.played, isNotNull);
      await tester.tap(find.byKey(const Key('previously-skip')));
      await tester.pumpAndSettle();
      expect(audio, [false, true]);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('a late offer asks first, then plays the recap', (tester) async {
      final ctx = await app(tester);
      final shown = await offerPreviously(
        bookId: 9,
        client: FakeClient(recap),
        context: () => ctx,
        audioPlaying: () => playing,
        setAudio: (play) async {
          playing = play;
          audio.add(play);
        },
        player: player,
        speaker: speaker,
        late: true,
      );
      await tester.pump();
      expect(shown, isTrue);
      expect(audio, isEmpty, reason: 'asking does not pause the book');
      expect(find.byType(PreviouslySheet), findsNothing);
      const ask = 'Missed the recap? Tap to hear "Previously in The Saga"';
      expect(find.text(ask), findsOneWidget);
      await tester.tap(find.text(ask));
      await tester.pumpAndSettle();
      expect(audio, [false]);
      expect(player.played, isNotNull);
      await tester.tap(find.byKey(const Key('previously-skip')));
      await tester.pumpAndSettle();
      expect(audio, [false, true]);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('no toast while the app is off screen, so the offer is kept for later', (tester) async {
      final ctx = await app(tester);
      var onScreen = false;
      Future<bool> offer({bool late = true, FakeClient? client}) => offerPreviously(
            bookId: 9,
            client: client ?? FakeClient(recap),
            context: () => ctx,
            audioPlaying: () => playing,
            setAudio: (play) async => audio.add(play),
            player: player,
            speaker: speaker,
            onScreen: () => onScreen,
            late: late,
          );
      expect(await offer(), isFalse);
      await tester.pump();
      expect(find.textContaining('Missed the recap?'), findsNothing);

      onScreen = true;
      expect(await offer(), isTrue);
      await tester.pump();
      expect(find.textContaining('Missed the recap?'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('an offer made with the app\'s navigator shows its toast there', (tester) async {
      final ctx = await app(tester);
      final shown = await offerPreviously(
        bookId: 9,
        client: FakeClient(recap),
        context: () => ctx,
        navigator: () => tester.state<NavigatorState>(find.byType(Navigator)),
        audioPlaying: () => playing,
        setAudio: (play) async => audio.add(play),
        player: player,
        speaker: speaker,
        late: true,
      );
      await tester.pump();
      expect(shown, isTrue);
      expect(find.textContaining('Missed the recap?'), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
    });

    test('the heading names the series when there is one', () {
      expect(previouslyHeading('The Saga'), 'Previously in The Saga');
      expect(previouslyHeading(''), 'Previously...');
      expect(previouslyHeading(null), 'Previously...');
    });

    testWidgets('nothing happens for a first book', (tester) async {
      await offer(tester, FakeClient(const PreviouslyInfo()));
      expect(find.byType(PreviouslySheet), findsNothing);
      expect(audio, isEmpty);
    });
  });
}
