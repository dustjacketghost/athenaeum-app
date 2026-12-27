import 'package:absorb/services/book_requests.dart';
import 'package:absorb/services/bookorbit_match.dart';
import 'package:absorb/stacks/requests/request_sources.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

MatchCandidate _record(String provider, {String id = '1', String? url, String? isbn13}) => MatchCandidate({
      'provider': provider,
      'providerId': id,
      'title': 'The Salt Road',
      'sourceUrl': ?url,
      'isbn13': ?isbn13,
    });

String _label(String key) => key == 'itunes' ? 'Apple Books' : key;

void main() {
  group('requestSourceUrl', () {
    test('uses the page the server sent', () {
      expect(requestSourceUrl(_record('goodreads', url: 'https://www.goodreads.com/book/show/7')),
          'https://www.goodreads.com/book/show/7');
    });

    test('makes the page from the id when the server sent none, or something that is not a web page', () {
      expect(requestSourceUrl(_record('audible', id: 'B0ABC')), 'https://www.audible.com/pd/B0ABC');
      expect(requestSourceUrl(_record('audnexus', id: 'B0ABC')), 'https://www.audible.com/pd/B0ABC');
      expect(requestSourceUrl(_record('librofm', id: '978', url: 'javascript:alert(1)')),
          'https://libro.fm/audiobooks/978');
    });

    test('has none for a source it does not know, or with no id', () {
      expect(requestSourceUrl(_record('somewhere')), isNull);
      expect(requestSourceUrl(_record('audible', id: ' ')), isNull);
    });
  });

  test('a source with several editions opens the one the request sends', () {
    final work = BookRequestWork('k', [
      _record('goodreads', id: '1', url: 'https://g.test/1', isbn13: '9781861972712'),
      _record('goodreads', id: '2', url: 'https://g.test/2', isbn13: '9780306406157'),
      _record('hardcover', url: 'https://h.test/1', isbn13: '9780306406157'),
      _record('itunes', url: 'https://i.test/1'),
      _record('itunes', id: '2', url: 'https://i.test/2'),
    ]);
    expect(requestSourceLinks(work, _label).map((l) => (l.label, l.url)), [
      ('goodreads', 'https://g.test/2'),
      ('hardcover', 'https://h.test/1'),
      ('Apple Books', 'https://i.test/1'),
    ]);
  });

  testWidgets('tapping a logo opens its page, and one without a page does nothing', (tester) async {
    final opened = <String>[];
    final work = BookRequestWork('k', [_record('audible', id: 'B0ABC'), _record('somewhere')]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: RequestSourceLogos(work: work, providerLabel: _label, onOpen: opened.add)),
    ));
    await tester.tap(find.byTooltip('somewhere'));
    await tester.tap(find.byTooltip('audible'));
    expect(opened, ['https://www.audible.com/pd/B0ABC']);

    // Screen readers can open a linked logo too.
    tester.semantics.tap(find.semantics.byLabel('Open on audible'));
    expect(opened, hasLength(2));
    expect(find.semantics.byLabel('somewhere'), isSemantics(hasTapAction: false, isLink: false));
  });
}
