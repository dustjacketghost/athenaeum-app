import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/series/series_books.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'series_fixture.dart';

void main() {
  test('BookOrbit client talks to the series routes', () async {
    final calls = <String>[];
    final mock = MockClient((req) async {
      calls.add('${req.method} ${req.url.path}${req.url.hasQuery ? '?${req.url.query}' : ''}');
      final path = req.url.path;
      Object body;
      if (path.endsWith('/auth/me')) {
        body = {'permissions': ['new_releases_access', 'book_request_access']};
      } else if (path.endsWith('/new-releases/series-books')) {
        body = boneSeason();
      } else if (path.endsWith('/new-releases/series-books/request')) {
        final sent = jsonDecode(req.body) as Map<String, dynamic>;
        body = {'requested': sent['keys'], 'failed': ['x']};
      } else if (path.endsWith('/new-releases/follows/find')) {
        body = {'follow': {'id': 9}};
      } else if (path.endsWith('/new-releases/follows')) {
        body = {'id': 10};
      } else {
        body = {};
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });
    final api = BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: mock);
    final client = BookOrbitSeriesBooksClient(api);

    expect(await client.allowed(), isTrue);
    expect(await client.canRequest(), isTrue);
    final found = await client.load('The Bone Season', 'Samantha Shannon');
    expect(found.seriesName, 'The Bone Season');
    expect(found.books, hasLength(6));
    final outcome = await client.request('The Bone Season', null, ['c', 'e']);
    expect(outcome.requested, ['c', 'e']);
    expect(outcome.failed, ['x']);
    expect(await client.findFollow('The Bone Season'), 9);
    expect(await client.follow('The Bone Season', 12), 10);
    expect(calls, contains(startsWith('GET /api/v1/new-releases/series-books?name=The+Bone+Season&author=Samantha+Shannon')));
    expect(calls, contains('POST /api/v1/new-releases/follows'));
  });

  test('formatList joins three or more with commas', () {
    expect(formatList(['E-book', 'Audiobook', 'Paperback']), 'E-book, Audiobook, and Paperback');
  });
}
