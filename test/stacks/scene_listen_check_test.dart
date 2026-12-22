import 'package:absorb/stacks/scene_skip/scene_skip.dart';
import 'package:flutter_test/flutter_test.dart';

SkipScene scene(int section, int start, int end, {double from = 0.1, double to = 0.12, int? endSection}) =>
    SkipScene(section: section, start: start, endSection: endSection ?? section, end: end, from: from, to: to);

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
}
