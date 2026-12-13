import 'dart:convert';

import 'package:absorb/main.dart' show rootNavigatorKey;
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/rating/finished_rating_offer.dart';
import 'package:absorb/stacks/rating/personal_rating.dart';
import 'package:absorb/stacks/rating/personal_rating_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAuth extends AuthProvider {
  final ApiService? api;
  FakeAuth(this.api);
  @override
  ApiService? get apiService => api;
}

/// A BookOrbit server where book 42, "Dune", has no rating yet.
BookOrbitApiService orbit(List<String> calls) => BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        calls.add('${req.method} ${req.url.path}');
        final Object body = req.url.path.endsWith('/auth/me')
            ? {'settings': {'ratingScale': 'ten'}}
            : {'id': 42, 'title': 'Dune', 'rating': null, 'media': {'metadata': {'title': 'Dune'}}};
        return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
      }),
    );

class MemoryStore implements FinishedRatingStore {
  List<String> entries = [];
  @override
  Future<List<String>> read() async => List.of(entries);
  @override
  Future<void> write(List<String> e) async => entries = List.of(e);
}

class FakeRatings implements RatingClient {
  final Map<int, double?> stored;
  bool fail = false;
  final looked = <int>[];
  FakeRatings([Map<int, double?>? stored]) : stored = stored ?? {};

  @override
  Future<double?> rating(int bookId) async {
    looked.add(bookId);
    if (fail) throw Exception('offline');
    return stored[bookId];
  }

  @override
  Future<String> scale() async => 'ten';
  @override
  Future<void> save(int bookId, double? stars) async => stored[bookId] = stars;
}

class _Ctx extends Fake implements BuildContext {
  @override
  bool get mounted => true;
}

void main() {
  late MemoryStore store;
  late FakeRatings ratings;
  late bool onScreen;
  late DateTime now;
  late List<String> asked;
  late FinishedRatingAsker asker;

  setUp(() {
    store = MemoryStore();
    ratings = FakeRatings();
    onScreen = true;
    now = DateTime(2026, 12, 13, 9);
    asked = [];
    asker = FinishedRatingAsker(
      store: store,
      onScreen: () => onScreen,
      context: () => _Ctx(),
      client: () => ratings,
      title: (id) async => 'Book $id',
      settle: Duration.zero,
      clock: () => now,
      ask: (context, controller, title) async => asked.add('${controller.bookId} $title'),
    );
  });

  test('a book that played to the end is asked about once', () async {
    await asker.finished('42');
    expect(asked, ['42 Book 42']);
    expect(store.entries, isEmpty);
    await asker.askWaiting();
    expect(asked, ['42 Book 42']);
  });

  test('a book that already has a rating is not asked about', () async {
    ratings.stored[42] = 4;
    await asker.finished('42');
    expect(asked, isEmpty);
    expect(store.entries, isEmpty);
  });

  test('podcast episodes and non-BookOrbit items are skipped', () async {
    await asker.finished('12-34');
    await asker.finished('0f8fad5b-d9cb-469f-a165-70867728950e');
    expect(asked, isEmpty);
    expect(store.entries, isEmpty);
    expect(ratings.looked, isEmpty);
  });

  test('a finish with the screen off waits until the app is back', () async {
    onScreen = false;
    await asker.finished('42');
    expect(asked, isEmpty);
    expect(store.entries, hasLength(1));

    onScreen = true;
    await asker.askWaiting();
    expect(asked, ['42 Book 42']);
    expect(store.entries, isEmpty);
  });

  test('waits while ratings cannot be reached', () async {
    ratings.fail = true;
    await asker.finished('42');
    expect(asked, isEmpty);
    expect(store.entries, hasLength(1));

    ratings.fail = false;
    await asker.askWaiting();
    expect(asked, ['42 Book 42']);
  });

  test('waits while offline or signed out of BookOrbit', () async {
    final offline = FinishedRatingAsker(
      store: store,
      onScreen: () => true,
      context: () => _Ctx(),
      client: () => null,
      title: (id) async => '',
      settle: Duration.zero,
      ask: (context, controller, title) async => asked.add('${controller.bookId}'),
    );
    await offline.finished('42');
    expect(asked, isEmpty);
    expect(store.entries, hasLength(1));
  });

  test('several finishes while away are asked about oldest first', () async {
    onScreen = false;
    await asker.finished('1');
    now = now.add(const Duration(hours: 1));
    await asker.finished('2');
    onScreen = true;
    await asker.askWaiting();
    expect(asked, ['1 Book 1', '2 Book 2']);
  });

  test('a finish from over a week ago is dropped', () async {
    onScreen = false;
    await asker.finished('42');
    now = now.add(const Duration(days: 8));
    onScreen = true;
    await asker.askWaiting();
    expect(asked, isEmpty);
  });

  test('keeps only the latest few waiting books', () async {
    onScreen = false;
    for (var i = 1; i <= 7; i++) {
      await asker.finished('$i');
    }
    expect(store.entries.map((e) => e.split('|').first), ['3', '4', '5', '6', '7']);
  });

  test('finishing the same book again does not ask twice', () async {
    onScreen = false;
    await asker.finished('42');
    await asker.finished('42');
    onScreen = true;
    await asker.askWaiting();
    expect(asked, ['42 Book 42']);
  });

  test('ignores unreadable saved entries', () async {
    store.entries = ['junk', '5|nope', '6|${now.millisecondsSinceEpoch}'];
    await asker.askWaiting();
    expect(asked, ['6 Book 6']);
  });

  test('a problem showing the question still clears it', () async {
    final failing = FinishedRatingAsker(
      store: store,
      onScreen: () => true,
      context: () => _Ctx(),
      client: () => ratings,
      title: (id) async => '',
      settle: Duration.zero,
      clock: () => now,
      ask: (context, controller, title) async => throw StateError('no navigator'),
    );
    await failing.finished('42');
    expect(store.entries, isEmpty);
  });

  testWidgets('shows the same question as Mark Finished', (tester) async {
    final navigator = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: navigator, home: const Scaffold()));
    final real = FinishedRatingAsker(
      store: store,
      onScreen: () => true,
      context: () => navigator.currentContext,
      client: () => ratings,
      title: (id) async => 'Dune',
      settle: Duration.zero,
    );
    await tester.runAsync(() async {
      real.finished('42');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pumpAndSettle();
    expect(find.text('Finished! How was Dune?'), findsOneWidget);
    expect(find.byType(PersonalRatingEditor), findsOneWidget);
  });

  group('in the app', () {
    setUp(() => SharedPreferences.setMockInitialValues({}));

    Future<void> pumpApp(WidgetTester tester, ApiService? api) async {
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpWidget(MultiProvider(
        providers: [
          ChangeNotifierProvider<AuthProvider>.value(value: FakeAuth(api)),
          ChangeNotifierProvider<LibraryProvider>.value(value: LibraryProvider()),
        ],
        child: MaterialApp(navigatorKey: rootNavigatorKey, home: const Scaffold()),
      ));
    }

    testWidgets('a BookOrbit book that played to the end is asked about', (tester) async {
      final calls = <String>[];
      await pumpApp(tester, orbit(calls));
      FinishedRatingOffer.instance.start();
      await tester.runAsync(() async {
        FinishedRatingOffer.instance.finished('42');
        await Future<void>.delayed(const Duration(milliseconds: 2500));
      });
      await tester.pumpAndSettle();
      expect(find.text('Finished! How was Dune?'), findsOneWidget, reason: calls.join(', '));
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
    });

    testWidgets('coming back to the app asks about a waiting book', (tester) async {
      await pumpApp(tester, null);
      FinishedRatingOffer.instance.start();
      FinishedRatingOffer.instance.finished('42');
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.textContaining('Finished!'), findsNothing);

      final calls = <String>[];
      await pumpApp(tester, orbit(calls));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('Finished! How was Dune?'), findsOneWidget, reason: calls.join(', '));
    });
  });
}
