import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/releases/new_releases.dart';
import 'package:absorb/stacks/releases/release_store_badges.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

import 'discover_fixture.dart' show release;

Map<String, dynamic> withLinks(Map<String, dynamic> r, Map<String, String> ids, {String? isbn}) => {
  ...r,
  'providerIds': ids,
  'isbn13': isbn,
};

void main() {
  group('store links', () {
    test('site order, Goodreads by ISBN last, blank ids skipped', () {
      final r = NewRelease.fromJson(
        withLinks(release(1, 'A', '2027-01-04'), {
          'audible': 'B0AUD',
          'hardcover': 'salt-road',
          'google': ' ',
          'amazon': 'B0AMZ',
          'kobo': 'k1',
        }, isbn: '9780000000001'),
      );
      final links = r.storeLinks();
      expect(links.map((l) => l.label), ['Amazon', 'Hardcover', 'Audible', 'Goodreads']);
      expect(links.map((l) => l.url), [
        'https://www.amazon.com/dp/B0AMZ',
        'https://hardcover.app/books/salt-road',
        'https://www.audible.com/pd/B0AUD',
        'https://www.goodreads.com/book/isbn/9780000000001',
      ]);
      expect(links.first.icon, 'amazon.svg');
      expect(links.first.mark, 'A');
    });

    test('Amazon follows the server store, falling back to amazon.com', () {
      final r = NewRelease.fromJson(withLinks(release(1, 'A', '2027-01-04'), {'amazon': 'B0AMZ'}));
      expect(r.storeLinks(amazonDomain: 'Amazon.co.uk').single.url, 'https://www.amazon.co.uk/dp/B0AMZ');
      expect(r.storeLinks(amazonDomain: 'evil.example').single.url, 'https://www.amazon.com/dp/B0AMZ');
      expect(normalizeAmazonDomain(null), 'amazon.com');
    });

    test('no ids and no ISBN means no badges', () {
      final bare = NewRelease.fromJson({...release(1, 'A', '2027-01-04'), 'isbn13': '  '});
      expect(bare.storeLinks(), isEmpty);
      final r = NewRelease.fromJson(withLinks(release(2, 'B', '2027-01-04'), {'google': 'g1'}));
      expect(r.storeLinks().single.url, 'https://books.google.com/books?id=g1');
    });

    test('icon address on the server', () {
      expect(
        const StoreIcons('http://orbit.test/').url('amazon.svg'),
        'http://orbit.test/assets/provider-icons/amazon.svg',
      );
    });
  });

  testWidgets('tapping a badge opens its page', (tester) async {
    final opened = <String>[];
    final links = NewRelease.fromJson(
      withLinks(release(1, 'A', '2027-01-04'), {'audible': 'B0AUD'}, isbn: '978'),
    ).storeLinks();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ReleaseStoreBadges(links: links, onOpen: opened.add),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Goodreads'));
    expect(opened, ['https://www.goodreads.com/book/isbn/978']);
    expect(find.bySemanticsLabel('Open on Audible'), findsOneWidget);
  });

  testWidgets('no links draws nothing', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ReleaseStoreBadges(links: [])));
    expect(find.byType(Tooltip), findsNothing);
  });

  test('BookOrbit client reads the Amazon store setting', () async {
    var answer = <String, dynamic>{'amazonDomain': 'amazon.de'};
    var fail = false;
    final mock = MockClient((req) async {
      expect(req.url.path, '/api/v1/metadata-preferences/provider-links');
      if (fail) return http.Response('nope', 500);
      return http.Response(jsonEncode(answer), 200, headers: {'content-type': 'application/json'});
    });
    final client = BookOrbitNewReleasesClient(
      BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: mock),
    );
    expect(await client.amazonDomain(), 'amazon.de');
    answer = {'amazonDomain': ''};
    expect(await client.amazonDomain(), 'amazon.com');
    fail = true;
    expect(await client.amazonDomain(), 'amazon.com');
  });
}
