import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/bookorbit_admin.dart' show BookOrbitAdminError;
import 'package:absorb/stacks/account/website_settings_screen.dart';
import 'package:absorb/stacks/admin/ai_allowance_section.dart';
import 'package:absorb/stacks/admin/ai_settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A pretend BookOrbit server that answers each route with [answers] and
/// writes down every call it gets.
({BookOrbitApiService api, List<String> calls}) _server(Map<String, Object?> answers) {
  final calls = <String>[];
  final api = BookOrbitApiService(
    baseUrl: 'http://orbit.test',
    token: '',
    httpClient: MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      calls.add('${req.method} $path ${req.body}'.trim());
      final key = '${req.method} $path';
      if (!answers.containsKey(key)) return http.Response('{"message":"nope"}', 404);
      final answer = answers[key];
      if (answer is int) return http.Response('{"message":"refused"}', answer);
      return http.Response(jsonEncode(answer), 200);
    }),
  );
  return (api: api, calls: calls);
}

void main() {
  // Saving a language clears the cached one, so no test sees the last one's.
  setUp(() => _server({'PUT /user-preferences/book-requests': {}}).api.stacksSetRequestLanguage(null));

  test('account settings are read fresh and saved as only the changed keys', () async {
    final s = _server({
      'GET /auth/me': {
        'permissions': ['book_request_access'],
        'settings': {'ratingScale': 'ten', 'cawpileRatings': true},
      },
      'PATCH /users/me/settings': {},
    });
    final client = ApiAccountSettingsClient(s.api);
    expect(await client.load(), {'ratingScale': 'ten', 'cawpileRatings': true});
    await client.save({'showBookRequests': false});
    expect(s.calls, contains('PATCH /users/me/settings {"settings":{"showBookRequests":false}}'));
    expect(await client.mayRequestBooks(), isTrue);
  });

  test('the request language is read, saved and cleared', () async {
    final s = _server({
      'GET /user-preferences/book-requests': {
        'settings': {'defaultLanguage': 'fr'},
      },
      'PUT /user-preferences/book-requests': {},
    });
    final client = ApiAccountSettingsClient(s.api);
    expect(await client.requestLanguage(), 'fr');
    await client.setRequestLanguage(null);
    expect(s.calls.last, 'PUT /user-preferences/book-requests {"settings":{"defaultLanguage":null}}');
  });

  test('an empty request language means any language', () async {
    final s = _server({
      'GET /user-preferences/book-requests': {
        'settings': {'defaultLanguage': ''},
      },
    });
    expect(await ApiAccountSettingsClient(s.api).requestLanguage(), isNull);
  });

  test('a request with no language asks for the saved one', () async {
    final s = _server({
      'GET /user-preferences/book-requests': {
        'settings': {'defaultLanguage': 'de'},
      },
      'POST /book-requests': {'id': 1},
    });
    await s.api.submitBookRequest({'title': 'Momo'});
    await s.api.submitBookRequest({'title': 'Momo', 'language': 'en'});
    final posts = s.calls.where((c) => c.startsWith('POST')).toList();
    expect(jsonDecode(posts[0].split(' ').skip(2).join(' '))['language'], 'de');
    expect(jsonDecode(posts[1].split(' ').skip(2).join(' '))['language'], 'en');
    expect(s.calls.where((c) => c.startsWith('GET')), hasLength(1), reason: 'the language is kept for a while');
  });

  test('a half number is sent only to a server that takes one', () async {
    for (final (features, sent) in [(<String>[], 6), (['book-request-decimal-series'], 6.5)]) {
      final s = _server({
        'GET /app-info': {'version': '3.0.0', 'features': features},
        'POST /book-requests': {'id': 1},
        'POST /book-requests/pairs': {},
      });
      BookOrbitApiService.clearCaches();
      await s.api.submitBookRequest({'title': 'Strange Dogs', 'seriesIndex': 6.5});
      await s.api.submitBookRequestPair({'title': 'Strange Dogs', 'seriesIndex': 6.5});
      final posts = s.calls.where((c) => c.startsWith('POST')).toList();
      expect([for (final p in posts) jsonDecode(p.split(' ').skip(2).join(' '))['seriesIndex']], [sent, sent]);
    }
  });

  test('a request still goes out when the saved language cannot be read', () async {
    final s = _server({'POST /book-requests': {'id': 1}});
    await s.api.submitBookRequest({'title': 'Momo'});
    final post = s.calls.firstWhere((c) => c.startsWith('POST'));
    expect(jsonDecode(post.split(' ').skip(2).join(' ')).containsKey('language'), isFalse);
  });

  test('reading sharing is read, defaults to private, and saved', () async {
    final s = _server({
      'GET /reading-insights-sharing/me': {'sharingLevel': 'summary'},
      'PATCH /reading-insights-sharing/me': {},
    });
    final client = ApiAccountSettingsClient(s.api);
    expect(await client.readingSharing(), 'summary');
    await client.setReadingSharing('detailed');
    expect(s.calls.last, 'PATCH /reading-insights-sharing/me {"sharingLevel":"detailed"}');
    expect(await ApiAccountSettingsClient(_server({'GET /reading-insights-sharing/me': {}}).api).readingSharing(), 'private');
  });

  test('admins read and set one person\'s monthly AI limit', () async {
    final s = _server({
      'GET /users/7/ai-allowance': {'monthlyLimit': 5},
      'PUT /users/7/ai-allowance': {'monthlyLimit': 2.5},
    });
    final client = ApiAiAllowanceClient(s.api);
    expect((await client.load(7))['monthlyLimit'], 5);
    expect((await client.save(7, 2.5))['monthlyLimit'], 2.5);
    expect(s.calls.last, 'PUT /users/7/ai-allowance {"monthlyLimit":2.5}');
  });

  test('admins read and change the AI switches and the server budget', () async {
    final s = _server({
      'GET /admin/ai/settings': {'features': []},
      'PUT /admin/ai/settings/features/recap': {'features': []},
      'PUT /admin/ai/settings/budget': {'monthlyBudget': null},
    });
    final client = ApiAiSettingsClient(s.api);
    expect(await client.load(), {'features': []});
    await client.setFeature('recap', {'enabled': true});
    expect(s.calls.last, 'PUT /admin/ai/settings/features/recap {"enabled":true}');
    await client.setServerBudget(null);
    expect(s.calls.last, 'PUT /admin/ai/settings/budget {"monthlyBudget":null}');
  });

  test('a refused admin call says so', () async {
    final s = _server({'GET /admin/ai/settings': 403});
    await expectLater(ApiAiSettingsClient(s.api).load(), throwsA(isA<BookOrbitAdminError>()));
  });
}
