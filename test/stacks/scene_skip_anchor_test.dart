import 'package:absorb/services/audio_locator.dart';
import 'package:flutter_test/flutter_test.dart';

class _Text implements BookTextSource {
  _Text(this.toc, this.chars);
  final Map<String, String?> toc;
  final List<double> chars;

  @override
  Future<List<String>> spineHrefs() async => toc.keys.toList();

  @override
  String? chapterForHref(String href) => toc[href];

  @override
  Future<List<double>> sectionCharCounts(int from, int to) async => [for (var i = from; i <= to; i++) chars[i]];

  @override
  Future<Map<String, dynamic>?> locateTranscriptInSection(int si, String transcript) async => null;
}

Map<String, dynamic> ch(String title, double start, double end) => {'title': title, 'start': start, 'end': end};

void main() {
  // Chapter titles that repeat an age, as "In Every Future, It's Us" does.
  final chapters = [
    ch('Chapter 1: Last December: Age 22', 0, 1000),
    ch('Chapter 2: This December: Age 30', 1000, 2000),
    ch('Chapter 22: This December: Age 30', 2000, 3000),
    ch('Chapter 23: Last December: Age 22', 3000, 4000),
  ];

  test('a unique match needs no position', () {
    expect(pickAudioChapter(chapters, 'Chapter 23')?['start'], 3000);
  });

  test('titles that several chapters share are told apart by where the spot is', () {
    expect(pickAudioChapter(chapters, 'This December: Age 30'), isNull);
    expect(pickAudioChapter(chapters, 'This December: Age 30', pct: 0.6, duration: 4000)?['start'], 2000);
    expect(pickAudioChapter(chapters, 'This December: Age 30', pct: 0.3, duration: 4000)?['start'], 1000);
    expect(pickAudioChapter(chapters, 'This December: Age 30', pct: 0.95, duration: 4000)?['start'], 2000, reason: 'nearest');
    expect(pickAudioChapter(chapters, 'Epilogue', pct: 0.5, duration: 4000), isNull);
  });

  test('places a spot in its own chapter', () async {
    final text = _Text({'a.xhtml': 'This December: Age 30', 'b.xhtml': null}, [10000, 5000]);
    final at = await chapterAnchoredEstimate(text,
        chapters: chapters, duration: 4000, spine: await text.spineHrefs(), si: 0, offset: 5000, total: 10000, href: 'a.xhtml', pct: 0.55);
    expect(at!.est, 2500);
    expect(at.lo, 2000);
  });

  test('paces on from an earlier section when its own has no chapter', () async {
    final text = _Text({'a.xhtml': 'Chapter 23', 'b.xhtml': null, 'c.xhtml': null}, [4000, 2000, 1000]);
    final at = await chapterAnchoredEstimate(text,
        chapters: chapters, duration: 4000, spine: await text.spineHrefs(), si: 2, offset: 0, total: 1000, href: 'c.xhtml', pct: 0.9);
    expect(at!.est, closeTo(3000 + 6000 * 0.075, 0.01));
    expect(at.lo, 3000);
  });

  test('gives up when nothing nearby names a chapter', () async {
    final text = _Text({'a.xhtml': null, 'b.xhtml': null}, [100, 100]);
    expect(
        await chapterAnchoredEstimate(text,
            chapters: chapters, duration: 4000, spine: await text.spineHrefs(), si: 1, offset: 0, total: 100, href: 'b.xhtml'),
        isNull);
  });
}
