import 'dart:async';
import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/status/cover_status_badge.dart';
import 'package:absorb/stacks/status/reading_status.dart';
import 'package:absorb/stacks/status/started_status.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A BookOrbit server with one audiobook, book 7, that turns it to Reading
/// once a listening position is saved, as the real server does.
class FakeServer {
  final calls = <String>[];
  String status = 'unread';
  bool movesToReading = true;
  Completer<void>? holdStatusRead;

  late final api = BookOrbitApiService(
    baseUrl: 'http://orbit.test',
    token: '',
    httpClient: MockClient((req) async {
      final path = req.url.path;
      calls.add('${req.method} $path');
      Object? body = const <String, dynamic>{};
      if (req.method == 'GET' && path.endsWith('/books/7')) {
        await holdStatusRead?.future;
        body = {
          'id': 7,
          'readStatus': {'status': status},
        };
      } else if (path.endsWith('/audiobooks/7/manifest')) {
        body = {
          'revision': 'r1',
          'assets': [
            {'assetId': 'a1', 'fileId': 70, 'durationMs': 3600000},
          ],
        };
      } else if (req.method == 'GET' && path.endsWith('/audiobooks/7/playback-state')) {
        return http.Response('', 404);
      } else if (req.method == 'PUT' && path.endsWith('/audiobooks/7/playback-state')) {
        if (movesToReading) status = 'reading';
        body = {'revision': 1};
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    }),
  );

  int get statusReads => calls.where((c) => c == 'GET /api/v1/books/7').length;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late FakeServer server;
  var now = DateTime(2026, 12, 10, 4);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ReadStatusMemory.accountSource = () => 'a';
    ReadStatusMemory.clear();
    PhoneSavedStatus.clear();
    BookOrbitApiService.clearCaches();
    StartedStatusCheck.clear();
    now = DateTime(2026, 12, 10, 4);
    StartedStatusCheck.clock = () => now;
    server = FakeServer();
  });

  test('a saved listening position brings in the Reading status', () async {
    ReadStatusMemory.remember('7', 'unread', fetched: true);
    expect(await server.api.stacksReadStatus('7'), 'unread');

    await server.api.updateProgress('7', currentTime: 600, duration: 3600);
    await pumpEventQueue();

    expect(server.calls, contains('PUT /api/v1/audiobooks/7/playback-state'));
    expect(ReadStatusMemory.of('7'), 'reading');
    expect(await server.api.stacksReadStatus('7'), 'reading');
  });

  test('finishing a book does not catch Reading on the way to Finished', () async {
    ReadStatusMemory.remember('7', 'unread', fetched: true);

    expect(await server.api.updateLibraryItemsFinished(['7'], isFinished: true), isTrue);
    await pumpEventQueue();

    expect(server.calls, contains('PUT /api/v1/audiobooks/7/playback-state'));
    expect(server.statusReads, 0);
    expect(ReadStatusMemory.of('7'), 'read');
  });

  test('a book not loaded yet is looked up', () async {
    server.status = 'reading';
    await StartedStatusCheck.afterListening(server.api, '7');
    expect(ReadStatusMemory.of('7'), 'reading');
  });

  test('a book already started is not asked about', () async {
    for (final status in ['reading', 'rereading', 'on_hold', 'read', 'skimmed']) {
      ReadStatusMemory.remember('7', status, fetched: true);
      await StartedStatusCheck.afterListening(server.api, '7');
    }
    expect(server.statusReads, 0);
  });

  test('asks at most once per gap', () async {
    ReadStatusMemory.remember('7', 'want_to_read', fetched: true);
    server.status = 'want_to_read';
    await StartedStatusCheck.afterListening(server.api, '7');
    await StartedStatusCheck.afterListening(server.api, '7');
    expect(server.statusReads, 1);

    now = now.add(StartedStatusCheck.gap);
    server.status = 'reading';
    await StartedStatusCheck.afterListening(server.api, '7');
    expect(server.statusReads, 2);
    expect(ReadStatusMemory.of('7'), 'reading');
  });

  test('replaces a status picked on this phone on the covers too', () async {
    ReadStatusMemory.remember('7', 'want_to_read');
    expect(PhoneSavedStatus.of('7'), 'want_to_read');
    server.status = 'reading';

    await StartedStatusCheck.afterListening(server.api, '7');

    expect(ReadStatusMemory.of('7'), 'reading');
    expect(PhoneSavedStatus.of('7'), 'reading');
  });

  test('a fresh status shows on the covers of a book never picked on the phone', () async {
    ReadStatusMemory.remember('7', 'unread', fetched: true);
    server.status = 'reading';
    await StartedStatusCheck.afterListening(server.api, '7');
    expect(ReadStatusMemory.of('7'), 'reading');
    expect(PhoneSavedStatus.of('7'), 'reading');
  });

  test('a status picked while asking wins', () async {
    ReadStatusMemory.remember('7', 'unread', fetched: true);
    server.status = 'reading';
    server.holdStatusRead = Completer<void>();
    final check = StartedStatusCheck.afterListening(server.api, '7');
    await pumpEventQueue();
    ReadStatusMemory.remember('7', 'on_hold');
    server.holdStatusRead!.complete();
    await check;
    expect(ReadStatusMemory.of('7'), 'on_hold');

    server.status = 'on_hold';
    expect(await server.api.stacksReadStatus('7'), 'on_hold');
  });

  test('a look that started before the app wrote a status is dropped', () async {
    ReadStatusMemory.remember('7', 'unread', fetched: true);
    server.status = 'reading';
    server.holdStatusRead = Completer<void>();
    final check = StartedStatusCheck.afterListening(server.api, '7');
    await pumpEventQueue();
    expect(await server.api.updateProgressFinishedDate('7', DateTime(2026, 12, 9).millisecondsSinceEpoch), isTrue);
    server.status = 'read';
    server.holdStatusRead!.complete();
    await check;
    expect(ReadStatusMemory.of('7'), 'read');

    server.holdStatusRead = null;
    expect(await server.api.stacksReadStatus('7'), 'read');
  });

  test('finishing a book replaces a Reading the app already had', () async {
    ReadStatusMemory.remember('7', 'reading', fetched: true);
    expect(await server.api.updateLibraryItemsFinished(['7'], isFinished: true), isTrue);
    expect(ReadStatusMemory.of('7'), 'read');
  });

  test('a status picked while a finish is on its way wins', () async {
    final patch = Completer<void>();
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        if (req.method == 'PATCH') await patch.future;
        return http.Response('{}', 200, headers: {'content-type': 'application/json'});
      }),
    );
    final finish = api.updateProgressFinishedDate('7', DateTime(2026, 12, 9).millisecondsSinceEpoch);
    await pumpEventQueue();
    ReadStatusMemory.remember('7', 'skimmed');
    patch.complete();
    expect(await finish, isTrue);
    expect(ReadStatusMemory.of('7'), 'skimmed');
  });

  test('a status seen while a finish is on its way does not undo the finish', () async {
    final patch = Completer<void>();
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        if (req.method == 'PATCH') await patch.future;
        return http.Response('{}', 200, headers: {'content-type': 'application/json'});
      }),
    );
    final finish = api.updateProgressFinishedDate('7', DateTime(2026, 12, 9).millisecondsSinceEpoch);
    await pumpEventQueue();
    ReadStatusMemory.remember('7', 'reading', fetched: true, fresh: true);
    patch.complete();
    expect(await finish, isTrue);
    expect(ReadStatusMemory.of('7'), 'read');
  });

  test('a finish that answers after a later reset does not bring back Read', () async {
    final first = Completer<void>();
    var patches = 0;
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        if (req.method == 'PATCH' && ++patches == 1) await first.future;
        final path = req.url.path;
        Object body = const <String, dynamic>{};
        if (req.method == 'GET' && path.endsWith('/books/7/progress')) body = const [];
        if (req.method == 'GET' && path.endsWith('/books/7')) {
          body = {
            'id': 7,
            'readStatus': {'status': 'read'},
          };
        }
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    final finish = api.updateProgressFinishedDate('7', DateTime(2026, 12, 9).millisecondsSinceEpoch);
    await pumpEventQueue();
    expect(await api.resetProgress('7', 3600), isTrue);
    expect(ReadStatusMemory.of('7'), 'unread');
    first.complete();
    expect(await finish, isTrue);
    expect(ReadStatusMemory.of('7'), 'unread');
  });

  test('a later status write that fails leaves the earlier one standing', () async {
    final first = Completer<void>();
    var patches = 0;
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        if (req.method == 'PATCH') {
          final n = ++patches;
          if (n == 1) await first.future;
          if (n == 2) return http.Response('{"message":"down"}', 500);
        }
        final path = req.url.path;
        Object body = const <String, dynamic>{};
        if (req.method == 'GET' && path.endsWith('/books/7/progress')) body = const [];
        if (req.method == 'GET' && path.endsWith('/books/7')) {
          body = {
            'id': 7,
            'readStatus': {'status': 'read'},
          };
        }
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    ReadStatusMemory.remember('7', 'reading', fetched: true, fresh: true);
    final finish = api.updateProgressFinishedDate('7', DateTime(2026, 12, 9).millisecondsSinceEpoch);
    await pumpEventQueue();
    expect(await api.resetProgress('7', 3600), isFalse);
    first.complete();
    expect(await finish, isTrue);
    expect(ReadStatusMemory.of('7'), 'read');
  });

  test('a finish that answers after the caches were cleared still loses to a later reset', () async {
    final first = Completer<void>();
    var patches = 0;
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        if (req.method == 'PATCH' && ++patches == 2) await first.future;
        final path = req.url.path;
        Object body = const <String, dynamic>{};
        if (req.method == 'GET' && path.endsWith('/books/7/progress')) body = const [];
        if (req.method == 'GET' && path.endsWith('/books/7')) {
          body = {
            'id': 7,
            'readStatus': {'status': 'read'},
          };
        }
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    expect(await api.updateProgressFinishedDate('7', DateTime(2026, 12, 8).millisecondsSinceEpoch), isTrue);
    final finish = api.updateProgressFinishedDate('7', DateTime(2026, 12, 9).millisecondsSinceEpoch);
    await pumpEventQueue();
    BookOrbitApiService.clearCaches();
    expect(await api.resetProgress('7', 3600), isTrue);
    first.complete();
    expect(await finish, isTrue);
    expect(ReadStatusMemory.of('7'), 'unread');
  });

  test('a reset of a book already unread on the server clears a Finished the app still had', () async {
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        final path = req.url.path;
        Object body = const <String, dynamic>{};
        if (req.method == 'GET' && path.endsWith('/books/7/progress')) body = const [];
        if (req.method == 'GET' && path.endsWith('/books/7')) {
          body = {
            'id': 7,
            'readStatus': {'status': 'unread'},
          };
        }
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    ReadStatusMemory.remember('7', 'read', fetched: true, fresh: true);
    expect(await api.resetProgress('7', 3600), isTrue);
    expect(ReadStatusMemory.of('7'), 'unread');
  });

  test('a reset look that a finish overtook does not cover up the finish', () async {
    var status = 'unread';
    Completer<void>? hold;
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        final path = req.url.path;
        if (req.method == 'PATCH' && path.endsWith('/books/7/status')) {
          status = (jsonDecode(req.body) as Map)['status'] as String;
        }
        Object body = const <String, dynamic>{};
        if (req.method == 'GET' && path.endsWith('/books/7/progress')) body = const [];
        if (req.method == 'GET' && path.endsWith('/books/7')) {
          body = {
            'id': 7,
            'readStatus': {'status': status},
          };
          final wait = hold;
          hold = null;
          if (wait != null) await wait.future;
        }
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    final release = Completer<void>();
    hold = release;
    final reset = api.resetProgress('7', 3600);
    await pumpEventQueue();
    expect(await api.updateProgressFinishedDate('7', DateTime(2026, 12, 9).millisecondsSinceEpoch), isTrue);
    expect(ReadStatusMemory.of('7'), 'read');
    release.complete();
    expect(await reset, isTrue);
    expect(ReadStatusMemory.of('7'), 'read');
  });

  test('a status picked while a finish saves its end position is not replaced by Finished', () async {
    final putHeld = Completer<void>();
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        final path = req.url.path;
        if (req.method == 'PUT' && path.endsWith('/audiobooks/7/playback-state')) await putHeld.future;
        Object body = const <String, dynamic>{};
        if (req.method == 'GET' && path.endsWith('/audiobooks/7/manifest')) {
          body = {
            'revision': 'r1',
            'assets': [
              {'assetId': 'a1', 'fileId': 70, 'durationMs': 3600000},
            ],
          };
        }
        if (req.method == 'GET' && path.endsWith('/audiobooks/7/playback-state')) return http.Response('', 404);
        if (req.method == 'PUT') body = {'revision': 1};
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );
    final finish = api.updateLibraryItemsFinished(['7'], isFinished: true);
    await pumpEventQueue();
    ReadStatusMemory.remember('7', 'skimmed');
    putHeld.complete();
    expect(await finish, isTrue);
    expect(ReadStatusMemory.of('7'), 'skimmed');
  });

  test('a fresh look that a status write overtook is reported as stale', () async {
    server.status = 'reading';
    server.holdStatusRead = Completer<void>();
    final look = server.api.stacksReadStatus('7', fresh: true);
    await pumpEventQueue();
    expect(await server.api.updateProgressFinishedDate('7', DateTime(2026, 12, 9).millisecondsSinceEpoch), isTrue);
    server.holdStatusRead!.complete();
    await expectLater(look, throwsA(isA<StaleStatusLook>()));
  });

  test('a failed look leaves the status alone', () async {
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((_) async => http.Response('{"message":"down"}', 500)),
    );
    ReadStatusMemory.remember('7', 'unread', fetched: true);
    await StartedStatusCheck.afterListening(api, '7');
    expect(ReadStatusMemory.of('7'), 'unread');
  });

  test('a position the server turned away checks nothing', () async {
    server.movesToReading = false;
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        server.calls.add('${req.method} ${req.url.path}');
        if (req.url.path.endsWith('/manifest')) {
          return http.Response(
              jsonEncode({
                'revision': 'r1',
                'assets': [
                  {'assetId': 'a1', 'fileId': 70, 'durationMs': 3600000},
                ],
              }),
              200,
              headers: {'content-type': 'application/json'});
        }
        if (req.method == 'PUT') return http.Response('{"message":"bad"}', 400);
        return http.Response('', 404);
      }),
    );
    await api.updateProgress('7', currentTime: 600, duration: 3600);
    await pumpEventQueue();
    expect(server.statusReads, 0);
  });

  test('a check that ends after an account switch stays with its own account', () async {
    ReadStatusMemory.remember('7', 'unread', account: 'a', fetched: true);
    server.status = 'reading';
    server.holdStatusRead = Completer<void>();
    final check = StartedStatusCheck.afterListening(server.api, '7', account: 'a');
    await pumpEventQueue();
    ReadStatusMemory.accountSource = () => 'b';
    server.holdStatusRead!.complete();
    await check;
    expect(ReadStatusMemory.of('7', account: 'a'), 'reading');
    expect(ReadStatusMemory.of('7', account: 'b'), isNull);
  });

  test('a book details load that started earlier does not bring back the old status', () async {
    ReadStatusMemory.remember('7', 'unread', fetched: true);
    final before = ReadStatusMemory.saves('7');
    server.status = 'reading';
    await StartedStatusCheck.afterListening(server.api, '7');
    final stale = keepNewerReadStatus(
        '7',
        {
          'bookOrbit': {
            'readStatus': {'status': 'unread'},
          },
        },
        'a',
        before);
    expect(ReadStatusMemory.of('7'), 'reading');
    expect(((stale['bookOrbit'] as Map)['readStatus'] as Map)['status'], 'reading');
  });

  test('a save that ends after an account switch checks nothing', () async {
    server.status = 'reading';
    ReadStatusMemory.accountSource = () => 'b';
    await StartedStatusCheck.afterListening(server.api, '7', account: 'a');
    expect(server.statusReads, 0);
    expect(ReadStatusMemory.of('7', account: 'a'), isNull);
    expect(ReadStatusMemory.of('7', account: 'b'), isNull);
  });

  test('a fresh look drops the shared copy instead of filling it, so another account never reads it', () async {
    server.status = 'unread';
    expect(await server.api.stacksReadStatus('7'), 'unread');
    server.status = 'reading';
    server.holdStatusRead = Completer<void>();
    final look = server.api.stacksReadStatus('7', fresh: true);
    await pumpEventQueue();
    ReadStatusMemory.accountSource = () => 'b';
    server.holdStatusRead!.complete();
    expect(await look, 'reading');
    server.holdStatusRead = null;
    server.status = 'on_hold';
    expect(await server.api.stacksReadStatus('7'), 'on_hold');
  });

  test('a fresh look keeps the details copy for what needs it until the reload', () async {
    expect(await server.api.stacksReadStatus('7'), 'unread');
    server.status = 'reading';
    expect(await server.api.stacksReadStatus('7', fresh: true), 'reading');
    expect(StacksStatusApi.stacksCachedDetail('7'), isNotNull);
  });

  test('a fresh look that confirms the status still outranks an older load', () async {
    ReadStatusMemory.remember('7', 'want_to_read', fetched: true);
    final before = ReadStatusMemory.saves('7');
    server.status = 'want_to_read';
    await StartedStatusCheck.afterListening(server.api, '7');
    keepNewerReadStatus(
        '7',
        {
          'bookOrbit': {
            'readStatus': {'status': 'unread'},
          },
        },
        'a',
        before);
    expect(ReadStatusMemory.of('7'), 'want_to_read');
  });

  test('a fresh look that confirms a fetched status still tells the covers', () async {
    ReadStatusMemory.remember('7', 'reading', fetched: true);
    var told = 0;
    void listener() => told++;
    ReadStatusMemory.known.addListener(listener);
    addTearDown(() => ReadStatusMemory.known.removeListener(listener));
    ReadStatusMemory.remember('7', 'reading', fetched: true, fresh: true);
    expect(told, 1);
    expect(PhoneSavedStatus.of('7'), 'reading');
    ReadStatusMemory.remember('7', 'reading', fetched: true);
    expect(told, 1);
  });
}
