import 'dart:async';
import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/listening/listening_help.dart';
import 'package:absorb/stacks/listening/listening_help_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class FakeHelpClient implements ListeningHelpClient {
  ListeningHelpInfo? infoAnswer;
  final List<Map<String, dynamic>> asked = [];
  List<Map<String, dynamic>> Function(Map<String, dynamic> request) events = (_) => const [];
  FakeHelpClient(this.infoAnswer);

  @override
  Future<ListeningHelpInfo?> info() async => infoAnswer;

  @override
  Stream<Map<String, dynamic>> ask(Map<String, dynamic> request) {
    asked.add(request);
    return Stream.fromIterable(events(request));
  }
}

Future<void> pumpPanel(WidgetTester tester, ListeningHelpClient client, PrepareAsk prepare, {String? selection}) async {
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
        body: ListeningHelpPanel(client: client, fileId: 7, title: 'The Book', prepare: prepare, selection: selection)),
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('request body follows the server DTO', () {
    expect(
      readingHelpRequest(ask: ListeningAsk.whoIs, fileId: 3, language: 'en', passages: ['p'], term: 'Ada', careful: true),
      {'kind': 'term', 'fileId': 3, 'language': 'en', 'careful': true, 'term': 'Ada', 'scope': 'book', 'passages': ['p']},
    );
    expect(
      readingHelpRequest(ask: ListeningAsk.whatHappened, fileId: 3, language: 'en', passages: ['p']),
      {'kind': 'recap-stop', 'fileId': 3, 'language': 'en', 'passages': ['p']},
    );
    expect(readingHelpRequest(ask: ListeningAsk.explain, fileId: 3, language: 'en', passages: ['p'])['kind'], 'recap-note');
  });

  test('error codes have plain words', () {
    for (final code in ['READING_HELP_OFF', 'READING_HELP_CAREFUL_OFF', 'READING_HELP_BUDGET', 'READING_HELP_READER_CAP',
      'READING_HELP_TIMEOUT', 'READING_HELP_REFUSED', 'READING_HELP_TOO_LONG', 'READING_HELP_MISSING', null]) {
      expect(readingHelpErrorText(code), isNotEmpty);
    }
    expect(readingHelpErrorText('READING_HELP_OFF'), contains('Settings > AI > Features > Reading help'));
  });

  test("error text gives the server's reason when the code alone says nothing", () {
    expect(readingHelpErrorText('READING_HELP_PROVIDER'), "The AI couldn't answer. Try again.");
    expect(readingHelpErrorText('READING_HELP_PROVIDER', 'The AI provider could not answer'), "The AI couldn't answer. Try again.");
    expect(readingHelpErrorText('READING_HELP_PROVIDER', 'The AI provider could not answer: The provider rejected the key'),
        "The AI couldn't answer: The provider rejected the key");
    expect(readingHelpErrorText(null, 'Internal server error (HTTP 500)'), "The AI couldn't answer: Internal server error (HTTP 500)");
    expect(readingHelpErrorText('READING_HELP_OFF', 'anything'), contains('Settings > AI'));
    expect(readingHelpErrorText('READING_HELP_SIGNED_OUT'), contains('Sign out'));
    expect(readingHelpErrorText('READING_HELP_NOT_ALLOWED'), contains('turned on for your account'));
    expect(readingHelpErrorText('AI_ALLOWANCE_USED_UP'), contains('used up'));
  });

  test('BookOrbit client names sign-in and access refusals and keeps the status of others', () async {
    final mock = MockClient((req) async {
      final term = (jsonDecode(req.body) as Map)['term'];
      return switch (term) {
        'a' => http.Response('{"message":"Unauthorized"}', 401),
        'b' => http.Response('{"message":"Forbidden"}', 403),
        'd' => http.Response('{"message":"Missing permission: reading_help_access","statusCode":403}', 403),
        'e' => http.Response(
            jsonEncode({'message': 'Your AI allowance for this month is used up. It resets on January 1.', 'errorCode': 'AI_ALLOWANCE_USED_UP'}),
            429),
        _ => http.Response('{"message":"Internal server error"}', 500),
      };
    });
    final client = BookOrbitListeningHelpClient(BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: mock));
    expect((await client.ask({'term': 'a'}).toList()).single['errorCode'], 'READING_HELP_SIGNED_OUT');
    expect((await client.ask({'term': 'b'}).toList()).single['errorCode'], 'READING_HELP_NO_ACCESS');
    expect((await client.ask({'term': 'd'}).toList()).single['errorCode'], 'READING_HELP_NOT_ALLOWED');
    final usedUp = (await client.ask({'term': 'e'}).toList()).single;
    expect(usedUp['errorCode'], 'AI_ALLOWANCE_USED_UP');
    expect(readingHelpErrorText(usedUp['errorCode'] as String?, usedUp['message'] as String?),
        'Your AI allowance for this month is used up. It resets on January 1.');
    final other = (await client.ask({'term': 'c'}).toList()).single;
    expect(other['errorCode'], 'READING_HELP_PROVIDER');
    expect(other['message'], 'Internal server error (HTTP 500)');
  });

  test('BookOrbit client reads app-info and streams the answer', () async {
    final calls = <String>[];
    final mock = MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      if (req.url.path.endsWith('/app-info')) {
        return http.Response(jsonEncode({'readingHelp': {'enabled': true, 'careful': true, 'passageTokens': 8000}}), 200);
      }
      final sent = jsonDecode(req.body) as Map<String, dynamic>;
      if (sent['term'] == 'Off') {
        return http.Response(jsonEncode({'message': 'off', 'errorCode': 'READING_HELP_OFF'}), 403);
      }
      return http.Response(
        ': keep-alive\n\ndata: {"type":"delta","text":"Ada is "}\n\ndata: not json\n\n'
        'data: {"type":"done","text":"Ada is a pilot.","cached":false,"careful":false}\n\n',
        200,
        headers: {'content-type': 'text/event-stream'},
      );
    });
    final api = BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: mock);
    final client = BookOrbitListeningHelpClient(api);

    final info = await client.info();
    expect(info!.enabled, isTrue);
    expect(info.careful, isTrue);
    expect(info.passageTokens, 8000);

    final events = await client.ask({'kind': 'term', 'term': 'Ada'}).toList();
    expect(events.map((e) => e['type']), ['delta', 'done']);
    expect(events.last['text'], 'Ada is a pilot.');

    final refused = await client.ask({'kind': 'term', 'term': 'Off'}).toList();
    expect(refused.single['errorCode'], 'READING_HELP_OFF');
    expect(calls, contains('POST /api/v1/reading-help'));
  });

  test('BookOrbit client says a server without the route is missing it', () async {
    final mock = MockClient((req) async => http.Response('{}', req.url.path.endsWith('/app-info') ? 200 : 404));
    final client = BookOrbitListeningHelpClient(BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: mock));
    expect(await client.info(), isNull);
    final events = await client.ask({'kind': 'term'}).toList();
    expect(events.single['errorCode'], 'READING_HELP_MISSING');
  });

  testWidgets('says how to turn reading help on when it is off', (tester) async {
    await pumpPanel(tester, FakeHelpClient(const ListeningHelpInfo(enabled: false, careful: false)),
        (a, t, b, s) async => const PreparedAsk());
    expect(find.textContaining('Settings > AI > Features > Reading help'), findsOneWidget);
    expect(find.text('What just happened?'), findsNothing);
  });

  testWidgets('says the server needs an update when it has no reading help', (tester) async {
    await pumpPanel(tester, FakeHelpClient(null), (a, t, b, s) async => const PreparedAsk());
    expect(find.textContaining('Update your Athenaeum'), findsOneWidget);
  });

  testWidgets('asks who someone is and offers a careful answer', (tester) async {
    final client = FakeHelpClient(const ListeningHelpInfo(enabled: true, careful: true, passageTokens: 8000));
    client.events = (req) => [
          {'type': 'delta', 'text': 'Ada is '},
          {'type': 'done', 'text': req['careful'] == true ? 'Ada is a careful pilot.' : 'Ada is a pilot.', 'cached': false, 'careful': false},
        ];
    int? budget;
    await pumpPanel(tester, client, (ask, term, b, step) async {
      budget = b;
      step('Finding');
      expect(ask, ListeningAsk.whoIs);
      return PreparedAsk(passages: ['Ada flew.'], estimated: true, matched: term == 'Captain Ada' ? 'Ada' : null);
    });

    await tester.enterText(find.byType(TextField), 'Captain Ada');
    await tester.tap(find.byTooltip('Ask'));
    await tester.pumpAndSettle();

    expect(budget, 28000);
    expect(find.text('Ada is a pilot.'), findsOneWidget);
    expect(find.textContaining('estimated'), findsOneWidget);
    expect(find.textContaining('Found as "Ada"'), findsOneWidget);
    expect(client.asked.single, containsPair('term', 'Captain Ada'));
    expect(client.asked.single['fileId'], 7);

    await tester.tap(find.text('Ask more carefully'));
    await tester.pumpAndSettle();
    expect(client.asked.last['careful'], isTrue);
    expect(find.text('Ada is a careful pilot.'), findsOneWidget);
    expect(find.text('Ask more carefully'), findsNothing);
  });

  testWidgets('recaps what just happened, and shows errors', (tester) async {
    final client = FakeHelpClient(const ListeningHelpInfo(enabled: true, careful: false));
    client.events = (_) => [
          {'type': 'error', 'errorCode': 'READING_HELP_BUDGET', 'message': 'x'},
        ];
    await pumpPanel(tester, client, (ask, term, b, step) async => const PreparedAsk(passages: ['Pages']));
    await tester.tap(find.text('What just happened?'));
    await tester.pumpAndSettle();
    expect(client.asked.single['kind'], 'recap-stop');
    expect(find.textContaining('budget is used up'), findsOneWidget);
  });

  testWidgets('explains a name not heard yet without asking the AI', (tester) async {
    final client = FakeHelpClient(const ListeningHelpInfo(enabled: true, careful: false));
    await pumpPanel(tester, client, (ask, term, b, step) async => const PreparedAsk(problem: PrepareProblem.notYet));
    await tester.enterText(find.byType(TextField), 'Zed');
    await tester.testTextInput.receiveAction(TextInputAction.search);
    await tester.pumpAndSettle();
    expect(find.textContaining("hasn't come up"), findsOneWidget);
    expect(client.asked, isEmpty);
  });

  testWidgets('handles too early, unreadable, a failed stream and an empty one', (tester) async {
    final client = FakeHelpClient(const ListeningHelpInfo(enabled: true, careful: false));
    var round = 0;
    await pumpPanel(tester, client, (ask, term, b, step) async {
      round++;
      if (round == 1) return const PreparedAsk(problem: PrepareProblem.tooEarly);
      if (round == 2) throw StateError('broken');
      return const PreparedAsk(passages: ['Pages']);
    });
    final button = find.text('What just happened?');
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.textContaining("haven't heard enough"), findsOneWidget);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't read the ebook"), findsOneWidget);

    client.events = (_) => const [];
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.textContaining("couldn't answer"), findsOneWidget);
  });

  testWidgets('a stream that fails shows an error', (tester) async {
    final client = _ThrowingClient();
    await pumpPanel(tester, client, (ask, term, b, step) async => const PreparedAsk(passages: ['Pages']));
    await tester.tap(find.text('What just happened?'));
    await tester.pumpAndSettle();
    expect(find.textContaining("Couldn't reach your server"), findsOneWidget);
  });

  testWidgets('in the reader, asks about the selected words', (tester) async {
    final client = FakeHelpClient(const ListeningHelpInfo(enabled: true, careful: false));
    client.events = (req) => [
          {'type': 'done', 'text': req['kind'] == 'term' ? 'Ada is a pilot.' : 'Ada lands the plane.', 'cached': true, 'careful': false},
        ];
    final asks = <(ListeningAsk, String?)>[];
    await pumpPanel(tester, client, (ask, term, b, step) async {
      asks.add((ask, term));
      return const PreparedAsk(passages: ['Ada flew.'], estimated: true);
    }, selection: '"Ada,"');

    expect(find.text('Reading help'), findsOneWidget);
    expect(find.text('What just happened?'), findsNothing);
    await tester.tap(find.text('Who or what is "Ada"?'));
    await tester.pumpAndSettle();
    expect(find.text('Ada is a pilot.'), findsOneWidget);
    expect(find.textContaining('estimated'), findsNothing);
    await tester.tap(find.text('Explain this passage'));
    await tester.pumpAndSettle();
    expect(find.text('Ada lands the plane.'), findsOneWidget);
    expect(asks, [(ListeningAsk.whoIs, 'Ada'), (ListeningAsk.explain, null)]);
    expect(client.asked.last['kind'], 'recap-note');
  });

  testWidgets('a long selection is only explained', (tester) async {
    final client = FakeHelpClient(const ListeningHelpInfo(enabled: true, careful: false));
    await pumpPanel(tester, client, (a, t, b, s) async => const PreparedAsk(),
        selection: 'She looked out over the water and thought of everything they had lost on the way here.');
    expect(find.textContaining('Who or what'), findsNothing);
    expect(find.text('Explain this passage'), findsOneWidget);
  });

  testWidgets('the sheet opens from a button', (tester) async {
    final client = FakeHelpClient(const ListeningHelpInfo(enabled: true, careful: false));
    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => showListeningHelpSheet(context,
              client: client, fileId: 1, title: 'T', prepare: (a, t, b, s) async => const PreparedAsk()),
          child: const Text('open'),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Listening help'), findsOneWidget);
  });
}

class _ThrowingClient implements ListeningHelpClient {
  @override
  Future<ListeningHelpInfo?> info() async => const ListeningHelpInfo(enabled: true, careful: false);

  @override
  Stream<Map<String, dynamic>> ask(Map<String, dynamic> request) => Stream.error(StateError('network'));
}
