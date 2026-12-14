import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/listening/read_aloud.dart';
import 'package:absorb/stacks/listening/recap_voice.dart';
import 'package:absorb/stacks/listening/voice_picker.dart';
import 'package:absorb/stacks/story/previously.dart' show RecapPlayer;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Player implements RecapPlayer {
  final played = <Uint8List>[];
  void Function()? done;
  int stops = 0;

  @override
  Future<void> play(Uint8List mp3, {required void Function() onDone}) async {
    played.add(mp3);
    done = onDone;
  }

  @override
  Future<void> stop() async => stops++;
}

class _Speaker implements Speaker {
  @override
  Future<void> speak(String text, {required void Function() onDone}) async {}
  @override
  Future<void> stop() async {}
}

class _Client implements VoicePickerClient {
  final List<TtsVoiceOption> list;
  final chosen = <TtsVoiceOption?>[];
  final sampled = <TtsVoiceOption>[];
  bool failVoices = false;
  bool failChoose = false;
  _Client(this.list);

  @override
  Future<List<TtsVoiceOption>> voices() async {
    if (failVoices) throw Exception('offline');
    return list;
  }

  @override
  Future<void> choose(TtsVoiceOption? voice) async {
    if (failChoose) throw Exception('refused');
    chosen.add(voice);
  }

  @override
  Future<Uint8List> sample(TtsVoiceOption voice) async {
    sampled.add(voice);
    return Uint8List.fromList([1, 2, 3]);
  }
}

class _SlowClient extends _Client {
  final Future<void> gate;
  _SlowClient(super.list, this.gate);

  @override
  Future<void> choose(TtsVoiceOption? voice) async {
    chosen.add(voice);
    await gate;
  }
}

const _alloy = TtsVoiceOption(id: 'alloy', name: 'Alloy', locale: 'en-US', gender: 'Neutral', providerId: '1', providerName: 'OpenAI');
const _nova = TtsVoiceOption(id: 'nova', name: 'Nova', locale: 'en-US', gender: 'Female', providerId: '1', providerName: 'OpenAI');
const _kokoro = TtsVoiceOption(id: 'af_bella', name: 'Bella', locale: 'en-GB', providerId: '2', providerName: 'Kokoro');

const _ownAlloy = RecapVoiceInfo(ready: true, provider: 'OpenAI', providerId: '1', voice: 'alloy', own: true);
const _readAloud = RecapVoiceInfo(ready: true, provider: 'OpenAI', providerId: '1', voice: 'alloy');

Future<void> _open(WidgetTester tester, _Client client, _Player player, {RecapVoiceInfo current = _ownAlloy}) async {
  await tester.pumpWidget(MaterialApp(
    home: Builder(
      builder: (context) => TextButton(
        onPressed: () => Navigator.of(context).push(
          MaterialPageRoute<bool>(builder: (_) => VoicePickerScreen(client: client, current: current, player: player)),
        ),
        child: const Text('open'),
      ),
    ),
  ));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('voices are read from the website list and named like the website names them', () {
    final v = TtsVoiceOption.fromJson({
      'id': 'nova',
      'name': ' ',
      'shortName': 'Nova',
      'locale': 'en-US',
      'gender': 'Female',
      'providerId': '3',
      'providerName': 'OpenAI',
    });
    expect(v.name, 'Nova');
    expect(v.isVoice(const RecapVoiceInfo(ready: true, providerId: '3', voice: 'nova')), isTrue);
    expect(v.isVoice(const RecapVoiceInfo(ready: true, provider: 'OpenAI', providerId: '4', voice: 'nova')), isFalse);
    expect(v.isVoice(const RecapVoiceInfo(ready: true, provider: 'OpenAI', voice: 'nova')), isTrue);
    expect(v.isVoice(const RecapVoiceInfo(ready: true, provider: 'Kokoro', voice: 'nova')), isFalse);
    expect(v.isVoice(const RecapVoiceInfo(ready: true, voice: 'nova')), isTrue);
    expect(v.matches('female'), isTrue);
    expect(v.matches('kokoro'), isFalse);
  });

  test('the API lists voices, saves or clears the recap voice and fetches samples', () async {
    final calls = <String>[];
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        final path = req.url.path.replaceFirst('/api/v1', '');
        calls.add('${req.method} $path ${req.body}'.trim());
        if (path == '/tts/voices') {
          return http.Response(
            jsonEncode([
              {'id': 'alloy', 'name': 'Alloy', 'locale': 'en-US', 'gender': '', 'providerId': '1', 'providerName': 'OpenAI'},
              {'id': '', 'name': 'Broken', 'providerId': '1'},
            ]),
            200,
          );
        }
        if (path == '/recap-audio/voice') {
          return http.Response('{"ready":true,"provider":"OpenAI","providerId":"1","voice":"nova","own":true}', 200);
        }
        if (path == '/tts/preview') return http.Response.bytes([9, 9], 200, headers: {'content-type': 'audio/mpeg'});
        return http.Response('{"message":"nope"}', 404);
      }),
    );
    final client = ApiVoicePickerClient(api);
    final voices = await client.voices();
    expect(voices.map((v) => v.id), ['alloy']);
    await client.choose(_nova);
    expect(calls, contains('PUT /recap-audio/voice {"providerId":"1","voiceId":"nova"}'));
    await client.choose(null);
    expect(calls, contains('DELETE /recap-audio/voice'));
    expect(await client.sample(_nova), [9, 9]);
    expect(calls, contains('POST /tts/preview {"providerId":"1","voiceId":"nova"}'));
  });

  testWidgets('marks the voice in use, plays samples, and saves the picked voice', (tester) async {
    final client = _Client([_alloy, _nova, _kokoro]);
    final player = _Player();
    bool? changed;
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async {
            changed = await Navigator.of(context).push(MaterialPageRoute<bool>(
              builder: (_) => VoicePickerScreen(client: client, current: _ownAlloy, player: player),
            ));
          },
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('Alloy'), findsOneWidget);
    expect(find.text('Bella'), findsOneWidget);
    expect(find.text('All providers'), findsOneWidget);
    final alloyTile = tester.widget<ListTile>(find.byKey(const ValueKey('voice-1-alloy')));
    expect(alloyTile.selected, isTrue);
    expect(tester.widget<ListTile>(find.byKey(const ValueKey('voice-same'))).selected, isFalse);

    await tester.tap(find.byKey(const ValueKey('voice-sample-1-nova')));
    await tester.pumpAndSettle();
    expect(client.sampled, [_nova]);
    expect(player.played, hasLength(1));
    await tester.tap(find.byKey(const ValueKey('voice-sample-1-nova')));
    await tester.pumpAndSettle();
    expect(player.played, hasLength(1));

    await tester.tap(find.widgetWithText(ChoiceChip, 'Kokoro'));
    await tester.pumpAndSettle();
    expect(find.text('Alloy'), findsNothing);
    expect(find.text('Bella'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, 'All providers'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const ValueKey('voice-search')), 'nov');
    await tester.pumpAndSettle();
    expect(find.text('Alloy'), findsNothing);
    await tester.tap(find.text('Nova'));
    await tester.pumpAndSettle();
    expect(client.chosen, [_nova]);
    expect(changed, isTrue);
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('marks "Same as my read-aloud voice" until a recap voice is picked, and can go back to it', (tester) async {
    final client = _Client([_alloy, _nova]);
    await _open(tester, client, _Player(), current: _readAloud);
    expect(tester.widget<ListTile>(find.byKey(const ValueKey('voice-same'))).selected, isTrue);
    expect(tester.widget<ListTile>(find.byKey(const ValueKey('voice-1-alloy'))).selected, isFalse);
    await tester.tap(find.text('Alloy'));
    await tester.pumpAndSettle();
    expect(client.chosen, [_alloy]);

    final again = _Client([_alloy, _nova]);
    await _open(tester, again, _Player());
    await tester.tap(find.text('Same as my read-aloud voice'));
    await tester.pumpAndSettle();
    expect(again.chosen, [null]);
  });

  testWidgets('saves even the voice marked current, and Back waits while saving', (tester) async {
    final gate = Completer<void>();
    final client = _SlowClient([_alloy], gate.future);
    await _open(tester, client, _Player());
    await tester.tap(find.text('Alloy'));
    await tester.pump();
    expect(client.chosen, [_alloy]);
    final popped = await tester.binding.handlePopRoute();
    await tester.pump();
    expect(popped, isTrue);
    expect(find.text('Alloy'), findsOneWidget);
    gate.complete();
    await tester.pumpAndSettle();
    expect(find.text('open'), findsOneWidget);
  });

  testWidgets('says so when saving fails and stays open', (tester) async {
    final client = _Client([_alloy, _nova])..failChoose = true;
    await _open(tester, client, _Player());
    expect(find.text('All providers'), findsNothing);
    await tester.tap(find.text('Nova'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't save the voice"), findsOneWidget);
    expect(find.text('Nova'), findsOneWidget);
  });

  testWidgets('offers to try again when the voices could not load', (tester) async {
    final client = _Client([_alloy])..failVoices = true;
    await _open(tester, client, _Player());
    expect(find.text("Couldn't load the server's voices"), findsOneWidget);
    client.failVoices = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Alloy'), findsOneWidget);
  });

  testWidgets('explains an empty list', (tester) async {
    await _open(tester, _Client([]), _Player());
    expect(find.textContaining('The server has no voices yet'), findsOneWidget);
  });

  testWidgets('Settings opens the picker from the Voice row and shows the new voice', (tester) async {
    var voice = 'alloy';
    RecapVoiceInfo? asked;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: RecapVoiceSettingGroup(
            loadVoice: () async => RecapVoiceInfo(ready: true, provider: 'OpenAI', voice: voice, own: voice == 'nova'),
            pickVoice: (context, current) async {
              asked = current;
              voice = 'nova';
              return true;
            },
            readAloud: ReadAloud(speaker: _Speaker(), audioPlaying: () => false, setAudio: (_) {}),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recap-voice')));
    await tester.pumpAndSettle();
    expect(asked?.voice, 'alloy');
    expect(find.text("Server's voice: OpenAI, nova. Tap to change"), findsOneWidget);
  });

  testWidgets('Settings has nothing to pick when the server has no voice', (tester) async {
    var asked = false;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: RecapVoiceSettingGroup(
            loadVoice: () async => const RecapVoiceInfo(ready: false),
            pickVoice: (context, current) async {
              asked = true;
              return false;
            },
            readAloud: ReadAloud(speaker: _Speaker(), audioPlaying: () => false, setAudio: (_) {}),
          ),
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('recap-voice')));
    await tester.pumpAndSettle();
    expect(asked, isFalse);
    expect(find.textContaining("Phone's voice"), findsOneWidget);
  });
}
