import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../../services/audio_player_service.dart';
import '../site_icons.dart';
import 'recap_voice.dart';

/// What reads text aloud: the phone's own text-to-speech, or a stand-in in
/// tests.
abstract class Speaker {
  Future<void> speak(String text, {required void Function() onDone});
  Future<void> stop();
}

class PhoneSpeaker implements Speaker {
  final Future<double> Function() speed;
  PhoneSpeaker({Future<double> Function()? speed}) : speed = speed ?? RecapSpeed.get;

  FlutterTts? _tts;
  int _generation = 0;

  @override
  Future<void> speak(String text, {required void Function() onDone}) async {
    final mine = ++_generation;
    final tts = _tts ??= FlutterTts();
    final rate = phoneSpeechRate(await speed());
    if (mine != _generation) return;
    await tts.setSpeechRate(rate);
    // A stop while the speed was being set must not be followed by speech.
    if (mine != _generation) return;
    tts.setCompletionHandler(onDone);
    tts.setCancelHandler(onDone);
    tts.setErrorHandler((_) => onDone());
    await tts.speak(text);
  }

  @override
  Future<void> stop() async {
    _generation++;
    await _tts?.stop();
  }
}

/// Dawson's Stacks: reads a recap or an answer aloud with the server's voice,
/// or the phone's when the server has none. A playing audiobook pauses
/// meanwhile and carries on when the reading ends.
class ReadAloud extends ChangeNotifier {
  ReadAloud({Speaker? speaker, bool Function()? audioPlaying, void Function(bool play)? setAudio})
      : _speaker = speaker ?? ServerVoiceSpeaker(),
        _audioPlaying = audioPlaying ?? (() => AudioPlayerService().isPlaying),
        _setAudio = setAudio ??
            ((play) {
              final player = AudioPlayerService();
              play ? player.play() : player.pause();
            });

  static final ReadAloud instance = ReadAloud();

  final Speaker _speaker;
  final bool Function() _audioPlaying;
  final void Function(bool play) _setAudio;
  String? _speaking;
  bool _pausedAudio = false;

  /// The text being read now, or null.
  String? get speaking => _speaking;

  bool isSpeaking(String text) => _speaking == text;

  Future<void> speak(String text) async {
    if (_speaking != null) {
      // The old text's end must not resume the audio this one keeps paused.
      _speaking = null;
      await _speaker.stop();
    }
    if (_audioPlaying()) {
      _setAudio(false);
      _pausedAudio = true;
    }
    _speaking = text;
    notifyListeners();
    await _speaker.speak(text, onDone: () => _finished(text));
  }

  Future<void> stop() async {
    final text = _speaking;
    if (text == null) return;
    await _speaker.stop();
    _finished(text);
  }

  void _finished(String text) {
    if (_speaking != text) return;
    _speaking = null;
    if (_pausedAudio) {
      _pausedAudio = false;
      _setAudio(true);
    }
    notifyListeners();
  }
}

/// A recap as it reads aloud: list dashes and markdown marks dropped, every
/// line a full sentence, after "Previously in [seriesName]." when one is
/// given. Mirrors the server's recap-audio-text.ts.
String spokenRecap(String text, {String? seriesName}) {
  final lines = [
    for (final raw in text.split('\n'))
      if (raw.replaceFirst(RegExp(r'^\s*[-*•]\s+'), '').replaceAll(RegExp(r'[*_#`]'), '').trim()
          case final String line when line.isNotEmpty)
        RegExp(r'''[.!?:"')\]]$''').hasMatch(line) ? line : '$line.',
  ];
  return [if (seriesName != null && seriesName.isNotEmpty) 'Previously in $seriesName.', ...lines].join('\n');
}

/// "Listen" / "Stop" for [text].
class ReadAloudButton extends StatelessWidget {
  final String text;
  final ReadAloud? readAloud;
  const ReadAloudButton({super.key, required this.text, this.readAloud});

  @override
  Widget build(BuildContext context) {
    final reader = readAloud ?? ReadAloud.instance;
    return ListenableBuilder(
      listenable: reader,
      builder: (context, _) {
        final on = reader.isSpeaking(text);
        return TextButton.icon(
          onPressed: on ? reader.stop : () => reader.speak(text),
          icon: Icon(on ? SiteIcons.square : SiteIcons.volume2),
          label: Text(on ? 'Stop' : 'Listen'),
        );
      },
    );
  }
}
