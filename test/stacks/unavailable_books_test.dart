import 'dart:async';
import 'dart:convert';

import 'package:absorb/l10n/app_localizations.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/services/server_notifications.dart';
import 'package:absorb/services/socket_service.dart';
import 'package:absorb/stacks/notifications/unavailable_books.dart';
import 'package:absorb/stacks/notifications/unavailable_books_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

/// The server's word on some books, and what it was asked to remove.
class _Server {
  final Map<int, Map<String, dynamic>> books;
  final onDisk = <int>{};
  final removed = <List<dynamic>>[];
  final looked = <String?>[];
  bool down = false;
  bool downAfterRemoving = false;
  Completer<void>? hold;
  _Server(List<Map<String, dynamic>> books) : books = {for (final b in books) b['id'] as int: b};

  late final api = BookOrbitApiService(
    baseUrl: 'http://orbit.test',
    token: '',
    httpClient: MockClient((req) async {
      await hold?.future;
      return _answer(req);
    }),
  );

  http.Response _json(Object body) =>
      http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'});

  http.Response _answer(http.Request req) {
    if (down) return http.Response('{}', 500);
    switch (req.url.path) {
      case '/api/v1/maintenance/unavailable-books':
        looked.add(req.url.queryParameters['ids']);
        final ids = req.url.queryParameters['ids']!.split(',').map(int.parse);
        return _json({
          'items': [
            for (final id in ids)
              if (books[id] != null) books[id],
          ],
        });
      case '/api/v1/maintenance/missing-resources/books/clean':
        final ids = (jsonDecode(req.body) as Map)['bookIds'] as List;
        removed.add(ids);
        final gone = ids.where((id) => !onDisk.contains(id)).toList();
        gone.forEach(books.remove);
        if (downAfterRemoving) down = true;
        return _json({'cleaned': gone.length, 'stillOnDisk': ids.length - gone.length});
    }
    return http.Response('{}', 404);
  }
}

Map<String, dynamic> _book(int id, String title, {bool missing = true, bool canRemove = true}) => {
  'id': id,
  'title': title,
  'authors': ['Ann Author'],
  'libraryId': 3,
  'libraryName': 'Fiction',
  'formats': ['epub'],
  'missing': missing,
  'canRemove': canRemove,
};

const _refs = <UnavailableBookRef>[(id: 1, title: 'Paper Harbor'), (id: 2, title: 'Midnight Post')];

Future<List<int>> _show(WidgetTester tester, _Server server, {List<UnavailableBookRef> books = _refs}) async {
  final opened = <int>[];
  await tester.pumpWidget(
    MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                UnavailableBooksSheet.show(context, api: server.api, books: books, onOpenBook: opened.add),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await _settle(tester);
  return opened;
}

/// Covers never load here, so the page is never quite still.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 10; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

/// Lets a toast run out, so no timer is left behind.
Future<void> _toastGone(WidgetTester tester) => tester.pump(const Duration(seconds: 10));

void main() {
  group('the notification', () {
    ServerNotification note(Map<String, dynamic> meta, {String type = 'books_unavailable'}) =>
        ServerNotification(id: 1, type: type, title: 'Book unavailable', actionUrl: '/library/3', meta: meta);

    test('opens the list when it names its books', () {
      final n = note({
        'count': 2,
        'books': [
          {'id': 1, 'title': 'Paper Harbor'},
          {'id': 'x', 'title': 'Not a book'},
          {'id': 2, 'title': 'Midnight Post'},
        ],
      });
      expect(n.link?.kind, NotificationLinkKind.unavailableBooks);
      expect(n.unavailableBooks, _refs);
    });

    test('goes nowhere when it only has a count', () {
      expect(note({'libraryId': 3, 'count': 1}).link, isNull);
    });

    test('of another kind is not taken for one', () {
      final books = [
        {'id': 1, 'title': 'Paper Harbor'},
      ];
      expect(note({'books': books}, type: 'books_restored').link, isNull);
    });
  });

  testWidgets('shows how each book is doing', (tester) async {
    final server = _Server([_book(1, 'Paper Harbor'), _book(2, 'Midnight Post', missing: false, canRemove: false)]);
    await _show(tester, server, books: const [..._refs, (id: 3, title: 'Salt and Starlight')]);
    expect(server.looked, ['1,2,3']);
    expect(find.text('Ann Author · Fiction · EPUB'), findsNWidgets(2));
    expect(find.text('Missing from disk'), findsOneWidget);
    expect(find.text('Back in your library'), findsOneWidget);
    expect(find.text('Salt and Starlight'), findsOneWidget);
    expect(find.text('No longer in your library'), findsOneWidget);
    expect(find.byTooltip('Remove from library'), findsOneWidget);
    expect(find.textContaining('Remove all'), findsNothing);
  });

  testWidgets('a tap opens the book', (tester) async {
    final opened = await _show(tester, _Server([_book(1, 'Paper Harbor')]));
    await tester.tap(find.text('Midnight Post'));
    await _settle(tester);
    expect(opened, isEmpty);
    await tester.tap(find.text('Paper Harbor'));
    await _settle(tester);
    expect(opened, [1]);
    expect(find.byType(UnavailableBooksSheet), findsNothing);
  });

  testWidgets('removes a book only after asking', (tester) async {
    final server = _Server([_book(1, 'Paper Harbor'), _book(2, 'Midnight Post')]);
    await _show(tester, server);
    await tester.tap(find.byTooltip('Remove from library').first);
    await _settle(tester);
    expect(find.text('Remove Paper Harbor?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await _settle(tester);
    expect(server.removed, isEmpty);

    await tester.tap(find.byTooltip('Remove from library').first);
    await _settle(tester);
    await tester.tap(find.text('Remove'));
    await _settle(tester);
    expect(server.removed, [
      [1],
    ]);
    expect(find.text('No longer in your library'), findsOneWidget);
    expect(find.text('Missing from disk'), findsOneWidget);
    await _toastGone(tester);
  });

  testWidgets('removes all at once, keeping one that is back', (tester) async {
    final server = _Server([_book(1, 'Paper Harbor'), _book(2, 'Midnight Post')])..onDisk.add(2);
    await _show(tester, server);
    await tester.tap(find.text('Remove all 2'));
    await _settle(tester);
    await tester.tap(find.text('Remove'));
    await _settle(tester);
    expect(server.removed, [
      [1, 2],
    ]);
    expect(find.text('1 book found on disk again, so kept.'), findsOneWidget);
    await _toastGone(tester);
  });

  testWidgets('does not offer a removed book when the next look fails', (tester) async {
    final forgotten = <String>[];
    void listen(Map<String, dynamic> item) => forgotten.add('${item['id']}');
    SocketService().addItemRemovedListener(listen);
    addTearDown(() => SocketService().removeItemRemovedListener(listen));
    final server = _Server([_book(1, 'Paper Harbor'), _book(2, 'Midnight Post')])..downAfterRemoving = true;
    await _show(tester, server);
    await tester.tap(find.byTooltip('Remove from library').first);
    await _settle(tester);
    await tester.tap(find.text('Remove'));
    await _settle(tester);
    expect(find.text('These books did not load.'), findsOneWidget);
    expect(find.text('Paper Harbor'), findsNothing);
    expect(forgotten, isEmpty);

    server.down = false;
    final answer = server.hold = Completer<void>();
    await tester.tap(find.text('Retry'));
    await _settle(tester);
    expect(find.text('Paper Harbor'), findsNothing);
    answer.complete();
    await _settle(tester);
    expect(find.text('No longer in your library'), findsOneWidget);
    expect(forgotten, ['1']);
    await _toastGone(tester);
  });

  testWidgets('says when the list did not load, and tries again', (tester) async {
    final server = _Server([_book(1, 'Paper Harbor')])..down = true;
    await _show(tester, server);
    expect(find.text('These books did not load.'), findsOneWidget);
    server.down = false;
    await tester.tap(find.text('Retry'));
    await _settle(tester);
    expect(find.text('Paper Harbor'), findsOneWidget);
  });
}
