import 'dart:async';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/releases/new_releases_screen.dart';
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

  tearDown(() => StacksNewReleasesHold.available = false);

  test('New Releases is a hold option with its own label', () {
    expect(navHoldOptions.map((o) => o.id), contains('newReleases'));
    expect(navHoldLabel('newReleases', l), 'New Releases');
  });

  test('offered only when the account can open New Releases', () {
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

  testWidgets('the shortcut opens New Releases on a BookOrbit server only', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
    final ctx = tester.element(find.byType(Scaffold));

    StacksNewReleasesHold.open(ctx, null);
    await tester.pumpAndSettle();
    expect(find.byType(NewReleasesScreen), findsNothing);

    expect(StacksNewReleasesHold.run(ctx, 'search', orbit(const [])), isFalse);
    await tester.pumpAndSettle();
    expect(find.byType(NewReleasesScreen), findsNothing);

    expect(StacksNewReleasesHold.run(ctx, 'newReleases', orbit(const [])), isTrue);
    await tester.pumpAndSettle();
    expect(find.byType(NewReleasesScreen), findsOneWidget);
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
}
