import 'dart:convert';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/providers/library_provider.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/audio_player_service.dart';
import 'package:absorb/services/download_service.dart';
import 'package:absorb/services/progress_sync_service.dart';
import 'package:absorb/stacks/status/read_status_button.dart';
import 'package:absorb/stacks/status/reading_status.dart';
import 'package:absorb/widgets/card_button_config.dart';
import 'package:absorb/widgets/card_buttons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeAuth extends AuthProvider {
  final ApiService? api;
  FakeAuth(this.api);
  @override
  ApiService? get apiService => api;
}

/// A BookOrbit server whose book 7 is On Hold; [failStatus] makes saving a
/// status fail.
class FakeServer {
  final calls = <String>[];
  bool failStatus = false;
  bool failWrites = false;
  String status = 'on_hold';
  void Function()? beforeStatusSave;

  late final api = BookOrbitApiService(
    baseUrl: 'http://orbit.test',
    token: '',
    httpClient: MockClient((req) async {
      calls.add('${req.method} ${req.url.path}');
      final isStatusRead = req.method == 'GET' && req.url.path.endsWith('/books/7');
      if (failWrites && !isStatusRead) return http.Response('{"message":"down"}', 500);
      if (req.method == 'PATCH' && req.url.path.endsWith('/status')) {
        beforeStatusSave?.call();
        if (failStatus) return http.Response('{"message":"nope"}', 500);
        status = (jsonDecode(req.body) as Map)['status'] as String;
      }
      final body = req.url.path.endsWith('/books/7')
          ? {'id': 7, 'readStatus': {'status': status}}
          : <String, dynamic>{};
      return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json'});
    }),
  );
}

Widget app(AuthProvider auth, LibraryProvider lib, Widget child) => MultiProvider(
      providers: [
        ChangeNotifierProvider<AuthProvider>.value(value: auth),
        ChangeNotifierProvider<LibraryProvider>.value(value: lib),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: Center(child: child)),
      ),
    );

Widget button() => ReadStatusCardButton(
      itemId: '7',
      duration: 3600,
      title: 'Dune',
      builder: (_, status, busy, onTap) => TextButton(
        onPressed: onTap,
        child: Text('status:${status ?? 'loading'}${busy ? ' busy' : ''}'),
      ),
    );

Future<void> pick(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

Future<void> settleToasts(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 7));
  await tester.pumpAndSettle();
}

void main() {
  late FakeServer server;
  late LibraryProvider lib;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ReadStatusMemory.clear();
    ReadStatusMemory.accountSource = () => 'a';
    server = FakeServer();
    lib = LibraryProvider();
  });

  testWidgets('loads the status and saves a new pick', (tester) async {
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();
    expect(find.text('status:on_hold'), findsOneWidget);

    await tester.tap(find.text('status:on_hold'));
    await tester.pumpAndSettle();
    await pick(tester, 'Want to Read');
    expect(server.calls, contains('PATCH /api/v1/books/7/status'));
    expect(ReadStatusMemory.of('7'), 'want_to_read');
    expect(find.text('status:want_to_read'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('picking the same status saves nothing', (tester) async {
    ReadStatusMemory.remember('7', 'reading');
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('status:reading'));
    await tester.pumpAndSettle();
    await pick(tester, 'Reading');
    expect(server.calls.where((c) => c.startsWith('PATCH')), isEmpty);
    expect(server.calls, isNot(contains('GET /api/v1/books/7')));
  });

  testWidgets('a failed save says so and keeps the old status', (tester) async {
    server.failStatus = true;
    ReadStatusMemory.remember('7', 'reading');
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('status:reading'));
    await tester.pumpAndSettle();
    await pick(tester, 'On Hold');
    expect(ReadStatusMemory.of('7'), 'reading');
    expect(find.textContaining('Failed to update'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('abandoning takes the book off Now Playing', (tester) async {
    ReadStatusMemory.remember('7', 'reading');
    await lib.addToAbsorbing('7');
    expect(lib.isOnAbsorbingList('7'), isTrue);
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('status:reading'));
    await tester.pumpAndSettle();
    await pick(tester, 'Abandoned');
    await tester.pump();
    expect(server.status, 'abandoned');
    expect(lib.isOnAbsorbingList('7'), isFalse);
    expect(find.text('Abandoned: removed from Now Playing. Tap to undo'), findsOneWidget);
    await settleToasts(tester);
    expect(server.status, 'abandoned');
  });

  testWidgets('tapping the Abandoned notice undoes it', (tester) async {
    ReadStatusMemory.remember('7', 'reading');
    await lib.addToAbsorbing('7');
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('status:reading'));
    await tester.pumpAndSettle();
    await pick(tester, 'Abandoned');
    await tester.pump();
    await tester.tap(find.text('Abandoned: removed from Now Playing. Tap to undo'));
    await tester.pumpAndSettle();
    expect(server.status, 'reading');
    expect(ReadStatusMemory.of('7'), 'reading');
    expect(lib.isOnAbsorbingList('7'), isTrue);
    expect(find.text('status:reading'), findsOneWidget);
    expect(find.text('Back on Now Playing'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('an undo that cannot be saved says so and changes nothing', (tester) async {
    ReadStatusMemory.remember('7', 'reading');
    await lib.addToAbsorbing('7');
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('status:reading'));
    await tester.pumpAndSettle();
    await pick(tester, 'Abandoned');
    await tester.pump();
    server.failStatus = true;
    await tester.tap(find.text('Abandoned: removed from Now Playing. Tap to undo'));
    await tester.pumpAndSettle();
    expect(ReadStatusMemory.of('7'), 'abandoned');
    expect(lib.isOnAbsorbingList('7'), isFalse);
    expect(find.textContaining("Couldn't undo"), findsOneWidget);
    await settleToasts(tester);
  });

  test('an undo starts the download again, and a newer pick wins over it', () async {
    final started = <String>[];
    final before = AbandonCleanup.startDownload;
    AbandonCleanup.startDownload = (_, info) async => started.add('${info.itemId}:${info.title}');
    addTearDown(() => AbandonCleanup.startDownload = before);
    final undone = <String>[];
    final cleanup = AbandonCleanup(lib, null, api: server.api, previous: 'on_hold', onUndone: undone.add);
    final download = DownloadInfo(itemId: '7', title: 'Dune');

    ReadStatusMemory.remember('7', 'reading');
    await cleanup.undo('7', server.api, 'on_hold', account: 'a', relist: false, download: download);
    expect(started, isEmpty, reason: 'the book is no longer Abandoned');
    expect(server.calls.where((c) => c.startsWith('PATCH')), isEmpty);

    ReadStatusMemory.remember('7', 'abandoned');
    await cleanup.undo('7', server.api, 'on_hold', account: 'b', relist: false, download: download);
    expect(started, isEmpty, reason: 'another account is signed in');

    await cleanup.undo('7', server.api, 'on_hold', account: 'a', relist: false, download: download);
    expect(started, ['7:Dune']);
    expect(undone, ['on_hold']);
    expect(server.status, 'on_hold');
    expect(ReadStatusMemory.of('7'), 'on_hold');
  });

  testWidgets('picking Abandoned again redoes the clean-up', (tester) async {
    ReadStatusMemory.remember('7', 'abandoned');
    await lib.addToAbsorbing('7');
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('status:abandoned'));
    await tester.pumpAndSettle();
    await pick(tester, 'Abandoned');
    await tester.pump();
    expect(lib.isOnAbsorbingList('7'), isFalse);
    await settleToasts(tester);
  });

  testWidgets('Finished asks first, then marks the book finished', (tester) async {
    ReadStatusMemory.remember('7', 'reading');
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('status:reading'));
    await tester.pumpAndSettle();
    await pick(tester, 'Finished');
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
    await tester.pumpAndSettle();
    expect(ReadStatusMemory.of('7'), 'reading');

    await tester.tap(find.text('status:reading'));
    await tester.pumpAndSettle();
    await pick(tester, 'Finished');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(ReadStatusMemory.of('7'), 'read');
    expect(find.text('status:read'), findsOneWidget);
    expect(lib.isItemFinishedByKey('7'), isTrue);
    expect(find.text('Finished! How was Dune?'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('leaving Finished from the player marks it not finished first', (tester) async {
    lib.markFinishedLocally('7', skipRefresh: true, skipAutoAdvance: true);
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('status:read'));
    await tester.pumpAndSettle();
    await pick(tester, 'On Hold');
    expect(find.byType(AlertDialog), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(lib.isItemFinishedByKey('7'), isFalse);
    expect(server.calls, contains('PATCH /api/v1/books/7/status'));
    expect(ReadStatusMemory.of('7'), 'on_hold');
    await settleToasts(tester);
  });

  testWidgets('a refused unfinish keeps the book finished', (tester) async {
    server.failWrites = true;
    lib.markFinishedLocally('7', skipRefresh: true, skipAutoAdvance: true);
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('status:read'));
    await tester.pumpAndSettle();
    await pick(tester, 'Reading');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(lib.isItemFinishedByKey('7'), isTrue);
    expect(server.calls.where((c) => c.endsWith('/status')), isEmpty);
    await settleToasts(tester);
  });

  testWidgets('a newer status drops a finish still waiting to sync', (tester) async {
    await ProgressSyncService().saveFinishedOffline('7', 3600);
    ReadStatusMemory.remember('7', 'reading');
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('status:reading'));
    await tester.pumpAndSettle();
    await pick(tester, 'On Hold');
    expect(await ProgressSyncService().hasPendingSync('7'), isFalse);
    await settleToasts(tester);
  });

  test('unsent listening progress is kept when a status changes', () async {
    await ProgressSyncService().saveLocal(itemId: '7', currentTime: 60, duration: 3600, speed: 1);
    await dropPendingFinish('7');
    expect(await ProgressSyncService().hasPendingSync('7'), isTrue);
  });

  testWidgets('a finish the server refuses is kept to sync later', (tester) async {
    server.failWrites = true;
    ReadStatusMemory.remember('7', 'reading');
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('status:reading'));
    await tester.pumpAndSettle();
    await pick(tester, 'Finished');
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.textContaining('will sync'), findsOneWidget);
    await settleToasts(tester);
  });

  testWidgets('a save that ends after an account switch stays with its account', (tester) async {
    await tester.pumpWidget(app(FakeAuth(server.api), lib, button()));
    await tester.pumpAndSettle();
    await tester.tap(find.text('status:on_hold'));
    await tester.pumpAndSettle();
    server.beforeStatusSave = () => ReadStatusMemory.accountSource = () => 'b';
    await pick(tester, 'Want to Read');
    expect(ReadStatusMemory.of('7', account: 'a'), 'want_to_read');
    expect(ReadStatusMemory.of('7', account: 'b'), isNull);
    await settleToasts(tester);
  });

  test('statuses are kept apart by account', () {
    ReadStatusMemory.remember('7', 'on_hold', account: 'a');
    expect(ReadStatusMemory.of('7', account: 'a'), 'on_hold');
    expect(ReadStatusMemory.of('7', account: 'b'), isNull);
  });

  testWidgets('a book the app counts as finished shows Finished', (tester) async {
    ReadStatusMemory.remember('7', 'reading');
    lib.markFinishedLocally('7', skipRefresh: true, skipAutoAdvance: true);
    late String? shown;
    await tester.pumpWidget(app(FakeAuth(server.api), lib, Builder(builder: (c) {
      shown = shownReadStatus(c, '7');
      return const SizedBox();
    })));
    expect(shown, 'read');
  });

  testWidgets('nothing loads without a BookOrbit server', (tester) async {
    await tester.pumpWidget(app(FakeAuth(null), lib, button()));
    await tester.pumpAndSettle();
    expect(find.text('status:loading'), findsOneWidget);
    expect(ReadStatusMemory.of('7'), isNull);
  });

  testWidgets('a status fetch that fails leaves it loading', (tester) async {
    final broken = BookOrbitApiService(
      baseUrl: 'http://orbit.test',
      token: '',
      httpClient: MockClient((_) async => http.Response('oops', 500)),
    );
    await tester.pumpWidget(app(FakeAuth(broken), lib, button()));
    await tester.pumpAndSettle();
    expect(find.text('status:loading'), findsOneWidget);
  });

  testWidgets('a new book on the same button loads its own status', (tester) async {
    ReadStatusMemory.remember('8', 'want_to_read');
    Widget forItem(String id) => ReadStatusCardButton(
          itemId: id,
          duration: 1,
          builder: (_, status, __, ___) => Text('status:$status'),
        );
    await tester.pumpWidget(app(FakeAuth(server.api), lib, forItem('8')));
    expect(find.text('status:want_to_read'), findsOneWidget);
    await tester.pumpWidget(app(FakeAuth(server.api), lib, forItem('7')));
    await tester.pumpAndSettle();
    expect(find.text('status:on_hold'), findsOneWidget);
  });

  testWidgets('book details: Finished and leaving Finished go through their own steps', (tester) async {
    final steps = <String>[];
    var unfinishOk = true;
    final results = <String?>[];
    Future<void> open(String current) async {
      await tester.pumpWidget(app(FakeAuth(server.api), lib, Builder(
        builder: (c) => TextButton(
          onPressed: () async => results.add(await chooseReadStatus(
            c,
            current,
            markFinished: () async => steps.add('finish'),
            markNotFinished: () async {
              steps.add('unfinish');
              return unfinishOk;
            },
          )),
          child: const Text('open'),
        ),
      )));
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await open('reading');
    await pick(tester, 'Finished');
    await open('read');
    await pick(tester, 'Reading');
    await open('read');
    await pick(tester, 'On Hold');
    unfinishOk = false;
    await open('read');
    await pick(tester, 'On Hold');
    await open('reading');
    await pick(tester, 'Want to Read');
    await open('read');
    await pick(tester, 'Skimmed');
    await open('skimmed');
    await pick(tester, 'Finished');

    expect(steps, ['finish', 'unfinish', 'unfinish', 'unfinish', 'finish']);
    expect(results, [null, 'reading', 'on_hold', null, 'want_to_read', 'skimmed', null]);
  });

  group('player button', () {
    CardActionDelegate delegate(BuildContext c, {String? episodeId}) => CardActionDelegate(
          context: c,
          player: AudioPlayerService(),
          item: const {'id': '7'},
          itemId: '7',
          episodeId: episodeId,
          title: 'The Mime Order',
          duration: 3600,
          effectiveDuration: 3600,
          chapters: const [],
          isActive: false,
          isPlaybackActive: false,
          isCastingThis: false,
          speedAdjustedTime: false,
          savedSpeed: 1,
          visibleCount: 4,
          buttonOrder: const ['readstatus', 'chapters'],
          removeFromAbsorbing: () {},
          onReorder: (_, __) {},
        );

    testWidgets('shows the status and its More menu entry', (tester) async {
      ReadStatusMemory.remember('7', 'on_hold');
      await tester.pumpWidget(app(FakeAuth(server.api), lib, Builder(builder: (c) {
        final d = delegate(c);
        final tt = Theme.of(c).textTheme;
        return SizedBox(
          width: 300,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            d.buildCardButton('readstatus', Colors.teal, tt),
            SizedBox(height: 90, child: d.buildMoreMenuItem('readstatus', Colors.teal, tt, c)),
          ]),
        );
      })));
      await tester.pumpAndSettle();
      expect(find.text('On Hold'), findsOneWidget);
      expect(find.text('Reading status: On Hold'), findsOneWidget);
      expect(localizedCardButtonLabel(AppLocalizations.of(tester.element(find.text('On Hold')))!,
          buttonDefById('readstatus')!), 'Reading status');
    });

    testWidgets('the More menu entry opens the status list', (tester) async {
      await tester.pumpWidget(app(FakeAuth(server.api), lib, Builder(builder: (c) {
        final tt = Theme.of(c).textTheme;
        return TextButton(
          onPressed: () => showModalBottomSheet<void>(
            context: c,
            builder: (ctx) => SizedBox(
              height: 90,
              width: 120,
              child: delegate(c).buildMoreMenuItem('readstatus', Colors.teal, tt, ctx),
            ),
          ),
          child: const Text('more'),
        );
      })));
      await tester.tap(find.text('more'));
      await tester.pumpAndSettle();
      expect(find.text('Reading status'), findsOneWidget);
      await tester.tap(find.text('Reading status'));
      await tester.pumpAndSettle();
      expect(find.text('Not Interested'), findsOneWidget);
      final onHold = find.byKey(const ValueKey('read-status-option-on_hold'));
      expect(find.descendant(of: onHold, matching: find.byIcon(Icons.check_rounded)), findsOneWidget);
      await pick(tester, 'Unread');
      expect(server.status, 'unread');
    });
  });
}
