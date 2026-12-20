import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/main.dart' show rootNavigatorKey;
import 'package:absorb/screens/achievements_screen.dart';
import 'package:absorb/screens/server_notifications_screen.dart';
import 'package:absorb/services/achievements.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/server_notifications.dart';
import 'package:absorb/stacks/notifications/achievement_notes.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

ServerNotification unlock({int id = 7, Object? key = 'genre_explorer_2', String? message = 'Genre Adventurer'}) =>
    ServerNotification(
      id: id,
      type: 'achievement_unlocked',
      title: 'Achievement Unlocked!',
      message: message,
      actionUrl: '/statistics?tab=achievements',
      meta: {'achievementKey': key, 'achievementName': message},
    );

AchievementCatalogue catalogue({String description = 'Finish books in 10 different genres', String? book}) =>
    AchievementCatalogue.fromJson({
      'categories': [
        {
          'achievements': [
            {
              'key': 'genre_explorer_1',
              'groupKey': 'genre_explorer',
              'tier': 1,
              'category': 'exploration',
              'name': 'Genre Curious',
              'description': 'Finish books in 5 different genres',
              'earned': true,
              'threshold': 5,
            },
            {
              'key': 'genre_explorer_2',
              'groupKey': 'genre_explorer',
              'tier': 2,
              'category': 'exploration',
              'name': 'Genre Adventurer',
              'description': description,
              'earned': true,
              'threshold': 10,
              'contextBookTitle': book,
            },
            {
              'key': 'night_owl',
              'category': 'dedication',
              'name': 'Night Owl',
              'description': 'Read after midnight',
              'earned': false,
            },
          ],
        },
      ],
    });

class FakeAuth extends AuthProvider {
  final ApiService? api;
  FakeAuth(this.api);
  @override
  ApiService? get apiService => api;
}

class FakeAchievementsApi extends ApiService {
  final AchievementCatalogue result;
  final fetches = <bool>[];
  FakeAchievementsApi(this.result) : super(baseUrl: 'http://orbit.test', token: '');

  @override
  Future<AchievementCatalogue?> achievements({bool fresh = false}) async {
    fetches.add(fresh);
    return result;
  }

  @override
  Future<List<AchievementHint>> achievementHints() async => const [];

  @override
  Future<({List<ServerNotification> items, int total})?> serverNotifications({int limit = 20, int offset = 0}) async =>
      (items: [unlock(id: 21)], total: 1);

  final read = <int>[];
  @override
  Future<bool> markNotificationRead(int id) async {
    read.add(id);
    return true;
  }
}

const scan = ServerNotification(id: 1, type: 'scan_completed', title: 'Scan done');

void main() {
  group('achievementKeyOf', () {
    test('reads the key from an unlock', () {
      expect(achievementKeyOf(unlock()), 'genre_explorer_2');
    });

    test('ignores other types and missing keys', () {
      expect(achievementKeyOf(unlock(key: null)), isNull);
      expect(achievementKeyOf(unlock(key: '')), isNull);
      expect(achievementKeyOf(unlock(key: 3)), isNull);
      expect(
        achievementKeyOf(const ServerNotification(
            id: 1, type: 'scan_completed', title: 'Scan done', meta: {'achievementKey': 'x'})),
        isNull,
      );
    });
  });

  group('achievementPhoneText', () {
    test('names the medal in the title and says what it was for', () {
      final text = achievementPhoneText(unlock(), catalogue());
      expect(text?.title, 'Achievement Unlocked: Genre Adventurer');
      expect(text?.body, 'Finish books in 10 different genres');
    });

    test('adds the book it was earned with', () {
      final text = achievementPhoneText(unlock(), catalogue(book: 'Dune'));
      expect(text?.body, 'Finish books in 10 different genres\nDune');
    });

    test('falls back to the notification as sent', () {
      expect(achievementPhoneText(unlock(), null), isNull);
      expect(achievementPhoneText(unlock(key: 'gone'), catalogue()), isNull);
      expect(achievementPhoneText(unlock(), catalogue(description: '  ')), isNull);
      expect(
        achievementPhoneText(
            const ServerNotification(id: 1, type: 'scan_completed', title: 'Scan done'), catalogue()),
        isNull,
      );
    });
  });

  group('AchievementTap', () {
    test('round trips the notification and the medal', () {
      final tap = AchievementTap.parse(const AchievementTap(42, 'genre_explorer_2', 'nas:8080/books_hads').payload);
      expect(tap?.notificationId, 42);
      expect(tap?.key, 'genre_explorer_2');
      expect(tap?.scope, 'nas:8080/books_hads');
      expect(AchievementTap.parse(const AchievementTap(1, 'night_owl').payload)?.scope, '');
    });

    test('leaves other payloads alone', () {
      for (final p in [null, '', 'bonotif', 'show:12', 'bonotif:achievement:', 'bonotif:achievement:x:key',
        'bonotif:achievement:5:', 'bonotif:achievement::key', 'bonotif:achievement:5:key',
        'bonotif:achievement:5::scope', 'bonotif:achievement:5:key:%E0']) {
        expect(AchievementTap.parse(p), isNull, reason: '$p');
      }
    });
  });

  test('achievementEntryFor finds the tier set or single medal', () {
    final c = catalogue();
    expect(achievementEntryFor(c, 'genre_explorer_2')?.id, 'genre_explorer');
    expect(achievementEntryFor(c, 'night_owl')?.id, 'night_owl');
    expect(achievementEntryFor(c, 'gone'), isNull);
  });

  group('the phone notification', () {
    test('looks the medals up only when an unlock is among them', () async {
      final api = FakeAchievementsApi(catalogue());
      expect(await unlockCatalogue(api, [scan]), isNull);
      expect(api.fetches, isEmpty);
      expect(await unlockCatalogue(api, [scan, unlock()]), isNotNull);
      expect(api.fetches, [true]);
    });

    test('shows the whole description when expanded, on the same channel', () {
      const plain = NotificationDetails(
        android: AndroidNotificationDetails('bo', 'BookOrbit notifications',
            channelDescription: 'What the server says', icon: 'drawable/ic_notification'),
        iOS: DarwinNotificationDetails(threadIdentifier: 'bookorbit_notifications'),
      );
      final d = achievementDetails(plain, 'Finish books in 10 different genres');
      expect(d.android?.channelId, 'bo');
      expect(d.android?.channelName, 'BookOrbit notifications');
      expect(d.android?.channelDescription, 'What the server says');
      expect(d.android?.icon, 'drawable/ic_notification');
      final style = d.android?.styleInformation;
      expect(style, isA<BigTextStyleInformation>());
      expect((style as BigTextStyleInformation).bigText, 'Finish books in 10 different genres');
      expect(d.iOS?.threadIdentifier, 'bookorbit_notifications');
      expect(achievementDetails(const NotificationDetails(), 'x').android, isNull);
    });

    test('an unlock opens its medal, anything else the list', () {
      expect(AchievementTap.parse(phonePayloadFor(unlock(id: 9)))?.key, 'genre_explorer_2');
      expect(phonePayloadFor(scan), 'bonotif');
      expect(phonePayloadFor(unlock(key: null)), 'bonotif');
    });
  });

  group('opening a tapped unlock', () {
    Future<BuildContext> host(WidgetTester tester, ApiService? api, GlobalKey<NavigatorState> nav) async {
      await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
        value: FakeAuth(api),
        child: MaterialApp(
          navigatorKey: nav,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(),
        ),
      ));
      return nav.currentContext!;
    }

    testWidgets('waits for an account', (tester) async {
      final nav = GlobalKey<NavigatorState>();
      final ctx = await host(tester, null, nav);
      expect(openAchievementTap(ctx, const AchievementTap(7, 'genre_explorer_2')), isFalse);
      expect(openAchievementToast(nav.currentState!, unlock()), isFalse);
    });

    testWidgets('marks it read and opens the medal', (tester) async {
      final nav = GlobalKey<NavigatorState>();
      final api = FakeAchievementsApi(catalogue());
      final ctx = await host(tester, api, nav);
      expect(openAchievementTap(ctx, const AchievementTap(7, 'genre_explorer_2')), isTrue);
      await tester.pumpAndSettle();
      expect(api.read, [7]);
      expect(find.byType(AchievementsScreen), findsOneWidget);
      expect(find.byType(AchievementDetailSheet), findsOneWidget);
    });

    testWidgets('a tap from another account opens the medal but marks nothing read', (tester) async {
      final nav = GlobalKey<NavigatorState>();
      final api = FakeAchievementsApi(catalogue());
      final ctx = await host(tester, api, nav);
      expect(openAchievementTap(ctx, const AchievementTap(7, 'genre_explorer_2', 'other.server_someone')), isTrue);
      await tester.pumpAndSettle();
      expect(api.read, isEmpty);
      expect(find.byType(AchievementDetailSheet), findsOneWidget);
    });

    testWidgets('the in-app pop-up opens an unlock and leaves the rest', (tester) async {
      final nav = GlobalKey<NavigatorState>();
      final api = FakeAchievementsApi(catalogue());
      await host(tester, api, nav);
      expect(openAchievementToast(nav.currentState!, scan), isFalse);
      expect(openAchievementToast(nav.currentState!, unlock(id: 12)), isTrue);
      await tester.pumpAndSettle();
      expect(api.read, [12]);
      expect(find.byType(AchievementDetailSheet), findsOneWidget);
    });
  });

  group('AchievementsScreen', () {
    Future<FakeAchievementsApi> pump(WidgetTester tester, {String? focusKey}) async {
      final api = FakeAchievementsApi(catalogue());
      await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
        value: FakeAuth(api),
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: AchievementsScreen(focusKey: focusKey),
        ),
      ));
      await tester.pumpAndSettle();
      return api;
    }

    testWidgets('opens the medal it was asked for, with a fresh list', (tester) async {
      final api = await pump(tester, focusKey: 'genre_explorer_2');
      expect(find.byType(AchievementDetailSheet), findsOneWidget);
      final sheet = tester.widget<AchievementDetailSheet>(find.byType(AchievementDetailSheet));
      expect(sheet.entry.id, 'genre_explorer');
      expect(api.fetches, [true]);
    });

    testWidgets('opens no medal on its own', (tester) async {
      final api = await pump(tester);
      expect(find.byType(AchievementDetailSheet), findsNothing);
      expect(api.fetches, [false]);
    });

    testWidgets('an unknown medal just shows the list', (tester) async {
      await pump(tester, focusKey: 'gone');
      expect(find.byType(AchievementDetailSheet), findsNothing);
    });
  });

  group('in the app', () {
    Future<FakeAchievementsApi> app(WidgetTester tester, {Widget home = const Scaffold()}) async {
      final api = FakeAchievementsApi(catalogue());
      await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
        value: FakeAuth(api),
        child: MaterialApp(
          navigatorKey: rootNavigatorKey,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home,
        ),
      ));
      await tester.pumpAndSettle();
      return api;
    }

    testWidgets('an unlock in the notification list opens its medal', (tester) async {
      final api = await app(tester, home: const ServerNotificationsScreen());
      await tester.tap(find.text('Genre Adventurer'));
      await tester.pumpAndSettle();
      expect(api.read, [21]);
      final sheet = tester.widget<AchievementDetailSheet>(find.byType(AchievementDetailSheet));
      expect(sheet.entry.id, 'genre_explorer');
    });

    testWidgets('the pop-up for an unlock opens its medal', (tester) async {
      final api = await app(tester);
      showIncomingNotificationToast(unlock(id: 30));
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.textContaining('Genre Adventurer'));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(api.read, [30]);
      expect(find.byType(AchievementDetailSheet), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
    });

    testWidgets('the pop-up for anything else opens the list', (tester) async {
      await app(tester);
      showIncomingNotificationToast(scan);
      await tester.pump(const Duration(milliseconds: 400));
      await tester.tap(find.text('Scan done'));
      await tester.pumpAndSettle(const Duration(seconds: 1));
      expect(find.byType(ServerNotificationsScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 10));
    });
  });
}
