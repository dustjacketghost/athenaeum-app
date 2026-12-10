import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/services/player_settings.dart';
import 'package:absorb/stacks/status/cover_status_badge.dart';
import 'package:absorb/stacks/status/reading_status.dart';
import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/widgets/library_grid_tiles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget host(Widget child) => MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: Center(child: child)),
    );

Map<String, dynamic> book(String id, String? status) => {
      'id': id,
      'bookOrbit': {'readStatus': status == null ? null : {'status': status}},
    };

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ReadStatusMemory.clear();
    PhoneSavedStatus.clear();
    ReadStatusMemory.accountSource = () => 'a';
    PlayerSettings.showStatusBadge = true;
  });

  test('a cover shows the listed status, but not Unread or none', () {
    expect(coverReadStatus(book('1', 'on_hold')), 'on_hold');
    expect(coverReadStatus(book('1', 'unread')), isNull);
    expect(coverReadStatus(book('1', null)), isNull);
    expect(coverReadStatus({'id': '1'}), isNull);
  });

  test('a status set on the phone wins over the listed one', () {
    ReadStatusMemory.remember('1', 'read');
    expect(coverReadStatus(book('1', 'reading')), 'read');
    expect(coverReadStatus(book('2', 'reading')), 'reading');
  });

  test('a status only fetched does not hide a newer listed one', () {
    ReadStatusMemory.remember('1', 'unread', fetched: true);
    expect(coverReadStatus(book('1', 'reading')), 'reading');
  });

  test('a fetch after a phone save does not replace the saved status', () {
    ReadStatusMemory.remember('1', 'read');
    expect(coverReadStatus(book('1', 'reading')), 'read');
    ReadStatusMemory.remember('1', 'unread', fetched: true);
    expect(coverReadStatus(book('1', 'reading')), 'read');
    ReadStatusMemory.remember('1', 'on_hold');
    expect(coverReadStatus(book('1', 'reading')), 'on_hold');
  });

  test('forgetting a book drops its saved status, so the list shows through', () {
    ReadStatusMemory.remember('1', 'read');
    expect(coverReadStatus(book('1', 'reading')), 'read');
    ReadStatusMemory.forget('1');
    expect(coverReadStatus(book('1', 'reading')), 'reading');
    ReadStatusMemory.remember('1', 'on_hold', fetched: true);
    expect(coverReadStatus(book('1', 'reading')), 'reading');
  });

  test('books without BookOrbit data never show a status', () {
    ReadStatusMemory.remember('9', 'read');
    expect(coverReadStatus({'id': '9'}), isNull);
  });

  test('odd status data counts as none', () {
    expect(coverReadStatus({'id': '1', 'bookOrbit': {'readStatus': 'reading'}}), isNull);
    expect(coverReadStatus({'id': '1', 'bookOrbit': 'x'}), isNull);
    expect(coverReadStatus({'id': 1, 'bookOrbit': {'readStatus': {'status': 3}}}), isNull);
    expect(coverReadStatus(book('1', 'future_status')), isNull);
  });

  testWidgets('the badge shows in the status color and follows changes', (tester) async {
    await tester.pumpWidget(host(CoverStatusBadge(item: book('1', 'want_to_read'))));
    final badge = find.byKey(const ValueKey('cover-status-badge'));
    expect(badge, findsOneWidget);
    Color fill() => tester.widget<Icon>(find.descendant(of: badge, matching: find.byType(Icon))).color!;
    expect(fill(), readStatusColor('want_to_read'));
    expect(find.bySemanticsLabel('Reading status: Want to Read'), findsOneWidget);

    ReadStatusMemory.remember('1', 'read');
    await tester.pump();
    expect(fill(), readStatusColor('read'));

    ReadStatusMemory.remember('1', 'unread');
    await tester.pump();
    expect(badge, findsNothing);
  });

  testWidgets('the setting hides and shows badges already on screen', (tester) async {
    await tester.pumpWidget(host(CoverStatusBadge(item: book('1', 'reading'))));
    expect(find.byKey(const ValueKey('cover-status-badge')), findsOneWidget);
    await PlayerSettings.setShowStatusBadge(false);
    await tester.pump();
    expect(find.byKey(const ValueKey('cover-status-badge')), findsNothing);
    await PlayerSettings.setShowStatusBadge(true);
    await tester.pump();
    expect(find.byKey(const ValueKey('cover-status-badge')), findsOneWidget);
  });

  testWidgets('the Settings switch follows a change made elsewhere, like a restore', (tester) async {
    await tester.pumpWidget(host(const StatusBadgeSettingTile()));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await PlayerSettings.setShowStatusBadge(false);
    await tester.pump();
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
  });

  testWidgets('the badge below moves under the status, and stays without one', (tester) async {
    const below = Text('E', key: ValueKey('below'));
    await tester.pumpWidget(host(CoverStatusBadge(item: book('1', 'reading'), below: below)));
    final top = tester.getTopLeft(find.byKey(const ValueKey('cover-status-badge'))).dy;
    expect(tester.getTopLeft(find.byKey(const ValueKey('below'))).dy, greaterThan(top));

    await tester.pumpWidget(host(CoverStatusBadge(item: book('2', null), below: below)));
    expect(find.byKey(const ValueKey('cover-status-badge')), findsNothing);
    expect(find.byKey(const ValueKey('below')), findsOneWidget);
  });

  testWidgets('the Settings switch turns the badge off and remembers it', (tester) async {
    await tester.pumpWidget(host(const StatusBadgeSettingTile()));
    expect(find.text('Show reading status badge'), findsOneWidget);
    expect(find.textContaining('Books show a small colored'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(PlayerSettings.showStatusBadge, isFalse);
    expect(find.text('Off - reading status badge hidden'), findsOneWidget);
    expect(await PlayerSettings.getShowStatusBadge(), isFalse);
  });

  testWidgets('library grid covers show the badge with the explicit tag under it', (tester) async {
    final item = {
      ...book('1', 'on_hold'),
      'media': {
        'metadata': {'title': 'Dune', 'authorName': 'Frank Herbert', 'explicit': true},
      },
    };
    PlayerSettings.showExplicitBadge = true;
    await tester.pumpWidget(ChangeNotifierProvider<LibraryProvider>(
      create: (_) => LibraryProvider(),
      child: host(SizedBox(width: 160, height: 240, child: GridBookTile(item: item))),
    ));
    await tester.pump();
    final badge = find.byKey(const ValueKey('cover-status-badge'));
    expect(badge, findsOneWidget);
    expect(find.text('E'), findsOneWidget);
    expect(tester.getTopLeft(find.text('E')).dy, greaterThan(tester.getTopLeft(badge).dy));
  });

  test('bulk not-finished moves a Finished cover back to Reading', () {
    rememberUnfinished('1', account: 'a');
    expect(coverReadStatus(book('1', 'read')), 'reading');

    ReadStatusMemory.remember('2', 'read');
    ReadStatusMemory.remember('2', 'reading', fetched: true);
    expect(coverReadStatus(book('2', 'reading')), 'read');
    rememberUnfinished('2', account: 'a');
    expect(coverReadStatus(book('2', 'reading')), 'reading');

    ReadStatusMemory.remember('3', 'on_hold');
    rememberUnfinished('3', account: 'a');
    expect(coverReadStatus(book('3', 'read')), 'on_hold');

    ReadStatusMemory.remember('4', 'on_hold');
    expect(coverReadStatus(book('4', 'read')), 'on_hold');
    ReadStatusMemory.remember('4', 'read', fetched: true);
    rememberUnfinished('4', account: 'a');
    expect(coverReadStatus(book('4', 'read')), 'on_hold');
  });
}
