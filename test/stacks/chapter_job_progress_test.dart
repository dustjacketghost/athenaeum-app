import 'package:flutter_test/flutter_test.dart';
import 'package:absorb/services/bookorbit_chapters.dart';

BoChapterJob _job({int written = 0, int total = 1, Object? percent}) => BoChapterJob.fromJson({
      'id': 'job',
      'kind': 'write',
      'status': 'processing',
      'filesWritten': written,
      'filesTotal': total,
      'percent': ?percent,
    })!;

void main() {
  test('a write shows how much of the audio is copied', () {
    expect(_job(percent: 0).progress, 0);
    expect(_job(percent: 42).progress, 0.42);
  });

  test('the bar just moves while a write waits, and once everything is copied', () {
    expect(_job().progress, isNull);
    expect(_job(percent: 100).progress, isNull);
  });

  test('a server without the percent still counts finished files', () {
    expect(_job(written: 1, total: 4).progress, 0.25);
    expect(_job(written: 4, total: 4).progress, isNull);
  });
}
