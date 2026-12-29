import 'package:absorb/services/book_requests.dart';
import 'package:absorb/stacks/requests/release_check.dart';
import 'package:absorb/stacks/requests/stacks_request_row.dart';
import 'package:absorb/stacks/site_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

BookRequest req(int id, {String kind = 'ebook', String status = 'approved', int? companion, String? tracking, bool auto = false,
        String? released, int userId = 1, String? narrator, String? series, num? number}) =>
    BookRequest({
      'id': id,
      'userId': userId,
      'title': 'The Salt Road',
      'authors': ['Ada Lin'],
      'mediaKind': kind,
      'status': status,
      'companionRequestId': companion,
      'trackingStatus': tracking,
      'trackingStatusAuto': auto,
      'publishedDate': released,
      'narrator': narrator,
      'seriesName': series,
      'seriesIndex': number,
      'createdAt': '2026-12-01T10:00:00Z',
    });

Widget host(Widget child) => MaterialApp(home: Scaffold(body: child));

StacksRequestRow row(List<BookRequest> halves, {bool editable = true, void Function(BookRequest, String?)? onTrack, void Function(BookRequest)? onCheck}) =>
    StacksRequestRow(
      halves: halves,
      cover: (r, w, h) => SizedBox(width: w, height: h),
      requested: '2 days ago',
      requester: null,
      automaticDownloads: false,
      statusLabel: (s) => s == 'available' ? 'Available' : s,
      statusColor: (_) => Colors.green,
      outcome: (r) => r.status == 'available' ? 'Added to Books' : r.status,
      canTrack: (_) => editable,
      onTrack: onTrack ?? (_, __) {},
      onCheckRelease: onCheck ?? (_) {},
      onOpen: (_) {},
      busy: const {},
      step: (_) => null,
    );

void main() {
  test('folds an e-book and audiobook asked for together into one row, e-book first', () {
    final rows = stacksPairRows([req(1, kind: 'audiobook', companion: 2), req(3), req(2, companion: 1)]);
    expect(rows.map((r) => r.map((h) => h.id).toList()), [
      [2, 1],
      [3],
    ]);
  });

  testWidgets('names the narrator asked for, and nobody when anyone will do', (tester) async {
    await tester.pumpWidget(host(row([req(1), req(2, kind: 'audiobook', narrator: 'Theo Marlowe')])));
    expect(find.text('Theo Marlowe'), findsOneWidget);
    expect(find.byIcon(LucideIcons.mic), findsOneWidget);
    await tester.pumpWidget(host(row([req(2, kind: 'audiobook')])));
    expect(find.byIcon(LucideIcons.mic), findsNothing);
  });

  testWidgets('names the series and number under the title, and nothing for a standalone book', (tester) async {
    await tester.pumpWidget(host(row([req(1, series: 'The Expanse', number: 6.5), req(2, kind: 'audiobook', series: 'The Expanse', number: 6.5)])));
    expect(find.text('The Expanse #6.5'), findsOneWidget);
    await tester.pumpWidget(host(row([req(1)])));
    expect(find.textContaining('#'), findsNothing);
  });

  test('writes whole numbers plainly and leaves out an unknown one', () {
    expect(req(1, series: 'The Expanse', number: 9.0).seriesLine, 'The Expanse #9');
    expect(req(1, series: 'The Expanse').seriesLine, 'The Expanse');
    expect(req(1).seriesLine, isNull);
  });

  test('shows the tracking status only while a request is waiting', () {
    expect(stacksShowsTracking('approved', false), isTrue);
    expect(stacksShowsTracking('failed', false), isTrue);
    expect(stacksShowsTracking('failed', true), isFalse);
    expect(stacksShowsTracking('available', false), isFalse);
  });

  test('lets the requester, the fulfiller and managers change tracking, never on an available book', () {
    expect(stacksCanTrack(req(1), userId: '1', canManage: false, canSelfFulfil: false), isTrue);
    expect(stacksCanTrack(req(1), userId: '2', canManage: false, canSelfFulfil: false), isFalse);
    expect(stacksCanTrack(req(1), userId: '2', canManage: true, canSelfFulfil: false), isTrue);
    expect(stacksCanTrack(req(1, status: 'available'), userId: '1', canManage: true, canSelfFulfil: false), isFalse);
  });

  testWidgets('a pair shows a status and release date for each format', (tester) async {
    await tester.pumpWidget(host(row([
      req(1, tracking: 'not_yet_released', auto: true, released: '2027-03-04'),
      req(2, kind: 'audiobook', status: 'available'),
    ])));
    expect(find.text('Both formats'), findsOneWidget);
    expect(find.text('Not Yet Released'), findsOneWidget);
    expect(find.byIcon(SiteIcons.sparkles), findsOneWidget);
    expect(find.text('Available'), findsOneWidget);
    expect(find.text('Added to Books'), findsOneWidget);
    expect(find.text('Released Mar 4, 2027'), findsOneWidget);
    expect(find.text('Released N/A'), findsOneWidget);
  });

  testWidgets('picking a tracking status hands it on', (tester) async {
    String? picked = 'unset';
    await tester.pumpWidget(host(row([req(1, tracking: null)], onTrack: (_, choice) => picked = choice)));
    expect(find.text('None'), findsOneWidget);
    await tester.tap(find.text('None'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Missing').last);
    await tester.pumpAndSettle();
    expect(picked, 'missing');
  });

  testWidgets('someone who cannot change it just sees the status', (tester) async {
    await tester.pumpWidget(host(row([req(1, tracking: 'grabbed')], editable: false)));
    expect(find.text('Grabbed'), findsOneWidget);
    expect(find.byIcon(SiteIcons.chevronDown), findsNothing);
  });

  BookRequest checked(List<Map<String, Object?>> sites, {String? released}) => BookRequest({
        ...req(1, tracking: 'check_failed', auto: true, released: released).raw,
        'releaseCheck': {'checkedAt': '2026-12-29T12:00:00Z', 'sites': sites},
      });
  final refused = {
    'provider': 'amazon',
    'label': 'Amazon',
    'result': 'failed',
    'outcome': 'failed',
    'problem': {'reason': 'refused', 'httpStatus': 503},
  };

  testWidgets("a request that couldn't be checked says so and can be checked again", (tester) async {
    BookRequest? asked;
    await tester.pumpWidget(host(row([checked([refused])], onCheck: (r) => asked = r)));
    expect(find.text("Couldn't Check"), findsOneWidget);
    await tester.tap(find.byIcon(SiteIcons.refreshCw));
    expect(asked?.id, 1);
  });

  testWidgets('no check button with a date, without permission, or on an older server', (tester) async {
    for (final widget in [
      row([checked(const [], released: '2026-08-04')]),
      row([checked([refused])], editable: false),
      row([req(1, tracking: 'format_not_available', auto: true)]),
    ]) {
      await tester.pumpWidget(host(widget));
      expect(find.byIcon(SiteIcons.refreshCw), findsNothing);
    }
  });

  test('sums a check up in one line', () {
    final found = {'provider': 'itunes', 'label': 'Apple Books', 'result': 'found', 'date': '2026-08-04'};
    final missing = {'provider': 'google', 'label': 'Google Books', 'result': 'not_found'};
    expect(checked([refused, found], released: '2026-08-04').releaseCheckMessage, 'Release date: Aug 4, 2026');
    expect(checked([refused, missing]).releaseCheckMessage, 'Amazon: refused (503)');
    expect(checked([missing]).releaseCheckMessage, 'No site lists this format');
    expect(checked(const []).releaseCheckMessage, 'No book sites are on');
  });

  testWidgets('lists what each site said', (tester) async {
    await tester.pumpWidget(host(ReleaseCheckAnswers(
        request: checked([
      refused,
      {'provider': 'google', 'label': 'Google Books', 'result': 'no_date'},
    ]))));
    expect(find.text('Amazon: refused (503)'), findsOneWidget);
    expect(find.text('Google Books: no date'), findsOneWidget);
  });
}
