import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../services/scoped_prefs.dart';
import '../../services/sync_point_store.dart';
import 'scene_skip_core.dart';

/// What the listening check needs from one book: its phone copy's section
/// lengths, the sync points already known for it, and a way to hear a spot.
abstract class ListenBook {
  int sectionLength(int si);
  List<SyncPoint> get points;

  /// Where [end] is in the audio, remembered as a sync point; null when the
  /// audio there didn't match. Throws [ListenLater] when it can't listen now.
  Future<double?> locate(SceneEnd end);
  void close();
}

/// Hears each scene's start and end with the on-device speech model and keeps
/// what it finds, one book at a time since the model takes one job. Ends it
/// heard but couldn't match are remembered and not tried again.
class SceneListenCheck {
  SceneListenCheck({
    required this.canListen,
    required this.stillOn,
    Future<List<String>> Function(String key)? readTried,
    Future<void> Function(String key, List<String> value)? writeTried,
  })  : _readTried = readTried ?? ScopedPrefs.getStringList,
        _writeTried = writeTried ?? ScopedPrefs.setStringList;

  /// Whether the phone can listen to [itemId] now (speech model there, book reachable).
  final Future<bool> Function(String itemId) canListen;

  /// Whether Skip sex scenes is still on, asked before each end.
  final Future<bool> Function() stillOn;
  final Future<List<String>> Function(String key) _readTried;
  final Future<void> Function(String key, List<String> value) _writeTried;

  static const triedKey = 'stacks_scene_listen_tried_';

  Future<void> _queue = Future<void>.value();
  final Map<String, Future<int>> _running = {};

  /// Queues the check for [itemId]'s [status], with the book [open] gives:
  /// how many scene ends it pinned. Ends at or past [after] (a share of the
  /// story) go first. A book already queued answers with that run's result.
  Future<int> check(String itemId, SceneSkipStatus status, Future<ListenBook?> Function() open, {double after = 0}) {
    final queued = _running[itemId];
    if (queued != null) return queued;
    final run = _queue.then((_) => _check(itemId, status, open, after)).whenComplete(() {
      _running.remove(itemId);
    });
    _running[itemId] = run;
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<int> _check(String itemId, SceneSkipStatus status, Future<ListenBook?> Function() open, double after) async {
    if (!await canListen(itemId)) return 0;
    final book = await open();
    if (book == null) return 0;
    final started = DateTime.now();
    try {
      final key = '$triedKey$itemId';
      final tried = (await _readTried(key)).toSet();
      final points = book.points;
      final ends = sceneEnds(status.scenes, status.sectionChars, book.sectionLength, after: after);
      debugPrint('[scene_skip.listen_check] [start] itemId=$itemId ends=${ends.length} '
          'tried=${tried.length} syncPoints=${points.length} - listening for scene ends');
      // Pinned ends are remembered too: the store may fold a new point into a
      // nearby one, and the end would otherwise look unheard every time.
      final pinned = <String>[];
      final result = await listenForSceneEnds(
        ends: ends,
        settled: (end) =>
            tried.contains(sceneEndKey(end)) || points.any((p) => p.si == end.si && (p.off - end.offset).abs() < 2),
        pin: (end) async {
          if (!await stillOn()) throw const ListenLater();
          final at = await book.locate(end);
          if (at != null) pinned.add(sceneEndKey(end));
          return at;
        },
      );
      if (pinned.isNotEmpty || result.missed.isNotEmpty) await _writeTried(key, [...tried, ...pinned, ...result.missed]);
      debugPrint('[scene_skip.listen_check] [end] itemId=$itemId '
          'durationMs=${DateTime.now().difference(started).inMilliseconds} '
          'pinned=${result.pinned} missed=${result.missed.length} stopped=${result.stopped} - listening check done');
      return result.pinned;
    } finally {
      book.close();
    }
  }
}

/// The books in [downloading] that [isDownloaded] now says finished, taken out
/// of it, after adding the ones [active] says are downloading.
List<String> finishedDownloads(Set<String> downloading, Iterable<String> active, bool Function(String) isDownloaded) {
  downloading.addAll(active);
  final done = downloading.where(isDownloaded).toList();
  downloading.removeAll(done);
  return done;
}

/// How far through the book [position] of [total] seconds is, 0 to 1.
double shareThrough(double position, double total) => total > 0 ? (position / total).clamp(0.0, 1.0) : 0.0;
