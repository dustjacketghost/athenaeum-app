import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:vibration/vibration.dart';

import '../../main.dart' show rootNavigatorKey;
import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../../services/audio_locator.dart';
import '../../services/audio_player_service.dart';
import '../../services/download_service.dart';
import '../../services/ebook_cache.dart';
import '../../services/epub_book_text.dart';
import '../../services/find_in_ebook.dart';
import '../../services/narration_service.dart';
import '../../services/scoped_prefs.dart';
import '../../services/sync_point_store.dart';
import '../../services/transcription_service.dart';
import '../../widgets/settings_tiles.dart';
import 'scene_listen_check.dart';
import 'scene_skip_core.dart';

export 'scene_skip_core.dart';

class SceneSkipSettings {
  static const key = 'stacks_scene_skip';
  static const buzzKey = 'stacks_scene_skip_buzz';
  static Future<bool> enabled() async => await ScopedPrefs.getBool(key) ?? false;
  static Future<void> setEnabled(bool on) async {
    await ScopedPrefs.setBool(key, on);
    SceneSkip.instance.refresh();
  }

  /// Buzz the phone when a scene's countdown starts.
  static Future<bool> buzz() async => await ScopedPrefs.getBool(buzzKey) ?? true;
  static Future<void> setBuzz(bool on) => ScopedPrefs.setBool(buzzKey, on);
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

/// The listening check's view of the phone's EPUB copy, heard through [locator].
class EpubListenBook implements ListenBook {
  EpubListenBook(this.book, this.locator, this.points, this.api);
  final EpubBookText book;
  final AudioLocator locator;
  @override
  final List<SyncPoint> points;
  final ApiService api;

  @override
  int sectionLength(int si) => si < book.spine.length ? book.sectionLength(si) : 0;

  @override
  Future<double?> locate(SceneEnd end) async {
    try {
      return await locator.locate(
        {'si': end.si, 'offset': end.offset, 'total': end.total, 'href': book.spine[end.si], 'pct': end.pct},
        api,
      );
    } on TranscriptionException {
      throw const ListenLater();
    }
  }

  @override
  void close() => book.close();
}

/// Skips the scenes of the playing audiobook when Settings > Playback >
/// "Skip sex scenes" is on, with a toast to hear the scene after all.
class SceneSkip {
  SceneSkip._();
  static final SceneSkip instance = SceneSkip._();

  bool _started = false;
  final SceneSkipChecks _checks = SceneSkipChecks();
  SceneSkipper? _skipper;
  StreamSubscription<Duration>? _sub;

  /// Where skipping stands for the book playing now; null when none is.
  final ValueNotifier<SceneSkipPlayback?> playback = ValueNotifier(null);

  /// The scene about to be skipped in the playing book, while its countdown
  /// runs; null otherwise.
  ValueNotifier<SceneCountdown?> get countdown => _countdowns.showing;

  /// The scene playing now that the listener chose to hear; null otherwise.
  ValueNotifier<HeardScene?> get hearing => _countdowns.hearing;

  /// The scene just skipped in the playing book, while it can be undone.
  ValueNotifier<HeardScene?> get skipped => _countdowns.skipped;

  /// How long the skip in [skipped] can still be undone.
  Duration get undoLeft => _countdowns.undoLeft;
  final SceneCountdowns _countdowns = SceneCountdowns();

  final Set<String> _downloading = {};
  KeptHeard? _keepHeard;
  final Set<Future<int>> _placing = {};

  @visibleForTesting
  SceneListenCheck listenCheck = SceneListenCheck(canListen: _canListen, stillOn: SceneSkipSettings.enabled);

  static Future<bool> _canListen(String itemId) async =>
      TranscriptionService.instance.canTranscribeBook(itemId) && await TranscriptionService.instance.canTranscribeNow();

  void start() {
    if (_started) return;
    _started = true;
    AudioPlayerService().addListener(_onPlayer);
    DownloadService().addListener(onDownloads);
    hearing.addListener(_refreshControls);
    skipped.addListener(_refreshControls);
    // Ticks often so a look falls due soon after the wait, whenever the last one ended.
    Timer.periodic(const Duration(minutes: 1), (_) => _recheck());
  }

  /// The setting changed: set up again for the book playing now.
  void refresh() {
    _checks.forget();
    _onPlayer();
  }

  /// Someone started a scan of [itemId] by hand: when it is the book playing,
  /// wait for that scan, since the book may be outside the scan rule.
  void scanStarted(String itemId) {
    if (_checks.item == itemId) refresh();
  }

  /// The book page saw a finished scan of [itemId]: when it is playing with
  /// nothing to skip yet, look again now.
  /// A different set of [scenes] (a newer scan) replaces the placed ones.
  void scanReady(String itemId, List<SkipScene> scenes) {
    if (_checks.item != itemId) return;
    final now = playback.value;
    if (now != null && now.phase == SceneSkipPhase.skipping && !sameScenes(now.scenes, scenes)) {
      _restart();
    } else {
      _recheck(force: true);
    }
  }

  /// A book that finishes downloading gets its scenes and listening check
  /// now, so they are ready before playback reaches them.
  @visibleForTesting
  void onDownloads() {
    final downloads = DownloadService();
    final active = downloads.activeDownloads.map((d) => d.itemId);
    for (final id in finishedDownloads(_downloading, active, downloads.isDownloaded)) {
      unawaited(getReady(id));
    }
  }

  /// Gets [itemId]'s scenes (asking for a scan when the server's rule allows)
  /// and runs its listening check.
  @visibleForTesting
  Future<void> getReady(String itemId) async {
    final started = DateTime.now();
    try {
      if (!await SceneSkipSettings.enabled()) return;
      final api = _api();
      final bookId = int.tryParse(itemId);
      if (api == null || bookId == null) return;
      final book = await _bookWithEpub(api, itemId);
      if (book == null) return;
      final status = await readyScenes(
        BookOrbitSceneSkipClient(api),
        bookId,
        int.tryParse('${book.ebook['ino']}'),
        stillWanted: () => true,
      );
      if (status == null || status.scenes.isEmpty) return;
      await _placeAfter(itemId, listenCheck.check(itemId, status, () => _openListenBook(api, itemId, book.item, book.ebook)));
    } catch (e) {
      debugPrint('[scene_skip.listen_check] [fail] itemId=$itemId trigger=download '
          'durationMs=${DateTime.now().difference(started).inMilliseconds} '
          'errorClass=${e.runtimeType} - getting a downloaded book ready failed');
    }
  }

  static BookOrbitApiService? _api() {
    final ctx = rootNavigatorKey.currentContext;
    if (ctx == null) return null;
    final api = ctx.read<AuthProvider>().apiService;
    return api is BookOrbitApiService ? api : null;
  }

  /// The book's details and its EPUB file entry; null when it has no EPUB.
  static Future<({Map<String, dynamic> item, Map<String, dynamic> ebook})?> _bookWithEpub(
    ApiService api,
    String itemId,
  ) async {
    final item = await api.getLibraryItem(itemId);
    if (item == null) throw StateError('book details could not be read');
    final ebook = resolveEbookFile(item);
    if (ebook == null || ebookExtFromFile(ebook) != '.epub') return null;
    return (item: item, ebook: ebook);
  }

  void _onPlayer() {
    final p = AudioPlayerService();
    final id = p.hasBook && p.currentEpisodeId == null ? p.currentItemId : null;
    if (_checks.onPlayer(id, p.isPlaying)) _restart();
  }

  void _recheck({bool force = false}) {
    if (_checks.due(force: force)) _restart();
  }

  void _restart() {
    final generation = _checks.begin();
    final id = _checks.item;
    _sub?.cancel();
    _sub = null;
    _skipper = null;
    playback.value = null;
    _countdowns.clear();
    if (id != null) unawaited(_run(id, generation));
  }

  Future<void> _run(String itemId, int generation) async {
    try {
      await _prepare(itemId, generation);
    } finally {
      _checks.ended(generation);
    }
  }

  bool _current(String id, int generation) => _checks.current(id, generation);

  /// Retries after a failed read (no connection, say), at 1, 2 and 4 minutes.
  static const int _maxRetries = 3;

  void _report(String itemId, int generation, SceneSkipPhase phase, [List<SkipRange?> placed = const [], List<SkipScene> scenes = const []]) {
    if (!_current(itemId, generation)) return;
    _checks.phase = phase;
    playback.value = SceneSkipPlayback(itemId, phase, placed, scenes);
  }

  Future<void> _prepare(String itemId, int generation, {int attempt = 0}) async {
    try {
      if (!await SceneSkipSettings.enabled()) return _report(itemId, generation, SceneSkipPhase.off);
      final bookId = int.tryParse(itemId);
      final api = _api();
      if (bookId == null || api == null) return;
      if (attempt == 0) _report(itemId, generation, SceneSkipPhase.checking);
      final book = await _bookWithEpub(api, itemId);
      if (book == null) return _report(itemId, generation, SceneSkipPhase.noEpub);
      final (:item, :ebook) = book;
      final status = await readyScenes(
        BookOrbitSceneSkipClient(api),
        bookId,
        int.tryParse('${ebook['ino']}'),
        stillWanted: () => _current(itemId, generation),
      );
      if (!_current(itemId, generation)) return;
      if (status == null || status.scenes.isEmpty) return _report(itemId, generation, phaseBeforePlacing(status));
      final placed = await _place(api, itemId, item, ebook, status);
      final ranges = mergeSkipRanges(placed);
      if (!_current(itemId, generation)) return;
      if (ranges.isEmpty) return _report(itemId, generation, SceneSkipPhase.unplaced);
      debugPrint('[SceneSkip] $itemId: ${ranges.join(', ')}');
      _skipper = SceneSkipper(ranges);
      _skipper!.hearKept(_keepHeard, itemId, status.scenes, placed);
      _keepHeard = null;
      _sub = AudioPlayerService().absolutePositionStream.listen(_onPosition);
      _report(itemId, generation, SceneSkipPhase.skipping, placed, status.scenes);
      unawaited(listenThenPlace(api, itemId, item, ebook, status));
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
        estimate: (si, offset, total, pct) async => (await locator.estimate(
          {'si': si, 'offset': offset, 'total': total, 'href': book.spine[si], 'pct': pct},
          api,
        ))
            ?.est,
      );
    } finally {
      book.close();
    }
  }

  /// Runs the listening check for the playing book, scenes still ahead first,
  /// and places the scenes again when it pinned any.
  @visibleForTesting
  Future<void> listenThenPlace(
    ApiService api,
    String itemId,
    Map<String, dynamic> item,
    Map<String, dynamic> ebook,
    SceneSkipStatus status,
  ) async {
    final player = AudioPlayerService();
    final after = shareThrough(player.position.inMilliseconds / 1000.0, player.totalDuration);
    final started = DateTime.now();
    try {
      await _placeAfter(itemId, listenCheck.check(itemId, status, () => _openListenBook(api, itemId, item, ebook), after: after));
    } catch (e) {
      debugPrint('[scene_skip.listen_check] [fail] itemId=$itemId trigger=play '
          'durationMs=${DateTime.now().difference(started).inMilliseconds} '
          'errorClass=${e.runtimeType} - listening check failed');
    }
  }

  /// The phone's copy of [itemId]'s EPUB, for the listening check.
  static Future<ListenBook?> _openListenBook(
    ApiService api,
    String itemId,
    Map<String, dynamic> item,
    Map<String, dynamic> ebook,
  ) async {
    final title = ((item['media'] as Map?)?['metadata'] as Map?)?['title'] as String? ?? '';
    final file = await NarrationService.instance.readerFile(api, itemId, ebook, title);
    final book = EpubBookText.open(file.path);
    if (book == null) return null;
    try {
      final audio = await resolveAudioChapters(itemId, api);
      // Without chapters nothing is heard, and a miss would be remembered.
      if (audio.chapters.isEmpty) {
        book.close();
        return null;
      }
      final points = await SyncPointStore.instance.load(
        itemId,
        audioDuration: audio.duration > 0 ? audio.duration : null,
        spineLength: book.spine.length,
      );
      return EpubListenBook(book, AudioLocator(itemId, _EpubSource(book)), points, api);
    } catch (_) {
      book.close();
      rethrow;
    }
  }

  /// Waits for a listening check [run] of [itemId], and places the scenes
  /// again once if it pinned any while the book is playing, whichever of
  /// playback or a download started it.
  Future<void> _placeAfter(String itemId, Future<int> run) async {
    if (!_placing.add(run)) return;
    try {
      if (await run > 0 && _checks.item == itemId) _placeAgain(itemId);
    } finally {
      _placing.remove(run);
    }
  }

  /// Places the playing book's scenes again, keeping the ones the listener
  /// chose to hear unskipped wherever they land.
  void _placeAgain(String itemId) {
    _keepHeard = heardToKeep(playback.value, _skipper, itemId);
    _restart();
  }

  /// Plays scene [scene] of the playing book [itemId] from its start, and
  /// leaves it unskipped from then on, as the toast's tap does.
  Future<void> listenTo(String itemId, int scene) async {
    final range = _checks.item == itemId ? takeSceneToHear(playback.value, _skipper, itemId, scene) : null;
    if (range == null) return;
    final player = AudioPlayerService();
    await player.seekTo(_at(range.start), logDetail: 'scene listened to');
    if (!player.isPlaying) await player.play();
  }

  /// Skips the scene whose countdown is showing for [itemId] right away.
  Future<void> skipNow(String itemId) async {
    final range = _countdowns.skipNow(itemId, _skipper);
    if (range != null) await AudioPlayerService().seekTo(_at(range.end), logDetail: 'scene skipped early');
  }

  /// Skips the scene of [itemId] that the listener chose to hear, from
  /// wherever it has got to.
  Future<void> skipHeard(String itemId) async {
    final range = _countdowns.skipHeard(itemId, _skipper);
    if (range != null) await AudioPlayerService().seekTo(_at(range.end), logDetail: 'heard scene skipped');
  }

  /// Skips the heard scene playing now, for the notification's Skip scene.
  Future<void> skipHeardNow() async {
    final heard = hearing.value;
    if (heard != null) await skipHeard(heard.itemId);
  }

  /// Undoes the skip just made in [itemId]: plays the scene from its start
  /// and leaves it unskipped.
  Future<void> undoSkip(String itemId) async {
    final range = _countdowns.undoSkip(itemId, _skipper);
    if (range != null) await AudioPlayerService().seekTo(_at(range.start), logDetail: 'skipped scene undone');
  }

  /// Undoes the skip just made, for the notification's Undo skip.
  Future<void> undoSkipNow() async {
    final s = skipped.value;
    if (s != null) await undoSkip(s.itemId);
  }

  /// The notification shows Skip scene or Undo skip only while they apply.
  static void _refreshControls() => AudioPlayerService.handler?.refreshPlaybackState();

  /// The exact seconds left on [itemId]'s countdown right now, or null.
  double? countdownLeft(String itemId) {
    final player = AudioPlayerService();
    return _countdowns.left(itemId, _skipper, player.position.inMilliseconds / 1000.0, player.speed);
  }

  /// Leaves the scene whose countdown is showing for [itemId] unskipped.
  void letItPlay(String itemId) => _countdowns.letItPlay(itemId, _skipper);

  static Future<void> _buzz() async {
    if (!await SceneSkipSettings.buzz()) return;
    if (await Vibration.hasVibrator() && AudioPlayerService().isPlaying) {
      await Vibration.vibrate(pattern: [0, 120, 80, 120]);
    }
  }

  void _onPosition(Duration position) {
    final skipper = _skipper;
    final player = AudioPlayerService();
    final itemId = _checks.item;
    if (skipper == null || itemId == null) return;
    final seconds = position.inMilliseconds / 1000.0;
    if (_countdowns.at(skipper, itemId, seconds, player.speed, player.isPlaying)) unawaited(_buzz());
    final i = skipper.onPosition(seconds, player.isPlaying);
    if (i == null) return;
    final range = skipper.ranges[i];
    unawaited(player.seekTo(_at(range.end), logDetail: 'scene skipped'));
    _countdowns.justSkipped(itemId, i);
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
  bool _buzz = true;

  @override
  void initState() {
    super.initState();
    SceneSkipSettings.enabled().then((on) {
      if (mounted) setState(() => _on = on);
    });
    SceneSkipSettings.buzz().then((on) {
      if (mounted) setState(() => _buzz = on);
    });
  }

  Future<void> _set(bool value) async {
    setState(() => _on = value);
    await SceneSkipSettings.setEnabled(value);
  }

  Future<void> _setBuzz(bool value) async {
    setState(() => _buzz = value);
    await SceneSkipSettings.setBuzz(value);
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
        if (_on)
          SettingsSwitchTile(
            key: const ValueKey('scene-skip-buzz-setting'),
            title: 'Buzz before a scene',
            subtitle: 'The phone buzzes as the 10 second countdown starts',
            value: _buzz,
            onChanged: _setBuzz,
          ),
      ],
    );
  }
}
