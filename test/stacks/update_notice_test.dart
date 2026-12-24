import 'dart:async';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/screens/server_notifications_screen.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/bookorbit_notification_socket.dart';
import 'package:absorb/services/server_notifications.dart';
import 'package:absorb/services/update_checker_service.dart';
import 'package:absorb/stacks/notifications/header_bell.dart';
import 'package:absorb/stacks/notifications/notification_bell.dart';
import 'package:absorb/stacks/updates/update_box.dart';
import 'package:absorb/stacks/updates/update_bubble.dart';
import 'package:absorb/stacks/updates/update_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

UpdateInfo _info(int build) => UpdateInfo(
      latestVersion: 'v1.15.1-$build',
      currentVersion: '1.15.1+100375',
      downloadUrl: 'https://github.com/x/y.apk',
      publishedAt: DateTime.now().subtract(const Duration(minutes: 4)),
    );

class _Auth extends AuthProvider {
  final ApiService? api;
  _Auth(this.api);
  @override
  ApiService? get apiService => api;
}

class _Api extends ApiService {
  final bool has;
  _Api({this.has = true}) : super(baseUrl: 'http://orbit.test', token: '');

  static const items = [ServerNotification(id: 1, type: 'scan_completed', title: 'Scan done')];

  @override
  Future<bool> hasServerNotifications() async => has;
  @override
  Future<({List<ServerNotification> items, int total})?> serverNotifications({int limit = 20, int offset = 0}) async =>
      (items: items, total: 1);
  @override
  Future<int?> unreadNotificationCount() async => 1;
  @override
  Future<bool> markAllNotificationsRead() async => true;
  @override
  Future<bool> clearNotifications() async => true;
}

Future<void> _show(WidgetTester tester, Widget home, {bool has = true}) async {
  await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
    create: (_) => _Auth(_Api(has: has)),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: home,
    ),
  ));
  await tester.pumpAndSettle();
}

const _bell = Align(alignment: Alignment.topRight, child: HeaderNotificationBell());
final _bubble = find.text('Tap to install');

void main() {
  final notice = UpdateNotice.instance;
  final realNewest = UpdateBox.newest;
  final realInstall = UpdateBox.install;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    notice.clear();
  });
  tearDown(() {
    UpdateBox.newest = realNewest;
    UpdateBox.install = realInstall;
    BookOrbitNotificationSocket.instance.unread.value = null;
  });

  group('checking', () {
    var now = DateTime(2026, 12, 22, 8);
    var asked = 0;
    var online = true;

    Future<UpdateInfo?> check() => http.runWithClient(
          UpdateCheckerService.check,
          () => MockClient((_) async {
            asked++;
            if (!online) throw http.ClientException('offline');
            return http.Response('{"tag_name":"v1.15.1-100376","published_at":"2026-12-22T09:26:06Z","assets":[]}', 200);
          }),
        );

    setUp(() {
      PackageInfo.setMockInitialValues(
          appName: 'a', packageName: 'p', version: '1.15.1', buildNumber: '100375', buildSignature: '');
      UpdateCheckerService.debugForgetLastCheck();
      UpdateCheckerService.clock = () => now;
      now = DateTime(2026, 12, 22, 8);
      asked = 0;
      online = true;
    });
    tearDown(() => UpdateCheckerService.clock = DateTime.now);

    test('looks on every open, except right after a look', () async {
      expect((await check())?.latestVersion, 'v1.15.1-100376');
      now = now.add(const Duration(minutes: 1));
      expect(await check(), isNull);
      now = now.add(const Duration(minutes: 1));
      expect(await check(), isNull);
      expect(asked, 1);
      now = now.add(const Duration(minutes: 5));
      expect((await check())?.publishedAt, DateTime.utc(2026, 12, 22, 9, 26, 6));
      expect(asked, 2);
    });

    test('a look without a connection does not count', () async {
      online = false;
      expect(await check(), isNull);
      online = true;
      expect(await check(), isNotNull);
    });
  });

  test('versions read plainly', () {
    expect(describeVersion('v1.15.1-100376'), 'Version 1.15.1, build 100376');
    expect(describeUpdate(_info(100376)), 'Build 100376 is out. You have 100375.');
    expect(
        describeUpdate(UpdateInfo(latestVersion: 'v1.16.0-100400', currentVersion: '1.15.1+100375', downloadUrl: '')),
        'Version 1.16.0 is out. You have 1.15.1.');
  });

  testWidgets('a new version shows its bubble once, wiggles the bell and stays counted', (tester) async {
    await _show(tester, const Scaffold(body: _bell));
    final nudges = notificationNudges.value;
    await notice.found(_info(100376));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_bubble, findsOneWidget);
    expect(find.text('2'), findsOneWidget);
    expect(notificationNudges.value, nudges + 1);
    final bell = tester.getRect(find.byType(NotificationBellIcon));
    final bubble = tester.getRect(_bubble);
    expect(bubble.top, greaterThan(bell.bottom));
    expect(bubble.right, lessThanOrEqualTo(800));

    await tester.pump(UpdateBubble.showFor);
    await tester.pumpAndSettle();
    expect(_bubble, findsNothing);
    expect(find.text('2'), findsOneWidget);

    await notice.found(_info(100376));
    await tester.pumpAndSettle();
    expect(_bubble, findsNothing);

    await notice.found(_info(100377));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_bubble, findsOneWidget);
    await tester.pumpAndSettle(UpdateBubble.showFor);
  });

  testWidgets('the bubble waits until the bell can be seen', (tester) async {
    final tab = ValueNotifier(1);
    await _show(
        tester,
        Scaffold(
          body: ValueListenableBuilder(
            valueListenable: tab,
            builder: (_, i, _) => IndexedStack(index: i, children: const [_bell, Text('Library')]),
          ),
        ));
    await notice.found(_info(100376));
    await tester.pump(const Duration(seconds: 20));
    expect(_bubble, findsNothing);
    expect(notice.bubbleDue, isTrue);

    tab.value = 0;
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_bubble, findsOneWidget);

    tab.value = 1;
    await tester.pumpAndSettle();
    expect(_bubble, findsNothing);
  });

  testWidgets('the bubble waits for a page over Home and for the way back up', (tester) async {
    final scroll = ScrollController(initialScrollOffset: 100);
    await _show(
        tester,
        Scaffold(
          body: SingleChildScrollView(
            controller: scroll,
            child: const SizedBox(height: 3000, child: _bell),
          ),
        ));
    final context = tester.element(find.byType(HeaderNotificationBell));
    unawaited(showDialog<void>(context: context, builder: (_) => const AlertDialog(title: Text('Updated'))));
    await tester.pumpAndSettle();
    await notice.found(_info(100376));
    await tester.pumpAndSettle();
    expect(_bubble, findsNothing);

    Navigator.pop(context);
    await tester.pumpAndSettle();
    expect(_bubble, findsNothing);

    scroll.jumpTo(0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_bubble, findsOneWidget);
    await tester.pumpAndSettle(UpdateBubble.showFor);
  });

  testWidgets('tapping the bubble downloads, shows how far it is and can be cancelled', (tester) async {
    late void Function(int, int) progress;
    final done = Completer<UpdateInstallResult>();
    UpdateBox.newest = (i) async => i;
    UpdateBox.install = (i, {required onProgress}) {
      progress = onProgress;
      return done.future;
    };
    await _show(tester, const Scaffold(body: _bell));
    await notice.found(_info(100376));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(_bubble);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(_bubble, findsNothing);
    expect(notice.unread, 0);
    progress(42, 100);
    await tester.pump();
    expect(find.text('Downloading 42%', findRichText: true), findsOneWidget);

    await tester.tapAt(const Offset(5, 590));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(UpdateBox), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(UpdateBox), findsNothing);
    done.complete(const UpdateInstallResult(UpdateInstallStatus.cancelled));
    await tester.pumpAndSettle();
    expect(notice.info, isNotNull);
  });

  testWidgets('cancel leaves the page underneath when the download ends while the box fades', (tester) async {
    final done = Completer<UpdateInstallResult>();
    UpdateBox.newest = (i) async => i;
    UpdateBox.install = (i, {required onProgress}) => done.future;
    await notice.found(_info(100376));
    await _show(tester, const ServerNotificationsScreen());
    await tester.tap(find.text('Update ready'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Cancel'));
    await tester.pump(const Duration(milliseconds: 16));
    done.complete(const UpdateInstallResult(UpdateInstallStatus.cancelled));
    await tester.pumpAndSettle();
    expect(find.byType(UpdateBox), findsNothing);
    expect(find.byType(ServerNotificationsScreen), findsOneWidget);
  });

  testWidgets('a download that ends under another box closes only its own', (tester) async {
    final done = Completer<UpdateInstallResult>();
    UpdateBox.newest = (i) async => i;
    UpdateBox.install = (i, {required onProgress}) => done.future;
    await notice.found(_info(100376));
    await _show(tester, const ServerNotificationsScreen());
    await tester.tap(find.text('Update ready'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final context = tester.element(find.byType(UpdateBox));
    unawaited(showDialog<void>(context: context, builder: (_) => const AlertDialog(title: Text('Rate it?'))));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    done.complete(const UpdateInstallResult(UpdateInstallStatus.ok));
    await tester.pumpAndSettle();
    expect(find.byType(UpdateBox), findsNothing);
    expect(find.text('Rate it?'), findsOneWidget);
    expect(find.byType(ServerNotificationsScreen), findsOneWidget);
  });

  testWidgets('the update sits on top of the notification page until swiped away', (tester) async {
    await notice.found(_info(100376));
    await _show(tester, const ServerNotificationsScreen());
    expect(tester.getTopLeft(find.text('Update ready')).dy, lessThan(tester.getTopLeft(find.text('Scan done')).dy));
    expect(find.text('Version 1.15.1, build 100376. Tap to install.'), findsOneWidget);
    expect(find.text('4m'), findsOneWidget);

    await tester.tap(find.byTooltip('Awards'));
    await tester.pumpAndSettle();
    expect(find.text('Update ready'), findsNothing);
    await tester.tap(find.byTooltip('Unread'));
    await tester.pumpAndSettle();
    expect(find.text('Update ready'), findsOneWidget);

    await tester.drag(find.text('Update ready'), const Offset(-700, 0));
    await tester.pumpAndSettle();
    expect(find.text('Update ready'), findsNothing);
    expect(notice.info, isNull);
    expect((await SharedPreferences.getInstance()).getString('update_dismissed_version'), 'v1.15.1-100376');
  });

  testWidgets('mark all read stops counting it but keeps it', (tester) async {
    await notice.found(_info(100376));
    await _show(tester, const ServerNotificationsScreen());
    await tester.tap(find.byTooltip('Mark all read'));
    await tester.pumpAndSettle();
    expect(notice.unread, 0);
    expect(find.text('Update ready'), findsOneWidget);
    await notice.found(_info(100376));
    expect(notice.unread, 0);
  });

  testWidgets('without server notifications the bell shows for an update and offers it', (tester) async {
    await _show(tester, const Scaffold(body: _bell), has: false);
    expect(find.byType(NotificationBellIcon), findsNothing);
    await notice.found(_info(100376));
    await tester.pump();
    await tester.pumpAndSettle(UpdateBubble.showFor);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(NotificationBellIcon));
    await tester.pumpAndSettle();
    expect(find.text('Build 100376 is out. You have 100375.'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    expect(notice.info, isNotNull);
  });

  testWidgets('box and bubble fit a small phone with large text', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 640)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 1.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _show(tester, const Scaffold(body: _bell));
    await notice.found(_info(100376));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getRect(_bubble).left, greaterThan(0));
    await tester.pumpAndSettle(UpdateBubble.showFor);
    unawaited(showUpdateBox(tester.element(find.byType(HeaderNotificationBell)), _info(100376)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
