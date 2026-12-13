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
import '../../services/audio_player_service.dart';
import '../../services/scoped_prefs.dart';
import '../../widgets/overlay_toast.dart';
import '../../widgets/settings_tiles.dart';
import '../listening/read_aloud.dart' show PhoneSpeaker, Speaker, spokenRecap;
import '../listening/recap_voice.dart' show RecapSpeed;
import '../site_icons.dart';

/// Athenaeum: "Previously..." reads the series recap aloud when a later book
/// of a series starts from the beginning, with a button to skip to the book.
/// The server's voice reads it when one is set up, else the phone's.

/// Only a start this close to the beginning counts as starting the book.
const previouslyStartWindow = 30.0;

/// A start the app was not on screen for (the car, the lock screen, a watch)
/// is still offered its recap when the app is next opened this early in the
/// book.
const previouslyLateWindow = 30 * 60.0;

String previouslyHeading(String? seriesName) =>
    seriesName == null || seriesName.isEmpty ? 'Previously...' : 'Previously in $seriesName';

class PreviouslyInfo {
  final String? seriesName;

  /// The book the recap covers, or null for the story so far.
  final String? bookTitle;
  final String? text;
  final ({int bookId, String? title})? writable;
  final bool voiceReady;
  final bool audioReady;

  const PreviouslyInfo({
    this.seriesName,
    this.bookTitle,
    this.text,
    this.writable,
    this.voiceReady = false,
    this.audioReady = false,
  });

  factory PreviouslyInfo.fromJson(Map<String, dynamic> j) {
    final recap = j['recap'];
    final writable = j['writable'];
    return PreviouslyInfo(
      seriesName: recap is Map ? '${recap['seriesName'] ?? ''}' : null,
      bookTitle: recap is Map ? recap['bookTitle'] as String? : null,
      text: recap is Map && recap['text'] is String ? recap['text'] as String : null,
      writable: writable is Map && writable['bookId'] is num
          ? (bookId: (writable['bookId'] as num).toInt(), title: writable['title'] as String?)
          : null,
      voiceReady: j['voiceReady'] == true,
      audioReady: j['audioReady'] == true,
    );
  }

  bool get hasRecap => text != null && text!.trim().isNotEmpty;

  /// What the phone's voice reads, the same words the server's voice gets.
  String get spoken => spokenRecap(text ?? '', seriesName: seriesName ?? '');
}

/// The server calls "Previously..." makes, so it can be tried with made-up answers.
abstract class PreviouslyClient {
  Future<PreviouslyInfo> info(int bookId);
  Future<Uint8List> audio(int bookId);
  Future<void> writeRecap(int bookId);
}

class BookOrbitPreviouslyClient implements PreviouslyClient {
  final BookOrbitApiService api;
  BookOrbitPreviouslyClient(this.api);

  @override
  Future<PreviouslyInfo> info(int bookId) async => PreviouslyInfo.fromJson(await api.stacksPreviously(bookId));

  @override
  Future<Uint8List> audio(int bookId) => api.stacksPreviouslyAudio(bookId);

  @override
  Future<void> writeRecap(int bookId) => api.stacksWriteRecap(bookId);
}

/// What plays the server's recording: a second player beside the book's.
abstract class RecapPlayer {
  Future<void> play(Uint8List mp3, {required void Function() onDone});
  Future<void> stop();
}

class FileRecapPlayer implements RecapPlayer {
  final Future<double> Function() speed;
  FileRecapPlayer({Future<double> Function()? speed}) : speed = speed ?? RecapSpeed.get;

  static int _files = 0;
  ja.AudioPlayer? _player;
  StreamSubscription<ja.PlayerState>? _sub;
  File? _file;
  int _generation = 0;

  @override
  Future<void> play(Uint8List mp3, {required void Function() onDone}) async {
    await stop();
    final mine = _generation;
    final dir = await getTemporaryDirectory();
    // Each play has its own file, so a stop still finishing deletes only its own.
    final file = File('${dir.path}/athenaeum_voice_${_files++}.mp3');
    if (mine != _generation) return;
    _file = file;
    await file.writeAsBytes(mp3, flush: true);
    if (mine != _generation) {
      // Stopped while writing: that stop found nothing to delete yet.
      await _delete(file);
      return;
    }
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
    unawaited(player.play().then((_) {}, onError: (Object e) {
      if (!started.isCompleted) started.completeError(e);
    }));
    await started.future.timeout(const Duration(seconds: 10), onTimeout: () {});
  }

  @override
  Future<void> stop() async {
    _generation++;
    final file = _file;
    _file = null;
    await _sub?.cancel();
    _sub = null;
    final player = _player;
    _player = null;
    await player?.stop();
    await player?.dispose();
    if (file != null) await _delete(file);
  }

  static Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on FileSystemException catch (_) {}
  }
}

class PreviouslySettings {
  static const key = 'stacks_previously_auto';
  static Future<bool> enabled() async => await ScopedPrefs.getBool(key) ?? true;
  static Future<void> setEnabled(bool on) => ScopedPrefs.setBool(key, on);

  static String _seenKey(String itemId) => 'stacks_previously_seen_$itemId';
  static Future<bool> seen(String itemId) async => await ScopedPrefs.getBool(_seenKey(itemId)) ?? false;
  static Future<void> markSeen(String itemId) => ScopedPrefs.setBool(_seenKey(itemId), true);
}

/// Notices a book starting from the beginning, once per book. Told about the
/// player by [onPlayer].
class PreviouslyTracker {
  final Future<bool> Function() enabled;
  final Future<bool> Function(String itemId) seen;
  final Future<void> Function(String itemId) markSeen;
  /// True once the server answered and the offer, if any, was shown; false
  /// when it could not be shown yet, so a later start tries again.
  final Future<bool> Function(String itemId) offer;

  /// The offer for a start that was missed: it asks first, since the book is
  /// already under way.
  final Future<bool> Function(String itemId) lateOffer;

  PreviouslyTracker({
    required this.enabled,
    required this.seen,
    required this.markSeen,
    required this.offer,
    Future<bool> Function(String itemId)? lateOffer,
  }) : lateOffer = lateOffer ?? offer;

  String? _item;
  bool _wasPlaying = false;
  String? _missed;
  final Set<String> _checking = {};

  /// Returns the check started when playing began, for tests to wait on.
  Future<void>? onPlayer(String? itemId, bool playing, double position) {
    if (itemId != _item) {
      _item = itemId;
      _wasPlaying = false;
    }
    if (itemId == null) return null;
    Future<void>? started;
    if (playing && !_wasPlaying && position < previouslyStartWindow) started = _started(itemId);
    _wasPlaying = playing;
    return started;
  }

  /// The app is back on screen with [itemId] in the player at [position].
  /// A book whose start could not be offered gets one late offer while it is
  /// still within [previouslyLateWindow].
  Future<void>? onResumed(String? itemId, double position) {
    final missed = _missed;
    if (missed == null) return null;
    if (itemId != missed || position >= previouslyLateWindow) {
      _missed = null;
      return null;
    }
    return _check(missed, lateOffer);
  }

  Future<void> _started(String itemId) => _check(itemId, offer);

  Future<void> _check(String itemId, Future<bool> Function(String itemId) offer) async {
    if (!_checking.add(itemId)) return;
    try {
      if (!await enabled() || await seen(itemId)) {
        if (_missed == itemId) _missed = null;
        return;
      }
      if (await offer(itemId)) {
        await markSeen(itemId);
        if (_missed == itemId) _missed = null;
      } else if (_item == itemId) {
        // Not for a book the player has since left: its late answer must not
        // take the place of the current book's.
        _missed = itemId;
      }
    } catch (e) {
      debugPrint('[Previously] $itemId: $e');
    } finally {
      _checking.remove(itemId);
    }
  }
}

class Previously {
  Previously._();
  static final Previously instance = Previously._();

  bool _started = false;
  final _tracker = PreviouslyTracker(
    enabled: PreviouslySettings.enabled,
    seen: PreviouslySettings.seen,
    markSeen: PreviouslySettings.markSeen,
    offer: _offer,
    lateOffer: (itemId) => _offer(itemId, late: true),
  );

  void start() {
    if (_started) return;
    _started = true;
    AudioPlayerService().addListener(_onPlayer);
    // Lives as long as the app: the binding keeps it.
    AppLifecycleListener(onResume: _onResumed);
  }

  static String? _book(AudioPlayerService p) => p.hasBook && p.currentEpisodeId == null ? p.currentItemId : null;

  void _onPlayer() {
    final p = AudioPlayerService();
    _tracker.onPlayer(_book(p), p.isPlaying, p.position.inMilliseconds / 1000.0);
  }

  void _onResumed() {
    final p = AudioPlayerService();
    _tracker.onResumed(_book(p), p.position.inMilliseconds / 1000.0);
  }

  static bool _onScreen() => WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  @visibleForTesting
  static Future<bool> offer(String itemId, {bool late = false}) => _offer(itemId, late: late);

  static Future<bool> _offer(String itemId, {bool late = false}) async {
    final bookId = int.tryParse(itemId);
    if (bookId == null) return true;
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null || !_onScreen()) return false;
    final api = ctx.read<AuthProvider>().apiService;
    if (api is! BookOrbitApiService) return true;
    return offerPreviously(
      bookId: bookId,
      client: BookOrbitPreviouslyClient(api),
      context: () => rootNavigatorKey.currentContext,
      navigator: () => rootNavigatorKey.currentState,
      stillCurrent: () => AudioPlayerService().currentItemId == itemId,
      stillWanted: PreviouslySettings.enabled,
      audioPlaying: () => AudioPlayerService().isPlaying,
      setAudio: (play) => play ? AudioPlayerService().play() : AudioPlayerService().pause(),
      onScreen: _onScreen,
      late: late,
    );
  }
}

/// Plays "Previously..." for [bookId] when its series has a recap, pausing the
/// book meanwhile. Without a recap but with a guide to write one from, a toast
/// asks first, since writing uses the AI connection. A [late] offer, for a book
/// already under way, always asks first. Returns false when nothing could be
/// shown yet (no screen, or another book took over the player). A toast is
/// held back while [onScreen] says the app is not in front: nobody would see
/// it, and the offer is made once.
Future<bool> offerPreviously({
  required int bookId,
  required PreviouslyClient client,
  required BuildContext? Function() context,
  NavigatorState? Function()? navigator,
  bool Function()? stillCurrent,
  Future<bool> Function()? stillWanted,
  required bool Function() audioPlaying,
  required Future<void> Function(bool play) setAudio,
  RecapPlayer? player,
  Speaker? speaker,
  bool Function()? onScreen,
  bool late = false,
}) async {
  final info = await client.info(bookId);
  if (stillCurrent != null && !stillCurrent()) return false;
  // Recaps may have been turned off while the server answered.
  if (stillWanted != null && !await stillWanted()) return false;
  Future<void> open({int? writeFirst}) async {
    if (stillCurrent != null && !stillCurrent()) return;
    final ctx = context();
    if (ctx == null || !ctx.mounted) return;
    final wasPlaying = audioPlaying();
    if (wasPlaying) await setAudio(false);
    if (!ctx.mounted) return;
    await showModalBottomSheet<void>(
      context: ctx,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => PreviouslySheet(
        bookId: bookId,
        client: client,
        info: info,
        writeFirst: writeFirst,
        player: player ?? FileRecapPlayer(),
        speaker: speaker ?? PhoneSpeaker(),
      ),
    );
    if (wasPlaying && (stillCurrent == null || stillCurrent())) await setAudio(true);
  }

  bool ask(String message, {int? writeFirst}) {
    const icon = SiteIcons.scrollText;
    void onTap() => unawaited(open(writeFirst: writeFirst));
    if (onScreen != null && !onScreen()) return false;
    final nav = navigator?.call();
    if (nav != null) {
      showNavigatorOverlayToast(nav, message, icon: icon, onTap: onTap);
      return true;
    }
    final ctx = context();
    if (ctx == null || !ctx.mounted) return false;
    showOverlayToast(ctx, message, icon: icon, onTap: onTap);
    return true;
  }

  if (info.hasRecap) {
    if (late) return ask('Missed the recap? Tap to hear "${previouslyHeading(info.seriesName)}"');
    final ctx = context();
    if (ctx == null || !ctx.mounted) return false;
    await open();
    return true;
  }
  final writable = info.writable;
  if (writable == null) return true;
  final title = writable.title == null || writable.title!.isEmpty ? 'the last book' : writable.title!;
  return ask('Tap to hear a recap of $title first', writeFirst: writable.bookId);
}

enum _Stage { writing, preparing, playing, failed }

class PreviouslySheet extends StatefulWidget {
  final int bookId;
  final PreviouslyClient client;
  final PreviouslyInfo info;

  /// Writes this earlier book's recap before playing.
  final int? writeFirst;
  final RecapPlayer player;
  final Speaker speaker;

  const PreviouslySheet({
    super.key,
    required this.bookId,
    required this.client,
    required this.info,
    required this.player,
    required this.speaker,
    this.writeFirst,
  });

  @override
  State<PreviouslySheet> createState() => _PreviouslySheetState();
}

class _PreviouslySheetState extends State<PreviouslySheet> {
  late PreviouslyInfo _info = widget.info;
  _Stage _stage = _Stage.preparing;
  bool _phoneVoice = false;
  String? _error;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    unawaited(_run());
  }

  @override
  void dispose() {
    _closed = true;
    unawaited(widget.player.stop());
    unawaited(widget.speaker.stop());
    super.dispose();
  }

  Future<void> _run() async {
    try {
      if (widget.writeFirst != null) {
        setState(() => _stage = _Stage.writing);
        await widget.client.writeRecap(widget.writeFirst!);
        final info = await widget.client.info(widget.bookId);
        if (_closed) return;
        setState(() => _info = info);
        if (!info.hasRecap) throw StateError('The recap was not saved');
      }
      if (_closed) return;
      setState(() => _stage = _Stage.preparing);
      if (_info.voiceReady) {
        try {
          final mp3 = await widget.client.audio(widget.bookId);
          if (_closed) return;
          setState(() => _stage = _Stage.playing);
          await widget.player.play(mp3, onDone: _done);
          return;
        } catch (e) {
          debugPrint('[Previously] server voice failed, using the phone: $e');
          await widget.player.stop();
        }
      }
      if (_closed) return;
      setState(() {
        _phoneVoice = true;
        _stage = _Stage.playing;
      });
      await widget.speaker.speak(_info.spoken, onDone: _done);
    } catch (e) {
      debugPrint('[Previously] ${widget.bookId}: $e');
      if (_closed) return;
      setState(() {
        _stage = _Stage.failed;
        _error = e is StacksApiException && e.message != null ? e.message : "Couldn't get the recap ready.";
      });
    }
  }

  void _done() {
    if (_closed || !mounted) return;
    Navigator.of(context).maybePop();
  }

  void _skip() => Navigator.of(context).maybePop();

  Future<void> _turnOff() async {
    await PreviouslySettings.setEnabled(false);
    if (mounted) _skip();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final status = switch (_stage) {
      _Stage.writing => 'Writing the recap...',
      _Stage.preparing => _info.audioReady || !_info.voiceReady ? 'Starting...' : 'Getting the voice ready...',
      _Stage.playing => _phoneVoice ? "Read by the phone's voice" : "Read by your server's voice",
      _Stage.failed => _error ?? "Couldn't get the recap ready.",
    };
    final busy = _stage == _Stage.writing || _stage == _Stage.preparing;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.75),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(SiteIcons.scrollText, color: cs.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                previouslyHeading(_info.seriesName),
                style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ),
          ]),
          if (_info.bookTitle != null) ...[
            const SizedBox(height: 2),
            Text('A recap of ${_info.bookTitle}', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ],
          const SizedBox(height: 12),
          Row(children: [
            if (busy)
              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
            else
              Icon(_stage == _Stage.failed ? SiteIcons.circleAlert : SiteIcons.audioLines,
                  size: 16, color: _stage == _Stage.failed ? cs.error : cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text(status,
                  key: const Key('previously-status'),
                  style: tt.bodySmall?.copyWith(color: _stage == _Stage.failed ? cs.error : cs.onSurfaceVariant)),
            ),
          ]),
          if (_phoneVoice) ...[
            const SizedBox(height: 4),
            Text('Set up a voice on the website (Settings > Text-to-Speech) for a better one.',
                style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          ],
          if (_info.hasRecap) ...[
            const SizedBox(height: 12),
            Flexible(
              child: SingleChildScrollView(
                child: Text(_info.text!.trim(), style: tt.bodyMedium?.copyWith(height: 1.45)),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Row(children: [
            TextButton(key: const Key('previously-off'), onPressed: _turnOff, child: const Text("Don't play these")),
            const Spacer(),
            FilledButton.icon(
              key: const Key('previously-skip'),
              onPressed: _skip,
              icon: const Icon(SiteIcons.skipForward),
              label: Text(_stage == _Stage.failed ? 'Go to the book' : 'Skip to the book'),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Settings > Playback switch for "Previously...".
class PreviouslySettingGroup extends StatefulWidget {
  const PreviouslySettingGroup({super.key});

  @override
  State<PreviouslySettingGroup> createState() => _PreviouslySettingGroupState();
}

class _PreviouslySettingGroupState extends State<PreviouslySettingGroup> {
  bool _on = true;

  @override
  void initState() {
    super.initState();
    PreviouslySettings.enabled().then((on) {
      if (mounted) setState(() => _on = on);
    });
  }

  Future<void> _set(bool value) async {
    setState(() => _on = value);
    await PreviouslySettings.setEnabled(value);
  }

  @override
  Widget build(BuildContext context) {
    return SettingsGroup(
      label: 'Series recaps',
      children: [
        SettingsSwitchTile(
          key: const ValueKey('previously-setting'),
          title: 'Play "Previously..." before later books',
          subtitle: _on
              ? 'Starting book 2 or later of a series from the beginning reads the recap first, with a skip button'
              : 'Off',
          value: _on,
          onChanged: _set,
        ),
      ],
    );
  }
}
