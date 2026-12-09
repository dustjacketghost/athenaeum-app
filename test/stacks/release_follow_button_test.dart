import 'dart:convert';

import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/releases/release_follow_button.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

class _FakeFollows implements ReleaseFollowClient {
  bool canUse;
  final Map<String, int> followed;
  final calls = <String>[];
  bool fail = false;
  int _next = 50;

  _FakeFollows({this.canUse = true, Map<String, int>? followed}) : followed = followed ?? {};

  @override
  Future<bool> allowed() async => canUse;
  @override
  Future<int?> find(String kind, String name) async => followed['$kind:$name'];
  @override
  Future<int> follow(String kind, String name, {int? authorId, int? seriesId}) async {
    calls.add('follow $kind $name author=$authorId series=$seriesId');
    if (fail) throw Exception('offline');
    return followed['$kind:$name'] = _next++;
  }

  @override
  Future<void> unfollow(int followId) async {
    calls.add('unfollow $followId');
    followed.removeWhere((_, id) => id == followId);
  }
}

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: Center(child: child)));

void main() {
  testWidgets('follows an author and shows Following', (tester) async {
    final fake = _FakeFollows();
    await tester.pumpWidget(_host(ReleaseFollowButton(kind: 'author', name: ' Samantha Shannon ', id: '42', client: fake)));
    await tester.pumpAndSettle();
    expect(find.text('Follow'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('author-follow')));
    await tester.pumpAndSettle();
    expect(fake.calls, ['follow author Samantha Shannon author=42 series=null']);
    expect(find.text('Following'), findsOneWidget);
    expect(find.text('Following Samantha Shannon for new releases'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('unfollows a followed series', (tester) async {
    final fake = _FakeFollows(followed: {'series:The Bone Season': 7});
    await tester.pumpWidget(_host(ReleaseFollowButton(kind: 'series', name: 'The Bone Season', id: 'x-name', client: fake)));
    await tester.pumpAndSettle();
    expect(find.text('Following'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('series-follow')));
    await tester.pumpAndSettle();
    expect(fake.calls, ['unfollow 7']);
    expect(find.text('Follow'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('passes a numeric series id and says when following fails', (tester) async {
    final fake = _FakeFollows()..fail = true;
    await tester.pumpWidget(_host(ReleaseFollowButton(kind: 'series', name: 'Mistborn', id: '12', client: fake)));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('series-follow')));
    await tester.pumpAndSettle();
    expect(fake.calls, ['follow series Mistborn author=null series=12']);
    expect(find.text('Could not follow.'), findsOneWidget);
    expect(find.text('Follow'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('hides without New Releases access or a name', (tester) async {
    await tester.pumpWidget(_host(ReleaseFollowButton(kind: 'author', name: 'A', client: _FakeFollows(canUse: false))));
    await tester.pumpAndSettle();
    expect(find.text('Follow'), findsNothing);

    await tester.pumpWidget(_host(ReleaseFollowButton(kind: 'author', name: '  ', client: _FakeFollows())));
    await tester.pumpAndSettle();
    expect(find.text('Follow'), findsNothing);
  });

  testWidgets('looks again when the name changes', (tester) async {
    final fake = _FakeFollows(followed: {'author:B': 3});
    await tester.pumpWidget(_host(ReleaseFollowButton(kind: 'author', name: 'A', client: fake)));
    await tester.pumpAndSettle();
    expect(find.text('Follow'), findsOneWidget);
    await tester.pumpWidget(_host(ReleaseFollowButton(kind: 'author', name: 'B', client: fake)));
    await tester.pumpAndSettle();
    expect(find.text('Following'), findsOneWidget);
  });

  testWidgets('looks again when a follow changes elsewhere', (tester) async {
    final fake = _FakeFollows();
    await tester.pumpWidget(_host(ReleaseFollowButton(kind: 'series', name: 'Mistborn', client: fake)));
    await tester.pumpAndSettle();
    expect(find.text('Follow'), findsOneWidget);
    fake.followed['series:Mistborn'] = 4;
    releaseFollowsChanged.value++;
    await tester.pumpAndSettle();
    expect(find.text('Following'), findsOneWidget);
  });

  testWidgets('a failure shows above an open bottom sheet', (tester) async {
    final fake = _FakeFollows()..fail = true;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              builder: (_) => SizedBox(
                  height: 300, child: Center(child: ReleaseFollowButton(kind: 'author', name: 'A', client: fake))),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('author-follow')));
    await tester.pumpAndSettle();
    final toast = find.text('Could not follow.');
    expect(toast, findsOneWidget);
    expect(find.byType(SnackBar), findsNothing);
    await tester.pump(const Duration(seconds: 5));
  });

  test('BookOrbit client talks to the follow routes', () async {
    final calls = <String>[];
    final mock = MockClient((req) async {
      calls.add('${req.method} ${req.url.path}${req.url.hasQuery ? '?${req.url.query}' : ''}'
          '${req.body.isEmpty ? '' : ' ${req.body}'}');
      final path = req.url.path;
      Object? body;
      if (path.endsWith('/auth/me')) {
        body = {'permissions': ['new_releases_access']};
      } else if (path.endsWith('/new-releases/follows/find')) {
        body = {'follow': req.url.queryParameters['name'] == 'Known' ? {'id': 9} : null};
      } else if (path.endsWith('/new-releases/follows')) {
        body = {'id': 10};
      }
      if (req.method == 'DELETE') return http.Response('', 204);
      return http.Response(jsonEncode(body ?? {}), 200, headers: {'content-type': 'application/json'});
    });
    final client = BookOrbitReleaseFollowClient(
        BookOrbitApiService(baseUrl: 'http://orbit.test', token: '', httpClient: mock));

    expect(await client.allowed(), isTrue);
    expect(await client.find('author', 'Known'), 9);
    expect(await client.find('author', 'Other'), isNull);
    expect(await client.follow('author', 'Other', authorId: 4), 10);
    await client.unfollow(9);
    expect(calls, contains('GET /api/v1/new-releases/follows/find?kind=author&name=Known'));
    expect(calls, contains('POST /api/v1/new-releases/follows {"kind":"author","name":"Other","authorId":4}'));
    expect(calls, contains('DELETE /api/v1/new-releases/follows/9'));
  });
}
