import 'package:absorb/stacks/releases/new_releases.dart';
import 'package:flutter_test/flutter_test.dart';

import 'discover_fixture.dart';

final today = DateTime(2026, 12, 7);

void main() {
  group('models', () {
    test('series line, followed names and out-now', () {
      final r = NewRelease.fromJson(release(1, 'A', '2026-12-07', series: 'Salt Road', index: 3));
      expect(r.seriesLine, 'Salt Road #3');
      expect(NewRelease.fromJson(release(2, 'B', '2026-12-08', series: 'S', index: 2.5)).seriesLine, 'S #2.5');
      expect(r.matchedFollows.single.unfollowLabel, 'Unfollow Ada Lin');
      expect(r.isOut(today), isTrue);
      expect(NewRelease.fromJson(release(2, 'B', '2026-12-08')).isOut(today), isFalse);
    });

    test('overview fields and labels', () {
      final o = NewReleasesOverview.fromJson(overview([], sources: false, authors: 1, series: 4));
      expect(o.anySource, isFalse);
      expect(o.followTotal, 5);
      expect(o.defaultFormats, ['ebook', 'audiobook']);
      expect(dayLabel('2027-01-04'), 'Jan 4, 2027');
      expect(lastCheckedLabel(DateTime(2026, 12, 6, 10), DateTime(2026, 12, 7, 12)), 'Last checked 1 day ago');
    });
  });

  group('calendar models', () {
    test('day keys, full day label and month grid', () {
      expect(dayKey(DateTime(2026, 1, 5)), '2026-01-05');
      expect(fullDayLabel(DateTime(2026, 12, 8)), 'Tuesday, December 8, 2026');
      final sundayFirst = monthGrid(DateTime(2026, 12), 0);
      expect(sundayFirst.length, 5);
      expect(sundayFirst.first.first, DateTime(2026, 11, 29));
      expect(sundayFirst.last.last, DateTime(2027, 1, 2));
      final mondayFirst = monthGrid(DateTime(2026, 2), 1);
      expect(mondayFirst.first.first, DateTime(2026, 1, 26));
      expect(mondayFirst.last.last, DateTime(2026, 3, 1));
      expect(monthGrid(DateTime(2026, 11), 0).first.first, DateTime(2026, 11, 1));
    });

    test('entries per day, sharing a day when both formats match', () {
      final items = NewReleasesOverview.fromJson(
        overview([
          release(1, 'Split', '2026-12-20', ebook: '2026-12-20', audio: '2027-01-02'),
          release(2, 'Same', '2026-12-20', ebook: '2026-12-20', audio: '2026-12-20'),
          release(3, 'Undated formats', '2026-12-24'),
        ]),
      ).items;
      final byDay = calendarEntries(items);
      expect(byDay['2026-12-20']!.map((e) => '${e.item.title} ${e.formatLabel}'), [
        'Split Ebook',
        'Same Ebook and audiobook',
      ]);
      expect(byDay['2027-01-02']!.single.formatLabel, 'Audiobook');
      expect(byDay['2026-12-24']!.single.formatLabel, 'Release');
    });
  });
}
