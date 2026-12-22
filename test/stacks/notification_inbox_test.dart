import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/screens/server_notifications_screen.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/bookorbit_notification_socket.dart';
import 'package:absorb/services/server_notifications.dart';
import 'package:absorb/stacks/notifications/header_bell.dart';
import 'package:absorb/stacks/notifications/notification_bell.dart';
import 'package:absorb/stacks/notifications/notification_filters.dart';
import 'package:absorb/stacks/notifications/notification_inbox.dart';
import 'package:absorb/stacks/site_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

ServerNotification _note(int id, String type, String title, {bool read = true, int count = 1, String? message}) =>
    ServerNotification(
      id: id,
      type: type,
      title: title,
      message: message,
      read: read,
      count: count,
      updatedAt: DateTime.now().subtract(Duration(hours: id)),
    );

final _mixed = [
  _note(1, 'explicit_needs_review', 'Check a flag', read: false),
  _note(2, 'scan_completed', 'Scan done', message: 'A long text about what the scan of the library found this time'),
  _note(3, 'book_dock_finalized', 'Two books filed', read: false),
  _note(4, 'book_request_submitted', 'New request'),
  _note(5, 'story_guides_imported', 'Guides ready', count: 3),
  _note(6, 'achievement_unlocked', 'Night Owl'),
];

class _Auth extends AuthProvider {
  final ApiService? api;
  _Auth(this.api);
  @override
  ApiService? get apiService => api;
}

class _Api extends ApiService {
  List<ServerNotification> all;
  final bool has;
  bool down = false;
  final offsets = <int>[];
  final calls = <String>[];
  _Api(this.all, {this.has = true}) : super(baseUrl: 'http://orbit.test', token: '');

  @override
  Future<bool> hasServerNotifications() async => has;

  @override
  Future<({List<ServerNotification> items, int total})?> serverNotifications({int limit = 20, int offset = 0}) async {
    offsets.add(offset);
    if (down) return null;
    return (items: all.skip(offset).take(limit).toList(), total: all.length);
  }

  @override
  Future<int?> unreadNotificationCount() async => all.where((n) => !n.read).length;

  @override
  Future<bool> markNotificationRead(int id) async {
    calls.add('read $id');
    return true;
  }

  @override
  Future<bool> markAllNotificationsRead() async {
    calls.add('read all');
    all = [for (final n in all) n.copyWith(read: true)];
    return true;
  }

  @override
  Future<bool> dismissNotification(int id) async {
    calls.add('dismiss $id');
    return true;
  }

  @override
  Future<bool> clearNotifications() async {
    calls.add('clear');
    return true;
  }
}

Future<void> _show(WidgetTester tester, ApiService api, {Widget home = const ServerNotificationsScreen()}) async {
  await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
    create: (_) => _Auth(api),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip(label));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => BookOrbitNotificationSocket.instance.unread.value = null);

  test('every kind of notification has a filter', () {
    final kinds = {for (final n in _mixed) n.title: NotificationFilter.kindOf(n)};
    expect(kinds, {
      'Check a flag': NotificationFilter.library,
      'Scan done': NotificationFilter.library,
      'Two books filed': NotificationFilter.bookDock,
      'New request': NotificationFilter.requests,
      'Guides ready': NotificationFilter.guides,
      'Night Owl': NotificationFilter.awards,
    });
    expect(NotificationFilter.kindOf(_note(9, 'something_new', 'x')), NotificationFilter.library);
    expect(NotificationFilter.kindOf(_note(9, 'ai_allowance_used_up', 'x')), NotificationFilter.guides);
  });

  test('icons match the website', () {
    expect(notificationIcon(_mixed[0]), SiteIcons.flame);
    expect(notificationIcon(_note(9, 'ai_allowance_used_up', 'x')), Icons.auto_awesome_rounded);
    expect(notificationIcon(_mixed[5]), Icons.emoji_events_rounded);
  });

  testWidgets('ages are short', (tester) async {
    late AppLocalizations l;
    await _show(tester, _Api([]), home: Builder(builder: (context) {
      l = AppLocalizations.of(context)!;
      return const SizedBox();
    }));
    final now = DateTime(2026, 12, 22, 12);
    String age(Duration d) => notificationAge(l, now.subtract(d), 'en', now: now);
    expect(age(const Duration(seconds: 20)), l.justNow);
    expect(age(const Duration(minutes: 4)), '4m');
    expect(age(const Duration(hours: 3)), '3h');
    expect(age(const Duration(days: 2)), '2d');
    expect(age(const Duration(days: 9)), 'Dec 13');
    expect(notificationAge(l, null, 'en'), '');
  });

  testWidgets('the pill filters the list', (tester) async {
    await _show(tester, _Api(_mixed));
    expect(find.text('All'), findsOneWidget);
    expect(find.text('Scan done'), findsOneWidget);
    expect(find.text('Night Owl'), findsOneWidget);

    await _pick(tester, 'Needs you');
    expect(find.text('Needs you'), findsOneWidget);
    expect(find.text('All'), findsNothing);
    expect(find.text('Check a flag'), findsOneWidget);
    expect(find.text('New request'), findsOneWidget);
    expect(find.text('Scan done'), findsNothing);

    await _pick(tester, 'Awards');
    expect(find.text('Night Owl'), findsOneWidget);
    expect(find.text('Check a flag'), findsNothing);
  });

  testWidgets('a filter with nothing in it says so', (tester) async {
    await _show(tester, _Api([_mixed[1]]));
    await _pick(tester, 'Awards');
    expect(find.text('Nothing here'), findsOneWidget);
  });

  testWidgets('a row without a link opens up in place, and stays in Unread until the filter changes',
      (tester) async {
    final api = _Api([
      _note(1, 'scan_completed', 'Scan done', read: false, count: 3, message: 'Text ' * 60),
      _note(2, 'scan_completed', 'Older scan'),
    ]);
    await _show(tester, api);
    await _pick(tester, 'Unread');
    expect(find.text('Older scan'), findsNothing);
    final before = tester.getSize(find.byType(Dismissible)).height;

    await tester.tap(find.text('Scan done'));
    await tester.pumpAndSettle();
    expect(api.calls, ['read 1']);
    expect(find.text('Scan done'), findsOneWidget);
    expect(tester.getSize(find.byType(Dismissible)).height, greaterThan(before));

    await _pick(tester, 'All');
    await _pick(tester, 'Unread');
    expect(find.text('Scan done'), findsNothing);
  });

  testWidgets('a filter looks through later pages', (tester) async {
    final api = _Api([
      for (var i = 1; i <= 230; i++) _note(i, 'scan_completed', 'Scan $i'),
      _note(231, 'achievement_unlocked', 'Night Owl'),
    ]);
    await _show(tester, api);
    expect(api.offsets, [0]);
    await _pick(tester, 'Awards');
    expect(api.offsets, [0, 100, 200]);
    expect(find.text('Night Owl'), findsOneWidget);
  });

  testWidgets('a page that fails to load stops the search instead of asking forever', (tester) async {
    final api = _Api([for (var i = 1; i <= 150; i++) _note(i, 'scan_completed', 'Scan $i')]);
    await _show(tester, api);
    api.down = true;
    await _pick(tester, 'Awards');
    expect(api.offsets, [0, 100]);
    expect(find.text('Nothing here'), findsOneWidget);
  });

  testWidgets('the header counts unread and marks all read', (tester) async {
    final api = _Api(_mixed);
    await _show(tester, api);
    expect(find.text('2'), findsOneWidget);
    await _pick(tester, 'Mark all read');
    expect(api.calls, ['read all']);
    expect(find.text('2'), findsNothing);
  });

  testWidgets('clear all asks first', (tester) async {
    final api = _Api(_mixed);
    await _show(tester, api);
    await _pick(tester, 'Clear all');
    expect(api.calls, isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, 'Clear all'));
    await tester.pumpAndSettle();
    expect(api.calls, ['clear']);
    expect(find.byType(Dismissible), findsNothing);
  });

  testWidgets('swiping a row dismisses it', (tester) async {
    final api = _Api(_mixed);
    await _show(tester, api);
    await tester.drag(find.text('Scan done'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(api.calls, ['dismiss 2']);
    expect(find.text('Scan done'), findsNothing);
  });

  testWidgets('a new one shows up while the page is open', (tester) async {
    await _show(tester, _Api(_mixed));
    BookOrbitNotificationSocket.instance.debugArrive(_note(50, 'scan_completed', 'Fresh scan', read: false));
    await tester.pumpAndSettle();
    expect(find.text('Fresh scan'), findsOneWidget);
  });

  testWidgets('everything fits on a small phone with large text', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _show(tester, _Api(_mixed));
    for (final f in NotificationFilter.values.skip(1)) {
      await _pick(tester, f.label);
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets("Home's bell opens the page, and hides without notifications", (tester) async {
    await _show(tester, _Api(_mixed, has: false), home: const Scaffold(body: HeaderNotificationBell()));
    expect(find.byType(NotificationBellIcon), findsNothing);

    await tester.pumpWidget(const SizedBox());
    await _show(tester, _Api(_mixed), home: const Scaffold(body: Center(child: HeaderNotificationBell())));
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byType(NotificationBellIcon));
    await tester.pumpAndSettle();
    expect(find.byType(ServerNotificationsScreen), findsOneWidget);

    await _pick(tester, 'Mark all read');
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(NotificationBellIcon), findsOneWidget);
    expect(find.byType(Badge), findsNothing);
  });
}
