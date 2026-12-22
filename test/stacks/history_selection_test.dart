import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/services/playback_history_service.dart';
import 'package:absorb/widgets/card_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final history = PlaybackHistoryService();
  final bin = find.byIcon(Icons.delete_outline_rounded);

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await history.clearHistory('42');
    for (final (type, at) in [
      (PlaybackEventType.play, 10.0),
      (PlaybackEventType.sessionStart, 10.0),
      (PlaybackEventType.pause, 20.0),
      (PlaybackEventType.skipForward, 30.0),
    ]) {
      await history.log(itemId: '42', type: type, positionSeconds: at);
    }
  });

  Future<List<String>> left() async => [for (final e in await history.getHistory('42')) e.type.name];

  Future<void> open(WidgetTester tester) async {
    tester.view.physicalSize = const Size(1200, 2600);
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>(create: (_) => AuthProvider()),
        ChangeNotifierProvider<LibraryProvider>(create: (_) => LibraryProvider()),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showPlaybackHistorySheet(context, itemId: '42', isActive: false),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('the bin only starts picking, and nothing goes without a yes', (tester) async {
    await open(tester);
    expect(find.byType(Checkbox), findsNothing);
    await tester.tap(bin);
    await tester.pumpAndSettle();
    expect(find.text('Select entries'), findsOneWidget);
    expect(await left(), hasLength(4));

    await tester.tap(find.text('Paused'));
    await tester.pumpAndSettle();
    await tester.tap(bin);
    await tester.pumpAndSettle();
    expect(find.text('Delete this entry?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(await left(), hasLength(4));
  });

  testWidgets('deletes only the ticked entry', (tester) async {
    await open(tester);
    await tester.tap(bin);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Paused'));
    await tester.pumpAndSettle();
    expect(find.text('1 selected'), findsOneWidget);
    await tester.tap(bin);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();

    expect(await left(), ['skipForward', 'sessionStart', 'play']);
    expect(find.text('Paused'), findsNothing);
    expect(find.text('Playback History'), findsOneWidget);
    expect(find.byType(Checkbox), findsNothing);
  });

  testWidgets('Select All ticks what is on screen and leaves hidden entries', (tester) async {
    await open(tester);
    await tester.tap(bin);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Select All'));
    await tester.pumpAndSettle();
    expect(find.text('3 selected'), findsOneWidget);
    await tester.tap(bin);
    await tester.pumpAndSettle();
    expect(find.text('Delete 3 entries?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(await left(), ['sessionStart']);
    expect(find.text('No history yet'), findsOneWidget);
    expect(bin, findsNothing);
  });

  testWidgets('closing the picking puts the list back', (tester) async {
    await open(tester);
    await tester.tap(bin);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Cancel'));
    await tester.pumpAndSettle();
    expect(find.byType(Checkbox), findsNothing);
    expect(find.text('Playback History'), findsOneWidget);
  });

  test('of two identical entries only one goes', () async {
    final event = (await history.getHistory('42')).first;
    SharedPreferences.setMockInitialValues({});
    await history.log(itemId: '42', type: PlaybackEventType.play, positionSeconds: 1);
    final one = (await history.getHistory('42')).single;
    await history.deleteEvents('42', [event]);
    expect(await left(), ['play']);
    await history.deleteEvents('42', [one]);
    expect(await left(), isEmpty);
  });
}
