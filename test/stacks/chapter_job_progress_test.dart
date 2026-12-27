import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/bookorbit_chapters.dart';
import 'package:absorb/stacks/chapters/chapter_job_overlay.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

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

  test('a running job passes on each step it hears from the server', () async {
    final answers = [
      {'status': 'queued'},
      {'status': 'processing', 'filesTotal': 1, 'percent': 42},
      {'status': 'processing', 'filesTotal': 1, 'percent': 100},
      {'status': 'success', 'filesWritten': 1, 'filesTotal': 1},
    ];
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async => req.url.path.contains('/chapters/jobs/')
          ? http.Response(jsonEncode({'id': 'job', 'kind': 'read', ...answers.removeAt(0)}), 200)
          : http.Response('{}', 404)),
    );
    final heard = <double?>[];

    final res = await api.runChapterJob('9', 'read',
        baseRevision: 'a', onProgress: heard.add, pollEvery: Duration.zero);

    expect(res.value?.succeeded, isTrue);
    expect(heard, [null, 0.42, null]);
  });

  testWidgets('the bar has its percent under it only while there is one', (tester) async {
    Future<void> show(double? progress) => tester.pumpWidget(
        MaterialApp(home: ChapterJobOverlay(text: 'Writing', progress: progress)));

    await show(0.42);
    expect(find.text('42%'), findsOneWidget);
    expect(tester.widget<LinearProgressIndicator>(find.byType(LinearProgressIndicator)).value, 0.42);

    await show(null);
    expect(find.textContaining('%'), findsNothing);
    expect(find.text('Writing'), findsOneWidget);
  });
}
