import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/requests/other_languages_notice.dart';
import 'package:absorb/stacks/requests/request_language_filter.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  group('statedLanguageCode', () {
    test('reads codes, three-letter codes, regional tags and names', () {
      expect(statedLanguageCode('en'), 'en');
      expect(statedLanguageCode('eng'), 'en');
      expect(statedLanguageCode('de-DE'), 'de');
      expect(statedLanguageCode('German'), 'de');
      expect(statedLanguageCode('german'), 'de');
      expect(statedLanguageCode('Deutsch'), 'de');
      expect(statedLanguageCode('Spanish'), 'es');
    });

    test('knows nothing from empty or no-language values', () {
      expect(statedLanguageCode(''), isNull);
      expect(statedLanguageCode(null), isNull);
      expect(statedLanguageCode('und'), isNull);
      expect(statedLanguageCode('Klingonish'), isNull);
      expect(statedLanguageCode('xx'), isNull);
      expect(workLanguage(['xx'], 'en'), WorkLanguage.unknown);
    });
  });

  group('workLanguage', () {
    test('marks a work as another language only when no source says the requested one', () {
      expect(workLanguage(['German', 'german', ''], 'en'), WorkLanguage.other);
      expect(workLanguage(['english', ''], 'en'), WorkLanguage.match);
      expect(workLanguage(['fr', 'English'], 'en'), WorkLanguage.match);
      expect(workLanguage(['', 'und'], 'en'), WorkLanguage.unknown);
    });

    test('hides nothing when no language is asked for', () {
      expect(workLanguage(['German'], null), WorkLanguage.unknown);
    });
  });

  group('filterByLanguage', () {
    final works = {
      'Lightning and Thunder': ['German', ''],
      'Lightning & Thunder': ['english'],
      'Unknown': [''],
    };
    List<String> titles(List<MapEntry<String, List<String>>> list) => [for (final e in list) e.key];

    test('holds back works in another language and counts them', () {
      final r = filterByLanguage(works.entries.toList(), (e) => e.value, 'en');
      expect(titles(r.shown), ['Lightning & Thunder', 'Unknown']);
      expect(r.hidden, 1);
    });

    test('lists them all when asked, still counting', () {
      final r = filterByLanguage(works.entries.toList(), (e) => e.value, 'en', showOthers: true);
      expect(r.shown, hasLength(3));
      expect(r.hidden, 1);
    });
  });

  group('OtherLanguagesNotice', () {
    Future<void> pump(WidgetTester tester, {required int count, required bool showing, required VoidCallback onToggle}) =>
        tester.pumpWidget(MaterialApp(
          home: Scaffold(
            body: OtherLanguagesNotice(count: count, language: 'en', showing: showing, onToggle: onToggle),
          ),
        ));

    testWidgets('says how many are hidden and offers to show them', (tester) async {
      var toggled = 0;
      await pump(tester, count: 1, showing: false, onToggle: () => toggled++);
      expect(find.text('1 result not in English hidden.'), findsOneWidget);
      await tester.tap(find.text('Show'));
      expect(toggled, 1);
    });

    testWidgets('offers to hide them again once shown', (tester) async {
      await pump(tester, count: 3, showing: true, onToggle: () {});
      expect(find.text('Including 3 results not in English.'), findsOneWidget);
      expect(find.text('Hide'), findsOneWidget);
    });

    testWidgets('shows nothing when no results are hidden', (tester) async {
      await pump(tester, count: 0, showing: false, onToggle: () {});
      expect(find.byType(TextButton), findsNothing);
    });
  });

  group('requestSearchLanguage', () {
    Future<String> languageFor(WidgetTester tester, String? pinned) async {
      late String language;
      await tester.pumpWidget(Localizations(
        locale: const Locale('fr'),
        delegates: const [DefaultWidgetsLocalizations.delegate],
        child: Builder(builder: (context) {
          language = requestSearchLanguage(context, pinned);
          return const SizedBox();
        }),
      ));
      return language;
    }

    testWidgets('follows the app language unless the account pins one', (tester) async {
      expect(await languageFor(tester, null), 'fr');
      expect(await languageFor(tester, 'de'), 'de');
    });
  });

  group('loadAccountRequestLanguage', () {
    BookOrbitApiService server(http.Response Function() answer) => BookOrbitApiService(
          baseUrl: 'http://orbit.test',
          token: '',
          httpClient: MockClient((req) async => req.method == 'PUT' ? http.Response('{}', 200) : answer()),
        );

    // A saved language is cached, so each test clears it first.
    setUp(() => server(() => http.Response('{}', 200)).stacksSetRequestLanguage(null));

    test("reads the account's request language", () async {
      final api = server(() => http.Response(
            jsonEncode({
              'settings': {'defaultLanguage': 'fr'},
            }),
            200,
          ));
      expect(await loadAccountRequestLanguage(api), 'fr');
    });

    test('gives null when the server refuses', () async {
      final api = server(() => http.Response('{"message":"refused"}', 500));
      expect(await loadAccountRequestLanguage(api), isNull);
    });
  });
}
