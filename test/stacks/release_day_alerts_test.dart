import 'package:absorb/services/player_settings.dart';
import 'package:absorb/services/scoped_prefs.dart';
import 'package:absorb/stacks/releases/background_check_default.dart';
import 'package:absorb/stacks/releases/new_releases.dart';
import 'package:absorb/stacks/releases/release_day_alerts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

NewRelease release(int id,
        {String date = '2026-12-10', String? ebook, String? audio, String? state, String? series = 'The Saga'}) =>
    NewRelease.fromJson({
      'id': id,
      'title': 'Book $id',
      'authors': ['Ann Writer'],
      'seriesName': series,
      'seriesIndex': series == null ? null : 3,
      'releaseDate': date,
      'ebookDate': ebook,
      'audiobookDate': audio,
      'state': state,
    });

Map<String, dynamic> overview(List<Map<String, dynamic>> items) => {'items': items};

void main() {
  final today = DateTime(2026, 12, 10, 9, 30);

  group('due', () {
    test('alerts on release day and up to two days late, not before or after', () {
      final alerts = ReleaseDayAlerts.due([
        release(1, date: '2026-12-10'),
        release(2, date: '2026-12-08'),
        release(3, date: '2026-12-07'),
        release(4, date: '2026-12-11'),
      ], {}, today);
      expect(alerts.map((a) => a.release.id), [1, 2]);
    });

    test('splits ebook and audiobook dates and joins them when they match', () {
      final split = ReleaseDayAlerts.due([release(1, ebook: '2026-12-10', audio: '2026-12-24')], {}, today);
      expect(split.single.formats, ['ebook']);
      expect(split.single.body, 'Ebook - The Saga #3');

      final later = ReleaseDayAlerts.due(
          [release(1, ebook: '2026-12-10', audio: '2026-12-24')], {'1:2026-12-10'}, DateTime(2026, 12, 24));
      expect(later.single.formats, ['audiobook']);
      expect(later.single.key, '1:2026-12-24');

      final joined = ReleaseDayAlerts.due([release(2, ebook: '2026-12-10', audio: '2026-12-10')], {}, today);
      expect(joined.single.formats, ['ebook', 'audiobook']);
      expect(joined.single.title, 'Book 2 is out today');
      expect(joined.single.body, 'Ebook and audiobook - The Saga #3');
    });

    test('skips hidden releases and ones already alerted', () {
      final alerts = ReleaseDayAlerts.due([
        release(1, state: 'dismissed'),
        release(2),
        release(3, series: null),
      ], {'2:2026-12-10'}, today);
      expect(alerts.single.release.id, 3);
      expect(alerts.single.body, 'Ebook and audiobook by Ann Writer');
    });
  });

  test('counts calendar days, not hours, across a clock change', () {
    final alerts = ReleaseDayAlerts.due([release(1, date: '2026-03-09')], {}, DateTime(2026, 3, 8, 23, 30));
    expect(alerts, isEmpty);
    expect(ReleaseDayAlerts.due([release(1, date: '2026-03-09')], {}, DateTime(2026, 3, 9, 0, 30)), hasLength(1));
  });

  test('remembered keeps only books still listed', () {
    final items = [release(1), release(2)];
    final shown = ReleaseDayAlerts.due(items, {}, today);
    final kept = ReleaseDayAlerts.remembered({'9:2026-11-01', '1:2026-11-20'}, shown, items);
    expect(kept.toSet(), {'1:2026-11-20', '1:2026-12-10', '2:2026-12-10'});
  });

  group('check', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('shows each alert once across runs', () async {
      final shown = <String>[];
      Future<Map<String, dynamic>> load() async => overview([
            {'id': 1, 'title': 'Book 1', 'authors': ['A'], 'releaseDate': '2026-12-10'},
            {'id': 2, 'title': 'Book 2', 'authors': ['A'], 'releaseDate': '2027-01-10'},
          ]);
      Future<void> notify(List<ReleaseDayAlert> alerts) async => shown.addAll(alerts.map((a) => a.key));

      await ReleaseDayAlerts.check(load, now: today, notify: notify);
      await ReleaseDayAlerts.check(load, now: today, notify: notify);
      expect(shown, ['1:2026-12-10']);
      expect(await ScopedPrefs.getStringList(ReleaseDayAlerts.prefsKey), ['1:2026-12-10']);
    });

    test('stays quiet when the page cannot be read', () async {
      var called = false;
      await ReleaseDayAlerts.check(() async => throw Exception('403'),
          now: today, notify: (_) async => called = true);
      expect(called, isFalse);
    });

    test('a failed alert is tried again next run', () async {
      Future<Map<String, dynamic>> load() async => overview([
            {'id': 1, 'title': 'Book 1', 'authors': ['A'], 'releaseDate': '2026-12-10'},
          ]);
      await ReleaseDayAlerts.check(load, now: today, notify: (_) async => throw Exception('no channel'));
      final shown = <String>[];
      await ReleaseDayAlerts.check(load, now: today, notify: (a) async => shown.addAll(a.map((x) => x.key)));
      expect(shown, ['1:2026-12-10']);
    });
  });

  test('the background check is on by default', () async {
    SharedPreferences.setMockInitialValues({});
    expect(defaultBackgroundCheckMinutes, 30);
    expect(await PlayerSettings.getEpisodeNotifIntervalMinutes(), 30);
  });
}
