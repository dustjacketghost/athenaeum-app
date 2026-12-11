import 'dart:async';
import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/bookorbit_mapper.dart';
import 'package:absorb/stacks/editions/book_editions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

Map<String, dynamic> summary(int id, List<String> formats,
        {String library = 'Audiobooks', bool lead = false, String? edition, List<String> narrators = const [],
        Map<String, dynamic>? progress, String? lastReadAt, String? publisher, int? year, String status = 'present'}) =>
    {
      'bookId': id,
      'libraryId': 1,
      'libraryName': library,
      'title': 'Dune',
      'formats': formats,
      'mediaKind': 'audio',
      'status': status,
      'isLead': lead,
      'editionName': edition,
      'narrators': narrators,
      'progress': progress,
      'lastReadAt': lastReadAt,
      'publisher': publisher,
      'publishedYear': year,
    };

Map<String, dynamic> detail(int id, List<Map<String, dynamic>> linked) => {
      'id': id,
      'libraryName': 'Ebooks',
      'status': 'present',
      'files': [
        {'role': 'content', 'format': 'EPUB'},
        {'role': 'cover', 'format': 'jpg'},
      ],
      'publisher': 'Ace',
      'publishedYear': 1990,
      'linkIsLead': true,
      'linkedBooks': linked,
    };

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  group('labels', () {
    test('edition name, else narrator of an audiobook, else publisher and year, else library', () {
      final labels = editionLabels([
        Edition.fromSummary(summary(1, ['epub'], edition: 'Deluxe')),
        Edition.fromSummary(summary(2, ['m4b'], narrators: ['Scott Brick'])),
        Edition.fromSummary(summary(3, ['epub'], publisher: 'Ace', year: 1990)),
        Edition.fromSummary(summary(4, ['pdf'], library: 'Scans')),
        Edition.fromSummary(summary(5, ['epub'], year: 2001)),
        Edition.fromSummary(summary(6, ['epub', 'm4b'], narrators: ['Not used'], publisher: 'Tor')),
      ]);
      expect(labels, {1: 'Deluxe', 2: 'Scott Brick', 3: 'Ace · 1990', 4: 'Scans', 5: '2001', 6: 'Tor'});
    });

    test('namesakes get their library added', () {
      final labels = editionLabels([
        Edition.fromSummary(summary(1, ['m4b'], narrators: ['Ann'], library: 'Audiobooks')),
        Edition.fromSummary(summary(2, ['mp3'], narrators: ['ann'], library: 'Kids')),
      ]);
      expect(labels, {1: 'Ann · Audiobooks', 2: 'ann · Kids'});
    });
  });

  test('order: main, then read latest first, then finished, then ebooks before audio, newest first', () {
    final sorted = sortEditions([
      Edition.fromSummary(summary(1, ['m4b'], year: 2020)),
      Edition.fromSummary(summary(2, ['epub'], year: 2010)),
      Edition.fromSummary(summary(3, ['epub'], year: 2015)),
      Edition.fromSummary(summary(4, ['m4b'], progress: {'percentage': 100, 'finished': true})),
      Edition.fromSummary(summary(5, ['m4b'], lastReadAt: '2026-01-01T00:00:00Z')),
      Edition.fromSummary(summary(6, ['m4b'], lastReadAt: '2026-03-01T00:00:00Z')),
      Edition.fromSummary(summary(7, ['epub'], lead: true)),
      Edition.fromSummary(summary(8, ['epub'])),
    ]);
    expect(sorted.map((e) => e.bookId), [7, 6, 5, 4, 3, 2, 8, 1]);
  });

  test('a book page lists itself among its editions, and none when unlinked', () {
    final editions = bookEditions(detail(10, [summary(11, ['m4b'], narrators: ['Scott Brick'])]));
    expect(editions.map((e) => e.bookId), [10, 11]);
    expect(editions.first.formats, ['epub']);
    expect(editions.first.isLead, isTrue);
    expect(bookEditions(detail(10, [])), isEmpty);
    expect(bookEditions({'id': 10}), isEmpty);
  });

  test('linkSelf from the server wins over the detail', () {
    final d = detail(10, [summary(11, ['m4b'])])..['linkSelf'] = summary(10, ['epub', 'pdf'], edition: 'Mine');
    expect(bookEditions(d).firstWhere((e) => e.bookId == 10).formats, ['epub', 'pdf']);
  });

  test('a library card keeps how many editions it stands for', () {
    final item = BookOrbitMapper.item(card: {
      'id': 7,
      'title': 'Dune',
      'files': [],
      'linked': {'groupId': 1, 'books': [], 'memberCount': 3},
    });
    expect(cardEditionCount(item), 3);
    expect(cardEditionCount(BookOrbitMapper.item(card: {'id': 8, 'title': 'Emma', 'files': []})), 0);
  });

  test('format colors follow the website', () {
    expect(formatColor('EPUB'), const Color(0xFF16A34A));
    expect(formatColor('m4b'), const Color(0xFFF59E0B));
    expect(formatColor('weird'), const Color(0xFF6B7280));
  });

  testWidgets('the Editions row shows each edition and opens another', (tester) async {
    final opened = <int>[];
    await tester.pumpWidget(host(EditionsRow(
      bookId: 10,
      loadBook: (_) async => detail(10, [
        summary(11, ['m4b'], narrators: ['Scott Brick'], progress: {'percentage': 42.4, 'finished': false}),
        summary(12, ['mp3'], narrators: ['Simon Vance'], progress: {'percentage': 100, 'finished': true}),
        summary(13, ['pdf'], library: 'Scans', status: 'missing'),
      ]),
      onOpen: opened.add,
    )));
    await tester.pumpAndSettle();
    expect(find.text('Editions'), findsOneWidget);
    expect(find.text('Ace · 1990'), findsOneWidget);
    expect(find.text('Scott Brick'), findsOneWidget);
    expect(find.text('42%'), findsOneWidget);
    expect(find.text('M4B'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('edition-10')));
    await tester.tap(find.byKey(const ValueKey('edition-11')));
    await tester.pump();
    expect(opened, [11]);
  });

  testWidgets('the Editions row stays empty for an unlinked book or a failed load', (tester) async {
    await tester.pumpWidget(host(EditionsRow(bookId: 10, loadBook: (_) async => detail(10, []), onOpen: (_) {})));
    await tester.pumpAndSettle();
    expect(find.text('Editions'), findsNothing);
    await tester.pumpWidget(host(EditionsRow(
      key: const ValueKey('b'),
      bookId: 10,
      loadBook: (_) async => throw Exception('offline'),
      onOpen: (_) {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('Editions'), findsNothing);
  });

  testWidgets('the Editions row reloads when the book is fetched again', (tester) async {
    var percent = 42.0;
    Widget row(int revision) => host(EditionsRow(
          key: const ValueKey('row'),
          bookId: 10,
          revision: revision,
          loadBook: (_) async => detail(10, [
            summary(11, ['m4b'], narrators: ['Scott Brick'], progress: {'percentage': percent, 'finished': false}),
          ]),
          onOpen: (_) {},
        ));
    await tester.pumpWidget(row(0));
    await tester.pumpAndSettle();
    expect(find.text('42%'), findsOneWidget);
    percent = 77;
    await tester.pumpWidget(row(0));
    await tester.pumpAndSettle();
    expect(find.text('42%'), findsOneWidget);
    await tester.pumpWidget(row(1));
    await tester.pumpAndSettle();
    expect(find.text('77%'), findsOneWidget);
  });

  testWidgets('a slow earlier load does not overwrite a newer one', (tester) async {
    final first = Completer<Map<String, dynamic>>();
    Widget row(int revision) => host(EditionsRow(
          key: const ValueKey('row'),
          bookId: 10,
          revision: revision,
          loadBook: (_) => revision == 0
              ? first.future
              : Future.value(detail(10, [
                  summary(11, ['m4b'], narrators: ['Scott Brick'], progress: {'percentage': 77.0, 'finished': false}),
                ])),
          onOpen: (_) {},
        ));
    await tester.pumpWidget(row(0));
    await tester.pumpWidget(row(1));
    await tester.pumpAndSettle();
    expect(find.text('77%'), findsOneWidget);
    first.complete(detail(10, [
      summary(11, ['m4b'], narrators: ['Scott Brick'], progress: {'percentage': 42.0, 'finished': false}),
    ]));
    await tester.pumpAndSettle();
    expect(find.text('77%'), findsOneWidget);
    expect(find.text('42%'), findsNothing);
  });

  testWidgets('a screen reader can open another edition', (tester) async {
    final handle = tester.ensureSemantics();
    final opened = <int>[];
    await tester.pumpWidget(host(EditionsRow(
      bookId: 10,
      loadBook: (_) async => detail(10, [summary(11, ['m4b'], narrators: ['Scott Brick'])]),
      onOpen: opened.add,
    )));
    await tester.pumpAndSettle();
    final node = tester.getSemantics(find.bySemanticsLabel(RegExp('^Scott Brick')));
    tester.binding.pipelineOwner.semanticsOwner!.performAction(node.id, SemanticsAction.tap);
    await tester.pump();
    expect(opened, [11]);
    handle.dispose();
  });

  testWidgets('a library card shows how many editions it stands for', (tester) async {
    await tester.pumpWidget(host(CoverEditionsPill(item: {
      'id': '7',
      'bookOrbit': {'editionCount': 2},
    })));
    expect(find.text('2'), findsOneWidget);
    await tester.pumpWidget(host(const CoverEditionsPill(item: {'id': '7', 'bookOrbit': {}})));
    expect(find.byKey(const ValueKey('cover-editions-pill')), findsNothing);
  });

  test('library pages ask the server to fold linked editions', () async {
    final bodies = <Map<String, dynamic>>[];
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        if (req.body.isNotEmpty) bodies.add(jsonDecode(req.body) as Map<String, dynamic>);
        return http.Response(jsonEncode({'items': [], 'total': 0}), 200);
      }),
    );
    await api.getLibraryItems('1');
    expect(bodies.single['collapseLinked'], isTrue);
    bodies.clear();
    await api.getLibraryItems('1', keepEditions: true);
    expect(bodies.single.containsKey('collapseLinked'), isFalse);
  });

  test('a primary file counts as one of the book\'s formats', () {
    expect(
      Edition.fromDetail({
        'id': 4,
        'files': [
          {'role': 'primary', 'format': 'M4B'},
          {'role': 'cover', 'format': 'JPG'},
        ],
      }).formats,
      ['m4b'],
    );
  });
}
