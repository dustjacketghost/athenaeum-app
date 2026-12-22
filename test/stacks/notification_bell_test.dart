import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/main.dart' show einkModeNotifier, rootNavigatorKey;
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/screens/server_notifications_screen.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/bookorbit_notification_socket.dart';
import 'package:absorb/services/server_notifications.dart';
import 'package:absorb/stacks/notifications/notification_bell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

const _explicit = ServerNotification(
  id: 7,
  type: 'explicit_needs_review',
  title: 'Check the explicit flag on The Unlikely Pursuit of Mary Bennet',
  message: 'Scene skip found explicit scenes and marked it explicit.',
);

Widget _host(Widget child, {bool reduceMotion = false}) => MaterialApp(
      navigatorKey: rootNavigatorKey,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: reduceMotion),
        child: Scaffold(body: Center(child: child)),
      ),
    );

class _Auth extends AuthProvider {
  final ApiService? api;
  _Auth(this.api);
  @override
  ApiService? get apiService => api;
}

class _Api extends ApiService {
  _Api() : super(baseUrl: 'http://orbit.test', token: '');

  @override
  Future<({List<ServerNotification> items, int total})?> serverNotifications({int limit = 20, int offset = 0}) async =>
      (items: [_explicit], total: 1);
}

double _angle(WidgetTester tester) {
  final rotate = tester.widget<Transform>(
    find.descendant(of: find.byType(NotificationBellIcon), matching: find.byType(Transform)).first,
  );
  return rotate.transform.getRotation().entry(1, 0);
}

void main() {
  tearDown(() {
    einkModeNotifier.value = false;
    BookOrbitNotificationSocket.instance.unread.value = null;
  });

  testWidgets('a new notification wiggles the bell and shows no pop-up', (tester) async {
    await tester.pumpWidget(_host(const NotificationBellIcon(api: null)));
    expect(_angle(tester), 0);

    nudgeNotificationBells(_explicit);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    expect(_angle(tester), isNot(0));
    expect(find.textContaining('explicit flag'), findsNothing);

    await tester.pumpAndSettle();
    expect(_angle(tester), 0);
  });

  testWidgets('the bell stays still with reduced motion or on e-ink', (tester) async {
    await tester.pumpWidget(_host(const NotificationBellIcon(api: null), reduceMotion: true));
    nudgeNotificationBells(_explicit);
    await tester.pump(const Duration(milliseconds: 60));
    expect(_angle(tester), 0);

    await tester.pumpWidget(_host(const NotificationBellIcon(api: null)));
    einkModeNotifier.value = true;
    nudgeNotificationBells(_explicit);
    await tester.pump(const Duration(milliseconds: 60));
    expect(_angle(tester), 0);
  });

  testWidgets('the badge shows the unread count, capped at 99+', (tester) async {
    await tester.pumpWidget(_host(const NotificationBellIcon(api: null, fallbackCount: 0)));
    expect(find.byType(Badge), findsNothing);

    await tester.pumpWidget(_host(const NotificationBellIcon(api: null, fallbackCount: 3)));
    expect(find.text('3'), findsOneWidget);

    await tester.pumpWidget(_host(const NotificationBellIcon(api: null, fallbackCount: 140)));
    expect(find.text('99+'), findsOneWidget);

    await tester.pumpWidget(_host(const NotificationBellIcon(api: null, fallbackCount: 3, showCount: false)));
    expect(find.text('3'), findsNothing);
    expect(find.byType(Badge), findsOneWidget);
  });

  testWidgets("the live count is used for the bell's own account only", (tester) async {
    final mine = _Api();
    BookOrbitNotificationSocket.instance.unread.value = (api: mine, count: 5);
    await tester.pumpWidget(_host(NotificationBellIcon(api: mine, fallbackCount: 2)));
    expect(find.text('5'), findsOneWidget);

    await tester.pumpWidget(_host(NotificationBellIcon(api: _Api(), fallbackCount: 2)));
    expect(find.text('2'), findsOneWidget);
  });

  testWidgets('the bell button opens the notification list', (tester) async {
    final api = _Api();
    var closed = 0;
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _Auth(api),
      child: MaterialApp(
        navigatorKey: rootNavigatorKey,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          appBar: AppBar(actions: [NotificationBellButton(api: api, tooltip: 'Notifications', onClosed: () => closed++)]),
        ),
      ),
    ));
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.byType(ServerNotificationsScreen), findsOneWidget);
    expect(find.textContaining('explicit flag'), findsOneWidget);

    rootNavigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(closed, 1);
  });
}
