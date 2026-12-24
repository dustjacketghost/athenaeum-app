import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

/// Athenaeum: fetches an update file without ever waiting forever. A phone can
/// lose a connection without being told, and the download then just goes
/// quiet. When nothing arrives for [quietAfter], it connects again and carries
/// on from the bytes it already has.
class UpdateDownload {
  final Duration connectWithin;
  final Duration quietAfter;

  /// How many connections in a row may bring nothing before it gives up.
  final int maxEmptyTries;
  final Duration Function(int emptyTries) waitBeforeRetry;

  UpdateDownload({
    this.connectWithin = const Duration(seconds: 20),
    this.quietAfter = const Duration(seconds: 12),
    this.maxEmptyTries = 6,
    this.waitBeforeRetry = _backOff,
  });

  static Duration _backOff(int emptyTries) => Duration(seconds: math.min(1 << emptyTries, 8));

  final _stop = Completer<void>();
  http.Client? _client;

  bool get cancelled => _stop.isCompleted;

  void cancel() {
    if (!cancelled) _stop.complete();
    _client?.close();
  }

  Future<void> fetch(Uri url, File file, void Function(int received, int total) onProgress) async {
    if (cancelled) throw const UpdateDownloadCancelled();
    if (await file.exists()) await file.delete();
    var emptyTries = 0;
    while (true) {
      final had = await _length(file);
      if (cancelled) throw const UpdateDownloadCancelled();
      Object problem;
      try {
        await _connect(url, file, had, onProgress);
        if (cancelled) throw const UpdateDownloadCancelled();
        return;
      } on TimeoutException catch (e) {
        problem = e;
      } on http.ClientException catch (e) {
        problem = e;
      } on IOException catch (e) {
        // A full disk stays full.
        if (e is FileSystemException && !cancelled) rethrow;
        problem = e;
      }
      if (cancelled) throw const UpdateDownloadCancelled();

      final has = await _length(file);
      emptyTries = has > had ? 0 : emptyTries + 1;
      debugPrint('[UpdateDownload] Stopped at $has bytes ($problem), empty tries: $emptyTries');
      if (emptyTries >= maxEmptyTries) throw problem;
      await Future.any([Future<void>.delayed(waitBeforeRetry(emptyTries)), _stop.future]);
      if (cancelled) throw const UpdateDownloadCancelled();
    }
  }

  Future<void> _connect(Uri url, File file, int had, void Function(int, int) onProgress) async {
    final client = _client = http.Client();
    try {
      final request = http.Request('GET', url);
      if (had > 0) request.headers['range'] = 'bytes=$had-';
      final response = await client.send(request).timeout(connectWithin);

      final status = response.statusCode;
      final range = RegExp(r'^bytes (\d+)-\d+/(\d+)$').firstMatch(response.headers['content-range'] ?? '');
      final resumed = status == 206 && range?.group(1) == '$had';
      if (status == 416 || (status == 206 && !resumed)) {
        await file.delete();
        throw http.ClientException('Could not carry on from $had bytes', url);
      }
      if (status >= 500 || status == 408 || status == 429) throw http.ClientException('HTTP $status', url);
      if (status != 200 && !resumed) throw UpdateDownloadRefused(status);

      var received = resumed ? had : 0;
      final length = response.contentLength;
      final total = resumed ? int.parse(range!.group(2)!) : length ?? 0;
      final sink = file.openWrite(mode: resumed ? FileMode.append : FileMode.write);
      final done = Completer<void>();
      final chunks = response.stream
          .timeout(quietAfter)
          .listen(
            (chunk) {
              sink.add(chunk);
              received += chunk.length;
              onProgress(received, total);
            },
            onError: (Object e, StackTrace s) {
              if (!done.isCompleted) done.completeError(e, s);
            },
            onDone: () {
              if (!done.isCompleted) done.complete();
            },
          );
      try {
        await done.future;
        await sink.flush();
      } finally {
        // Not awaited, and no cancelOnError, which would wait for it too: a dead
        // connection may never finish hanging up.
        chunks.cancel().ignore();
        await sink.close();
      }
      if (total > 0 && received != total) throw http.ClientException('Got $received of $total bytes', url);
    } finally {
      client.close();
      if (identical(_client, client)) _client = null;
    }
  }

  static Future<int> _length(File file) async => await file.exists() ? await file.length() : 0;
}

class UpdateDownloadCancelled implements Exception {
  const UpdateDownloadCancelled();
}

/// The server said no in a way that asking again won't change.
class UpdateDownloadRefused implements Exception {
  final int status;
  const UpdateDownloadRefused(this.status);

  @override
  String toString() => 'HTTP $status';
}
