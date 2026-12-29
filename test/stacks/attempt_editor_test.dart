import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/status/attempt_editor.dart';
import 'package:absorb/stacks/status/reading_status.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// A pretend BookOrbit server that answers each route with [answers] and
/// writes down every call it gets.
({BookOrbitApiService api, List<String> calls}) _server(Map<String, Object?> answers) {
  final calls = <String>[];
  final api = BookOrbitApiService(
    baseUrl: 'http://orbit.test',
    token: '',
    httpClient: MockClient((req) async {
      final path = req.url.path.replaceFirst('/api/v1', '');
      calls.add('${req.method} $path ${req.body}'.trim());
      final key = '${req.method} $path';
      if (!answers.containsKey(key)) return http.Response('{"message":"nope"}', 404);
      final answer = answers[key];
      if (answer is int) return http.Response('{"message":"refused"}', answer);
      if (answer == null) return http.Response('', 204);
      return http.Response(jsonEncode(answer), 200);
    }),
  );
  return (api: api, calls: calls);
}

Map<String, dynamic> _attempt({String? started, String? ended, String? outcome}) =>
    {'id': 7, 'startedOn': started, 'endedOn': ended, 'outcome': outcome};

/// Opens the sheet from a button and keeps what it closed with.
class _Host extends StatefulWidget {
  final Map<String, dynamic> attempt;
  final Future<void> Function(Map<String, dynamic>) save;
  final Future<void> Function(bool)? delete;
  final void Function(AttemptEditResult?) done;
  const _Host({required this.attempt, required this.save, this.delete, required this.done});

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () async => widget.done(await showAttemptSheet(context,
                title: 'Attempt 1', attempt: widget.attempt, save: widget.save, delete: widget.delete)),
            child: const Text('open'),
          ),
        ),
      );
}

Future<void> _open(
  WidgetTester tester,
  Map<String, dynamic> attempt, {
  required Future<void> Function(Map<String, dynamic>) save,
  Future<void> Function(bool)? delete,
  required void Function(AttemptEditResult?) done,
}) async {
  await tester.pumpWidget(MaterialApp(home: _Host(attempt: attempt, save: save, delete: delete, done: done)));
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
}

void main() {
  group('attemptPatch', () {
    test('nothing changed sends nothing', () {
      expect(attemptPatch(_attempt(ended: '2026-12-09', outcome: 'completed'), endedOn: '2026-12-09', outcome: 'completed'),
          isNull);
    });

    test('only the changed fields are sent', () {
      final a = _attempt(started: '2026-12-01', ended: '2026-12-09', outcome: 'completed');
      expect(attemptPatch(a, startedOn: '2026-12-02', endedOn: '2026-12-09', outcome: 'completed'), {'startedOn': '2026-12-02'});
      expect(attemptPatch(a, startedOn: '2026-12-01', endedOn: '2026-12-09', outcome: 'abandoned'), {'outcome': 'abandoned'});
      expect(attemptPatch(a, startedOn: null, endedOn: '2026-12-09', outcome: 'completed'), {'startedOn': null});
    });

    test('server dates with a time part compare by day', () {
      final a = _attempt(started: '2026-12-01T00:00:00.000Z', outcome: null);
      expect(attemptPatch(a, startedOn: '2026-12-01'), isNull);
    });
  });

  test('outcome choices follow the website', () {
    expect(attemptOutcomeChoices(_attempt()), [null, 'completed', 'abandoned']);
    expect(attemptOutcomeChoices(_attempt(outcome: 'completed')), ['completed', 'abandoned']);
    expect(attemptOutcomeChoices(_attempt(outcome: 'skimmed')), ['completed', 'abandoned', 'skimmed']);
    expect([for (final o in attemptOutcomeChoices(_attempt(outcome: 'skimmed'))) attemptOutcomeLabel(o)],
        ['Completed', 'Abandoned', 'Skimmed']);
    expect(attemptOutcomeLabel(null), 'In progress');
  });

  test('the saved place belongs to the read in progress, else to the last one that ended', () {
    final first = {'id': 7, 'startedOn': '2026-12-17', 'endedOn': '2026-12-26', 'outcome': 'completed'};
    final again = {'id': 8, 'startedOn': '2026-12-27', 'endedOn': null, 'outcome': null};
    final older = {'id': 9, 'startedOn': null, 'endedOn': null, 'outcome': 'completed'};
    expect(attemptHoldsPlace([first, again], again), isTrue);
    expect(attemptHoldsPlace([first, again], first), isFalse);
    expect(attemptHoldsPlace([first, older], first), isTrue);
    expect(attemptHoldsPlace([first, older], older), isFalse);
  });

  test('an end before the start is refused', () {
    expect(attemptDatesProblem('2026-12-09', '2026-12-01'), isNotNull);
    expect(attemptDatesProblem('2026-12-09', '2026-12-09'), isNull);
    expect(attemptDatesProblem(null, '2026-12-01'), isNull);
    expect(attemptDatesProblem('2026-12-09', null), isNull);
  });

  group('server calls', () {
    setUp(() {
      ReadStatusMemory.accountSource = () => 'a';
      ReadStatusMemory.clear();
    });

    test('an edit is sent and the new status is remembered', () async {
      final s = _server({
        'PATCH /books/12/reading-attempts/7': {'id': 7},
        'GET /books/12': {
          'readStatus': {'status': 'abandoned'},
        },
      });
      expect(await s.api.stacksUpdateAttempt('12', 7, {'outcome': 'abandoned'}), 'abandoned');
      expect(s.calls.first, 'PATCH /books/12/reading-attempts/7 {"outcome":"abandoned"}');
      expect(ReadStatusMemory.of('12'), 'abandoned');
    });

    test('a delete is sent and a book with no status reads as unread', () async {
      final s = _server({'DELETE /books/12/reading-attempts/7': null, 'GET /books/12': {}});
      expect(await s.api.stacksDeleteAttempt('12', 7), 'unread');
      expect(s.calls.first, 'DELETE /books/12/reading-attempts/7');
      expect(ReadStatusMemory.of('12'), 'unread');
    });

    test('a delete can take the sessions along', () async {
      final s = _server({'DELETE /books/12/reading-attempts/7/with-sessions': null, 'GET /books/12': {}});
      await s.api.stacksDeleteAttempt('12', 7, withSessions: true);
      expect(s.calls.first, 'DELETE /books/12/reading-attempts/7/with-sessions');
    });

    test('a status the server cannot give is forgotten, not guessed', () async {
      ReadStatusMemory.remember('12', 'read');
      final s = _server({'DELETE /books/12/reading-attempts/7': null, 'GET /books/12': 500});
      expect(await s.api.stacksDeleteAttempt('12', 7), isNull);
      expect(ReadStatusMemory.of('12'), isNull);
    });

    test('a refused change throws', () async {
      final s = _server({'DELETE /books/12/reading-attempts/7': 404});
      await expectLater(s.api.stacksDeleteAttempt('12', 7), throwsA(isA<StacksApiException>()));
    });

    test('only accounts that may edit book details may delete', () async {
      final editor = _server({
        'GET /auth/me': {
          'permissions': ['library_edit_metadata'],
        },
      });
      expect(await editor.api.stacksMayDeleteAttempts(), isTrue);
      final reader = _server({
        'GET /auth/me': {'permissions': <String>[]},
      });
      expect(await reader.api.stacksMayDeleteAttempts(), isFalse);
    });
  });

  group('sheet', () {
    testWidgets('deleting asks first, then deletes', (tester) async {
      var deleted = 0;
      AttemptEditResult? result;
      await _open(tester, _attempt(ended: '2026-12-09', outcome: 'completed'),
          save: (_) async {}, delete: (_) async => deleted++, done: (r) => result = r);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete attempt 1?'), findsOneWidget);
      await tester.tap(find.widgetWithText(TextButton, 'Cancel').last);
      await tester.pumpAndSettle();
      expect(deleted, 0);

      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();
      expect(deleted, 1);
      expect(result, AttemptEditResult.deleted);
    });

    testWidgets('the sessions go too only when ticked', (tester) async {
      final asked = <bool>[];
      Future<void> run({required bool tick}) async {
        await _open(tester, _attempt(started: '2026-12-27'),
            save: (_) async {}, delete: (withSessions) async => asked.add(withSessions), done: (_) {});
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        if (tick) {
          await tester.tap(find.text('Delete its sessions too'));
          await tester.pumpAndSettle();
        }
        await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
        await tester.pumpAndSettle();
      }

      await run(tick: false);
      await run(tick: true);
      expect(asked, [false, true]);
    });

    testWidgets('a finished read without sessions offers none', (tester) async {
      await _open(tester, _attempt(ended: '2026-12-09', outcome: 'completed'),
          save: (_) async {}, delete: (_) async {}, done: (_) {});
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete its sessions too'), findsNothing);
    });

    testWidgets('no bin without permission', (tester) async {
      await _open(tester, _attempt(outcome: 'completed'), save: (_) async {}, done: (_) {});
      expect(find.text('Delete'), findsNothing);
    });

    testWidgets('closing a read in progress ends it today', (tester) async {
      Map<String, dynamic>? sent;
      AttemptEditResult? result;
      await _open(tester, _attempt(started: '2026-12-01'),
          save: (p) async => sent = p, done: (r) => result = r);
      expect(find.text('Ended'), findsNothing);
      await tester.tap(find.text('Abandoned'));
      await tester.pumpAndSettle();
      expect(find.text('Ended'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      final now = DateTime.now();
      final today = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      expect(sent, {'endedOn': today, 'outcome': 'abandoned'});
      expect(result, AttemptEditResult.saved);
    });

    testWidgets('a cleared date is sent as empty', (tester) async {
      Map<String, dynamic>? sent;
      await _open(tester, _attempt(started: '2026-12-09', ended: '2026-12-09', outcome: 'abandoned'),
          save: (p) async => sent = p, done: (_) {});
      await tester.tap(find.byTooltip('Clear Started'));
      await tester.pumpAndSettle();
      expect(find.text('Not set'), findsOneWidget);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(sent, {'startedOn': null});
    });

    testWidgets('saving with no change just closes', (tester) async {
      var saves = 0;
      AttemptEditResult? result = AttemptEditResult.saved;
      await _open(tester, _attempt(ended: '2026-12-09', outcome: 'completed'),
          save: (_) async => saves++, done: (r) => result = r);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(saves, 0);
      expect(result, isNull);
    });

    testWidgets('a failed save stays open with a message', (tester) async {
      await _open(tester, _attempt(ended: '2026-12-09', outcome: 'completed'),
          save: (_) async => throw Exception('down'), done: (_) {});
      await tester.tap(find.text('Abandoned'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't save"), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
    });

    testWidgets('a failed delete stays open with a message', (tester) async {
      await _open(tester, _attempt(ended: '2026-12-09', outcome: 'completed'),
          save: (_) async {}, delete: (_) async => throw Exception('down'), done: (_) {});
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Delete').last);
      await tester.pumpAndSettle();
      expect(find.textContaining("Couldn't delete"), findsOneWidget);
    });

    testWidgets('an end before the start is caught before saving', (tester) async {
      var saves = 0;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AttemptEditorPanel(
            title: 'Attempt 1',
            attempt: _attempt(started: '2026-12-09', ended: '2026-12-01', outcome: 'completed'),
            save: (_) async => saves++,
          ),
        ),
      ));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('The end date is before the start date.'), findsOneWidget);
      expect(saves, 0);
    });

    testWidgets('picking a day fills it in', (tester) async {
      Map<String, dynamic>? sent;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: AttemptEditorPanel(
            title: 'Attempt 1',
            attempt: _attempt(ended: '2026-12-09', outcome: 'completed'),
            save: (p) async => sent = p,
            today: DateTime(2026, 12, 14),
          ),
        ),
      ));
      await tester.tap(find.text('Started'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('3'));
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(sent, {'startedOn': '2026-12-03'});
    });
  });
}
