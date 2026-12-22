import 'dart:async';

import 'package:absorb/services/sync_point_store.dart';
import 'package:absorb/stacks/scene_skip/scene_listen_check.dart';
import 'package:absorb/stacks/scene_skip/scene_skip.dart';
import 'package:flutter_test/flutter_test.dart';

SkipScene scene(int section, int start, int end, {double from = 0.1, double to = 0.12, int? endSection}) =>
    SkipScene(section: section, start: start, endSection: endSection ?? section, end: end, from: from, to: to);

class FakeBook implements ListenBook {
  FakeBook({this.points = const [], this.answer, this.later = false});
  @override
  final List<SyncPoint> points;
  final double? Function(SceneEnd end)? answer;
  final bool later;
  final heard = <String>[];
  var closed = false;

  @override
  int sectionLength(int si) => 2000;

  @override
  Future<double?> locate(SceneEnd end) async {
    if (later) throw const ListenLater();
    heard.add(sceneEndKey(end));
    return answer?.call(end);
  }

  @override
  void close() => closed = true;
}

SceneSkipStatus ready(List<SkipScene> scenes) =>
    SceneSkipStatus(state: 'ready', scenes: scenes, sectionChars: const {1: 1000, 2: 1000});

void main() {
  int phone(int si) => si == 9 ? 0 : 2000;

  group('phoneSpot', () {
    test('scales a server offset to the phone copy', () {
      final spot = phoneSpot(3, 500, {3: 1000}, phone);
      expect(spot?.offset, 1000);
      expect(spot?.total, 2000);
    });

    test('is null when either copy lacks the section', () {
      expect(phoneSpot(3, 500, {}, phone), isNull);
      expect(phoneSpot(9, 500, {9: 1000}, phone), isNull);
    });
  });

  group('sceneEnds', () {
    final chars = {1: 1000, 2: 1000, 9: 1000};

    test('lists both ends of each scene once, in book order', () {
      final ends = sceneEnds(
        [scene(1, 100, 200, from: 0.2, to: 0.21), scene(2, 0, 50, from: 0.5, to: 0.51)],
        chars,
        phone,
      );
      expect(ends.map(sceneEndKey), ['1:200', '1:400', '2:0', '2:100']);
      expect(ends.first.pct, 0.2);
      expect(ends.first.total, 2000);
    });

    test('puts the ends still ahead first', () {
      final ends = sceneEnds(
        [scene(1, 100, 200, from: 0.2, to: 0.21), scene(2, 0, 50, from: 0.5, to: 0.51)],
        chars,
        phone,
        after: 0.3,
      );
      expect(ends.map(sceneEndKey), ['2:0', '2:100', '1:200', '1:400']);
    });

    test('drops repeated ends and sections the phone copy lacks', () {
      final ends = sceneEnds([scene(1, 100, 200), scene(1, 100, 200), scene(9, 0, 10)], chars, phone);
      expect(ends.map(sceneEndKey), ['1:200', '1:400']);
    });
  });

  group('listenForSceneEnds', () {
    final ends = sceneEnds([scene(1, 100, 200), scene(2, 0, 50)], {1: 1000, 2: 1000}, phone);

    test('pins what it hears, notes misses, skips what is settled', () async {
      final heard = <String>[];
      final result = await listenForSceneEnds(
        ends: ends,
        settled: (end) => sceneEndKey(end) == '1:200',
        pin: (end) async {
          heard.add(sceneEndKey(end));
          return sceneEndKey(end) == '2:0' ? null : 42.0;
        },
      );
      expect(heard, ['1:400', '2:0', '2:100']);
      expect(result.pinned, 2);
      expect(result.missed, ['2:0']);
      expect(result.stopped, isFalse);
    });

    test('stops when it has to listen later', () async {
      var calls = 0;
      final result = await listenForSceneEnds(
        ends: ends,
        settled: (_) => false,
        pin: (end) async {
          if (++calls == 2) throw const ListenLater();
          return 10.0;
        },
      );
      expect(calls, 2);
      expect(result.pinned, 1);
      expect(result.missed, isEmpty);
      expect(result.stopped, isTrue);
    });
  });

  group('SceneListenCheck', () {
    late Map<String, List<String>> prefs;
    SceneListenCheck make({bool can = true, bool on = true}) => SceneListenCheck(
          canListen: (_) async => can,
          stillOn: () async => on,
          readTried: (key) async => prefs[key] ?? const [],
          writeTried: (key, value) async => prefs[key] = value,
        );
    setUp(() => prefs = {});

    test('pins each end once, skips known ones, and remembers misses', () async {
      final book = FakeBook(
        points: const [SyncPoint(t: 5, si: 1, off: 200, src: 'a')],
        answer: (end) => sceneEndKey(end) == '2:0' ? null : 99,
      );
      final pinned = await make().check('b1', ready([scene(1, 100, 200), scene(2, 0, 50)]), () async => book);
      expect(pinned, 2);
      expect(book.heard, ['1:400', '2:0', '2:100']);
      expect(book.closed, isTrue);
      expect(prefs['${SceneListenCheck.triedKey}b1'], ['1:400', '2:100', '2:0']);

      final again = FakeBook(answer: (_) => 1);
      expect(await make().check('b1', ready([scene(2, 0, 50), scene(2, 300, 400)]), () async => again), 2);
      expect(again.heard, ['2:600', '2:800']);
    });

    test('does nothing without a speech model or a book', () async {
      var opened = false;
      expect(await make(can: false).check('b1', ready([scene(1, 0, 10)]), () async {
        opened = true;
        return FakeBook();
      }), 0);
      expect(opened, isFalse);
      expect(await make().check('b1', ready([scene(1, 0, 10)]), () async => null), 0);
    });

    test('stops when the setting goes off or it has to listen later', () async {
      final off = FakeBook(answer: (_) => 1);
      expect(await make(on: false).check('b1', ready([scene(1, 0, 10)]), () async => off), 0);
      expect(off.heard, isEmpty);
      expect(off.closed, isTrue);
      expect(await make().check('b1', ready([scene(1, 0, 10)]), () async => FakeBook(later: true)), 0);
      expect(prefs, isEmpty);
    });

    test('runs one book at a time and a repeat shares the queued run', () async {
      final check = make();
      final gate = Completer<void>();
      final order = <String>[];
      final first = check.check('b1', ready([scene(1, 0, 10)]), () async {
        order.add('b1');
        await gate.future;
        return FakeBook(answer: (_) => 1);
      });
      final repeat = check.check('b1', ready([scene(1, 0, 10)]), () async => FakeBook(answer: (_) => 1));
      final second = check.check('b2', ready([scene(1, 0, 10)]), () async {
        order.add('b2');
        return FakeBook(answer: (_) => 1);
      });
      await Future<void>.delayed(Duration.zero);
      expect(order, ['b1']);
      gate.complete();
      expect(await first, 2);
      expect(await repeat, 2);
      expect(await second, 2);
      expect(order, ['b1', 'b2']);
    });

    test('a failing book does not hold up the next', () async {
      final check = make();
      final broken = check.check('b1', ready([scene(1, 0, 10)]), () async => throw StateError('no file'));
      await expectLater(broken, throwsStateError);
      expect(await check.check('b1', ready([scene(1, 0, 10)]), () async => FakeBook(answer: (_) => 1)), 2);
    });
  });

  test('finishedDownloads hands over each book once it is downloaded', () {
    final downloading = <String>{};
    expect(finishedDownloads(downloading, ['a', 'b'], (_) => false), isEmpty);
    expect(finishedDownloads(downloading, ['b'], (id) => id == 'a'), ['a']);
    expect(downloading, {'b'});
    expect(finishedDownloads(downloading, const [], (_) => true), ['b']);
    expect(downloading, isEmpty);
  });

  test('shareThrough', () {
    expect(shareThrough(30, 120), 0.25);
    expect(shareThrough(30, 0), 0);
    expect(shareThrough(200, 120), 1);
  });
}
