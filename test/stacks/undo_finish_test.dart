import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/status/reading_status.dart';
import 'package:absorb/stacks/status/undo_finish.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

final now = DateTime.utc(2026, 12, 9, 13);

Map<String, dynamic> attempt(int id, {String? started, String? ended, String? outcome, Duration ago = const Duration(minutes: 2)}) => {
      'id': id,
      'startedOn': started,
      'endedOn': ended,
      'outcome': outcome,
      'updatedAt': now.subtract(ago).toIso8601String(),
      'createdAt': now.subtract(ago).toIso8601String(),
    };

String today() => DateTime.now().toIso8601String().substring(0, 10);

void main() {
  setUp(() {
    ReadStatusMemory.accountSource = () => 'a';
    ReadStatusMemory.clear();
  });

  group('recentFinish', () {
    test('finds a finish from just now', () {
      final done = attempt(3, ended: '2026-12-09', outcome: 'completed');
      expect(recentFinish([done], now), done);
    });

    test('picks the newest read', () {
      final old = attempt(1, started: '2025-01-01', ended: '2025-02-01', outcome: 'completed', ago: const Duration(days: 300));
      final done = attempt(3, ended: '2026-12-09', outcome: 'completed');
      expect(recentFinish([old, done], now), done);
      expect(recentFinish([done, old], now), done);
    });

    test('leaves an older finish alone', () {
      expect(recentFinish([attempt(3, ended: '2026-12-01', outcome: 'completed', ago: const Duration(days: 8))], now), isNull);
    });

    test('leaves a book with a read still open alone', () {
      final done = attempt(3, ended: '2026-12-09', outcome: 'completed');
      expect(recentFinish([done, attempt(4, started: '2026-12-09')], now), isNull);
    });

    test('leaves an abandoned read alone', () {
      expect(recentFinish([attempt(3, ended: '2026-12-09', outcome: 'abandoned')], now), isNull);
    });

    test('takes back a skim too', () {
      expect(recentFinish([attempt(3, ended: '2026-12-09', outcome: 'skimmed')], now)?['id'], 3);
    });

    test('an old read rated today is not a recent finish', () {
      expect(recentFinish([attempt(3, ended: '2025-06-01', outcome: 'completed')], now), isNull);
    });

    test('a finish from yesterday edited just now is not taken back', () {
      expect(recentFinish([attempt(3, ended: '2026-12-08', outcome: 'completed')], now), isNull);
    });

    test('nothing to take back without reads', () {
      expect(recentFinish([], now), isNull);
    });
  });

  group('undoRecentFinish', () {
    Future<(bool, List<String>)> run(List<Map<String, dynamic>> attempts, {String? after}) async {
      final calls = <String>[];
      final undone = await undoRecentFinish(
        '7',
        attempts: () async => attempts,
        reopen: (id) async => calls.add('reopen $id'),
        delete: (id) async => calls.add('delete $id'),
        statusNow: () async => after,
        now: now,
      );
      return (undone, calls);
    }

    test('a finish made up on its own is deleted, and the book goes back', () async {
      ReadStatusMemory.remember('7', 'read');
      final (undone, calls) = await run([attempt(3, ended: '2026-12-09', outcome: 'completed')], after: 'unread');
      expect(undone, isTrue);
      expect(calls, ['delete 3']);
      expect(ReadStatusMemory.of('7'), 'unread');
      ReadStatusMemory.unfinished('7');
      expect(ReadStatusMemory.of('7'), 'unread');
    });

    test('a read that was under way opens again', () async {
      final (undone, calls) = await run([attempt(3, started: '2026-11-30', ended: '2026-12-09', outcome: 'completed')], after: 'reading');
      expect(undone, isTrue);
      expect(calls, ['reopen 3']);
      expect(ReadStatusMemory.of('7'), 'reading');
    });

    test('keeps the result with the account that asked', () async {
      final calls = <String>[];
      await undoRecentFinish(
        '7',
        attempts: () async => [attempt(3, ended: '2026-12-09', outcome: 'completed')],
        reopen: (id) async {},
        delete: (id) async => calls.add('delete $id'),
        statusNow: () async {
          ReadStatusMemory.accountSource = () => 'b';
          return 'unread';
        },
        now: now,
      );
      expect(ReadStatusMemory.of('7', account: 'a'), 'unread');
      expect(ReadStatusMemory.of('7', account: 'b'), isNull);
    });

    test('a failed status check after the take-back still counts as done', () async {
      ReadStatusMemory.remember('7', 'read');
      final undone = await undoRecentFinish(
        '7',
        attempts: () async => [attempt(3, ended: '2026-12-09', outcome: 'completed')],
        reopen: (id) async {},
        delete: (id) async {},
        statusNow: () async => throw Exception('offline'),
        now: now,
      );
      expect(undone, isTrue);
      expect(ReadStatusMemory.of('7'), isNull);
      ReadStatusMemory.unfinished('7');
      expect(ReadStatusMemory.of('7'), isNull);
    });

    test('an old made-up read edited today is never deleted', () async {
      final edited = {...attempt(3, ended: '2026-12-09', outcome: 'completed'), 'createdAt': '2026-12-08T01:00:00Z'};
      final (undone, calls) = await run([edited]);
      expect(undone, isFalse);
      expect(calls, isEmpty);
    });

    test('an older finish is left for a reread', () async {
      final (undone, calls) =
          await run([attempt(3, ended: '2026-11-01', outcome: 'completed', ago: const Duration(days: 38))]);
      expect(undone, isFalse);
      expect(calls, isEmpty);
    });
  });

  group('Mark Not Finished on BookOrbit', () {
    Future<(List<String>, String)> unfinish(Map<String, dynamic> finish) async {
      final calls = <String>[];
      var status = 'read';
      final api = BookOrbitApiService(
        baseUrl: 'http://orbit.test',
        token: '',
        httpClient: MockClient((req) async {
          final path = req.url.path;
          if (req.method != 'GET' && !path.endsWith('/progress') && !path.contains('/position')) {
            calls.add('${req.method} ${path.replaceFirst('/api/v1', '')}${req.body.isEmpty ? '' : ' ${req.body}'}');
          }
          if (req.method == 'DELETE' && path.contains('/reading-attempts/')) status = 'unread';
          if (req.method == 'PATCH' && path.contains('/reading-attempts/')) status = 'reading';
          if (req.method == 'PATCH' && path.endsWith('/status')) status = 'rereading';
          final Object body = path.endsWith('/reading-attempts')
              ? {'items': [finish]}
              : path.endsWith('/books/7')
                  ? {'id': 7, 'readStatus': {'status': status}}
                  : path.endsWith('/progress')
                      ? <Object>[]
                      : <String, dynamic>{};
          return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
        }),
      );
      await api.updateProgress('7', currentTime: 0, duration: 100, isFinished: false);
      return (calls, status);
    }

    test('right after an accidental finish, the book goes back to unread', () async {
      final fresh = {
        ...attempt(3, ended: today(), outcome: 'completed'),
        'updatedAt': DateTime.now().toIso8601String(),
        'createdAt': DateTime.now().toIso8601String(),
      };
      final (calls, status) = await unfinish(fresh);
      expect(calls, contains('DELETE /books/7/reading-attempts/3'));
      expect(calls.where((c) => c.contains('/status')), isEmpty);
      expect(status, 'unread');
      expect(ReadStatusMemory.of('7'), 'unread');
    });

    test('right after finishing a read under way, that read opens again', () async {
      final fresh = {
        ...attempt(3, started: '2026-12-01', ended: today(), outcome: 'completed'),
        'updatedAt': DateTime.now().toIso8601String(),
      };
      final (calls, status) = await unfinish(fresh);
      expect(calls, contains('PATCH /books/7/reading-attempts/3 {"endedOn":null,"outcome":null}'));
      expect(status, 'reading');
    });

    test('long after a finish, it is a reread as before', () async {
      final old = attempt(3, ended: '2026-01-01', outcome: 'completed', ago: const Duration(days: 400));
      final (calls, _) = await unfinish(old);
      expect(calls.where((c) => c.contains('/reading-attempts/')), isEmpty);
      expect(calls, contains('PATCH /books/7/status {"status":"reading"}'));
    });
  });
}
