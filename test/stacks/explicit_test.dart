import 'dart:convert';

import 'package:absorb/screens/library_screen.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/bookorbit_mapper.dart';
import 'package:absorb/services/player_settings.dart';
import 'package:absorb/services/server_backend.dart';
import 'package:absorb/stacks/explicit/explicit_title.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> _metadata(Map<String, dynamic> item) =>
    (item['media'] as Map)['metadata'] as Map<String, dynamic>;

void main() {
  tearDown(() {
    ServerBackend.active = ServerBackend.audiobookshelf;
    PlayerSettings.showExplicitBadge = true;
  });

  group('mapper', () {
    test('a book card or detail carries the server explicit flag', () {
      expect(_metadata(BookOrbitMapper.item(card: {'id': 1, 'title': 'A', 'explicit': true}))['explicit'], isTrue);
      expect(_metadata(BookOrbitMapper.item(detail: {'id': 1, 'title': 'A', 'explicit': true}))['explicit'], isTrue);
      expect(_metadata(BookOrbitMapper.item(card: {'id': 1, 'title': 'A'}))['explicit'], isFalse);
    });

    test('people with explicit content blocked lose the Explicit filter; superusers keep it', () {
      Map perms(Map<String, dynamic> u) => BookOrbitMapper.user(u)['permissions'] as Map;
      expect(perms({'id': 2, 'permissions': <String>[]})['accessExplicitContent'], isTrue);
      expect(perms({'id': 2, 'permissions': ['explicit_content_blocked']})['accessExplicitContent'], isFalse);
      expect(
        perms({'id': 1, 'isSuperuser': true, 'permissions': ['explicit_content_blocked']})['accessExplicitContent'],
        isTrue,
      );
    });
  });

  test('the Explicit filter asks the server for flagged books', () async {
    ServerBackend.active = ServerBackend.bookorbit;
    expect(libraryFilterSupportedOnServer(LibraryFilter.explicit), isTrue);
    final bodies = <Map<String, dynamic>>[];
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        if (req.body.isNotEmpty) bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response(jsonEncode({'items': [], 'content': [], 'total': 0, 'totalElements': 0}), 200);
      }),
    );
    await api.getLibraryItems('1', filter: buildLibraryFilterQuery(LibraryFilter.explicit));
    final rules = [
      for (final b in bodies)
        if (b['filter'] case {'rules': final List rules}) ...rules,
    ];
    expect(rules, [
      {'type': 'rule', 'field': 'explicit', 'operator': 'isPresent'},
    ]);
  });

  group('editing the Explicit switch', () {
    Future<List<http.Request>> edit(Map<String, dynamic> metadata, {required bool explicitNow}) async {
      final sent = <http.Request>[];
      final api = BookOrbitApiService(
        baseUrl: 'http://orbit.test',
        token: '',
        httpClient: MockClient((req) async {
          if (req.method != 'GET') sent.add(req);
          if (req.method == 'GET' && req.url.path == '/api/v1/books/7') {
            return http.Response(jsonEncode({'id': 7, 'title': 'Velvet Nights', 'explicit': explicitNow, 'files': []}), 200);
          }
          return http.Response(jsonEncode({'explicit': metadata['explicit'], 'source': 'manual'}), 200);
        }),
      );
      await api.updateItemMedia('7', metadata);
      return sent;
    }

    test('a changed switch saves through the explicit endpoint only', () async {
      final sent = await edit({'explicit': true}, explicitNow: false);
      expect(sent.map((r) => '${r.method} ${r.url.path}'), ['PUT /api/v1/books/7/explicit']);
      expect(jsonDecode(sent.single.body), {'explicit': true});
    });

    test('an unchanged switch sends nothing', () async {
      expect(await edit({'explicit': true}, explicitNow: true), isEmpty);
    });
  });

  group('title mark', () {
    Future<void> pump(WidgetTester tester, {required bool explicit}) => tester.pumpWidget(MaterialApp(
          home: Scaffold(body: Text.rich(explicitTitleSpan('Velvet Nights', explicit: explicit, label: 'E'))),
        ));

    testWidgets('an explicit title starts with the red E', (tester) async {
      await pump(tester, explicit: true);
      expect(find.byType(ExplicitMark), findsOneWidget);
      final mark = tester.getTopLeft(find.byType(ExplicitMark));
      expect(mark.dx, lessThan(50));
    });

    testWidgets('any other title is plain', (tester) async {
      await pump(tester, explicit: false);
      expect(find.byType(ExplicitMark), findsNothing);
      expect(find.text('Velvet Nights'), findsOneWidget);
    });

    test('the Settings switch hides the mark', () {
      expect(showsExplicitMark({'explicit': true}), isTrue);
      expect(showsExplicitMark({'explicit': false}), isFalse);
      expect(showsExplicitMark(null), isFalse);
      PlayerSettings.showExplicitBadge = false;
      expect(showsExplicitMark({'explicit': true}), isFalse);
    });
  });
}
