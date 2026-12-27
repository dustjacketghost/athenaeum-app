import 'package:absorb/services/book_requests.dart';
import 'package:absorb/services/bookorbit_match.dart';
import 'package:absorb/stacks/requests/request_isbns.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

MatchCandidate _record(String provider, {String? isbn13, String? isbn10, String? title, String? year, String? language}) =>
    MatchCandidate({
      'provider': provider,
      'providerId': '$provider-1',
      'title': title ?? 'The Crafting Con',
      'authors': ['E.P. Stavs'],
      'isbn13': ?isbn13,
      'isbn10': ?isbn10,
      'publishedDate': ?year,
      'language': ?language,
    });

BookRequestWork _work(List<MatchCandidate> records) => BookRequestWork('k', records);

String _label(String key) => key == 'hardcover' ? 'Hardcover' : key;

void main() {
  group('requestIsbnSummary', () {
    test('says when no source gave an ISBN', () {
      expect(requestIsbnSummary(_work([_record('amazon'), _record('audible')])), 'No ISBN');
    });

    test('counts one ISBN from one source', () {
      expect(requestIsbnSummary(_work([_record('hardcover', isbn13: '9780306406157'), _record('amazon')])), '1 ISBN');
    });

    test('calls an ISBN confirmed when two sources agree, reading ISBN-10s as ISBN-13s', () {
      final work = _work([
        _record('hardcover', isbn13: '978-0-306-40615-7'),
        _record('goodreads', isbn10: '0306406152'),
      ]);
      expect(requestIsbns(work), ['9780306406157']);
      expect(requestIsbnSummary(work), 'ISBN confirmed');
    });

    test('needs two different sources to confirm an ISBN', () {
      final work = _work([
        _record('amazon', isbn13: '9780306406157'),
        MatchCandidate({'provider': 'amazon', 'providerId': 'amazon-2', 'title': 'The Crafting Con', 'isbn13': '9780306406157'}),
      ]);
      expect(requestIsbnSummary(work), '1 ISBN');
    });

    test('counts different ISBNs and ignores broken ones', () {
      final work = _work([
        _record('hardcover', isbn13: '9780306406157'),
        _record('goodreads', isbn13: '9781861972712'),
        _record('amazon', isbn13: '9781861972713'),
      ]);
      expect(requestIsbnSummary(work), '2 ISBNs');
    });

    test('puts the ISBN a request sends first', () {
      final work = _work([
        _record('amazon', isbn13: '9781861972712'),
        _record('hardcover', isbn13: '9780306406157'),
        _record('goodreads', isbn13: '9780306406157'),
      ]);
      expect(requestIsbns(work), ['9780306406157', '9781861972712']);
    });
  });

  test('requestIsbnLanguage names languages and keeps what it does not know', () {
    expect(requestIsbnLanguage('eng'), 'English');
    expect(requestIsbnLanguage('German'), 'German');
    expect(requestIsbnLanguage('Klingonish'), 'Klingonish');
    expect(requestIsbnLanguage(' '), '');
  });

  testWidgets('the chip opens every source with its ISBN, and tapping one copies it', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final work = _work([
      _record('hardcover', isbn13: '9780306406157', year: '2026-03-01', language: 'eng'),
      _record('goodreads', isbn13: '9780306406157'),
      _record('amazon', title: 'The Crafting Con (The Geek Life Book 1)'),
    ]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Center(child: RequestIsbnChip(work: work, providerLabel: _label))),
    ));
    expect(find.text('ISBN confirmed'), findsOneWidget);

    await tester.tap(find.byType(RequestIsbnChip));
    await tester.pumpAndSettle();
    expect(find.byType(RequestIsbnSheet), findsOneWidget);
    expect(find.text('Hardcover'), findsOneWidget);
    expect(find.text('2026 · English'), findsOneWidget);
    expect(find.text('9780306406157'), findsNWidgets(2));
    expect(find.text('No ISBN'), findsOneWidget);
    expect(find.text('The Crafting Con (The Geek Life Book 1)'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsNWidgets(2));

    await tester.tap(find.text('9780306406157').first);
    await tester.pump();
    expect(copied, '9780306406157');
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });

  testWidgets('tapping a source opens its book page and copies nothing', (tester) async {
    final opened = <String>[];
    var copies = 0;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copies++;
      return null;
    });
    addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));

    final work = _work([_record('audible', isbn13: '9780306406157'), _record('unknown', isbn13: '9781861972712')]);
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: RequestIsbnSheet(work: work, providerLabel: _label, onOpen: opened.add)),
    ));
    expect(find.byIcon(Icons.open_in_new_rounded), findsOneWidget);
    await tester.tap(find.text('audible'));
    expect(opened, ['https://www.audible.com/pd/audible-1']);
    expect(copies, 0);

    // A source with no page keeps the whole row for copying.
    await tester.tap(find.text('unknown'));
    await tester.pump();
    expect(opened, hasLength(1));
    expect(copies, 1);
    await tester.pump(const Duration(seconds: 5));
    await tester.pumpAndSettle();
  });
}
