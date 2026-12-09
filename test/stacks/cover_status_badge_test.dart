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

  testWidgets('the badge shows in the status color and follows changes', (tester) async {
    await tester.pumpWidget(host(CoverStatusBadge(item: book('1', 'want_to_read'))));
    final badge = find.byKey(const ValueKey('cover-status-badge'));
    expect(badge, findsOneWidget);
    Color fill() => ((tester.widget<Container>(badge).decoration as BoxDecoration).color!).withValues(alpha: 1);
    expect(fill(), readStatusColor('want_to_read'));
    expect(find.bySemanticsLabel('Reading status: Want to Read'), findsOneWidget);

    ReadStatusMemory.remember('1', 'read');
    await tester.pump();
    expect(fill(), readStatusColor('read'));

    ReadStatusMemory.remember('1', 'unread');
    await tester.pump();
    expect(badge, findsNothing);
  });

  testWidgets('the setting hides the badge', (tester) async {
    PlayerSettings.showStatusBadge = false;
    await tester.pumpWidget(host(CoverStatusBadge(item: book('1', 'reading'))));
    expect(find.byKey(const ValueKey('cover-status-badge')), findsNothing);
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
}
