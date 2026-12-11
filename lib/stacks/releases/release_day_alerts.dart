import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../../services/scoped_prefs.dart';
import 'new_releases.dart';

/// One phone alert per followed book and format date on the New Releases
/// page, on the day it comes out. The background check runs every 15 minutes
/// or more and can be held back by the phone, so a release up to two days old
/// still gets its alert once.
class ReleaseDayAlert {
  final String key;
  final NewRelease release;

  /// `ebook`, `audiobook`, or both when they share the date.
  final List<String> formats;

  const ReleaseDayAlert(this.key, this.release, this.formats);

  String get title => '${release.title} is out today';

  String get body {
    final what = switch (formats) {
      ['ebook'] => 'Ebook',
      ['audiobook'] => 'Audiobook',
      _ => 'Ebook and audiobook',
    };
    final series = release.seriesLine;
    return series == null ? '$what by ${release.authors.join(', ')}' : '$what - $series';
  }

  int get notificationId => 0x4E520000 | (key.hashCode & 0xFFFF);
}

class ReleaseDayAlerts {
  static const channelId = 'stacks_release_day';
  static const channelName = 'New Releases';
  static const channelDescription = 'A book from an author or series you follow is out';
  static const payload = 'newreleases';
  static const prefsKey = 'stacks_release_day_alerted';
  static const catchUpDays = 2;

  /// The alerts due today, leaving out the ones already [alerted].
  static List<ReleaseDayAlert> due(List<NewRelease> items, Set<String> alerted, DateTime now) {
    final today = DateTime.utc(now.year, now.month, now.day);
    final out = <ReleaseDayAlert>[];
    for (final r in items) {
      if (r.hidden) continue;
      final byDate = <String, List<String>>{};
      if (_isDate(r.ebookDate)) byDate.putIfAbsent(r.ebookDate!, () => []).add('ebook');
      if (_isDate(r.audiobookDate)) byDate.putIfAbsent(r.audiobookDate!, () => []).add('audiobook');
      if (byDate.isEmpty && _isDate(r.releaseDate)) byDate[r.releaseDate] = ['ebook', 'audiobook'];
      for (final e in byDate.entries) {
        final key = '${r.id}:${e.key}';
        if (alerted.contains(key)) continue;
        final day = parseReleaseDate(e.key);
        final late = today.difference(DateTime.utc(day.year, day.month, day.day)).inDays;
        if (late < 0 || late > catchUpDays) continue;
        out.add(ReleaseDayAlert(key, r, e.value));
      }
    }
    return out;
  }

  /// What to keep remembering: only keys of books still listed, so the list
  /// shrinks as releases age off the New Releases page.
  static List<String> remembered(Set<String> alerted, List<ReleaseDayAlert> shown, List<NewRelease> items) {
    final listed = {for (final r in items) '${r.id}'};
    return {...alerted, ...shown.map((a) => a.key)}.where((k) => listed.contains(k.split(':').first)).toList();
  }

  /// Background check: reads the New Releases page and shows any release-day
  /// alerts. Quiet for people without New Releases access.
  static Future<void> check(
    Future<Map<String, dynamic>> Function() loadOverview, {
    DateTime? now,
    Future<void> Function(List<ReleaseDayAlert> alerts)? notify,
  }) async {
    try {
      final overview = NewReleasesOverview.fromJson(await loadOverview());
      final alerted = (await ScopedPrefs.getStringList(prefsKey)).toSet();
      final alerts = due(overview.items, alerted, now ?? DateTime.now());
      if (alerts.isNotEmpty) await (notify ?? _show)(alerts);
      await ScopedPrefs.setStringList(prefsKey, remembered(alerted, alerts, overview.items));
      debugPrint('[Stacks] release day alerts: ${overview.items.length} listed, ${alerts.length} shown');
    } catch (e) {
      debugPrint('[Stacks] release day alerts skipped: $e');
    }
  }

  static Future<void> _show(List<ReleaseDayAlert> alerts) async {
    final plugin = FlutterLocalNotificationsPlugin();
    final android = plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    // Blocked notifications would be remembered as sent and never come back
    // once they are allowed, so leave them for a later check.
    if (await android?.areNotificationsEnabled() == false) throw StateError('notifications are turned off');
    await android?.createNotificationChannel(const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDescription,
          importance: Importance.defaultImportance,
        ));
    final channels = await android?.getNotificationChannels() ?? const <AndroidNotificationChannel>[];
    if (channels.any((c) => c.id == channelId && c.importance == Importance.none)) {
      throw StateError('the New Releases channel is turned off');
    }
    for (final a in alerts) {
      await plugin.show(a.notificationId, a.title, a.body, _details, payload: payload);
    }
  }

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      icon: 'drawable/ic_notification',
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    ),
    iOS: DarwinNotificationDetails(threadIdentifier: channelId),
  );

  static bool _isDate(String? v) => v != null && RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(v);
}
