import 'dart:convert';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/screens/reading_log_screen.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/progress_sync_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Auth extends AuthProvider {
  final ApiService api;
  _Auth(this.api);
  @override
  ApiService? get apiService => api;
}

class _Library extends LibraryProvider {
  final changed = <String>[];
  @override
  Future<void> readsChanged(String itemId) async => changed.add(itemId);
}

/// Book 42, finished once and then opened again by mistake.
BookOrbitApiService _server() {
  final attempts = <Map<String, dynamic>>[
    {'id': 7, 'startedOn': '2026-12-13', 'endedOn': '2026-12-19', 'outcome': 'completed'},
    {'id': 8, 'startedOn': '2026-12-22', 'endedOn': null, 'outcome': null},
  ];
  return BookOrbitApiService(
    baseUrl: 'http://orbit.test',
    token: '',
    httpClient: MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      if (req.method == 'DELETE' && path.startsWith('/books/42/reading-attempts/8')) {
        attempts.removeWhere((a) => a['id'] == 8);
        return http.Response('', 204);
      }
      final Object? body = switch (path) {
        '/auth/me' => {'id': 1, 'isSuperuser': true, 'permissions': ['library_edit_metadata']},
        '/books/42/reading-attempts' => {'items': attempts, 'page': 1, 'pageSize': 20, 'total': attempts.length},
        '/books/42/sessions' => {'items': <Object>[], 'total': 0, 'stats': <String, Object>{}},
        '/books/query' => {
            'items': [
              if (req.body.contains('"skimmed"'))
                {'id': 42, 'title': 'Rolls', 'readStatus': {'status': 'read', 'finishedAt': '2026-12-19T00:00:00Z'}},
            ],
            'total': 1,
          },
        '/books/42' => {
            'id': 42,
            'title': 'Rolls',
            'readStatus': {'status': attempts.length > 1 ? 'rereading' : 'read'},
          },
        _ => null,
      };
      return body == null
          ? http.Response('{"message":"nope"}', 404)
          : http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    }),
  );
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    BookOrbitApiService.clearCaches();
  });

  Future<_Library> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    final lib = _Library();
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => _Auth(_server())),
        ChangeNotifierProvider<LibraryProvider>.value(value: lib),
      ],
      child: const MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: ReadingLogScreen(itemId: '42', title: 'Rolls'),
      ),
    ));
    await tester.pumpAndSettle();
    return lib;
  }

  // First, as the sync service queues its writes on a future kept from the first test that uses it,
  // which never completes in a later one.
  testWidgets('the phone forgets its saved place when the sessions go too', (tester) async {
    await ProgressSyncService().saveLocal(itemId: '42', currentTime: 900, duration: 3600, speed: 1);
    await open(tester);
    await tester.tap(find.text('Attempt 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete its sessions too'));
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(find.text('Attempt 2'), findsNothing);
    expect(await ProgressSyncService().getLocal('42'), isNull);
  });

  testWidgets('deleting an attempt tells the library the reads changed', (tester) async {
    final lib = await open(tester);
    await tester.tap(find.text('Attempt 2'));
    await tester.pumpAndSettle();
    expect(lib.changed, isEmpty);

    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();

    expect(find.text('Attempt 2'), findsNothing);
    expect(lib.changed, ['42']);
  });

  testWidgets('the phone keeps its saved place when only the attempt goes', (tester) async {
    await ProgressSyncService().saveLocal(itemId: '42', currentTime: 900, duration: 3600, speed: 1);
    await open(tester);
    await tester.tap(find.text('Attempt 2'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    expect(await ProgressSyncService().getLocal('42'), isNotNull);
  });

  test('a finished book that was played again is finished once the new read is gone', () async {
    final lib = LibraryProvider()..updateAuth(_Auth(_server()));
    lib.resetProgressFor('42');
    // The refresh by hand that did not help.
    await lib.refresh();
    expect(lib.getProgressData('42'), isNull);

    await lib.readsChanged('42');
    expect(lib.getProgressData('42')?['isFinished'], isTrue);
  });

  testWidgets('closing the attempt without a change leaves the library alone', (tester) async {
    final lib = await open(tester);
    await tester.tap(find.text('Attempt 2'));
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    expect(lib.changed, isEmpty);
  });
}
