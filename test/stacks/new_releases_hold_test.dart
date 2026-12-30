import 'dart:async';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/discover/discover_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:absorb/l10n/app_localizations_en.dart';
import 'package:absorb/stacks/releases/new_releases_hold.dart';
import 'package:absorb/widgets/nav_hold_options.dart';

void main() {
  final l = AppLocalizationsEn();

  tearDown(() => StacksNewReleasesHold.available = StacksNewReleasesHold.soonAvailable = false);

  test('Discover is a hold option with its own label', () {
    expect(navHoldOptions.map((o) => o.id), contains('newReleases'));
    expect(navHoldLabel('newReleases', l), 'Discover');
    expect(navHoldOptions.map((o) => o.id), contains('discoverSoon'));
    expect(navHoldLabel('discoverSoon', l), 'Discover: Coming soon');
  });

  test('offered only when the account can open Discover', () {
    bool offered() => navHoldAllIds(admin: NavHoldAdmin.none, libraryIds: const []).contains('newReleases');
    expect(offered(), isFalse);
    expect(navHoldIdAvailable('newReleases', admin: NavHoldAdmin.none, rmabConfigured: false, rmabWeb: false), isFalse);

    StacksNewReleasesHold.available = true;
    expect(offered(), isTrue);
    expect(
      navHoldDefaultMenu(admin: NavHoldAdmin.none, rmabConfigured: false, rmabWeb: false),
      contains('newReleases'),
    );
  });

  test('refresh is off without a BookOrbit server', () async {
    StacksNewReleasesHold.available = true;
    expect(await StacksNewReleasesHold.refresh(null), isFalse);
    expect(StacksNewReleasesHold.available, isFalse);
  });

  BookOrbitApiService orbit(List<String> permissions) => BookOrbitApiService(
    baseUrl: 'http://orbit.test',
    token: '',
    httpClient: MockClient(
      (req) async => req.url.path.endsWith('/auth/me')
          ? http.Response('{"permissions": ${permissions.map((p) => '"$p"').toList()}}', 200)
          : http.Response('{}', 404),
    ),
  );

  test('refresh follows the New Releases permission', () async {
    expect(await StacksNewReleasesHold.refresh(orbit(['new_releases_access'])), isTrue);
    expect(StacksNewReleasesHold.available, isTrue);
    expect(await StacksNewReleasesHold.refresh(orbit(const [])), isFalse);
  });

  test('suggestions alone are enough, but only once an admin turned Discover on', () async {
    BookOrbitApiService server(bool enabled, [String source = 'audible']) => BookOrbitApiService(
          baseUrl: 'http://orbit.test',
          token: '',
          httpClient: MockClient((req) async => req.url.path.endsWith('/auth/me')
              ? http.Response('{"permissions": ["discover_external"]}', 200)
              : http.Response('{"enabled": $enabled, "sources": ["$source"]}', 200)),
        );
    expect(await StacksNewReleasesHold.refresh(server(false)), isFalse);
    expect(await StacksNewReleasesHold.refresh(server(true)), isTrue);

    bool soon() => navHoldAllIds(admin: NavHoldAdmin.none, libraryIds: const []).contains('discoverSoon');
    expect(soon(), isTrue);
    expect(await StacksNewReleasesHold.refresh(server(true, 'goodreads')), isTrue);
    expect(soon(), isFalse, reason: 'Coming soon comes from Audible there');
    await StacksNewReleasesHold.refresh(orbit(['new_releases_access']));
    expect(soon(), isTrue);
  });

  testWidgets('the shortcut opens Discover on a BookOrbit server only', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
    final ctx = tester.element(find.byType(Scaffold));

    StacksNewReleasesHold.open(ctx, null);
    await tester.pumpAndSettle();
    expect(find.byType(DiscoverScreen), findsNothing);

    expect(StacksNewReleasesHold.run(ctx, 'search', orbit(const [])), isFalse);
    await tester.pumpAndSettle();
    expect(find.byType(DiscoverScreen), findsNothing);

    expect(StacksNewReleasesHold.run(ctx, 'newReleases', orbit(const [])), isTrue);
    await tester.pumpAndSettle();
    expect(tester.widget<DiscoverScreen>(find.byType(DiscoverScreen)).tab, isNull);
    Navigator.pop(ctx);
    await tester.pumpAndSettle();

    expect(StacksNewReleasesHold.run(ctx, 'discoverSoon', orbit(const [])), isTrue);
    await tester.pumpAndSettle();
    expect(tester.widget<DiscoverScreen>(find.byType(DiscoverScreen)).tab, DiscoverTab.soon);
  });

  test('an older check finishing last does not overwrite the newer one', () async {
    final slow = Completer<http.Response>();
    final old = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((_) => slow.future),
    );
    final pending = StacksNewReleasesHold.refresh(old);
    expect(await StacksNewReleasesHold.refresh(orbit(['new_releases_access'])), isTrue);
    slow.complete(http.Response('{"permissions": []}', 200));
    expect(await pending, isFalse);
    expect(StacksNewReleasesHold.available, isTrue);
  });

  test('watch asks again until a server that was down says yes', () async {
    var calls = 0;
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient(
        (_) async =>
            ++calls < 3 ? http.Response('{}', 503) : http.Response('{"permissions": ["new_releases_access"]}', 200),
      ),
    );
    await StacksNewReleasesHold.watch(() => api, firstPause: Duration.zero);
    expect(StacksNewReleasesHold.available, isTrue);
    expect(calls, 3);
  });

  test('watch gives up after its tries and stops when a newer watch starts', () async {
    var calls = 0;
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((_) async {
        calls++;
        return http.Response('{}', 503);
      }),
    );
    await StacksNewReleasesHold.watch(() => api, firstPause: Duration.zero, tries: 2);
    // Coming soon and suggestions are asked about separately on each try.
    expect(calls, 4);

    calls = 0;
    final older = StacksNewReleasesHold.watch(() => api, firstPause: const Duration(milliseconds: 20));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    final newer = StacksNewReleasesHold.watch(() => orbit(['new_releases_access']), firstPause: Duration.zero);
    await Future.wait([older, newer]);
    expect(calls, 2);
    expect(StacksNewReleasesHold.available, isTrue);
  });

  test('a new watch hides the shortcut until its own answer arrives', () async {
    StacksNewReleasesHold.available = true;
    final slow = Completer<http.Response>();
    final pending = StacksNewReleasesHold.watch(
      () => BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: MockClient((_) => slow.future)),
      tries: 1,
    );
    expect(StacksNewReleasesHold.available, isFalse);
    slow.complete(http.Response('{"permissions": ["new_releases_access"]}', 200));
    await pending;
    expect(StacksNewReleasesHold.available, isTrue);
  });

  test('watch asks the current client each try, so an address switch is picked up', () async {
    BookOrbitApiService current = BookOrbitApiService(
      baseUrl: 'http://remote.test',
      token: '',
      httpClient: MockClient((_) async => http.Response('{}', 503)),
    );
    final watching = StacksNewReleasesHold.watch(() => current, firstPause: const Duration(milliseconds: 10));
    await Future<void>.delayed(const Duration(milliseconds: 2));
    current = orbit(['new_releases_access']);
    await watching;
    expect(StacksNewReleasesHold.available, isTrue);
  });
}
