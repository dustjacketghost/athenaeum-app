import 'dart:io';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/audio_locator.dart';
import 'package:absorb/services/epub_book_text.dart';
import 'package:absorb/services/sync_point_store.dart';
import 'package:absorb/services/transcription_service.dart';
import 'package:absorb/stacks/scene_skip/scene_skip.dart';
import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';

String _writeEpub(Directory dir) {
  final archive = Archive();
  void add(String name, String text) {
    final bytes = text.codeUnits;
    archive.addFile(ArchiveFile(name, bytes.length, bytes));
  }

  add('mimetype', 'application/epub+zip');
  add('META-INF/container.xml',
      '<?xml version="1.0"?><container version="1.0" xmlns="urn:oasis:names:tc:opendocument:xmlns:container"><rootfiles><rootfile full-path="OEBPS/content.opf" media-type="application/oebps-package+xml"/></rootfiles></container>');
  add('OEBPS/c0.xhtml',
      '<?xml version="1.0"?><html xmlns="http://www.w3.org/1999/xhtml"><head><title>c</title></head><body><p>Ada came to the harbour town at dawn.</p></body></html>');
  add('OEBPS/content.opf',
      '<?xml version="1.0"?><package xmlns="http://www.idpf.org/2007/opf" version="3.0"><metadata/><manifest><item id="c0" href="c0.xhtml" media-type="application/xhtml+xml"/></manifest><spine><itemref idref="c0"/></spine></package>');
  final path = '${dir.path}/book.epub';
  File(path).writeAsBytesSync(ZipEncoder().encode(archive));
  return path;
}

class _Locator extends AudioLocator {
  _Locator(super.itemId, super.text, this.answer);
  final Future<double?> Function() answer;
  @override
  Future<double?> locate(Map<String, dynamic> info, ApiService? api) => answer();
}

class _NoText implements BookTextSource {
  @override
  String? chapterForHref(String href) => null;
  @override
  Future<Map<String, dynamic>?> locateTranscriptInSection(int si, String transcript) async => null;
  @override
  Future<List<double>> sectionCharCounts(int from, int to) async => const [];
  @override
  Future<List<String>> spineHrefs() async => const [];
}

void main() {
  late Directory dir;
  late EpubBookText book;
  final api = ApiService(baseUrl: 'http://orbit.test', token: '');
  const end = (si: 0, offset: 5.0, total: 30.0, pct: 0.1);

  setUp(() {
    dir = Directory.systemTemp.createTempSync('scene-listen');
    book = EpubBookText.open(_writeEpub(dir))!;
  });
  tearDown(() => dir.deleteSync(recursive: true));

  test('reads section lengths and hears a spot through the locator', () async {
    const points = [SyncPoint(t: 1, si: 0, off: 0, src: 'a')];
    final listen = EpubListenBook(book, _Locator('42', _NoText(), () async => 12.5), points, api);
    expect(listen.points, points);
    expect(listen.sectionLength(0), greaterThan(10));
    expect(listen.sectionLength(5), 0);
    expect(await listen.locate(end), 12.5);
    listen.close();
  });

  test('a transcription problem means listen later', () async {
    final listen = EpubListenBook(
      book,
      _Locator('42', _NoText(), () async => throw TranscriptionException(TranscriptionError.modelMissing)),
      const [],
      api,
    );
    await expectLater(listen.locate(end), throwsA(isA<ListenLater>()));
    listen.close();
  });
}
