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
    final sentBodies = <Object?>[];
    final mock = MockClient((req) async {
      calls.add('${req.method} ${req.url.path}${req.url.hasQuery ? '?${req.url.query}' : ''}');
      final path = req.url.path;
      if (req.body.isNotEmpty) sentBodies.add(jsonDecode(req.body));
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
        body = {'id': 10, 'autoRequest': true};
      } else if (path.endsWith('/new-releases/follows/10')) {
        body = {'id': 10, 'autoRequest': false};
      } else {
        body = {};
      }
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    });
    final api = BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: mock);
    final client = BookOrbitSeriesBooksClient(api);

    expect(await client.allowed(), isTrue);
    expect(await client.canRequest(), isTrue);
    final found = await client.load(const SeriesTarget(
        name: 'The Bone Season', author: 'Samantha Shannon', hardcoverIds: ['a', 'b'], audibleAsins: ['B0ONE']));
    expect(found.seriesName, 'The Bone Season');
    expect(found.books, hasLength(6));
    final outcome = await client.request(const SeriesTarget(name: 'The Bone Season', audibleAsins: ['B0ONE']), ['c', 'e']);
    expect(outcome.requested, ['c', 'e']);
    expect(outcome.failed, ['x']);
    final follow = await client.findFollow('The Bone Season');
    expect((follow?.id, follow?.autoRequest), (9, false));
    final followed = await client.follow(
        const SeriesTarget(name: 'The Bone Season', author: 'Samantha Shannon', hardcoverIds: ['a']),
        seriesId: 12,
        autoRequest: true);
    expect((followed.id, followed.autoRequest), (10, true));
    expect((await client.setAutoRequest(10, false)).autoRequest, isFalse);
    expect(calls, contains(startsWith('GET /api/v1/new-releases/series-books?name=The+Bone+Season&author=Samantha+Shannon&hardcoverIds=a%2Cb&audibleAsins=B0ONE')));
    expect(calls, contains('POST /api/v1/new-releases/follows'));
    expect(calls, contains('PUT /api/v1/new-releases/follows/10'));
    expect(sentBodies, [
      {'name': 'The Bone Season', 'audibleAsins': ['B0ONE'], 'keys': ['c', 'e']},
      {
        'kind': 'series',
        'name': 'The Bone Season',
        'seriesId': 12,
        'author': 'Samantha Shannon',
        'autoRequest': true,
        'hardcoverIds': ['a'],
      },
      {'autoRequest': false},
    ]);
  });

  test('formatList joins three or more with commas', () {
    expect(formatList(['Ebook', 'Audiobook', 'Paperback']), 'Ebook, Audiobook, and Paperback');
  });
}
