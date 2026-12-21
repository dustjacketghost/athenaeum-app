import 'package:absorb/providers/auth_provider.dart';
import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/scene_skip/scene_scan.dart';
import 'package:absorb/stacks/site_icons.dart';
import 'package:absorb/stacks/scene_skip/scene_skip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeScanClient implements SceneSkipClient {
  SceneSkipStatus current;
  SceneSkipEstimate quote;
  Object? scanError;
  final calls = <String>[];
  FakeScanClient(this.current, {this.quote = const SceneSkipEstimate(), this.scanError});

  @override
  Future<SceneSkipStatus> status(int bookId, int? fileId) async {
    calls.add('status $fileId');
    return current;
  }

  @override
  Future<SceneSkipStatus> scan(int bookId, int? fileId, {bool again = false, bool anyway = false}) async {
    calls.add('scan $fileId again=$again anyway=$anyway');
    if (scanError != null) throw scanError!;
    current = SceneSkipStatus(state: 'running', fileId: fileId, total: 60, matchesRule: current.matchesRule);
    return current;
  }

  @override
  Future<SceneSkipEstimate> estimate(int bookId, int? fileId) async {
    calls.add('estimate $fileId');
    return quote;
  }
}

/// A running scan's spinner never settles, so the dialog's closing is pumped through by hand.
Future<void> settleDialog(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  test('reads the cost, model and date of a kept scan', () {
    final s = SceneSkipStatus.fromJson({
      'state': 'ready',
      'fileId': 4,
      'matchesRule': false,
      'scannedAt': '2026-12-20T15:00:00.000Z',
      'cost': 0.0234,
      'model': 'deepseek-v4-flash',
    });
    expect(s.matchesRule, isFalse);
    expect(s.cost, 0.0234);
    expect(s.model, 'deepseek-v4-flash');
    expect(s.scannedAt?.toUtc(), DateTime.utc(2026, 12, 20, 15));
  });

  test('says what a scan found, or how far it got, in the website\'s words', () {
    expect(sceneScanLine(const SceneSkipStatus(state: 'none', matchesRule: true)), 'Not scanned yet');
    expect(sceneScanLine(const SceneSkipStatus(state: 'none')), 'Not scanned · outside the scan rule');
    expect(sceneScanLine(const SceneSkipStatus(state: 'running', done: 12, total: 60)), 'Scanning · 12 of 60 passages');
    expect(sceneScanLine(const SceneSkipStatus(state: 'failed', error: 'No model')), 'Scan failed: No model');
    final ready = SceneSkipStatus(
      state: 'ready',
      scenes: const [SkipScene(section: 1, start: 0, endSection: 1, end: 9, from: 0.1, to: 0.2)],
      cost: 0.02,
      model: 'deepseek',
      scannedAt: DateTime(2026, 12, 20),
    );
    expect(sceneScanLine(ready), '1 scene found · \$0.02 · deepseek · Dec 20, 2026');
    expect(sceneScanLine(const SceneSkipStatus(state: 'ready')), 'No scenes found');
  });

  test('shows its own icon for a clear book and for one with scenes found', () {
    const scene = SkipScene(section: 1, start: 0, endSection: 1, end: 9, from: 0.1, to: 0.2);
    expect(sceneScanIcon(const SceneSkipStatus(state: 'ready')), SiteIcons.shieldCheck);
    expect(sceneScanIcon(const SceneSkipStatus(state: 'ready', scenes: [scene])), SiteIcons.shieldAlert);
    expect(sceneScanIcon(const SceneSkipStatus(state: 'none')), SiteIcons.eyeOff);
    expect(sceneScanIcon(const SceneSkipStatus(state: 'failed')), SiteIcons.alertTriangle);
  });

  test('gives the estimate the way the website does', () {
    expect(
      sceneScanEstimateText(const SceneSkipEstimate(passages: 60, cost: 0.016, model: 'deepseek', basis: 'history', scans: 3)),
      'About \$0.02. 60 passages on deepseek. Based on 3 earlier scans on this model.',
    );
    expect(
      sceneScanEstimateText(const SceneSkipEstimate(passages: 2, cost: 0.001, model: 'deepseek', basis: 'prices')),
      "About under \$0.01. 2 passages on deepseek. Worked out from the model's prices.",
    );
    expect(
      sceneScanEstimateText(const SceneSkipEstimate(passages: 5, model: 'x')),
      "The cost can't be worked out because the model has no prices. 5 passages on x.",
    );
  });

  test('asks the server for the status, the estimate and a scan outside the rule', () async {
    final seen = <String>[];
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        seen.add('${req.method} ${req.url.path}?${req.url.query} ${req.body}');
        if (req.url.path.endsWith('/estimate')) {
          return http.Response(
            jsonEncode({'fileId': 4, 'passages': 60, 'words': 90000, 'cost': 0.03, 'model': 'deepseek', 'basis': 'history', 'scans': 2, 'matchesRule': false}),
            200,
          );
        }
        return http.Response(jsonEncode({'state': req.method == 'POST' ? 'running' : 'none', 'fileId': 4, 'canScan': false}), req.method == 'POST' ? 202 : 200);
      }),
    );
    final client = BookOrbitSceneSkipClient(api);
    expect((await client.status(1, 4)).state, 'none');
    final estimate = await client.estimate(1, 4);
    expect(estimate.fileId, 4);
    expect(estimate.passages, 60);
    expect(estimate.cost, 0.03);
    expect(estimate.model, 'deepseek');
    expect(estimate.basis, 'history');
    expect(estimate.scans, 2);
    expect(estimate.matchesRule, isFalse);
    expect((await client.scan(1, 4, again: true, anyway: true)).state, 'running');
    expect((await client.scan(1, null)).state, 'running');
    expect(seen, [
      'GET /api/v1/books/1/scene-skip?fileId=4 ',
      'GET /api/v1/books/1/scene-skip/estimate?fileId=4 ',
      'POST /api/v1/books/1/scene-skip? ${jsonEncode({'fileId': 4, 'again': true, 'anyway': true})}',
      'POST /api/v1/books/1/scene-skip? {}',
    ]);
  });

  test('an account that is not on BookOrbit may not scan for scenes', () {
    expect(AuthProvider().bookOrbitMayScanScenes, isFalse);
  });

  testWidgets('the card stays hidden for a book with no EPUB', (tester) async {
    final client = FakeScanClient(const SceneSkipStatus(state: 'none'));
    await tester.pumpWidget(host(SceneScanCard(client: client, bookId: 1, itemId: '1')));
    await tester.pump();
    expect(find.byKey(const ValueKey('scene-scan-card')), findsNothing);
  });

  testWidgets('scans a book outside the scan rule from the card, after showing the cost', (tester) async {
    final client = FakeScanClient(
      const SceneSkipStatus(state: 'none', fileId: 4),
      quote: const SceneSkipEstimate(fileId: 4, passages: 60, cost: 0.03, model: 'deepseek', basis: 'prices'),
    );
    await tester.pumpWidget(host(SceneScanCard(client: client, bookId: 1, itemId: '1', poll: const Duration(hours: 1))));
    await tester.pump();
    expect(find.text('Not scanned · outside the scan rule'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('scene-scan-button')));
    await tester.pumpAndSettle();
    expect(find.textContaining('About \$0.03.'), findsOneWidget);
    expect(find.textContaining("doesn't meet the scan rule"), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('scene-scan-start')));
    await settleDialog(tester);
    expect(client.calls, ['status null', 'estimate 4', 'scan 4 again=false anyway=true']);
    expect(find.text('Scanning · 0 of 60 passages'), findsOneWidget);
    expect(find.byKey(const ValueKey('scene-scan-button')), findsNothing);
  });

  testWidgets('a finished scan offers Scan again, which replaces it', (tester) async {
    final client = FakeScanClient(
      const SceneSkipStatus(state: 'ready', fileId: 4, matchesRule: true),
      quote: const SceneSkipEstimate(fileId: 4, passages: 60, cost: 0.03, model: 'deepseek', matchesRule: true),
    );
    await tester.pumpWidget(host(SceneScanCard(client: client, bookId: 1, itemId: '1', poll: const Duration(hours: 1))));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('scene-scan-button')));
    await tester.pumpAndSettle();
    expect(find.text('Scan again'), findsNWidgets(2));
    expect(find.textContaining("doesn't meet the scan rule"), findsNothing);
    await tester.tap(find.byKey(const ValueKey('scene-scan-start')));
    await settleDialog(tester);
    expect(client.calls.last, 'scan 4 again=true anyway=true');
  });

  testWidgets('the dialog reads the status itself and shows why a scan did not start', (tester) async {
    final client = FakeScanClient(
      const SceneSkipStatus(state: 'none', fileId: 4, matchesRule: true),
      quote: const SceneSkipEstimate(fileId: 4, passages: 60, cost: 0.03, model: 'deepseek', matchesRule: true),
      scanError: const StacksApiException(403, 'Monthly AI limit reached', null),
    );
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => askSceneScan(context, client: client, bookId: 1, itemId: '1', fileId: 4),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Not scanned yet'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('scene-scan-start')));
    await tester.pumpAndSettle();
    expect(find.text('Monthly AI limit reached'), findsOneWidget);
    expect(client.calls, ['status 4', 'estimate 4', 'scan 4 again=false anyway=true']);
  });

  testWidgets('a running scan is only shown, not started again', (tester) async {
    final client = FakeScanClient(const SceneSkipStatus(state: 'running', fileId: 4, done: 3, total: 60));
    await tester.pumpWidget(
      host(
        Builder(
          builder: (context) => TextButton(
            onPressed: () => askSceneScan(context, client: client, bookId: 1, itemId: '1'),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Scanning · 3 of 60 passages'), findsOneWidget);
    expect(find.byKey(const ValueKey('scene-scan-start')), findsNothing);
    expect(client.calls, ['status null']);
  });
}
