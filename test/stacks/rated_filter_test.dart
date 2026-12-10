import 'dart:convert';

import 'package:absorb/screens/library_screen.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/server_backend.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  tearDown(() => ServerBackend.active = ServerBackend.audiobookshelf);

  test('Rated and Not rated are BookOrbit-only filters with their own queries', () {
    ServerBackend.active = ServerBackend.bookorbit;
    expect(libraryFilterSupportedOnServer(LibraryFilter.rated), isTrue);
    expect(libraryFilterSupportedOnServer(LibraryFilter.notRated), isTrue);
    expect(libraryFilterRequiresValue(LibraryFilter.rated), isFalse);
    expect(buildLibraryFilterQuery(LibraryFilter.rated), 'myRating.${base64Encode(utf8.encode('rated'))}');
    expect(buildLibraryFilterQuery(LibraryFilter.notRated), 'myRating.${base64Encode(utf8.encode('unrated'))}');

    ServerBackend.active = ServerBackend.audiobookshelf;
    expect(libraryFilterSupportedOnServer(LibraryFilter.rated), isFalse);
    expect(libraryFilterSupportedOnServer(LibraryFilter.notRated), isFalse);
  });

  for (final (filter, op) in [(LibraryFilter.rated, 'isNotEmpty'), (LibraryFilter.notRated, 'isEmpty')]) {
    test('${filter.name} asks the server for books by personal rating', () async {
      final bodies = <Map<String, dynamic>>[];
      final api = BookOrbitApiService(
        baseUrl: 'http://orbit.test',
        token: '',
        httpClient: MockClient((req) async {
          if (req.body.isNotEmpty) bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
          return http.Response(jsonEncode({'items': [], 'content': [], 'total': 0, 'totalElements': 0}), 200);
        }),
      );
      await api.getLibraryItems('1', filter: buildLibraryFilterQuery(filter));
      final rules = [
        for (final b in bodies)
          if (b['filter'] case {'rules': final List rules}) ...rules,
      ];
      expect(rules, [
        {'type': 'rule', 'field': 'rating', 'operator': op},
      ]);
    });
  }
}
