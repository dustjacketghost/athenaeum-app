import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../main.dart' show rootNavigatorKey;
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/scoped_prefs.dart';
import '../../widgets/settings_tiles.dart';
import '../site_icons.dart';
import '../story/previously.dart' show FileRecapPlayer, RecapPlayer;
import 'read_aloud.dart';
import 'voice_picker.dart';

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

/// The server's voice for any text, or null when this server can't have one.
/// Throws when the server could not read it.
typedef ServerVoiceFetch = Future<Uint8List?> Function(String text);

Future<Uint8List?> appServerVoice(String text) => serverVoiceFrom(_appApi(), text);

/// The signed-in server, or null before sign-in or for a server without the
/// fork's routes.
ApiService? _appApi() {
  final ctx = rootNavigatorKey.currentContext;
  return ctx?.read<AuthProvider>().apiService;
}

Future<Uint8List?> serverVoiceFrom(ApiService? api, String text) async =>
    api is BookOrbitApiService ? api.stacksSpeak(text) : null;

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
  final String? providerId;
  final String? voice;

  /// Picked just for recaps, rather than following the website's read-aloud
  /// voice.
  final bool own;

  const RecapVoiceInfo({required this.ready, this.provider, this.providerId, this.voice, this.own = false});

  factory RecapVoiceInfo.fromJson(Map<String, dynamic> j) => RecapVoiceInfo(
    ready: j['ready'] == true,
    provider: j['provider'] as String?,
    providerId: j['providerId']?.toString(),
    voice: j['voice'] as String?,
    own: j['own'] == true,
  );

  String get description {
    if (!ready) return "Phone's voice. No voice is set up on the server (website Settings > Server > Text-to-Speech)";
    final name = [
      if (provider != null && provider!.isNotEmpty) provider!,
      if (voice != null && voice!.isNotEmpty) voice!,
    ].join(', ');
    final said = name.isEmpty ? "Server's voice" : "Server's voice: $name";
    return own ? said : '$said, same as your website read-aloud voice';
  }
}

Future<RecapVoiceInfo?> appRecapVoice() => recapVoiceFrom(_appApi());

Future<RecapVoiceInfo?> recapVoiceFrom(ApiService? api) async =>
    api is BookOrbitApiService ? RecapVoiceInfo.fromJson(await api.stacksRecapVoice()) : null;

const recapVoiceSample = 'This is how your recaps and reading help will sound.';

/// Opens the voice list. Answers true when the voice changed.
typedef RecapVoicePick = Future<bool> Function(BuildContext context, RecapVoiceInfo current);

Future<bool> appPickRecapVoice(BuildContext context, RecapVoiceInfo current) async {
  final api = _appApi();
  if (api is! BookOrbitApiService) return false;
  return VoicePickerScreen.show(context, ApiVoicePickerClient(api), current: current);
}

/// Settings > Playback: which voice reads recaps and reading help (tap to
/// pick another), its speed, and a sample to hear both.
class RecapVoiceSettingGroup extends StatefulWidget {
  final Future<RecapVoiceInfo?> Function() loadVoice;
  final RecapVoicePick pickVoice;
  final ReadAloud? readAloud;

  const RecapVoiceSettingGroup({
    super.key,
    this.loadVoice = appRecapVoice,
    this.pickVoice = appPickRecapVoice,
    this.readAloud,
  });

  @override
  State<RecapVoiceSettingGroup> createState() => _RecapVoiceSettingGroupState();
}

class _RecapVoiceSettingGroupState extends State<RecapVoiceSettingGroup> {
  double _speed = RecapSpeed.normal;
  String _voice = 'Checking...';
  RecapVoiceInfo? _info;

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
    RecapVoiceInfo? info;
    try {
      info = await widget.loadVoice();
      text = info?.description ?? "Phone's voice. This server has no voices";
    } catch (e) {
      text = "Couldn't reach the server to check. The phone's voice is used when it can't be reached";
    }
    if (mounted) {
      setState(() {
        _voice = text;
        _info = info;
      });
    }
  }

  Future<void> _pick() async {
    final info = _info;
    if (info == null || !info.ready) return;
    await _reader.stop();
    if (!mounted) return;
    final changed = await widget.pickVoice(context, info);
    if (!changed || !mounted) return;
    await _loadVoice();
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
          subtitle: _info?.ready == true ? '$_voice. Tap to change' : _voice,
          onTap: _info?.ready == true ? _pick : null,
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
