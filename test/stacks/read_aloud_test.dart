import 'dart:async';

import 'package:absorb/stacks/listening/listening_help.dart';
import 'package:absorb/stacks/listening/listening_help_sheet.dart';
import 'package:absorb/stacks/listening/read_aloud.dart';
import 'package:absorb/stacks/listening/where_was_i.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class FakeSpeaker implements Speaker {
  final List<String> said = [];
  void Function()? done;
  int stops = 0;

  @override
  Future<void> speak(String text, {required void Function() onDone}) async {
    said.add(text);
    done = onDone;
  }

  @override
  Future<void> stop() async {
    stops++;
    done?.call();
  }
}

class FakeClient implements ListeningHelpClient {
  final List<Map<String, dynamic>> asked = [];
  @override
  Future<ListeningHelpInfo?> info() async => const ListeningHelpInfo(enabled: true, careful: false);
  @override
  Stream<Map<String, dynamic>> ask(Map<String, dynamic> request) {
    asked.add(request);
    return Stream.value({'type': 'done', 'text': 'Ada was on the boat.', 'cached': false, 'careful': false});
  }
}

void main() {
  test('pauses a playing audiobook while reading and resumes it after', () async {
    final speaker = FakeSpeaker();
    var playing = true;
    final calls = <bool>[];
    final reader = ReadAloud(speaker: speaker, audioPlaying: () => playing, setAudio: (play) {
      calls.add(play);
      playing = play;
    });
    await reader.speak('Hello');
    expect(reader.isSpeaking('Hello'), isTrue);
    expect(calls, [false]);
    speaker.done!();
    expect(reader.speaking, isNull);
    expect(calls, [false, true]);
  });

  test('stop ends the reading, and a second text replaces the first', () async {
    final speaker = FakeSpeaker();
    final reader = ReadAloud(speaker: speaker, audioPlaying: () => false, setAudio: (_) => fail('no audio'));
    await reader.stop();
    expect(speaker.stops, 0);
    await reader.speak('One');
    await reader.speak('Two');
    expect(reader.speaking, 'Two');
    await reader.stop();
    expect(reader.speaking, isNull);
    expect(speaker.said, ['One', 'Two']);
  });

  test('spokenRecap drops list and markdown marks and ends every line', () {
    expect(spokenRecap('Story.\nWhere things stand:\n- Ada is home.\n  • Vance left.'),
        'Story.\nWhere things stand:\nAda is home.\nVance left.');
    expect(spokenRecap('**Ada** left\n\n* Bo waits'), 'Ada left.\nBo waits.');
    expect(spokenRecap('Ada left', seriesName: 'S'), 'Previously in S.\nAda left.');
    expect(spokenRecap('Ada left', seriesName: ''), 'Ada left.', reason: 'no series name, no "Previously in ."');
  });

  test('Where was I is offered only after a few days away and past the start', () {
    final now = DateTime(2026, 12, 8);
    final old = now.subtract(const Duration(days: 4)).millisecondsSinceEpoch;
    final recent = now.subtract(const Duration(days: 1)).millisecondsSinceEpoch;
    expect(shouldOfferWhereWasI(lastHeardMs: old, now: now, position: 600), isTrue);
    expect(shouldOfferWhereWasI(lastHeardMs: recent, now: now, position: 600), isFalse);
    expect(shouldOfferWhereWasI(lastHeardMs: old, now: now, position: 30), isFalse);
    expect(shouldOfferWhereWasI(lastHeardMs: null, now: now, position: 600), isFalse);
    expect(shouldOfferWhereWasI(lastHeardMs: 0, now: now, position: 600), isFalse);
  });

  testWidgets('the panel can ask by itself, and reads the answer aloud', (tester) async {
    final speaker = FakeSpeaker();
    final reader = ReadAloud(speaker: speaker, audioPlaying: () => false, setAudio: (_) {});
    final client = FakeClient();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: ListeningHelpPanel(
          client: client,
          fileId: 1,
          title: 'T',
          autoAsk: ListeningAsk.whatHappened,
          readAloud: reader,
          prepare: (a, t, b, s) async => const PreparedAsk(passages: ['Pages']),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(client.asked.single['kind'], 'recap-stop');
    expect(find.text('Ada was on the boat.'), findsOneWidget);

    await tester.tap(find.text('Listen'));
    await tester.pumpAndSettle();
    expect(speaker.said, ['Ada was on the boat.']);
    expect(find.text('Stop'), findsOneWidget);

    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    expect(speaker.stops, 1);
  });
  testWidgets('the phone speaker hands the text to the phone and tells when it is done', (tester) async {
    final calls = <String>[];
    Object? rate;
    const channel = MethodChannel('flutter_tts');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      if (call.method == 'setSpeechRate') rate = call.arguments;
      return 1;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    final speaker = PhoneSpeaker(speed: () async => 1.25);
    await speaker.stop();
    var done = 0;
    await speaker.speak('Hello there', onDone: () => done++);
    expect(calls, contains('speak'));
    expect(rate, 0.625, reason: 'the recap speed, on the phone voice scale where 0.5 is normal');
    for (final method in ['speak.onComplete', 'speak.onCancel']) {
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        'flutter_tts',
        const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
        (_) {},
      );
    }
    await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
      'flutter_tts',
      const StandardMethodCodec().encodeMethodCall(const MethodCall('speak.onError', 'no voice')),
      (_) {},
    );
    expect(done, 3);
    await speaker.stop();
    expect(calls.where((c) => c == 'stop'), hasLength(1));
  });

  testWidgets('a stop while the phone voice is getting its speed says nothing', (tester) async {
    final calls = <String>[];
    const channel = MethodChannel('flutter_tts');
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return 1;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));

    final speed = Completer<double>();
    final speaker = PhoneSpeaker(speed: () => speed.future);
    final speaking = speaker.speak('Hello there', onDone: () {});
    await speaker.stop();
    speed.complete(1.0);
    await speaking;
    expect(calls, isNot(contains('speak')));
    expect(calls, isNot(contains('setSpeechRate')));
  });
}
