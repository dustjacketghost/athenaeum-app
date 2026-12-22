import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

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

  // The listening check runs for one book at a time, since the speech model
  // only takes one job.
  Future<void> _listening = Future<void>.value();
  final Set<String> _listeningFor = {};
  final Set<String> _downloading = {};
  static const _triedKey = 'stacks_scene_listen_tried_';

  void start() {
    if (_started) return;
    _started = true;
    AudioPlayerService().addListener(_onPlayer);
    DownloadService().addListener(_onDownloads);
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
  void _onDownloads() {
    final downloads = DownloadService();
    for (final d in downloads.activeDownloads) {
      _downloading.add(d.itemId);
    }
    if (_downloading.isEmpty) return;
    final done = _downloading.where(downloads.isDownloaded).toList();
    for (final id in done) {
      _downloading.remove(id);
      unawaited(_getReady(id));
    }
  }

  Future<void> _getReady(String itemId) async {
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
      await _listenFor(api, itemId, book.item, book.ebook, status);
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
      _sub = AudioPlayerService().absolutePositionStream.listen(_onPosition);
      _report(itemId, generation, SceneSkipPhase.skipping, placed, status.scenes);
      unawaited(_listenThenPlace(api, itemId, generation, item, ebook, status));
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
  Future<void> _listenThenPlace(
    ApiService api,
    String itemId,
    int generation,
    Map<String, dynamic> item,
    Map<String, dynamic> ebook,
    SceneSkipStatus status,
  ) async {
    final player = AudioPlayerService();
    final total = player.totalDuration;
    final after = total > 0 ? player.position.inMilliseconds / 1000.0 / total : 0.0;
    final started = DateTime.now();
    try {
      final pinned = await _listenFor(api, itemId, item, ebook, status, after: after);
      if (pinned > 0 && _current(itemId, generation)) _restart();
    } catch (e) {
      debugPrint('[scene_skip.listen_check] [fail] itemId=$itemId trigger=play '
          'durationMs=${DateTime.now().difference(started).inMilliseconds} '
          'errorClass=${e.runtimeType} - listening check failed');
    }
  }

  /// Queues the listening check for [itemId]: how many scene ends it pinned.
  Future<int> _listenFor(
    ApiService api,
    String itemId,
    Map<String, dynamic> item,
    Map<String, dynamic> ebook,
    SceneSkipStatus status, {
    double after = 0,
  }) {
    if (!_listeningFor.add(itemId)) return Future.value(0);
    final run = _listening
        .then((_) => _listenNow(api, itemId, item, ebook, status, after))
        .whenComplete(() => _listeningFor.remove(itemId));
    _listening = run.then((_) {}, onError: (_) {});
    return run;
  }

  /// Hears each scene's start and end with the on-device speech model, the
  /// way Find in audiobook does, and keeps what it finds as sync points that
  /// placing the scenes then goes by. Ends it heard but couldn't match aren't
  /// tried again.
  Future<int> _listenNow(
    ApiService api,
    String itemId,
    Map<String, dynamic> item,
    Map<String, dynamic> ebook,
    SceneSkipStatus status,
    double after,
  ) async {
    final speech = TranscriptionService.instance;
    if (!speech.canTranscribeBook(itemId) || !await speech.canTranscribeNow()) return 0;
    final title = ((item['media'] as Map?)?['metadata'] as Map?)?['title'] as String? ?? '';
    final file = await NarrationService.instance.readerFile(api, itemId, ebook, title);
    final book = EpubBookText.open(file.path);
    if (book == null) return 0;
    try {
      final key = '$_triedKey$itemId';
      final tried = (await ScopedPrefs.getStringList(key)).toSet();
      final audio = await resolveAudioChapters(itemId, api);
      final points = await SyncPointStore.instance.load(
        itemId,
        audioDuration: audio.duration > 0 ? audio.duration : null,
        spineLength: book.spine.length,
      );
      final ends = sceneEnds(
        status.scenes,
        status.sectionChars,
        (si) => si < book.spine.length ? book.sectionLength(si) : 0,
        after: after,
      );
      final locator = AudioLocator(itemId, _EpubSource(book));
      final started = DateTime.now();
      debugPrint('[scene_skip.listen_check] [start] itemId=$itemId ends=${ends.length} '
          'tried=${tried.length} syncPoints=${points.length} - listening for scene ends');
      final result = await listenForSceneEnds(
        ends: ends,
        settled: (end) =>
            tried.contains(sceneEndKey(end)) || points.any((p) => p.si == end.si && (p.off - end.offset).abs() < 2),
        pin: (end) async {
          if (!await SceneSkipSettings.enabled()) throw const ListenLater();
          try {
            return await locator.locate(
              {'si': end.si, 'offset': end.offset, 'total': end.total, 'href': book.spine[end.si], 'pct': end.pct},
              api,
            );
          } on TranscriptionException {
            throw const ListenLater();
          }
        },
      );
      if (result.missed.isNotEmpty) await ScopedPrefs.setStringList(key, [...tried, ...result.missed]);
      debugPrint('[scene_skip.listen_check] [end] itemId=$itemId '
          'durationMs=${DateTime.now().difference(started).inMilliseconds} '
          'pinned=${result.pinned} missed=${result.missed.length} stopped=${result.stopped} - listening check done');
      return result.pinned;
    } finally {
      book.close();
    }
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
