import 'dart:async';
import 'dart:typed_data';

import 'dart:convert';

import 'package:absorb/main.dart' show rootNavigatorKey;
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/listening/read_aloud.dart';
import 'package:absorb/stacks/listening/recap_voice.dart';
import 'package:absorb/stacks/story/previously.dart' show FileRecapPlayer, RecapPlayer;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePlayer implements RecapPlayer {
  Uint8List? played;
  void Function()? done;
  bool fails = false;
  int stops = 0;

  @override
  Future<void> play(Uint8List mp3, {required void Function() onDone}) async {
    if (fails) throw Exception('no audio output');
    played = mp3;
    done = onDone;
  }

  @override
  Future<void> stop() async => stops++;
}

class FakeSpeaker implements Speaker {
  final said = <String>[];
  void Function()? done;
  int stops = 0;

  @override
  Future<void> speak(String text, {required void Function() onDone}) async {
    said.add(text);
    done = onDone;
  }

  @override
  Future<void> stop() async => stops++;
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('RecapSpeed', () {
    test('starts at 1.25x and keeps to steps of 0.05 within 0.5x to 2x', () async {
      expect(await RecapSpeed.get(), 1.25);
      await RecapSpeed.set(1.12);
      expect(await RecapSpeed.get(), 1.1);
      await RecapSpeed.set(3);
      expect(await RecapSpeed.get(), 2.0);
      await RecapSpeed.set(0.1);
      expect(await RecapSpeed.get(), 0.5);
    });

    test('labels speeds the way the book speed does', () {
      expect(RecapSpeed.label(1.0), '1.0x');
      expect(RecapSpeed.label(1.25), '1.25x');
      expect(RecapSpeed.label(1.5), '1.5x');
      expect(RecapSpeed.label(0.75), '0.75x');
    });

    test("maps to the phone voice's rate, where 0.5 is normal", () {
      expect(phoneSpeechRate(1.0), 0.5);
      expect(phoneSpeechRate(1.25), 0.625);
      expect(phoneSpeechRate(2.0), 1.0);
      expect(phoneSpeechRate(3.0), 1.0);
    });
  });

  group('ServerVoiceSpeaker', () {
    test("plays the server's recording when there is one", () async {
      final player = FakePlayer();
      final phone = FakeSpeaker();
      var finished = 0;
      final speaker = ServerVoiceSpeaker(
        fetch: (text) async => Uint8List.fromList([1, 2]),
        player: player,
        fallback: phone,
      );
      await speaker.speak('Ada is the captain.', onDone: () => finished++);
      expect(player.played, [1, 2]);
      expect(phone.said, isEmpty);
      player.done!();
      expect(finished, 1);
    });

    test("uses the phone's voice without a server voice, when the server fails, or when playing fails", () async {
      for (final setup in <(ServerVoiceFetch, bool)>[
        ((_) async => null, false),
        ((_) async => throw Exception('409'), false),
        ((_) async => Uint8List.fromList([1]), true),
      ]) {
        final player = FakePlayer()..fails = setup.$2;
        final phone = FakeSpeaker();
        await ServerVoiceSpeaker(fetch: setup.$1, player: player, fallback: phone).speak('Hi.', onDone: () {});
        expect(phone.said, ['Hi.']);
      }
    });

    test('a stop while the server is still making the audio plays nothing', () async {
      final made = Completer<Uint8List?>();
      final player = FakePlayer();
      final phone = FakeSpeaker();
      final speaker = ServerVoiceSpeaker(fetch: (_) => made.future, player: player, fallback: phone);
      final speaking = speaker.speak('Hi.', onDone: () {});
      await speaker.stop();
      made.complete(Uint8List.fromList([1]));
      await speaking;
      expect(player.played, isNull);
      expect(phone.said, isEmpty);
      expect(player.stops, 1);
      expect(phone.stops, 1);
    });
  });

  test('reads and speaks through the fork routes, and only on a BookOrbit server', () async {
    final seen = <String>[];
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        seen.add('${req.method} ${req.url.path} ${req.body}');
        if (req.url.path.endsWith('/recap-audio/voice')) {
          return http.Response('{"ready":true,"provider":"OpenAI","voice":"alloy","own":true}', 200);
        }
        return http.Response.bytes([7, 8], 200, headers: {'content-type': 'audio/mpeg'});
      }),
    );
    expect((await recapVoiceFrom(api))!.description, "Server's voice: OpenAI, alloy");
    expect(await serverVoiceFrom(api, 'Hi.'), [7, 8]);
    expect(seen, [
      'GET /api/v1/recap-audio/voice ',
      'POST /api/v1/recap-audio/speak ${jsonEncode({'text': 'Hi.'})}',
    ]);
    expect(await recapVoiceFrom(null), isNull);
    expect(await serverVoiceFrom(null, 'Hi.'), isNull);
  });

  test("a server that can't read the text says why", () async {
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient(
        (req) async => http.Response('{"message":"No voice","errorCode":"PREVIOUSLY_NO_VOICE"}', 409),
      ),
    );
    await expectLater(serverVoiceFrom(api, 'Hi.'), throwsA(isA<StacksApiException>()));
  });

  testWidgets('in the app, the signed-in server is asked, and nothing before sign-in', (tester) async {
    expect(await appServerVoice('Hi.'), isNull, reason: 'no screen yet');
    expect(await appRecapVoice(), isNull);
    await tester.pumpWidget(
      ChangeNotifierProvider<AuthProvider>(
        create: (_) => AuthProvider(),
        child: MaterialApp(navigatorKey: rootNavigatorKey, home: const SizedBox()),
      ),
    );
    expect(await appServerVoice('Hi.'), isNull, reason: 'not signed in');
    expect(await appRecapVoice(), isNull);
  });

  test('the app speaker starts with the server voice, the file player and the phone voice', () {
    final speaker = ServerVoiceSpeaker();
    expect(speaker.player, isA<FileRecapPlayer>());
    expect(speaker.fallback, isA<PhoneSpeaker>());
    expect(FileRecapPlayer().speed, RecapSpeed.get);
  });

  test('describes which voice the app uses', () {
    expect(
      RecapVoiceInfo.fromJson({'ready': true, 'provider': 'OpenAI', 'voice': 'alloy', 'own': true}).description,
      "Server's voice: OpenAI, alloy",
    );
    expect(
      RecapVoiceInfo.fromJson({'ready': true, 'provider': 'OpenAI', 'providerId': 1, 'voice': 'alloy'}).description,
      "Server's voice: OpenAI, alloy, same as your website read-aloud voice",
    );
    expect(
      RecapVoiceInfo.fromJson({'ready': false, 'provider': null, 'voice': null}).description,
      startsWith("Phone's voice"),
    );
  });

  testWidgets('Settings shows the voice, plays a sample and saves a speed', (tester) async {
    final phone = FakeSpeaker();
    final reader = ReadAloud(speaker: phone, audioPlaying: () => false, setAudio: (_) {});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RecapVoiceSettingGroup(
              loadVoice: () async => const RecapVoiceInfo(ready: true, provider: 'OpenAI', voice: 'alloy'),
              readAloud: reader,
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text("Server's voice: OpenAI, alloy, same as your website read-aloud voice. Tap to change"), findsOneWidget);
    expect(find.text('1.25x'), findsWidgets);

    await tester.tap(find.byKey(const ValueKey('recap-voice-sample')));
    await tester.pump();
    expect(phone.said, [recapVoiceSample]);
    expect(find.text('Stop'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('recap-voice-sample')));
    await tester.pump();
    expect(phone.stops, 1);
    expect(find.text('Sample'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, '1.5x'));
    await tester.pumpAndSettle();
    expect(await RecapSpeed.get(), 1.5);
  });

  testWidgets("Settings says when the server can't be reached", (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SingleChildScrollView(
            child: RecapVoiceSettingGroup(
              loadVoice: () async => throw Exception('offline'),
              readAloud: ReadAloud(speaker: FakeSpeaker(), audioPlaying: () => false, setAudio: (_) {}),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't reach the server"), findsOneWidget);
  });
}
