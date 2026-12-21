import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../main.dart' show rootNavigatorKey;
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/audio_locator.dart';
import '../../services/audio_player_service.dart';
import '../../services/ebook_cache.dart';
import '../../services/epub_book_text.dart';
import '../../services/find_in_ebook.dart';
import '../../services/narration_service.dart';
import '../../services/scoped_prefs.dart';
import '../../widgets/overlay_toast.dart';
import '../../widgets/settings_tiles.dart';
import '../site_icons.dart';
import 'scene_skip_core.dart';

export 'scene_skip_core.dart';

class SceneSkipSettings {
  static const key = 'stacks_scene_skip';
  static Future<bool> enabled() async => await ScopedPrefs.getBool(key) ?? false;
  static Future<void> setEnabled(bool on) async {
    await ScopedPrefs.setBool(key, on);
    SceneSkip.instance.refresh();
  }
}

abstract class SceneSkipClient {
  Future<SceneSkipStatus> status(int bookId, int? fileId);

  /// [again] replaces a finished scan; [anyway] scans a book outside the
  /// server's scan rule, as a scan someone asks for does.
  Future<SceneSkipStatus> scan(int bookId, int? fileId, {bool again = false, bool anyway = false});
  Future<SceneSkipEstimate> estimate(int bookId, int? fileId);
}

class BookOrbitSceneSkipClient implements SceneSkipClient {
  final BookOrbitApiService api;
  BookOrbitSceneSkipClient(this.api);

  @override
  Future<SceneSkipStatus> status(int bookId, int? fileId) async =>
      SceneSkipStatus.fromJson(await api.stacksSceneSkip(bookId, fileId: fileId));

  @override
  Future<SceneSkipStatus> scan(int bookId, int? fileId, {bool again = false, bool anyway = false}) async =>
      SceneSkipStatus.fromJson(await api.stacksSceneSkipScan(bookId, fileId: fileId, again: again, anyway: anyway));

  @override
  Future<SceneSkipEstimate> estimate(int bookId, int? fileId) async =>
      SceneSkipEstimate.fromJson(await api.stacksSceneSkipEstimate(bookId, fileId: fileId));
}

/// The book's scenes once the server has them: starts a scan when there is
/// none and the listener may start one, then waits while it runs. Null when
/// there is nothing to skip with, or [stillWanted] turns false. A failed scan
/// is not retried here, since each scan is paid for.
Future<SceneSkipStatus?> readyScenes(
  SceneSkipClient client,
  int bookId,
  int? fileId, {
  required bool Function() stillWanted,
  Duration poll = const Duration(seconds: 30),
  int maxPolls = 120,
  Future<void> Function(Duration) wait = Future<void>.delayed,
}) async {
  var status = await client.status(bookId, fileId);
  if (status.state == 'none' && status.canScan && stillWanted()) {
    status = await client.scan(bookId, status.fileId ?? fileId);
  }
  for (var polls = 0; status.state == 'running' && polls < maxPolls; polls++) {
    await wait(poll);
    if (!stillWanted()) return null;
    status = await client.status(bookId, status.fileId ?? fileId);
  }
  return status.state == 'ready' ? status : null;
}

/// The phone's copy of the EPUB, as Find in audiobook reads it.
class _EpubSource implements BookTextSource {
  _EpubSource(this.book);
  final EpubBookText book;

  @override
  Future<List<String>> spineHrefs() async => book.spine;

  @override
  String? chapterForHref(String href) => book.chapterForHref(href);

  @override
  Future<List<double>> sectionCharCounts(int from, int to) async => [
        for (var i = from; i <= to && i < book.spine.length; i++) book.sectionLength(i).toDouble(),
      ];

  @override
  Future<Map<String, dynamic>?> locateTranscriptInSection(int si, String transcript) async {
    final m = matchTranscript(book.sectionText(si), transcript);
    return m == null ? null : {'s': m.s, 'e': m.e, 'fine': m.fine};
  }
}

/// Where scene skipping stands for the book playing now.
enum SceneSkipPhase {
  /// Skip sex scenes is off in Settings.
  off,

  /// Reading the book's scan and placing its scenes.
  checking,

  /// The book has no EPUB, so it can't be scanned.
  noEpub,

  /// No finished scan yet, or it could not be read; looked at again later.
  waiting,

  /// The scan found nothing to skip.
  noScenes,

  /// The scenes could not be placed in the audio.
  unplaced,

  /// The scenes are placed and are being skipped.
  skipping,
}

class SceneSkipPlayback {
  final String itemId;
  final SceneSkipPhase phase;

  /// Each scene's place in the audio, in the scan's order, when [phase] is skipping.
  final List<SkipRange?> placed;

  const SceneSkipPlayback(this.itemId, this.phase, [this.placed = const []]);
}

/// Skips the scenes of the playing audiobook when Settings > Playback >
/// "Skip sex scenes" is on, with a toast to hear the scene after all.
class SceneSkip {
  SceneSkip._();
  static final SceneSkip instance = SceneSkip._();

  bool _started = false;
  String? _item;
  int _generation = 0;
  SceneSkipper? _skipper;
  StreamSubscription<Duration>? _sub;

  /// Where skipping stands for the book playing now; null when none is.
  final ValueNotifier<SceneSkipPlayback?> playback = ValueNotifier(null);

  /// The generation whose set-up is still running, and when the last one ended.
  int? _preparing;
  DateTime? _checkedAt;
  bool _wasPlaying = false;

  /// A book with no scenes to skip yet is checked again this often while it
  /// plays, and when play starts again after this long, so a scan that ends
  /// after the book started (one run from the website, say) is picked up.
  static const recheckAfter = Duration(minutes: 5);

  void start() {
    if (_started) return;
    _started = true;
    AudioPlayerService().addListener(_onPlayer);
    Timer.periodic(recheckAfter, (_) => _recheck());
  }

  /// The setting changed: set up again for the book playing now.
  void refresh() {
    _item = null;
    _onPlayer();
  }

  /// Someone started a scan of [itemId] by hand: when it is the book playing,
  /// wait for that scan, since the book may be outside the scan rule.
  void scanStarted(String itemId) {
    if (_item == itemId) refresh();
  }

  /// The book page saw a finished scan of [itemId]: when it is playing with
  /// nothing to skip yet, look again now.
  void scanReady(String itemId) {
    if (_item == itemId) _recheck(force: true);
  }

  void _onPlayer() {
    final p = AudioPlayerService();
    final id = p.hasBook && p.currentEpisodeId == null ? p.currentItemId : null;
    final playing = p.isPlaying;
    final resumed = playing && !_wasPlaying;
    _wasPlaying = playing;
    if (id == _item) {
      if (resumed) _recheck();
      return;
    }
    _item = id;
    _restart();
  }

  void _restart() {
    final id = _item;
    final generation = ++_generation;
    _sub?.cancel();
    _sub = null;
    _skipper = null;
    playback.value = null;
    if (id != null) unawaited(_run(id, generation));
  }

  void _recheck({bool force = false}) {
    if (_item == null || _skipper != null || _preparing == _generation) return;
    if (!force) {
      // Only a scan not picked up yet, or scenes that would not place, can change by waiting.
      final phase = playback.value?.phase;
      if (!_wasPlaying || phase == SceneSkipPhase.off || phase == SceneSkipPhase.noEpub || phase == SceneSkipPhase.noScenes) return;
      final at = _checkedAt;
      if (at != null && DateTime.now().difference(at) < recheckAfter) return;
    }
    _restart();
  }

  Future<void> _run(String itemId, int generation) async {
    _preparing = generation;
    try {
      await _prepare(itemId, generation);
    } finally {
      if (_preparing == generation) {
        _preparing = null;
        _checkedAt = DateTime.now();
      }
    }
  }

  bool _current(String id, int generation) => _item == id && _generation == generation;

  /// Retries after a failed read (no connection, say), at 1, 2 and 4 minutes.
  static const int _maxRetries = 3;

  void _report(String itemId, int generation, SceneSkipPhase phase, [List<SkipRange?> placed = const []]) {
    if (_current(itemId, generation)) playback.value = SceneSkipPlayback(itemId, phase, placed);
  }

  Future<void> _prepare(String itemId, int generation, {int attempt = 0}) async {
    try {
      if (!await SceneSkipSettings.enabled()) return _report(itemId, generation, SceneSkipPhase.off);
      final bookId = int.tryParse(itemId);
      final ctx = rootNavigatorKey.currentContext;
      if (bookId == null || ctx == null) return;
      final api = ctx.read<AuthProvider>().apiService;
      if (api is! BookOrbitApiService) return;
      if (attempt == 0) _report(itemId, generation, SceneSkipPhase.checking);
      final item = await api.getLibraryItem(itemId);
      if (item == null) throw StateError('book details could not be read');
      final ebook = resolveEbookFile(item);
      if (ebook == null || ebookExtFromFile(ebook) != '.epub') return _report(itemId, generation, SceneSkipPhase.noEpub);
      final status = await readyScenes(
        BookOrbitSceneSkipClient(api),
        bookId,
        int.tryParse('${ebook['ino']}'),
        stillWanted: () => _current(itemId, generation),
      );
      if (!_current(itemId, generation)) return;
      if (status == null) return _report(itemId, generation, SceneSkipPhase.waiting);
      if (status.scenes.isEmpty) return _report(itemId, generation, SceneSkipPhase.noScenes);
      final placed = await _place(api, itemId, item, ebook, status);
      final ranges = mergeSkipRanges(placed);
      if (!_current(itemId, generation)) return;
      if (ranges.isEmpty) return _report(itemId, generation, SceneSkipPhase.unplaced);
      debugPrint('[SceneSkip] $itemId: ${ranges.join(', ')}');
      _skipper = SceneSkipper(ranges);
      _sub = AudioPlayerService().absolutePositionStream.listen(_onPosition);
      _report(itemId, generation, SceneSkipPhase.skipping, placed);
    } catch (e) {
      debugPrint('[SceneSkip] $itemId: $e');
      if (attempt >= _maxRetries) return _report(itemId, generation, SceneSkipPhase.waiting);
      await Future<void>.delayed(Duration(minutes: 1 << attempt));
      if (_current(itemId, generation)) await _prepare(itemId, generation, attempt: attempt + 1);
    }
  }

  Future<List<SkipRange?>> _place(
    ApiService api,
    String itemId,
    Map<String, dynamic>? item,
    Map<String, dynamic> ebook,
    SceneSkipStatus status,
  ) async {
    final title = ((item?['media'] as Map?)?['metadata'] as Map?)?['title'] as String? ?? '';
    final file = await NarrationService.instance.readerFile(api, itemId, ebook, title);
    final book = EpubBookText.open(file.path);
    if (book == null) return const [];
    try {
      final locator = AudioLocator(itemId, _EpubSource(book));
      final audio = await resolveAudioChapters(itemId, api);
      return await placeEachScene(
        scenes: status.scenes,
        serverChars: status.sectionChars,
        phoneChars: (si) => si < book.spine.length ? book.sectionLength(si) : 0,
        duration: audio.duration,
        estimate: (si, offset, total) async => (await locator.estimate(
          {'si': si, 'offset': offset, 'total': total, 'href': book.spine[si]},
          api,
        ))
            ?.est,
      );
    } finally {
      book.close();
    }
  }

  /// Plays scene [scene] of the playing book [itemId] from its start, and
  /// leaves it unskipped from then on, as the toast's tap does.
  Future<void> listenTo(String itemId, int scene) async {
    final skipper = _skipper;
    final now = playback.value;
    if (skipper == null || _item != itemId || now == null || now.itemId != itemId || scene >= now.placed.length) return;
    final range = now.placed[scene];
    if (range == null) return;
    final i = skipper.rangeAt(range.start);
    if (i != null) skipper.hear(i);
    await AudioPlayerService().seekTo(_at(range.start), logDetail: 'scene listened to');
  }

  void _onPosition(Duration position) {
    final skipper = _skipper;
    final player = AudioPlayerService();
    if (skipper == null) return;
    final i = skipper.onPosition(position.inMilliseconds / 1000.0, player.isPlaying);
    if (i == null) return;
    final range = skipper.ranges[i];
    unawaited(player.seekTo(_at(range.end), logDetail: 'scene skipped'));
    if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) return;
    showNavigatorOverlayToast(
      rootNavigatorKey.currentState,
      'Skipped a scene. Tap to hear it.',
      icon: SiteIcons.fastForward,
      onTap: () {
        if (_skipper != skipper) return;
        skipper.hear(i);
        unawaited(player.seekTo(_at(range.start), logDetail: 'skipped scene undone'));
      },
    );
  }

  static Duration _at(double seconds) => Duration(milliseconds: (seconds * 1000).round());
}

class SceneSkipSettingGroup extends StatefulWidget {
  const SceneSkipSettingGroup({super.key});

  @override
  State<SceneSkipSettingGroup> createState() => _SceneSkipSettingGroupState();
}

class _SceneSkipSettingGroupState extends State<SceneSkipSettingGroup> {
  bool _on = false;

  @override
  void initState() {
    super.initState();
    SceneSkipSettings.enabled().then((on) {
      if (mounted) setState(() => _on = on);
    });
  }

  Future<void> _set(bool value) async {
    setState(() => _on = value);
    await SceneSkipSettings.setEnabled(value);
  }

  @override
  Widget build(BuildContext context) {
    return SettingsGroup(
      label: 'Scene skip',
      children: [
        SettingsSwitchTile(
          key: const ValueKey('scene-skip-setting'),
          title: 'Skip sex scenes',
          subtitle: _on
              ? 'Audiobooks with an EPUB skip past sex scenes the server found in the book. Tap the notice to hear one after all'
              : 'Off',
          value: _on,
          onChanged: _set,
        ),
      ],
    );
  }
}
