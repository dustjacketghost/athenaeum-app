import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/screens/book_requests_screen.dart';
import 'package:absorb/services/book_requests.dart';
import 'package:absorb/services/bookorbit_match.dart';
import 'package:absorb/stacks/requests/request_narrator.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

MatchCandidate record(String provider, String? narrator, {int? seconds, int? year, String title = 'The Clockmaker'}) =>
    MatchCandidate({
      'provider': provider,
      'providerId': '$provider-$narrator',
      'title': title,
      'authors': ['Juniper Vale'],
      if (narrator != null) 'narrators': [narrator, 'Someone Second'],
      'durationSeconds': ?seconds,
      'publishedYear': ?year,
    });

final records = [
  record('audible', 'Theo Marlowe', seconds: 42120, year: 2024),
  record('librofm', 'T.H.E.O. Marlowe'),
  record('google', null),
  record('librofm', 'Ida Fenn', seconds: 43500, year: 2019),
];

String label(String provider) => {'audible': 'Audible', 'librofm': 'Libro.fm'}[provider] ?? provider;

typedef Choice = ({Map<String, int?> libraries, String note, String? narrator});

void main() {
  test('one recording for each narrator the search named', () {
    final found = requestRecordings(records, providerLabel: label);
    expect(found.map((r) => r.narrator), ['Theo Marlowe', 'Ida Fenn']);
    expect(found.first.detail, '11h 42m \u00b7 2024 \u00b7 Audible');
    expect(
      requestRecordings([for (var i = 0; i < 9; i++) record('audible', 'Reader $i')], providerLabel: label),
      hasLength(6),
    );
  });

  test('the narrator goes with the audiobook only', () {
    final work = BookRequestWork('w', records);
    expect(bookRequestPayload(work, 'audiobook', narrator: ' Ida Fenn ')['narrator'], 'Ida Fenn');
    expect(bookRequestPayload(work, 'audiobook').containsKey('narrator'), isFalse);
    expect(bookRequestPayload(work, 'ebook', narrator: 'Ida Fenn').containsKey('narrator'), isFalse);
    final pair = bookRequestPairPayload(work, narrator: 'Ida Fenn', audiobookLibraryId: 2);
    expect(pair['audiobook'], {'targetLibraryId': 2, 'narrator': 'Ida Fenn'});
    expect(pair['ebook'], isEmpty);
    expect(pair.containsKey('narrator'), isFalse);
  });

  test('says when the request joined looks for another recording', () {
    BookRequestSubmitResult result(String? narrator, {bool joined = true}) =>
        BookRequestSubmitResult(request: BookRequest({'id': 1, 'narrator': narrator}), subscribed: joined);
    expect(joinedNarratorText(result('Theo Marlowe'), 'Ida Fenn'), contains('asks for Theo Marlowe'));
    expect(joinedNarratorText(result(null), 'Ida Fenn'), contains('any narrator'));
    expect(joinedNarratorText(result('IDA FENN'), 'Ida Fenn'), isNull);
    expect(joinedNarratorText(result('Theo Marlowe'), null), isNull);
    expect(joinedNarratorText(result('Theo Marlowe', joined: false), 'Ida Fenn'), isNull);
  });

  group('the request sheet', () {
    Future<void> request(WidgetTester tester) async {
      await tester.ensureVisible(find.byType(FilledButton));
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
    }

    testWidgets('takes any narrator without a tap, with the recordings folded away', (tester) async {
      Choice? answer;
      await _sheet(tester, (a) => answer = a);
      expect(find.text('Any narrator'), findsOneWidget);
      expect(find.text('Theo Marlowe'), findsNothing);
      await request(tester);
      expect(answer, isNotNull);
      expect(answer!.narrator, isNull);
    });

    testWidgets('picks a recording', (tester) async {
      Choice? answer;
      await _sheet(tester, (a) => answer = a);
      await tester.tap(find.text('Any narrator'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Ida Fenn'));
      await tester.pumpAndSettle();
      expect(find.text('Theo Marlowe'), findsNothing);
      expect(find.text('Ida Fenn'), findsOneWidget);
      await request(tester);
      expect(answer!.narrator, 'Ida Fenn');
    });

    testWidgets('takes a name typed in, and goes back to any', (tester) async {
      Choice? answer;
      await _sheet(tester, (a) => answer = a);
      await tester.tap(find.text('Any narrator'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Someone else'), '  Ray   Porter ');
      await tester.pumpAndSettle();
      expect(find.text('Ray Porter'), findsOneWidget);
      await request(tester);
      expect(answer!.narrator, 'Ray Porter');

      await _sheet(tester, (a) => answer = a);
      await tester.tap(find.text('Any narrator'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Theo Marlowe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Theo Marlowe'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Any narrator'));
      await tester.pumpAndSettle();
      await request(tester);
      expect(answer!.narrator, isNull);
    });

    testWidgets('leaves it out for an ebook, or a server that takes no narrator', (tester) async {
      await _sheet(tester, (_) {}, kinds: const ['ebook']);
      expect(find.text('Any narrator'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await _sheet(tester, (_) {}, narrators: false);
      expect(find.text('Any narrator'), findsNothing);
    });
  });
}

Future<void> _sheet(
  WidgetTester tester,
  ValueChanged<Choice?> onAnswer, {
  bool narrators = true,
  List<String> kinds = const ['audiobook'],
}) async {
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () async => onAnswer(
            await showBookRequestSheet(
              context,
              title: 'The Clockmaker',
              kinds: kinds,
              setup: (
                access: BookRequestAccess(canRequest: true, narrators: narrators),
                libraries: const [],
                defaults: const {},
              ),
              recordings: requestRecordings(records, providerLabel: label),
            ),
          ),
          child: const Text('Open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}
