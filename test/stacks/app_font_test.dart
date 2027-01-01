import 'dart:convert';

import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/brand/app_font.dart';
import 'package:absorb/stacks/brand/title_font.dart';
import 'package:absorb/stacks/fonts/fonts_screen.dart';
import 'package:absorb/stacks/fonts/recent_book.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Lib extends LibraryProvider {
  @override
  String? getCoverUrl(String? itemId, {int width = 400}) => null;
}

const _book = RecentBook(
    id: '7', title: 'The Tidewright', author: 'Juniper Vale', narrator: 'Theo Marlowe', series: 'Saltmarsh Tales #2', progress: 0.42, audio: true);

/// The app's theme as main.dart builds it, so a tap shows what it changes.
Future<void> _pump(WidgetTester tester, {Future<RecentBook?> Function()? find, Size size = const Size(412, 915)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ChangeNotifierProvider<LibraryProvider>(
    create: (_) => _Lib(),
    child: ListenableBuilder(
      listenable: AppFontPrefs.changes,
      builder: (_, _) => MaterialApp(
        theme: ThemeData(fontFamily: AppFontPrefs.font.value.family, textTheme: stacksTitleTextTheme),
        home: FontsScreen(findBook: find ?? () async => _book),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

String? _fontOf(WidgetTester tester, String text) {
  final rich = find.descendant(of: find.text(text), matching: find.byType(RichText));
  return tester.widget<RichText>(rich.first).text.style?.fontFamily;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppFontPrefs.reset();
  });
  tearDown(AppFontPrefs.reset);

  test('an unknown saved font is the default one', () {
    expect(AppFont.parse('quicksand'), AppFont.quicksand);
    expect(AppFont.parse('comic-sans'), AppFont.standard);
    expect(AppFont.parse(null), AppFont.standard);
  });

  test('every font is bundled with the family it asks for', () async {
    final manifest = json.decode(await rootBundle.loadString('FontManifest.json')) as List;
    final files = {for (final f in manifest) f['family'] as String: [for (final a in f['fonts'] as List) a['asset'] as String]};
    for (final font in AppFont.values.where((f) => f.family != null)) {
      expect(files[font.family], isNotNull, reason: font.label);
      expect(files[font.family]!.length, greaterThanOrEqualTo(font == AppFont.marcellus ? 1 : 3), reason: font.label);
      for (final asset in files[font.family]!) {
        expect((await rootBundle.load(asset)).lengthInBytes, greaterThan(20000), reason: asset);
      }
    }
  });

  test('titles stay in Marcellus until they match', () {
    AppFontPrefs.font.value = AppFont.quicksand;
    TextTheme theme() => ThemeData(fontFamily: AppFontPrefs.font.value.family, textTheme: stacksTitleTextTheme).textTheme;
    expect(theme().titleLarge?.fontFamily, marcellusFont);
    expect(theme().sectionTitle?.fontFamily, marcellusFont);
    expect(theme().bodyMedium?.fontFamily, 'AppQuicksand');
    AppFontPrefs.titlesMatch.value = true;
    expect(theme().titleLarge?.fontFamily, 'AppQuicksand');
    expect(theme().sectionTitle?.fontFamily, 'AppQuicksand');
    AppFontPrefs.font.value = AppFont.standard;
    expect(theme().titleLarge?.fontFamily, theme().bodyMedium?.fontFamily);
    expect(theme().cardTitle?.fontFamily, theme().bodyMedium?.fontFamily);
    AppFontPrefs.font.value = AppFont.marcellus;
    expect(theme().bodyMedium?.fontFamily, 'AppMarcellus');
    expect(theme().titleLarge?.fontFamily, marcellusFont);
  });

  testWidgets('a tap changes the preview, the app and what is saved', (tester) async {
    await _pump(tester);
    expect(find.text('The Tidewright'), findsWidgets);
    expect(find.text('Narrated by Theo Marlowe'), findsOneWidget);
    expect(_fontOf(tester, 'Continue  42%'), isNot('AppLexend'));

    await tester.tap(find.byKey(const ValueKey('font-atkinson')));
    await tester.pumpAndSettle();
    expect(_fontOf(tester, 'Continue  42%'), 'AppAtkinson');
    expect(_fontOf(tester, 'Fonts'), marcellusFont);

    await tester.ensureVisible(find.byKey(const ValueKey('titles-match')));
    await tester.tap(find.byKey(const ValueKey('titles-match')));
    await tester.pumpAndSettle();
    expect(_fontOf(tester, 'Fonts'), 'AppAtkinson');
    // The way back still shows what it brings back.
    expect(_fontOf(tester, 'Marcellus'), marcellusFont);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(AppFontPrefs.fontKey), 'atkinson');
    expect(prefs.getBool(AppFontPrefs.titlesKey), isTrue);
  });

  testWidgets('the row opens at the chosen font', (tester) async {
    AppFontPrefs.font.value = AppFont.sourceSerif;
    await _pump(tester);
    expect(find.byKey(const ValueKey('font-source-serif')).hitTestable(), findsOneWidget);
    expect(find.byKey(const ValueKey('font-atkinson')).hitTestable(), findsNothing);
  });

  testWidgets('without a book there is a sample', (tester) async {
    await _pump(tester, find: () async => null);
    expect(find.text('The title of a book'), findsWidgets);
  });

  testWidgets('when looking for the book fails there is a sample', (tester) async {
    var asked = false;
    await _pump(tester, find: () {
      asked = true;
      throw Exception('offline');
    });
    expect(asked, isTrue);
    expect(find.text('The title of a book'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('fits a small phone with large text', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await _pump(tester, size: const Size(320, 560));
    expect(tester.takeException(), isNull);
  });

  test('the last book is the newest read or heard, finished or not', () async {
    late Map<String, dynamic> asked;
    final api = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((req) async {
        asked = json.decode(req.body) as Map<String, dynamic>;
        return http.Response(
          json.encode({
            'items': [
              {
                'id': 7,
                'title': 'The Tidewright',
                'authors': ['Juniper Vale'],
                'narrators': <String>[],
                'files': <Object>[],
                'readStatus': {'status': 'read'},
                'readingProgress': 100,
              },
            ],
            'total': 1,
          }),
          200,
          headers: {'content-type': 'application/json'},
        );
      }),
    );
    final book = (await FontsScreen.recentBook(api))!;
    expect(asked['sort'], [
      {'field': 'lastReadAt', 'dir': 'desc'},
    ]);
    expect(asked['pagination'], {'page': 0, 'size': 1});
    expect(asked.containsKey('filter'), isFalse);
    expect((book.id, book.title, book.author, book.button), ('7', 'The Tidewright', 'Juniper Vale', 'Read'));
  });
}
