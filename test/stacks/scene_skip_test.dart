import 'package:absorb/stacks/scene_skip/scene_skip.dart';
import 'package:flutter_test/flutter_test.dart';

SkipScene scene(int section, int start, int end, {double from = 0.1, double to = 0.12, int? endSection}) =>
    SkipScene(section: section, start: start, endSection: endSection ?? section, end: end, from: from, to: to);

class FakeClient implements SceneSkipClient {
  final List<SceneSkipStatus> answers;
  final calls = <String>[];
  FakeClient(this.answers);

  SceneSkipStatus _next() => answers.length > 1 ? answers.removeAt(0) : answers.first;

  @override
  Future<SceneSkipStatus> status(int bookId, int? fileId) async {
    calls.add('status $fileId');
    return _next();
  }

  @override
  Future<SceneSkipStatus> scan(int bookId, int? fileId, {bool again = false, bool anyway = false}) async {
    calls.add('scan $fileId');
    return _next();
  }

  @override
  Future<SceneSkipEstimate> estimate(int bookId, int? fileId) async => const SceneSkipEstimate();
}

Future<void> noWait(Duration _) async {}

void main() {
  test('reads the server status', () {
    final s = SceneSkipStatus.fromJson({
      'state': 'ready',
      'fileId': 4,
      'scenes': [
        {'section': 2, 'start': 10, 'endSection': 3, 'end': 20, 'from': 0.1, 'to': 0.2, 'first': 'a', 'last': 'b'},
      ],
      'sections': [
        {'section': 2, 'chars': 1000, 'title': null},
      ],
      'done': 5,
      'total': 5,
      'error': null,
      'canScan': true,
    });
    expect(s.state, 'ready');
    expect(s.scenes.single.endSection, 3);
    expect(s.sectionChars, {2: 1000});
    expect(s.canScan, isTrue);
  });

  group('placeEachScene', () {
    test('keeps each scene in its own order, null where it lands nowhere', () async {
      final placed = await placeEachScene(
        scenes: [scene(1, 500, 750), scene(1, 0, 10, from: 0.1, to: 0.12)],
        serverChars: {1: 1000},
        phoneChars: (_) => 1000,
        duration: 1000,
        estimate: (si, offset, total) async => offset == 0 || offset == 10 ? null : offset,
      );
      expect(placed[0]!.start, 500 - sceneSkipPadding);
      expect(placed[1]!.rough, isTrue);
      expect((await placeEachScene(scenes: [scene(1, 0, 10)], serverChars: {}, phoneChars: (_) => 0, duration: 0, estimate: (_, _, _) async => 0)),
          [null]);
    });

    test('merges overlapping ranges in time order', () {
      final merged = mergeSkipRanges([const SkipRange(50, 60), null, const SkipRange(10, 20), const SkipRange(15, 30, rough: true)]);
      expect(merged.map((r) => [r.start, r.end, r.rough]), [
        [10, 30, true],
        [50, 60, false],
      ]);
    });

    test('finds the range that holds a time', () {
      final skipper = SceneSkipper(const [SkipRange(10, 20), SkipRange(50, 60)]);
      expect(skipper.rangeAt(10), 0);
      expect(skipper.rangeAt(55), 1);
      expect(skipper.rangeAt(30), isNull);
    });
  });

  group('placeScenes', () {
    test('scales server offsets to the phone copy and pads the range', () async {
      final asked = <List<double>>[];
      final ranges = await placeScenes(
        scenes: [scene(1, 500, 750)],
        serverChars: {1: 1000},
        phoneChars: (_) => 2000,
        duration: 3600,
        estimate: (si, offset, total) async {
          asked.add([si.toDouble(), offset, total]);
          return 100 + offset / 10;
        },
      );
      expect(asked, [
        [1, 1000, 2000],
        [1, 1500, 2000],
      ]);
      expect(ranges.single.start, 200 - sceneSkipPadding);
      expect(ranges.single.end, 250 + sceneSkipPadding);
      expect(ranges.single.rough, isFalse);
    });

    test('falls back to the share of the book without an anchor', () async {
      final ranges = await placeScenes(
        scenes: [scene(1, 0, 10, from: 0.5, to: 0.51)],
        serverChars: {1: 1000},
        phoneChars: (_) => 1000,
        duration: 1000,
        estimate: (_, __, ___) async => null,
      );
      expect(ranges.single.rough, isTrue);
      expect(ranges.single.start, 500 - sceneSkipPadding);
      expect(ranges.single.end, 510 + sceneSkipPadding);
    });

    test('places both ends by the share of the book when one has no anchor', () async {
      var call = 0;
      final ranges = await placeScenes(
        scenes: [scene(1, 0, 10, from: 0.5, to: 0.501, endSection: 2)],
        serverChars: {1: 1000, 2: 1000},
        phoneChars: (_) => 1000,
        duration: 36000,
        estimate: (_, __, ___) async => call++ == 0 ? 17000 : null,
      );
      expect(ranges.single.rough, isTrue);
      expect(ranges.single.start, 18000 - sceneSkipPadding);
      expect(ranges.single.end, closeTo(18036 + sceneSkipPadding, 0.001));
    });

    test('gives a scene that ends before it starts a length from its text', () async {
      var call = 0;
      final ranges = await placeScenes(
        scenes: [scene(1, 0, 400)],
        serverChars: {1: 1000},
        phoneChars: (_) => 1000,
        duration: 1000,
        estimate: (_, __, ___) async => call++ == 0 ? 300 : 290,
      );
      expect(ranges.single.end, closeTo(300 + 400 * 0.075 + sceneSkipPadding, 0.001));
    });

    test('merges overlapping scenes and keeps them in order', () async {
      final ranges = await placeScenes(
        scenes: [scene(2, 0, 100), scene(1, 0, 100), scene(1, 105, 200)],
        serverChars: {1: 1000, 2: 1000},
        phoneChars: (_) => 1000,
        duration: 5000,
        estimate: (si, offset, _) async => si * 1000 + offset,
      );
      expect(ranges.map((r) => [r.start, r.end]).toList(), [
        [1000 - sceneSkipPadding, 1200 + sceneSkipPadding],
        [2000 - sceneSkipPadding, 2100 + sceneSkipPadding],
      ]);
    });
  });

  group('SceneSkipper', () {
    test('skips a scene once while playing, and not while paused', () {
      final s = SceneSkipper([const SkipRange(100, 200)]);
      expect(s.onPosition(50, true), isNull);
      expect(s.onPosition(150, false), isNull);
      expect(s.onPosition(101, true), 0);
      expect(s.onPosition(102, true), isNull);
      expect(s.onPosition(200, true), isNull);
      expect(s.onPosition(120, true), 0);
    });

    test('leaves a scene alone once the listener chose to hear it', () {
      final s = SceneSkipper([const SkipRange(100, 200)]);
      expect(s.onPosition(100, true), 0);
      s.hear(0);
      expect(s.onPosition(50, true), isNull);
      expect(s.onPosition(100, true), isNull);
    });

    test('tries again when a skip did not take', () {
      final s = SceneSkipper([const SkipRange(100, 200)]);
      expect(s.onPosition(100, true), 0);
      expect(s.onPosition(102, true), isNull);
      expect(s.onPosition(103.5, true), 0);
      expect(s.onPosition(104, true), isNull);
    });
  });

  group('readyScenes', () {
    test('starts a scan when there is none and waits for it', () async {
      final client = FakeClient([
        const SceneSkipStatus(state: 'none', fileId: 4, canScan: true),
        const SceneSkipStatus(state: 'running', fileId: 4),
        const SceneSkipStatus(state: 'running', fileId: 4),
        SceneSkipStatus(state: 'ready', fileId: 4, scenes: [scene(1, 0, 10)]),
      ]);
      final s = await readyScenes(client, 1, 4, stillWanted: () => true, wait: noWait);
      expect(s?.scenes, hasLength(1));
      expect(client.calls, ['status 4', 'scan 4', 'status 4', 'status 4']);
    });

    test('does not scan for a listener without the permission, or retry a failed scan', () async {
      expect(await readyScenes(FakeClient([const SceneSkipStatus(state: 'none')]), 1, 4, stillWanted: () => true), isNull);
      final failed = FakeClient([const SceneSkipStatus(state: 'failed', canScan: true)]);
      expect(await readyScenes(failed, 1, 4, stillWanted: () => true), isNull);
      expect(failed.calls, ['status 4']);
    });

    test('stops waiting once another book plays', () async {
      var wanted = true;
      final client = FakeClient([const SceneSkipStatus(state: 'running')]);
      final s = await readyScenes(client, 1, 4, stillWanted: () => wanted, wait: (_) async => wanted = false);
      expect(s, isNull);
      expect(client.calls, ['status 4']);
    });
  });
}
