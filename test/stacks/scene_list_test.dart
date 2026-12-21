import 'package:absorb/stacks/scene_skip/scene_list.dart';
import 'package:absorb/stacks/scene_skip/scene_scan.dart';
import 'package:absorb/stacks/scene_skip/scene_skip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _scenes = [
  SkipScene(section: 3, start: 0, endSection: 3, end: 90, from: 0.2, to: 0.21, first: 'She kissed him.', last: 'They slept.'),
  SkipScene(section: 9, start: 0, endSection: 9, end: 90, from: 0.6, to: 0.61, first: 'Later that night.', last: 'Dawn came.'),
];

const _status = SceneSkipStatus(state: 'ready', fileId: 4, scenes: _scenes, sectionTitles: {3: 'Chapter 3'});

class _Client implements SceneSkipClient {
  @override
  Future<SceneSkipStatus> status(int bookId, int? fileId) async => _status;
  @override
  Future<SceneSkipStatus> scan(int bookId, int? fileId, {bool again = false, bool anyway = false}) async => _status;
  @override
  Future<SceneSkipEstimate> estimate(int bookId, int? fileId) async => const SceneSkipEstimate();
}

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  test('reads each scene\'s quotes and the chapter titles', () {
    final s = SceneSkipStatus.fromJson({
      'state': 'ready',
      'scenes': [
        {'section': 2, 'start': 1, 'endSection': 2, 'end': 9, 'from': 0.1, 'to': 0.2, 'first': 'A.', 'last': 'B.'},
      ],
      'sections': [
        {'section': 2, 'chars': 100, 'title': ' Chapter Two '},
        {'section': 3, 'chars': 100, 'title': null},
      ],
    });
    expect(s.scenes.single.first, 'A.');
    expect(s.scenes.single.last, 'B.');
    expect(s.sectionTitles, {2: 'Chapter Two'});
    expect(s.sectionChars, {2: 100, 3: 100});
  });

  test('writes times as h:mm:ss', () {
    expect(sceneTime(65), '1:05');
    expect(sceneTime(3 * 3600 + 7 * 60 + 9.4), '3:07:09');
  });

  test('says where skipping stands for the book', () {
    String line(SceneSkipPhase? phase, {String id = '7', bool casting = false}) =>
        sceneSkipLine(phase == null ? null : SceneSkipPlayback(id, phase), '7', casting: casting).text;
    expect(line(null), 'Times show while this book plays');
    expect(line(SceneSkipPhase.skipping, id: '8'), 'Times show while this book plays');
    expect(line(SceneSkipPhase.off), 'Skip sex scenes is off in Settings');
    expect(line(SceneSkipPhase.unplaced), "Couldn't place the scenes in the audio");
    expect(line(SceneSkipPhase.skipping), 'Skipping these scenes');
    expect(line(SceneSkipPhase.skipping, casting: true), 'Not skipping while casting');
  });

  testWidgets('lists the scenes with chapter, quote and no times while another book plays', (tester) async {
    final now = ValueNotifier<SceneSkipPlayback?>(const SceneSkipPlayback('8', SceneSkipPhase.skipping, [SkipRange(1, 2), SkipRange(3, 4)]));
    await tester.pumpWidget(host(SceneList(status: _status, itemId: '7', playback: now, casting: () => false)));
    expect(find.text('2 scenes found'), findsOneWidget);
    expect(find.text('Scene 1 · Chapter 3'), findsOneWidget);
    expect(find.text('Scene 2 · 60% in'), findsOneWidget);
    expect(find.text('"She kissed him."'), findsOneWidget);
    expect(find.byKey(const ValueKey('scene-time-0')), findsNothing);
    expect(find.byKey(const ValueKey('scene-listen-0')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('scene-row-0')));
    await tester.pump();
    expect(find.text('"They slept."'), findsOneWidget);
  });

  testWidgets('shows where each scene is skipped and plays one on request', (tester) async {
    final heard = <String>[];
    final now = ValueNotifier<SceneSkipPlayback?>(
      const SceneSkipPlayback('7', SceneSkipPhase.skipping, [SkipRange(3600, 3725), SkipRange(9000, 9100, rough: true)], _scenes),
    );
    await tester.pumpWidget(host(SceneList(status: _status, itemId: '7', playback: now, casting: () => false, onListen: (id, i) async => heard.add('$id $i'))));
    expect(find.text('Skipping these scenes'), findsOneWidget);
    expect(find.text('1:00:00 to 1:02:05'), findsOneWidget);
    expect(find.text('about 2:30:00 to 2:31:40'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('scene-listen-1')));
    expect(heard, ['7 1']);

    now.value = const SceneSkipPlayback('7', SceneSkipPhase.off);
    await tester.pump();
    expect(find.text('Skip sex scenes is off in Settings'), findsOneWidget);
    expect(find.byKey(const ValueKey('scene-listen-1')), findsNothing);
  });

  testWidgets('shows no times or Listen when playback placed a different scan', (tester) async {
    final now = ValueNotifier<SceneSkipPlayback?>(
      const SceneSkipPlayback('7', SceneSkipPhase.skipping, [SkipRange(3600, 3725), SkipRange(9000, 9100)], [
        SkipScene(section: 1, start: 0, endSection: 1, end: 9, from: 0.1, to: 0.2),
        SkipScene(section: 9, start: 0, endSection: 9, end: 90, from: 0.6, to: 0.61),
      ]),
    );
    await tester.pumpWidget(host(SceneList(status: _status, itemId: '7', playback: now, casting: () => false)));
    expect(find.text('1:00:00 to 1:02:05'), findsNothing);
    expect(find.byKey(const ValueKey('scene-listen-0')), findsNothing);
    expect(sameScenes(_scenes, _scenes), isTrue);
    expect(sameScenes(_scenes, _scenes.sublist(1)), isFalse);
  });

  testWidgets('the card opens the list when the scan found scenes', (tester) async {
    await tester.pumpWidget(host(SceneScanCard(client: _Client(), bookId: 7, itemId: '7')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('scene-scan-open-list')));
    await tester.pumpAndSettle();
    expect(find.text('"Later that night."'), findsOneWidget);
    expect(find.text('Times show while this book plays'), findsOneWidget);
  });
}
