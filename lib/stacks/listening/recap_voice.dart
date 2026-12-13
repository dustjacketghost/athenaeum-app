import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../main.dart' show rootNavigatorKey;
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/scoped_prefs.dart';
import '../../widgets/settings_tiles.dart';
import '../site_icons.dart';
import 'read_aloud.dart';

/// Athenaeum: the voice that reads recaps and reading help aloud, and its own
/// speed, apart from the book's.
class RecapSpeed {
  static const key = 'stacks_recap_speed';
  static const normal = 1.25;
  static const min = 0.5;
  static const max = 2.0;

  static Future<double> get() async => clamp(await ScopedPrefs.getDouble(key) ?? normal);
  static Future<void> set(double speed) => ScopedPrefs.setDouble(key, clamp(speed));

  /// Kept to steps of 0.05 within [min] and [max].
  static double clamp(double speed) => (speed.clamp(min, max) * 20).round() / 20;

  static String label(double speed) {
    return '${speed.toStringAsFixed(2).replaceFirst(RegExp(r'0$'), '')}x';
  }
}

/// The phone voice's rate for [speed]: 0.5 is its normal pace and 1.0 its
/// fastest, on Android and iOS alike.
double phoneSpeechRate(double speed) => (speed * 0.5).clamp(0.0, 1.0);

/// What plays the server's recording: a second player beside the book's.
abstract class RecapPlayer {
  Future<void> play(Uint8List mp3, {required void Function() onDone});
  Future<void> stop();
}

class FileRecapPlayer implements RecapPlayer {
  final Future<double> Function() speed;
  FileRecapPlayer({Future<double> Function()? speed}) : speed = speed ?? RecapSpeed.get;

  static int _files = 0;
  late final String _name = 'athenaeum_voice_${_files++}.mp3';
  ja.AudioPlayer? _player;
  StreamSubscription<ja.PlayerState>? _sub;
  int _generation = 0;

  @override
  Future<void> play(Uint8List mp3, {required void Function() onDone}) async {
    await stop();
    final mine = _generation;
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$_name');
    await file.writeAsBytes(mp3, flush: true);
    if (mine != _generation) return;
    final player = _player = ja.AudioPlayer();
    var done = false;
    void finish() {
      if (done) return;
      done = true;
      onDone();
    }

    // play() only completes when playback ends, so wait for it to start or
    // fail: a failure has to reach the caller, which then uses the phone voice.
    final started = Completer<void>();
    _sub = player.playerStateStream.listen((s) {
      if (s.playing && !started.isCompleted) started.complete();
      if (s.processingState == ja.ProcessingState.completed) finish();
    }, onError: (_) => finish());
    await player.setFilePath(file.path);
    await player.setSpeed(await speed());
    if (mine != _generation) return;
    unawaited(
      player.play().then(
        (_) {},
        onError: (Object e) {
          if (!started.isCompleted) started.completeError(e);
        },
      ),
    );
    await started.future.timeout(const Duration(seconds: 10), onTimeout: () {});
  }

  @override
  Future<void> stop() async {
    _generation++;
    await _sub?.cancel();
    _sub = null;
    final player = _player;
    _player = null;
    await player?.stop();
    await player?.dispose();
  }
}

/// The server's voice for any text, or null when this server can't have one.
/// Throws when the server could not read it.
typedef ServerVoiceFetch = Future<Uint8List?> Function(String text);

Future<Uint8List?> appServerVoice(String text) async {
  final ctx = rootNavigatorKey.currentContext;
  if (ctx == null) return null;
  final api = ctx.read<AuthProvider>().apiService;
  if (api is! BookOrbitApiService) return null;
  return api.stacksSpeak(text);
}

/// Reads with the server's voice, and with the phone's when the server has
/// none or could not read the text.
class ServerVoiceSpeaker implements Speaker {
  final ServerVoiceFetch fetch;
  final RecapPlayer player;
  final Speaker fallback;
  int _generation = 0;

  ServerVoiceSpeaker({ServerVoiceFetch? fetch, RecapPlayer? player, Speaker? fallback})
    : fetch = fetch ?? appServerVoice,
      player = player ?? FileRecapPlayer(),
      fallback = fallback ?? PhoneSpeaker();

  @override
  Future<void> speak(String text, {required void Function() onDone}) async {
    final mine = ++_generation;
    Uint8List? mp3;
    try {
      mp3 = await fetch(text);
    } catch (e) {
      debugPrint('[ReadAloud] server voice unavailable, using the phone: $e');
    }
    if (mine != _generation) return;
    if (mp3 != null) {
      try {
        await player.play(mp3, onDone: onDone);
        return;
      } catch (e) {
        debugPrint('[ReadAloud] server voice failed to play, using the phone: $e');
        await player.stop();
      }
      if (mine != _generation) return;
    }
    await fallback.speak(text, onDone: onDone);
  }

  @override
  Future<void> stop() async {
    _generation++;
    await player.stop();
    await fallback.stop();
  }
}

/// The server voice the app uses, as the server reports it.
class RecapVoiceInfo {
  final bool ready;
  final String? provider;
  final String? voice;
  const RecapVoiceInfo({required this.ready, this.provider, this.voice});

  factory RecapVoiceInfo.fromJson(Map<String, dynamic> j) =>
      RecapVoiceInfo(ready: j['ready'] == true, provider: j['provider'] as String?, voice: j['voice'] as String?);

  String get description {
    if (!ready) return "Phone's voice. No voice is set up on the server (Admin > Settings > Text-to-Speech)";
    final name = [
      if (provider != null && provider!.isNotEmpty) provider!,
      if (voice != null && voice!.isNotEmpty) voice!,
    ].join(', ');
    return name.isEmpty ? "Server's voice" : "Server's voice: $name";
  }
}

Future<RecapVoiceInfo?> appRecapVoice() async {
  final ctx = rootNavigatorKey.currentContext;
  if (ctx == null) return null;
  final api = ctx.read<AuthProvider>().apiService;
  if (api is! BookOrbitApiService) return null;
  return RecapVoiceInfo.fromJson(await api.stacksRecapVoice());
}

const recapVoiceSample = 'This is how your recaps and reading help will sound.';

/// Settings > Playback: which voice reads recaps and reading help, its speed,
/// and a sample to hear both.
class RecapVoiceSettingGroup extends StatefulWidget {
  final Future<RecapVoiceInfo?> Function() loadVoice;
  final ReadAloud? readAloud;

  const RecapVoiceSettingGroup({super.key, this.loadVoice = appRecapVoice, this.readAloud});

  @override
  State<RecapVoiceSettingGroup> createState() => _RecapVoiceSettingGroupState();
}

class _RecapVoiceSettingGroupState extends State<RecapVoiceSettingGroup> {
  double _speed = RecapSpeed.normal;
  String _voice = 'Checking...';

  ReadAloud get _reader => widget.readAloud ?? ReadAloud.instance;

  @override
  void initState() {
    super.initState();
    RecapSpeed.get().then((s) {
      if (mounted) setState(() => _speed = s);
    });
    unawaited(_loadVoice());
  }

  Future<void> _loadVoice() async {
    String text;
    try {
      final info = await widget.loadVoice();
      text = info?.description ?? "Phone's voice. This server has no voices";
    } catch (e) {
      text = "Couldn't reach the server to check. The phone's voice is used when it can't be reached";
    }
    if (mounted) setState(() => _voice = text);
  }

  void _slide(double value) => setState(() => _speed = RecapSpeed.clamp(value));

  Future<void> _save(double value) => RecapSpeed.set(value);

  Future<void> _preset(double value) async {
    _slide(value);
    await _save(value);
  }

  Future<void> _sample() async {
    if (_reader.isSpeaking(recapVoiceSample)) {
      await _reader.stop();
    } else {
      await _reader.speak(recapVoiceSample);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return SettingsGroup(
      label: 'Recap and reading help voice',
      children: [
        SettingsTile(
          key: const ValueKey('recap-voice'),
          icon: SiteIcons.audioLines,
          title: 'Voice',
          subtitle: _voice,
          trailing: ListenableBuilder(
            listenable: _reader,
            builder: (context, _) {
              final on = _reader.isSpeaking(recapVoiceSample);
              return TextButton.icon(
                key: const ValueKey('recap-voice-sample'),
                onPressed: _sample,
                icon: Icon(on ? SiteIcons.square : SiteIcons.volume2),
                label: Text(on ? 'Stop' : 'Sample'),
              );
            },
          ),
        ),
        SettingsSliderTile(
          key: const ValueKey('recap-speed'),
          title: 'Speed',
          value: RecapSpeed.label(_speed),
          subtitle: 'For "Previously..." recaps and Listen buttons, separate from the book\'s speed',
          slider: Slider(
            value: _speed,
            min: RecapSpeed.min,
            max: RecapSpeed.max,
            divisions: ((RecapSpeed.max - RecapSpeed.min) * 20).round(),
            onChanged: _slide,
            onChangeEnd: _save,
          ),
          below: Wrap(
            spacing: 8,
            children: [
              for (final preset in const [1.0, 1.25, 1.5])
                ChoiceChip(
                  label: Text(RecapSpeed.label(preset)),
                  selected: _speed == preset,
                  selectedColor: cs.primaryContainer,
                  onSelected: (_) => _preset(preset),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
