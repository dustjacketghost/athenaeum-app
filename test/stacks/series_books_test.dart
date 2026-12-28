import 'dart:async';

import 'package:absorb/stacks/series/series_books.dart';
import 'package:absorb/stacks/series/series_books_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'series_fixture.dart';

Future<void> pumpPopup(WidgetTester tester, FakeSeriesClient client, 
    {List<int>? opened,
    VoidCallback? onRequested,
    bool prompted = false,
    SeriesTarget target = const SeriesTarget(name: 'The Bone Season', author: 'Samantha Shannon')}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 2;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SeriesBooksPopup(client: client, target: target, prompted: prompted, onOpenBook: opened?.add, onRequested: onRequested),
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
    expect(formatList(['Ebook', 'Audiobook']), 'Ebook and Audiobook');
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
    expect(find.text('Requests are for: Ebook and Audiobook'), findsOneWidget);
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
    expect(client.followed?.id, 55);
    expect(find.text('Following'), findsOneWidget);
    await tester.tap(find.text('Following'));
    await tester.pumpAndSettle();
    expect(client.followed, isNull);
  });

  testWidgets('offers the books before the requested one on their own button', (tester) async {
    final data = boneSeason();
    (data['books'] as List)
      ..[1] = book('b', 'The Mime Order', 2)
      ..[2] = book('c', 'The Song Rising', 3)
      ..insert(0, book('p', 'The Pale Dreamer', 0.5));
    final client = FakeSeriesClient(data);
    await pumpPopup(tester, client,
        prompted: true, target: const SeriesTarget(name: 'The Bone Season', title: 'The Mask Falling'));
    expect(find.text('Request all missing (5)'), findsOneWidget);
    await tester.tap(find.text('Request earlier books (3)'));
    await tester.pumpAndSettle();
    expect(client.requests, [
      ['p', 'b', 'c']
    ]);
    expect(find.textContaining('Request earlier'), findsNothing);
    expect(find.text('Request all missing (2)'), findsOneWidget);
  });

  testWidgets('one button when only earlier books are missing', (tester) async {
    final data = boneSeason()..['books'] = [book('a', 'One', 1), book('b', 'Two', 2, status: 'requested', requestId: 3)];
    await pumpPopup(tester, FakeSeriesClient(data),
        prompted: true, target: const SeriesTarget(name: 'The Bone Season', title: 'Two'));
    expect(find.text('Request earlier books (1)'), findsOneWidget);
    expect(find.textContaining('Request all'), findsNothing);
  });

  testWidgets('for the first book, offers the rest, leaving out its own other format', (tester) async {
    final data = boneSeason()
      ..['books'] = [
        book('a', 'One', 1, missingFormats: ['ebook'], requestId: 3),
        book('b', 'Two', 2),
      ];
    await pumpPopup(tester, FakeSeriesClient(data),
        prompted: true, target: const SeriesTarget(name: 'The Bone Season', title: 'One'));
    expect(find.text('Request the rest (1)'), findsOneWidget);
  });

  testWidgets('auto-request follows the series with its site ids, and off keeps the follow', (tester) async {
    final data = boneSeason()
      ..['siteIds'] = {
        'hardcoverIds': ['bone-season'],
        'audibleAsins': ['B0BONE'],
      };
    final client = FakeSeriesClient(data);
    await pumpPopup(tester, client);
    await tester.tap(find.text('Auto-request'));
    await tester.pumpAndSettle();
    final sent = client.follows.single;
    expect((sent.seriesId, sent.autoRequest, sent.target.author), (12, true, 'Samantha Shannon'));
    expect(sent.target.hardcoverIds, ['bone-season']);
    expect(sent.target.audibleAsins, ['B0BONE']);
    expect(find.text('Following'), findsOneWidget);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(client.followed?.autoRequest, isFalse);
    expect(find.text('Following'), findsOneWidget);
    expect(find.text('Auto-request'), findsOneWidget);
  });

  testWidgets('the switch is locked on when the setting covers every followed series', (tester) async {
    await pumpPopup(tester,
        FakeSeriesClient(boneSeason()..['autoRequestsAllSeries'] = true, followed: const SeriesFollow(3)));
    final toggle = tester.widget<Switch>(find.byType(Switch));
    expect((toggle.value, toggle.onChanged), (true, null));
  });

  testWidgets('offers following after the first book, but passes over later books when asked', (tester) async {
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      ctx = context;
      return const Scaffold();
    })));
    final data = boneSeason()..['follow'] = {'id': 3};
    (data['books'] as List)[1] = book('b', 'The Mime Order', 2);
    unawaited(offerSeriesBooks(ctx,
        client: FakeSeriesClient(data),
        target: const SeriesTarget(name: 'The Bone Season', title: 'The Mask Falling'),
        onlyEarlier: true));
    await tester.pumpAndSettle();
    expect(find.byType(SeriesBooksPopup), findsOneWidget);
    Navigator.of(ctx).pop();
    await tester.pumpAndSettle();

    data['books'] = [book('d', 'The Bone Season', 1, status: 'requested', requestId: 7)];
    const first = SeriesTarget(name: 'The Bone Season', title: 'The Bone Season');
    await offerSeriesBooks(ctx, client: FakeSeriesClient(data), target: first);
    await tester.pumpAndSettle();
    expect(find.byType(SeriesBooksPopup), findsNothing);

    unawaited(offerSeriesBooks(ctx, client: FakeSeriesClient(data..['follow'] = null), target: first));
    await tester.pumpAndSettle();
    expect(find.byType(SeriesBooksPopup), findsOneWidget);
  });

  testWidgets('In library opens the book', (tester) async {
    final opened = <int>[];
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (context) {
      return Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => showSeriesBooksPopup(context,
                client: FakeSeriesClient(boneSeason()), target: const SeriesTarget(name: 'The Bone Season'), onOpenBook: opened.add),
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
    await offerSeriesBooks(ctx, client: FakeSeriesClient(done), target: const SeriesTarget(name: 'The Bone Season'));
    await tester.pumpAndSettle();
    expect(find.byType(SeriesBooksPopup), findsNothing);

    offerSeriesBooks(ctx, client: FakeSeriesClient(boneSeason()), target: const SeriesTarget(name: 'The Bone Season'));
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
    await offerSeriesBooks(ctx, client: client, target: const SeriesTarget(name: 'The Bone Season'));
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
    expect(find.text("Couldn't look up this series. Try again in a moment."), findsOneWidget);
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
    expect(find.text("Couldn't request that. Try again in a moment."), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
    await tester.tap(find.text('Follow'));
    await tester.pumpAndSettle();
    expect(find.text("Couldn't change that. Try again in a moment."), findsOneWidget);
    await tester.pumpAndSettle(const Duration(seconds: 5));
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
  Future<SeriesBooksResult> load(SeriesTarget target) {
    final h = hold;
    if (h != null) return h.future;
    return super.load(target);
  }
}

class BrokenLoad extends FakeSeriesClient {
  bool broken = true;
  BrokenLoad(super.data);
  @override
  Future<SeriesBooksResult> load(SeriesTarget target) async {
    if (broken) throw Exception('offline');
    return super.load(target);
  }
}

class BrokenActions extends FakeSeriesClient {
  BrokenActions(super.data);
  @override
  Future<({List<String> requested, List<String> failed})> request(SeriesTarget target, List<String> keys) async =>
      throw Exception('offline');
  @override
  Future<SeriesFollow> follow(SeriesTarget target, {int? seriesId, bool autoRequest = false}) async => throw Exception('offline');
}