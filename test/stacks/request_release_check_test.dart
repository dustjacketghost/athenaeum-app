import 'dart:convert';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/screens/book_requests_screen.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/requests/release_check.dart';
import 'package:absorb/stacks/site_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _refused = {
  'provider': 'amazon',
  'label': 'Amazon',
  'result': 'failed',
  'outcome': 'failed',
  'problem': {'reason': 'refused', 'httpStatus': 503},
};
const _found = {'provider': 'itunes', 'label': 'Apple Books', 'result': 'found', 'date': '2026-08-04'};

Map<String, Object?> _request({String tracking = 'check_failed', String? released, List<Object> sites = const [_refused]}) => {
      'id': 7,
      'userId': 1,
      'title': 'The Test Book',
      'authors': ['A. Writer'],
      'mediaKind': 'ebook',
      'status': 'approved',
      'trackingStatus': tracking,
      'trackingStatusAuto': true,
      'publishedDate': released,
      'releaseCheck': {'checkedAt': '2026-12-29T12:00:00Z', 'sites': sites},
    };

/// Answers a release check with [checked], or refuses it when that is null.
class _Server {
  _Server({this.checked});
  final Map<String, Object?>? checked;
  final checks = <String>[];

  late final api = BookOrbitApiService(
    baseUrl: 'http://orbit.test',
    token: '',
    httpClient: MockClient((req) async {
      final path = req.url.path;
      Object? answer;
      if (path.endsWith('/release-check')) {
        checks.add('${req.method} $path');
        answer = checked;
      } else if (path.endsWith('/auth/me')) {
        answer = {'id': 1, 'username': 'ann', 'permissions': ['book_request_access'], 'isSuperuser': false};
      } else if (path.endsWith('/libraries')) {
        answer = const [];
      } else if (path.endsWith('/book-requests')) {
        answer = {'items': [_request()], 'total': 1};
      }
      return answer == null ? http.Response('{}', 500) : http.Response(jsonEncode(answer), 200);
    }),
  );
}

class _Auth extends AuthProvider {
  _Auth(this.api);
  final ApiService api;
  @override
  ApiService? get apiService => api;
  @override
  bool get isBookOrbit => true;
  @override
  String? get userId => '1';
}

Future<void> _openList(WidgetTester tester, _Server server) async {
  await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
    create: (_) => _Auth(server.api),
    child: MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: const BookRequestsScreen(openList: true),
    ),
  ));
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 200));
  }
}

/// Lets the answer arrive and its short message come and go.
Future<void> _settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('checking again shows the date it found', (tester) async {
    final server = _Server(checked: _request(tracking: 'missing', released: '2026-08-04', sites: [_refused, _found]));
    await _openList(tester, server);
    expect(find.text("Couldn't Check"), findsOneWidget);

    await tester.tap(find.byType(ReleaseCheckButton));
    await _settle(tester);
    expect(server.checks, ['POST /api/v1/book-requests/7/release-check']);
    expect(find.text('Release date: Aug 4, 2026'), findsOneWidget);
    expect(find.text('Missing'), findsOneWidget);
    expect(find.byType(ReleaseCheckButton), findsNothing);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('a check the server refuses leaves the request as it was', (tester) async {
    await _openList(tester, _Server());
    await tester.tap(find.byType(ReleaseCheckButton));
    await _settle(tester);
    expect(find.text("Couldn't check the release date"), findsOneWidget);
    expect(find.text("Couldn't Check"), findsOneWidget);
    await tester.pump(const Duration(seconds: 10));
  });

  testWidgets('the request sheet lists the answers and can check again', (tester) async {
    final server = _Server(checked: _request());
    await _openList(tester, server);
    await tester.tap(find.text('The Test Book'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Amazon: refused (503)'), findsOneWidget);

    await tester.tap(find.byIcon(SiteIcons.refreshCw).last);
    await tester.pump(const Duration(seconds: 1));
    await _settle(tester);
    expect(server.checks, hasLength(1));
    await tester.pump(const Duration(seconds: 10));
  });

  test('names each way a site can answer', () {
    String text(Map<String, Object?> site) => ReleaseCheckSite.fromJson({'provider': 'kobo', 'label': 'Kobo', ...site}).text;
    expect(text({'result': 'found', 'date': '2026-08-04'}), 'Kobo: Aug 4, 2026');
    expect(text({'result': 'not_found'}), 'Kobo: not found');
    expect(text({'result': 'failed', 'problem': {'reason': 'bot_check'}}), 'Kobo: bot check');
    expect(text({'result': 'failed', 'problem': {'reason': 'refused'}}), 'Kobo: refused');
    expect(text({'result': 'failed', 'problem': {'reason': 'unreadable'}}), 'Kobo: unreadable page');
    expect(text({'result': 'failed', 'outcome': 'timeout'}), 'Kobo: timed out');
    expect(text({'result': 'failed', 'outcome': 'throttled'}), 'Kobo: rate limited');
    expect(text({'result': 'failed'}), 'Kobo: unreachable');
  });
}
