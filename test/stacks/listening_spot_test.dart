import 'dart:async';
import 'dart:io';

import 'package:absorb/services/epub_book_text.dart';
import 'package:absorb/stacks/listening/listening_help.dart';
import 'package:absorb/stacks/listening/listening_spot.dart';
import 'package:absorb/stacks/listening/reading_help_selection.dart';
import 'package:absorb/stacks/listening/where_was_i.dart';
import 'package:absorb/services/api_service.dart';
import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

String _filler(String word, int n) => List.filled(n, word).join(' ');

final _chapters = [
  'Ada came to the harbour town at dawn. ${_filler('quiet', 120)} The gulls were loud.',
  'Vance met Ada on the pier and offered her a job on his boat. ${_filler('waves', 120)} They sailed north together.',
  'Ada found the hidden map in the cabin. ${_filler('storm', 120)} Vance betrayed her at the end.',
];

String _writeEpub(Directory dir) {
  final archive = Archive();
  void add(String name, String text) {
    final bytes = text.codeUnits;
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('mimetype', 'application/epub+zip');
  add('META-INF/container.xml',
      '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>');
  final items = StringBuffer();
  final refs = StringBuffer();
  for (var i = 0; i < _chapters.length; i++) {
    items.write('<item id="c$i" href="c$i.xhtml" media-type="application/xhtml+xml"/>');
    refs.write('<itemref idref="c$i"/>');
    add('OEBPS/c$i.xhtml',
        '<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><head><title>c</title></head><body><p>${_chapters[i]}</p></body></html>');
  }
  add('OEBPS/content.opf',
      '<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0"><metadata/><manifest>$items</manifest><spine>$refs</spine></package>');
  final path = '${dir.path}/book.epub';
  File(path).writeAsBytesSync(ZipEncoder().encode(archive));
  return path;
}

HearingSource _source(String path, {double position = 600, double duration = 1200, String? words, bool fail = false}) =>
    HearingSource(
      progress: () async => (position: position, duration: duration),
      epubPath: () async => path,
      transcribe: (from, window) async {
        if (fail) throw StateError('no model');
        return words;
      },
    );

void main() {
  late Directory dir;
  late String path;
  setUp(() {
    dir = Directory.systemTemp.createTempSync('listening');
    path = _writeEpub(dir);
  });
  tearDown(() => dir.deleteSync(recursive: true));

  group('the EPUB', () {
    test('prepareInBook stops at the words just heard', () {
      final p = prepareInBook(path, 'Vance met Ada on the pier and offered her a job', 0.5, ListeningAsk.whoIs, 'Vance', 28000);
      expect(p.estimated, isFalse);
      expect(p.passages.join(' '), contains('Vance met Ada'));
      expect(p.passages.join(' '), isNot(contains('betrayed')));
    });

    test('prepareInBook estimates without words and says when the file is unreadable', () {
      final p = prepareInBook(path, null, 0.6, ListeningAsk.whatHappened, null, 28000);
      expect(p.estimated, isTrue);
      expect(p.passages.single, isNot(contains('betrayed')));
      expect(prepareInBook('${dir.path}/missing.epub', null, 0.5, ListeningAsk.whatHappened, null, 1).problem,
          PrepareProblem.unreadable);
    });

    test('sectionInBook finds the section heard, or estimates it', () {
      expect(sectionInBook(path, 'Ada found the hidden map in the cabin', 0.9), 2);
      expect(sectionInBook(path, null, 0.4), 1);
      expect(sectionInBook('${dir.path}/missing.epub', null, 0.5), isNull);
    });

    test('prepareAtSelection uses the pages up to the end of the selection', () {
      final book = EpubBookText.open(path)!;
      final at = _chapters[1].indexOf('Ada on the pier');
      final cfi = book.cfiAt(1, at + 'Ada on the '.length)!;
      final startCfi = book.cfiAt(1, at)!;
      book.close();
      expect(cfi, isNotEmpty);

      final who = prepareAtSelection(path, startCfi, 'Ada'.length, ListeningAsk.whoIs, 'Ada', 28000);
      expect(who.passages.first, contains('harbour town'));
      expect(who.passages.join(' '), isNot(contains('hidden map')));

      final explain = prepareAtSelection(path, startCfi, 'Ada on the pier'.length, ListeningAsk.explain, null, 28000);
      expect(explain.passages.single.endsWith('Ada on the pier'), isTrue);

      expect(prepareAtSelection(path, 'epubcfi(/6/99!/4/2/1:0)', 3, ListeningAsk.explain, null, 1).problem,
          PrepareProblem.unreadable);
      expect(prepareAtSelection('${dir.path}/x.epub', startCfi, 3, ListeningAsk.explain, null, 1).problem,
          PrepareProblem.unreadable);
    });
  });

  group('hearing', () {
    test('is null before 30 seconds or without a length', () async {
      expect(await hearing(_source(path, position: 10), (_) {}), isNull);
      expect(await hearing(_source(path, duration: 0), (_) {}), isNull);
    });

    test('keeps the words heard only when there are enough of them', () async {
      final steps = <String>[];
      final heard = await hearing(_source(path, words: ' one two three four five '), steps.add);
      expect(heard!.transcript, 'one two three four five');
      expect(heard.near, 0.5);
      expect(steps, hasLength(3));
      expect((await hearing(_source(path, words: 'too few'), (_) {}))!.transcript, isNull);
      expect((await hearing(_source(path, fail: true), (_) {}))!.transcript, isNull);
      expect((await hearing(_source(path), (_) {}))!.transcript, isNull);
    });

    test('prepareHeard reads the passages, or says it is too early', () async {
      final p = await prepareHeard(
          _source(path, words: 'Ada found the hidden map in the cabin'), ListeningAsk.whoIs, 'Vance', 28000, (_) {});
      expect(p.passages, isNotEmpty);
      expect(p.estimated, isFalse);
      expect((await prepareHeard(_source(path, position: 1), ListeningAsk.whatHappened, null, 1, (_) {})).problem,
          PrepareProblem.tooEarly);
    });
  });

  group('sectionForItem', () {
    Map<String, dynamic> item(Object? ino, {String format = 'epub'}) => {
          'media': {
            'ebookFile': {'ino': ino, 'ebookFormat': format},
            'metadata': {'title': 'Harbour'},
          },
        };

    test('needs an EPUB, and the same one the guide was built from', () async {
      expect((await sectionForItem(null, 7, (_, __) => _source(path))).problem, contains('no EPUB'));
      expect((await sectionForItem(item('7', format: 'pdf'), 7, (_, __) => _source(path))).problem, contains('no EPUB'));
      expect((await sectionForItem(item('8'), 7, (_, __) => _source(path))).problem, contains('different copy'));
    });

    test('finds the section, or says why not', () async {
      String? title;
      final found = await sectionForItem(item('7'), 7, (ebook, t) {
        title = t;
        return _source(path, words: 'Ada found the hidden map in the cabin');
      });
      expect(found.section, 2);
      expect(title, 'Harbour');
      expect((await sectionForItem(item('7'), 7, (_, __) => _source(path, position: 5))).problem,
          contains("haven't listened"));
      expect((await sectionForItem(item('7'), 7, (_, __) => _source('${dir.path}/missing.epub'))).problem,
          contains("Couldn't read"));
    });
  });

  group('Where was I', () {
    test('keeps when each book was last heard', () async {
      SharedPreferences.setMockInitialValues({});
      expect(await lastHeardAt('a'), 0);
      await saveHeardAt('a', 1234);
      expect(await lastHeardAt('a'), 1234);
      expect(await lastHeardAt('b'), 0);
    });

    test('whereWasIBook needs an EPUB', () {
      expect(whereWasIBook(null), isNull);
      expect(whereWasIBook({'media': {'ebookFile': {'ebookFormat': 'pdf'}}}), isNull);
      final book = whereWasIBook({
        'media': {
          'ebookFile': {'ino': '1', 'ebookFormat': 'epub'},
          'metadata': {'title': 'Harbour'},
        },
      });
      expect(book!.title, 'Harbour');
    });

    test('offers a recap when a book starts again after a break, and keeps the time heard', () async {
      final saved = <String, int>{};
      final offers = <String>[];
      final now = DateTime(2026, 12, 8, 12);
      final tracker = WhereWasITracker(
        lastHeard: (id) async => saved[id],
        saveHeard: (id, at) async => saved[id] = at,
        offer: (id, last) async => offers.add('$id ${now.difference(last).inDays}'),
      );
      saved['a'] = now.subtract(const Duration(days: 5)).millisecondsSinceEpoch;

      await tracker.onPlayer('a', true, 600, now);
      expect(offers, ['a 5']);
      expect(saved['a'], now.millisecondsSinceEpoch);

      expect(tracker.onPlayer('a', true, 610, now.add(const Duration(seconds: 30))), isNull);
      expect(saved['a'], now.millisecondsSinceEpoch);
      tracker.onPlayer('a', true, 700, now.add(const Duration(minutes: 2)));
      expect(saved['a'], now.add(const Duration(minutes: 2)).millisecondsSinceEpoch);
      tracker.onPlayer('a', false, 710, now.add(const Duration(minutes: 3)));
      expect(saved['a'], now.add(const Duration(minutes: 3)).millisecondsSinceEpoch);

      await tracker.onPlayer('a', true, 720, now.add(const Duration(minutes: 4)));
      expect(offers, hasLength(1));
      expect(tracker.onPlayer(null, false, 0, now), isNull);
    });

    test('a failed offer is only logged', () async {
      final tracker = WhereWasITracker(
        lastHeard: (_) async => 1,
        saveHeard: (_, __) async {},
        offer: (_, __) async => throw StateError('offline'),
      );
      await tracker.onPlayer('b', true, 600, DateTime(2026, 12, 8));
    });

    testWidgets('the toast shows only when listening help can answer, and opens a recap', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
      final ctx = tester.element(find.byType(Scaffold));
      final opened = <String>[];
      Future<void> open(BuildContext c,
          {required String itemId, required String title, required Map<String, dynamic>? ebookFile, ListeningAsk? autoAsk}) async {
        opened.add('$itemId $title ${autoAsk?.name}');
      }

      final epubItem = {
        'media': {
          'ebookFile': {'ino': '1', 'ebookFormat': 'epub'},
          'metadata': {'title': 'Harbour'},
        },
      };
      const on = ListeningHelpInfo(enabled: true, careful: false);
      Future<void> offer({Map<String, dynamic>? item, ListeningHelpInfo? info, BuildContext? context}) =>
          offerWhereWasI(
            itemId: 'a',
            lastHeard: DateTime(2026, 12, 1),
            now: DateTime(2026, 12, 8),
            item: () async => item,
            info: () async => info,
            context: () => context,
            open: open,
          );

      await tester.runAsync(() => offer(item: null, info: on, context: ctx));
      await tester.runAsync(() => offer(item: epubItem, info: null, context: ctx));
      await tester.runAsync(() => offer(item: epubItem, info: const ListeningHelpInfo(enabled: false, careful: false), context: ctx));
      await tester.runAsync(() => offer(item: epubItem, info: on, context: null));
      await tester.pump();
      expect(find.textContaining("It's been"), findsNothing);

      await tester.runAsync(() => offer(item: epubItem, info: on, context: ctx));
      await tester.pump();
      expect(find.text("It's been 7 days. Tap for where you left off."), findsOneWidget);
      await tester.tap(find.text("It's been 7 days. Tap for where you left off."));
      await tester.pump(const Duration(seconds: 10));
      expect(opened, ['a Harbour whatHappened']);
    });
  });
  group('reading help in the reader', () {
    final mock = MockClient((req) async => http.Response(
        '{"readingHelp":{"enabled":true,"careful":false}}', req.url.path.endsWith('/app-info') ? 200 : 404));
    final api = BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: mock);
    const epub = {'ino': '7', 'ebookFormat': 'epub'};

    test('is offered for an EPUB on a BookOrbit server', () {
      expect(readingHelpOfferedFor(api, epub), isTrue);
      expect(readingHelpOfferedFor(null, epub), isFalse);
      expect(readingHelpOfferedFor(api, {'ino': '7', 'ebookFormat': 'pdf'}), isFalse);
      expect(readingHelpOfferedFor(api, {'ino': 'x', 'ebookFormat': 'epub'}), isFalse);
    });

    testWidgets('opens on the words selected', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: Scaffold(body: SizedBox())));
      final ctx = tester.element(find.byType(Scaffold));
      await openSelectionHelp(ctx, null, itemId: 'a', title: 'Harbour', ebookFile: epub, selection: 'Ada', cfi: 'c');
      await tester.pump();
      expect(find.textContaining('Ada'), findsNothing);

      unawaited(openSelectionHelp(ctx, api, itemId: 'a', title: 'Harbour', ebookFile: epub, selection: 'Ada', cfi: 'c'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pumpAndSettle();
      expect(find.textContaining('Ada'), findsWidgets);

      await tester.tap(find.text('Explain this passage'));
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await tester.pumpAndSettle();
    });
  });
}
