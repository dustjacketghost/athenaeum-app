import 'package:absorb/stacks/story/story_guide_status.dart';
import 'package:flutter_test/flutter_test.dart';

import 'story_fakes.dart';

StoryGuidePresentation present(Map<String, dynamic> json) =>
    storyGuidePresentation(StoryGuideStatus.fromJson(json));

void main() {
  group('storyGuidePresentation', () {
    test('offers a build with its estimate when there is no guide', () {
      final p = present(status(estimate: {'minutes': 12, 'cost': 0.42}));
      final row = p.rows.single as StoryGuideBuildRow;
      expect(storyGuideEstimateText(row.estimate), 'About 12 minutes and \$0.42');
      expect(p.menu, [StoryGuideAction.build]);
    });

    test('shows a ready guide with rebuild in the menu', () {
      final p = present(status(guide: readyGuide));
      expect(p.rows.single, isA<StoryGuideReadyRow>());
      expect(p.menu, [StoryGuideAction.rebuild]);
    });

    test('offers an update for an outdated guide', () {
      final p = present(status(guide: {...readyGuide, 'outdated': true}));
      expect(p.rows.last, isA<StoryGuideUpdateRow>());
      expect(p.menu, [StoryGuideAction.update, StoryGuideAction.rebuild]);
    });

    test('names the step and both bars of a running build', () {
      final p = present(status(job: {
        'kind': 'build',
        'state': 'running',
        'phase': 'summaries',
        'done': 4,
        'total': 20,
        'overall': 0.8,
        'minutesLeft': 3,
      }));
      final row = p.rows.single as StoryGuideProgressRow;
      expect(row.title, 'Building the story guide');
      expect(row.step, 'Writing summaries, chapter 5 of 20');
      expect(row.fraction, 0.2);
      expect(row.overall, 0.8);
      expect(p.menu, [StoryGuideAction.cancelBuild]);
    });

    test('a build paused on cost offers Continue and Cancel', () {
      final p = present(status(job: {'kind': 'build', 'state': 'paused', 'reason': 'over-estimate'}));
      final row = p.rows.single as StoryGuideNoticeRow;
      expect(row.sentence, 'Paused: this build is costing more than expected.');
      expect(row.actions, [StoryGuideAction.keepBuilding, StoryGuideAction.cancelBuild]);
    });

    test('a low-coverage failure names its cause', () {
      final p = present(status(job: {'kind': 'build', 'state': 'failed', 'reason': 'low-coverage', 'cause': 'filtered'}));
      final row = p.rows.single as StoryGuideNoticeRow;
      expect(row.sentence, contains('content filter'));
      expect(row.actions, [StoryGuideAction.retry, StoryGuideAction.dismiss]);
      expect(row.settingsHint, isTrue);
    });

    test('says why a book cannot be built', () {
      final p = present(status(build: {'allowed': false, 'reason': 'too-long', 'limit': 400000}));
      expect((p.rows.single as StoryGuideNoticeRow).sentence, "This book is longer than this server's limit of 400,000 words.");
    });

    test('shows nothing for a book without a text file', () {
      expect(present(noFile).isEmpty, isTrue);
    });

    test('a reader sees a ready guide but never the build controls', () {
      final p = present(status(canManage: false, guide: readyGuide));
      expect(p.rows.single, isA<StoryGuideReadyRow>());
      expect(p.menu, isEmpty);
      expect(present(status(canManage: false)).isEmpty, isTrue);
    });
  });
}
