import 'package:absorb/main.dart' show einkModeNotifier, rootNavigatorKey;
import 'package:absorb/services/server_notifications.dart';
import 'package:absorb/stacks/notifications/notification_bell.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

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

double _angle(WidgetTester tester) {
  final rotate = tester.widget<Transform>(
    find.descendant(of: find.byType(NotificationBellIcon), matching: find.byType(Transform)).first,
  );
  return rotate.transform.getRotation().entry(1, 0);
}

void main() {
  tearDown(() => einkModeNotifier.value = false);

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
}
