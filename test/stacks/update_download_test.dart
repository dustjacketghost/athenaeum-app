import 'dart:async';
import 'dart:io';

import 'package:absorb/stacks/updates/update_download.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// What the server does with one connection.
typedef _Answer = Future<void> Function(HttpRequest request, int from);

void main() {
  final bytes = List.generate(200000, (i) => i % 251);
  late HttpServer server;
  late Directory dir;
  late File file;
  late List<_Answer> answers;
  final ranges = <String?>[];

  void head(HttpRequest r, int from) {
    r.response
      ..bufferOutput = false
      ..statusCode = from > 0 ? 206 : 200
      ..contentLength = bytes.length - from;
    if (from > 0) r.response.headers.set('content-range', 'bytes $from-${bytes.length - 1}/${bytes.length}');
  }

  Future<void> all(HttpRequest r, int from) async {
    head(r, from);
    r.response.add(bytes.sublist(from));
    await r.response.close();
  }

  /// Sends [count] bytes and then goes quiet without closing.
  _Answer quietAfter(int count) => (r, from) async {
    head(r, from);
    r.response.add(bytes.sublist(from, from + count));
    await r.response.flush();
  };

  Future<void> silent(HttpRequest r, int from) async {}

  _Answer status(int code) => (r, from) async {
    r.response.statusCode = code;
    await r.response.close();
  };

  UpdateDownload download() => UpdateDownload(
    connectWithin: const Duration(milliseconds: 400),
    quietAfter: const Duration(milliseconds: 400),
    maxEmptyTries: 3,
    waitBeforeRetry: (_) => const Duration(milliseconds: 5),
  );

  Uri url() => Uri.parse('http://127.0.0.1:${server.port}/app.apk');

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('update_download');
    file = File('${dir.path}/app.apk');
    ranges.clear();
    server = await HttpServer.bind('127.0.0.1', 0);
    server.listen((r) {
      final range = r.headers.value('range');
      ranges.add(range);
      final from = range == null ? 0 : int.parse(RegExp(r'bytes=(\d+)-').firstMatch(range)!.group(1)!);
      // The app hanging up on a quiet connection is the point of these tests.
      unawaited(
        answers[ranges.length - 1 < answers.length ? ranges.length - 1 : answers.length - 1](
          r,
          from,
        ).catchError((_) {}),
      );
    });
  });
  tearDown(() async {
    await server.close(force: true);
    await dir.delete(recursive: true);
  });

  test('carries on from where it was when the connection goes quiet', () async {
    answers = [quietAfter(1000), quietAfter(500), all];
    final seen = <(int, int)>[];
    await download().fetch(url(), file, (got, total) => seen.add((got, total)));
    expect(ranges, [null, 'bytes=1000-', 'bytes=1500-']);
    expect(await file.readAsBytes(), bytes);
    expect(seen.last, (bytes.length, bytes.length));
    expect(seen.map((s) => s.$2).toSet(), {bytes.length});
  });

  test('does not wait for a dead connection to hang up', () async {
    var asked = 0;
    final client = MockClient.streaming((request, _) async {
      if (++asked > 1)
        return http.StreamedResponse(
          Stream.value(bytes.sublist(1000)),
          206,
          contentLength: bytes.length - 1000,
          headers: {'content-range': 'bytes 1000-199999/200000'},
        );
      final dead = StreamController<List<int>>(onCancel: () => Completer<void>().future)..add(bytes.sublist(0, 1000));
      return http.StreamedResponse(dead.stream, 200, contentLength: bytes.length);
    });
    await http
        .runWithClient(() => download().fetch(url(), file, (_, __) {}), () => client)
        .timeout(const Duration(seconds: 5));
    expect(asked, 2);
    expect(await file.readAsBytes(), bytes);
  });

  test('connects again when the server never answers', () async {
    answers = [silent, status(503), all];
    await download().fetch(url(), file, (_, __) {});
    expect(ranges, hasLength(3));
    expect(await file.readAsBytes(), bytes);
  });

  test('starts over when the server cannot carry on', () async {
    answers = [quietAfter(1000), (r, _) => all(r, 0)];
    await download().fetch(url(), file, (_, __) {});
    expect(await file.readAsBytes(), bytes);

    ranges.clear();
    answers = [quietAfter(1000), status(416), all];
    await download().fetch(url(), file, (_, __) {});
    expect(ranges, [null, 'bytes=1000-', null]);
    expect(await file.readAsBytes(), bytes);
  });

  test('gives up when several connections in a row bring nothing', () async {
    answers = [quietAfter(1000), silent];
    await expectLater(download().fetch(url(), file, (_, __) {}), throwsA(isA<TimeoutException>()));
    expect(ranges, hasLength(4));
  });

  test('does not ask again for a file that is not there', () async {
    answers = [status(404)];
    await expectLater(download().fetch(url(), file, (_, __) {}), throwsA(isA<UpdateDownloadRefused>()));
    expect(ranges, hasLength(1));
  });

  test('replaces a file left by an earlier try', () async {
    await file.writeAsString('old');
    answers = [all];
    await download().fetch(url(), file, (_, __) {});
    expect(ranges, [null]);
    expect(await file.readAsBytes(), bytes);
  });

  test('keeps going when the server sends only part of what is left', () async {
    answers = [
      quietAfter(1000),
      (r, from) async {
        r.response
          ..statusCode = 206
          ..contentLength = 1000
          ..headers.set('content-range', 'bytes 1000-1999/${bytes.length}')
          ..add(bytes.sublist(1000, 2000));
        await r.response.close();
      },
      all,
    ];
    await download().fetch(url(), file, (_, __) {});
    expect(ranges, [null, 'bytes=1000-', 'bytes=2000-']);
    expect(await file.readAsBytes(), bytes);
  });

  test('cancelled before it starts, it asks for nothing and leaves the file alone', () async {
    await file.writeAsString('newer try');
    answers = [all];
    final d = download()..cancel();
    await expectLater(d.fetch(url(), file, (_, __) {}), throwsA(isA<UpdateDownloadCancelled>()));
    expect(ranges, isEmpty);
    expect(await file.readAsString(), 'newer try');
  });

  test('gives up at once when the file cannot be saved', () async {
    answers = [all];
    final nowhere = File('${dir.path}/gone/app.apk');
    await expectLater(download().fetch(url(), nowhere, (_, __) {}), throwsA(isA<FileSystemException>()));
    expect(ranges, hasLength(1));
  });

  test('waits longer after each empty try, up to 8 seconds', () {
    final wait = UpdateDownload().waitBeforeRetry;
    expect([for (var i = 0; i < 6; i++) wait(i).inSeconds], [1, 2, 4, 8, 8, 8]);
  });

  test('cancel ends a quiet download at once', () async {
    answers = [quietAfter(1000)];
    final d = UpdateDownload();
    final started = Completer<void>();
    final done = d.fetch(url(), file, (_, __) {
      if (!started.isCompleted) started.complete();
    });
    final ended = expectLater(done, throwsA(isA<UpdateDownloadCancelled>()));
    await started.future;
    d.cancel();
    await ended.timeout(const Duration(seconds: 2));
    expect(ranges, hasLength(1));
  });
}
