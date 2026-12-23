import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../widgets/overlay_toast.dart';
import '../site_icons.dart';
import '../story/previously.dart' show FileRecapPlayer, RecapPlayer;
import 'recap_voice.dart' show RecapVoiceInfo;

/// Athenaeum: one voice the server offers, as `GET /tts/voices` lists it.
class TtsVoiceOption {
  final String id;
  final String name;
  final String locale;
  final String gender;
  final String providerId;
  final String providerName;

  const TtsVoiceOption({
    required this.id,
    required this.name,
    this.locale = '',
    this.gender = '',
    required this.providerId,
    this.providerName = '',
  });

  factory TtsVoiceOption.fromJson(Map<String, dynamic> j) {
    String text(String key) => (j[key] ?? '').toString().trim();
    final id = text('id');
    final name = text('name');
    final short = text('shortName');
    return TtsVoiceOption(
      id: id,
      name: name.isNotEmpty ? name : (short.isNotEmpty ? short : id),
      locale: text('locale'),
      gender: text('gender'),
      providerId: text('providerId'),
      providerName: text('providerName'),
    );
  }

  /// Whether this is the voice [info] names: by provider id, or by provider
  /// name on a server that sends no id.
  bool isVoice(RecapVoiceInfo info) {
    if (info.voice == null || id != info.voice) return false;
    final pid = info.providerId;
    if (pid != null && pid.isNotEmpty) return providerId == pid;
    final name = info.provider;
    return name == null || name.isEmpty || providerName == name;
  }

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [name, id, locale, gender, providerName].any((s) => s.toLowerCase().contains(q));
  }
}

/// Lists the server's voices, saves the recap voice and fetches samples.
abstract class VoicePickerClient {
  Future<List<TtsVoiceOption>> voices();

  /// Saves [voice] for recaps, or with null goes back to the website's
  /// read-aloud voice.
  Future<void> choose(TtsVoiceOption? voice);
  Future<Uint8List> sample(TtsVoiceOption voice);
}

class ApiVoicePickerClient implements VoicePickerClient {
  final BookOrbitApiService api;
  const ApiVoicePickerClient(this.api);

  @override
  Future<List<TtsVoiceOption>> voices() async => [
    for (final v in await api.stacksTtsVoices())
      if (v is Map<String, dynamic>) TtsVoiceOption.fromJson(v),
  ].where((v) => v.id.isNotEmpty && v.providerId.isNotEmpty).toList();

  @override
  Future<void> choose(TtsVoiceOption? voice) async {
    if (voice == null) {
      await api.stacksClearRecapVoice();
    } else {
      await api.stacksSetRecapVoice(voice.providerId, voice.id);
    }
  }

  @override
  Future<Uint8List> sample(TtsVoiceOption voice) => api.stacksTtsPreview(voice.providerId, voice.id);
}

/// Settings > Playback > Recap and reading help voice > Voice: every voice the
/// server offers, with a sample of each, for recaps and Listen buttons only.
/// The website's read-aloud voice stays as it is. Closes with true when the
/// voice changed.
class VoicePickerScreen extends StatefulWidget {
  final VoicePickerClient client;
  final RecapVoiceInfo current;
  final RecapPlayer? player;

  const VoicePickerScreen({super.key, required this.client, required this.current, this.player});

  static Future<bool> show(BuildContext context, VoicePickerClient client, {required RecapVoiceInfo current}) async =>
      await Navigator.of(context).push(
        MaterialPageRoute<bool>(builder: (_) => VoicePickerScreen(client: client, current: current)),
      ) ==
      true;

  @override
  State<VoicePickerScreen> createState() => _VoicePickerScreenState();
}

class _VoicePickerScreenState extends State<VoicePickerScreen> {
  late final RecapPlayer _player = widget.player ?? FileRecapPlayer();
  List<TtsVoiceOption>? _voices;
  String? _loadError;
  String _query = '';
  String? _provider;

  /// The row being saved: a voice, or [_sameKey] for the read-aloud voice.
  Object? _saving;
  static const _sameKey = 'same';

  /// The voice being sampled, and whether its sample is still on its way.
  TtsVoiceOption? _sampling;
  bool _sampleLoading = false;
  int _sampleGeneration = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _sampleGeneration++;
    unawaited(_player.stop());
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _voices = null;
      _loadError = null;
    });
    try {
      final voices = await widget.client.voices();
      if (mounted) setState(() => _voices = voices);
    } catch (e) {
      debugPrint('[VoicePicker] voices failed: $e');
      if (mounted) setState(() => _loadError = "Couldn't load the server's voices");
    }
  }

  List<({String id, String name})> get _providers {
    final seen = <String, String>{};
    for (final v in _voices ?? const <TtsVoiceOption>[]) {
      seen.putIfAbsent(v.providerId, () => v.providerName.isEmpty ? 'Provider ${v.providerId}' : v.providerName);
    }
    return [for (final e in seen.entries) (id: e.key, name: e.value)];
  }

  List<TtsVoiceOption> get _shown => [
    for (final v in _voices ?? const <TtsVoiceOption>[])
      if ((_provider == null || v.providerId == _provider) && v.matches(_query)) v,
  ];

  bool _isCurrent(TtsVoiceOption v) => widget.current.own && v.isVoice(widget.current);

  Future<void> _chooseSame() => _choose(null);

  Future<void> _choose(TtsVoiceOption? voice) async {
    // Saved even when it looks current: another device may have changed it since this list opened.
    if (_saving != null) return;
    setState(() => _saving = voice ?? _sameKey);
    try {
      await widget.client.choose(voice);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      debugPrint('[VoicePicker] save failed: $e');
      if (!mounted) return;
      setState(() => _saving = null);
      showOverlayToast(context, "Couldn't save the voice. Try again", icon: Icons.error_outline_rounded);
    }
  }

  Future<void> _sample(TtsVoiceOption voice) async {
    final mine = ++_sampleGeneration;
    await _player.stop();
    if (!mounted || mine != _sampleGeneration) return;
    if (identical(_sampling, voice)) {
      setState(() {
        _sampling = null;
        _sampleLoading = false;
      });
      return;
    }
    setState(() {
      _sampling = voice;
      _sampleLoading = true;
    });
    void done() {
      if (mounted && mine == _sampleGeneration) {
        setState(() {
          _sampling = null;
          _sampleLoading = false;
        });
      }
    }

    try {
      final mp3 = await widget.client.sample(voice);
      if (!mounted || mine != _sampleGeneration) return;
      setState(() => _sampleLoading = false);
      await _player.play(mp3, onDone: done);
    } catch (e) {
      debugPrint('[VoicePicker] sample failed: $e');
      if (!mounted || mine != _sampleGeneration) return;
      done();
      showOverlayToast(context, "Couldn't play a sample of that voice", icon: Icons.error_outline_rounded);
    }
  }

  void _search(String value) => setState(() => _query = value);

  void _pickProvider(String? id) => setState(() => _provider = id);

  @override
  Widget build(BuildContext context) {
    // A save finishing after Back would leave Settings showing the old voice.
    return PopScope(
      canPop: _saving == null,
      child: Scaffold(
        appBar: AppBar(title: const Text('Voice')),
        body: _body(context),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    if (_loadError != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_loadError!, style: tt.bodyLarge),
            const SizedBox(height: 12),
            FilledButton.tonal(onPressed: _load, child: const Text('Try again')),
          ],
        ),
      );
    }
    final voices = _voices;
    if (voices == null) return const Center(child: CircularProgressIndicator());
    if (voices.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'The server has no voices yet. An admin adds them on the website under Settings > Server > Text-to-Speech',
            textAlign: TextAlign.center,
            style: tt.bodyLarge,
          ),
        ),
      );
    }
    final providers = _providers;
    final shown = _shown;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: Text(
            'Reads "Previously..." recaps and Listen buttons. Your read-aloud voice on the website stays as it is',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
          child: TextField(
            key: const ValueKey('voice-search'),
            onChanged: _search,
            decoration: const InputDecoration(
              prefixIcon: Icon(SiteIcons.search),
              hintText: 'Search voices',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
        ),
        if (providers.length > 1)
          SizedBox(
            height: 48,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              children: [
                _ProviderChip(label: 'All providers', id: null, selected: _provider == null, onPick: _pickProvider),
                for (final p in providers)
                  _ProviderChip(label: p.name, id: p.id, selected: _provider == p.id, onPick: _pickProvider),
              ],
            ),
          ),
        _sameRow(context),
        const Divider(height: 1),
        Expanded(
          child: shown.isEmpty
              ? Center(child: Text('No voices match', style: tt.bodyLarge))
              : ListView.builder(
                  itemCount: shown.length,
                  itemBuilder: (context, i) => _row(context, shown[i], showProvider: providers.length > 1),
                ),
        ),
      ],
    );
  }

  Widget _sameRow(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final current = !widget.current.own;
    return ListTile(
      key: const ValueKey('voice-same'),
      leading: _mark(context, saving: _saving == _sameKey, current: current),
      title: Text(
        'Same as my read-aloud voice',
        style: current ? TextStyle(color: cs.primary, fontWeight: FontWeight.w600) : null,
      ),
      subtitle: const Text('Follows Settings > Text-to-Speech on the website'),
      selected: current,
      onTap: _chooseSame,
    );
  }

  Widget _mark(BuildContext context, {required bool saving, required bool current}) => SizedBox(
    width: 24,
    child: saving
        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
        : current
        ? Icon(SiteIcons.check, color: Theme.of(context).colorScheme.primary)
        : null,
  );

  Widget _row(BuildContext context, TtsVoiceOption v, {required bool showProvider}) {
    final cs = Theme.of(context).colorScheme;
    final current = _isCurrent(v);
    final sampling = identical(_sampling, v);
    final details = [
      if (v.locale.isNotEmpty) v.locale,
      if (v.gender.isNotEmpty) v.gender,
      if (showProvider && v.providerName.isNotEmpty) v.providerName,
    ].join(' · ');
    return ListTile(
      key: ValueKey('voice-${v.providerId}-${v.id}'),
      leading: _mark(context, saving: identical(_saving, v), current: current),
      title: Text(v.name, style: current ? TextStyle(color: cs.primary, fontWeight: FontWeight.w600) : null),
      subtitle: details.isEmpty ? null : Text(details),
      selected: current,
      onTap: () => _choose(v),
      trailing: IconButton(
        key: ValueKey('voice-sample-${v.providerId}-${v.id}'),
        tooltip: sampling ? 'Stop' : 'Play a sample',
        onPressed: () => _sample(v),
        icon: sampling && _sampleLoading
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : Icon(sampling ? SiteIcons.square : SiteIcons.volume2),
      ),
    );
  }
}

class _ProviderChip extends StatelessWidget {
  final String label;
  final String? id;
  final bool selected;
  final void Function(String? id) onPick;

  const _ProviderChip({required this.label, required this.id, required this.selected, required this.onPick});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 8),
    child: ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: Theme.of(context).colorScheme.primaryContainer,
      onSelected: (_) => onPick(id),
    ),
  );
}
