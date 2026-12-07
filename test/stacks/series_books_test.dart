import 'dart:async';

import 'package:absorb/stacks/series/series_books.dart';
import 'package:absorb/stacks/series/series_books_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'series_fixture.dart';

Future<void> pumpPopup(WidgetTester tester, FakeSeriesClient client, {List<int>? opened, VoidCallback? onRequested}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SeriesBooksPopup(client: client, name: 'The Bone Season', author: 'Samantha Shannon', onOpenBook: opened?.add, onRequested: onRequested),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  test('parses the series answer', () {
    final r = SeriesBooksResult.fromJson(boneSeason());
    expect(r.books, hasLength(6));
    expect(r.missing.map((b) => b.key), ['c', 'e', 'f']);
    expect(r.books[2].partlyLabel(r.formats), 'Missing Audiobook');
    expect(r.books[4].partlyLabel(r.formats), isNull);
    expect(r.books[0].numberLabel, 'Book 1');
    expect(r.books[5].dateLine, 'Coming Sep 14, 2027');
    expect(r.hasComingSoon, isTrue);
    expect(formatList(['E-book', 'Audiobook']), 'E-book and Audiobook');
  });

  testWidgets('lists every book with where it stands', (tester) async {
    await pumpPopup(tester, FakeSeriesClient(boneSeason()));
    expect(find.text('The Bone Season'), findsNWidgets(2));
    expect(find.text('In library'), findsNWidgets(2));
    expect(find.text('Requested'), findsOneWidget);
    expect(find.text('Request'), findsNWidgets(3));
    expect(find.text('Missing Audiobook'), findsOneWidget);
    expect(find.text('Coming soon'), findsOneWidget);
    expect(find.text('Request all missing (3)'), findsOneWidget);
    expect(find.text('Requests are for: E-book and Audiobook'), findsOneWidget);
    expect(find.text('Follow'), findsOneWidget);
  });

  testWidgets('Request asks for one book and reloads', (tester) async {
    final client = FakeSeriesClient(boneSeason());
    await pumpPopup(tester, client);
    await tester.tap(find.text('Request').first);
    await tester.pumpAndSettle();
    expect(client.requests, [
      ['c']
    ]);
    expect(find.text('Requested The Song Rising'), findsOneWidget);
    expect(find.text('Request all missing (2)'), findsOneWidget);
  });

  testWidgets('Request all missing asks for the rest', (tester) async {
    final client = FakeSeriesClient(boneSeason());
    await pumpPopup(tester, client);
    await tester.tap(find.text('Request all missing (3)'));
    await tester.pumpAndSettle();
    expect(client.requests, [
      ['c', 'e', 'f']
    ]);
    expect(find.text('You have every book in this series, or have requested it.'), findsOneWidget);
    expect(find.textContaining('Request all'), findsNothing);
  });

  testWidgets('no Request buttons without request access', (tester) async {
    await pumpPopup(tester, FakeSeriesClient(boneSeason(), canRequestValue: false));
    expect(find.text('Request'), findsNothing);
    expect(find.textContaining('Request all'), findsNothing);
  });

  testWidgets('Follow toggles', (tester) async {
    final client = FakeSeriesClient(boneSeason());
    await pumpPopup(tester, client);
    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(client.followId, 55);
    expect(find.text('Following'), findsOneWidget);
    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    expect(client.followId, isNull);
  });

  testWidgets('In library opens the book', (tester) async {
    final opened = <int>[];
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      return Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => showSeriesBooksPopup(context,
                client: FakeSeriesClient(boneSeason()), name: 'The Bone Season', onOpenBook: opened.add),
            child: const Text('open'),
          ),
        ),
      );
    })));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('In library').first);
    await tester.pumpAndSettle();
    expect(opened, [101]);
    expect(find.byType(SeriesBooksPopup), findsNothing);
  });

  testWidgets('offer opens only when a book is missing', (tester) async {
    final done = boneSeason();
    for (final b in done['books'] as List) {
      b['status'] = 'owned';
    }
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      ctx = context;
      return const Scaffold();
    })));
    await offerSeriesBooks(ctx, client: FakeSeriesClient(done), name: 'The Bone Season');
    await tester.pumpAndSettle();
    expect(find.byType(SeriesBooksPopup), findsNothing);

    offerSeriesBooks(ctx, client: FakeSeriesClient(boneSeason()), name: 'The Bone Season');
    await tester.pumpAndSettle();
    expect(find.text('More books in The Bone Season'), findsOneWidget);
    expect(find.text('This book is part of a series. Want the others too?'), findsOneWidget);
  });

  testWidgets('offer stays quiet without request access', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      ctx = context;
      return const Scaffold();
    })));
    final client = FakeSeriesClient(boneSeason(), canRequestValue: false);
    await offerSeriesBooks(ctx, client: client, name: 'The Bone Season');
    await tester.pumpAndSettle();
    expect(find.byType(SeriesBooksPopup), findsNothing);
    expect(client.loads, 0);
  });

  testWidgets('a failed refresh after requesting keeps the book requested', (tester) async {
    final client = FakeSeriesClient(boneSeason())..failLoadsAfterRequest = true;
    var told = 0;
    await pumpPopup(tester, client, onRequested: () => told++);
    await tester.tap(find.text('Request').first);
    await tester.pumpAndSettle();
    expect(told, 1);
    expect(find.text('Requested'), findsNWidgets(2));
    expect(find.text('Request'), findsNWidgets(2));
    expect(find.byKey(const Key('series-refresh-retry')), findsOneWidget);
    client.failLoadsAfterRequest = false;
    await tester.tap(find.byKey(const Key('series-refresh-retry')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('series-refresh-retry')), findsNothing);
    expect(client.requests, hasLength(1));
  });

  testWidgets('a failed lookup offers Try again', (tester) async {
    final client = BrokenLoad(boneSeason());
    await pumpPopup(tester, client);
    expect(find.text('Could not look up this series. Try again in a moment.'), findsOneWidget);
    client.broken = false;
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(find.text('Request all missing (3)'), findsOneWidget);
  });

  testWidgets('says when no book sites are on', (tester) async {
    await pumpPopup(
        tester, FakeSeriesClient({'seriesName': 'X', 'books': [], 'sources': {'hardcover': false, 'audible': false}}));
    expect(find.textContaining('No book sites are turned on'), findsOneWidget);
  });

  testWidgets('says when no book site lists the series', (tester) async {
    await pumpPopup(tester, FakeSeriesClient({'seriesName': 'X', 'books': []}));
    expect(find.text('The book sites did not list any books for this series.'), findsOneWidget);
  });

  testWidgets('warns when a book site did not answer', (tester) async {
    await pumpPopup(tester, FakeSeriesClient(boneSeason()..['failedSources'] = ['audible']));
    expect(find.text('Some book sites did not answer, so this list may be missing books.'), findsOneWidget);
  });

  testWidgets('failed request and follow say so', (tester) async {
    await pumpPopup(tester, BrokenActions(boneSeason()));
    await tester.tap(find.text('Request').first);
    await tester.pumpAndSettle();
    expect(find.text('Could not request that. Try again in a moment.'), findsOneWidget);
    ScaffoldMessenger.of(tester.element(find.byType(SeriesBooksPopup))).clearSnackBars();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't change that. Try again in a moment."), findsOneWidget);
  });

  testWidgets('a slow older lookup does not undo a newer request', (tester) async {
    final client = HeldLoad(boneSeason())..failLoadsAfterRequest = true;
    await pumpPopup(tester, client);
    await tester.tap(find.text('Request').first);
    await tester.pumpAndSettle();
    client.failLoadsAfterRequest = false;
    final stale = SeriesBooksResult.fromJson(boneSeason());
    client.hold = Completer<SeriesBooksResult>();
    await tester.tap(find.byKey(const Key('series-refresh-retry')));
    await tester.pump();
    final held = client.hold!;
    client.hold = null;
    await tester.tap(find.text('Request').first);
    await tester.pumpAndSettle();
    expect(find.text('Requested'), findsNWidgets(3));
    held.complete(stale);
    await tester.pumpAndSettle();
    expect(find.text('Requested'), findsNWidgets(3));
  });
}

class HeldLoad extends FakeSeriesClient {
  Completer<SeriesBooksResult>? hold;
  HeldLoad(super.data);
  @override
  Future<SeriesBooksResult> load(String name, String? author) {
    final h = hold;
    if (h != null) return h.future;
    return super.load(name, author);
  }
}

class BrokenLoad extends FakeSeriesClient {
  bool broken = true;
  BrokenLoad(super.data);
  @override
  Future<SeriesBooksResult> load(String name, String? author) async {
    if (broken) throw Exception('offline');
    return super.load(name, author);
  }
}

class BrokenActions extends FakeSeriesClient {
  BrokenActions(super.data);
  @override
  Future<({List<String> requested, List<String> failed})> request(String name, String? author, List<String> keys) async =>
      throw Exception('offline');
  @override
  Future<int> follow(String name, int? seriesId) async => throw Exception('offline');
}