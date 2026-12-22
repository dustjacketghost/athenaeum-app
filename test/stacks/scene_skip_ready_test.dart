import 'dart:convert';

import 'package:absorb/main.dart' show rootNavigatorKey;
import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/services/api_service.dart';
import 'package:absorb/stacks/scene_skip/scene_listen_check.dart';
import 'package:absorb/stacks/scene_skip/scene_skip.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Pins extends SceneListenCheck {
  _Pins() : super(canListen: (_) async => true, stillOn: () async => true);
  final List<String> asked = [];

  @override
  Future<int> check(String itemId, SceneSkipStatus status, Future<ListenBook?> Function() open, {double after = 0}) {
    asked.add(itemId);
    return Future.value(2);
  }
}

class _SignedIn extends AuthProvider {
  _SignedIn(this.api);
  final ApiService api;
  @override
  ApiService? get apiService => api;
  @override
  bool get isBookOrbit => true;
}

class _Api extends BookOrbitApiService {
  _Api(this.item, http.Client client) : super(baseUrl: 'http://orbit.test', token: '', httpClient: client);
  final Map<String, dynamic>? item;
  @override
  Future<Map<String, dynamic>?> getLibraryItem(String itemId) async => item;
}

Map<String, dynamic> epubBook() => {
      'id': '42',
      'media': {
        'metadata': {'title': 'In Every Future'},
        'ebookFile': {
          'ino': '7',
          'metadata': {'filename': 'book.epub', 'ext': '.epub'},
        },
      },
    };

const _status = {
  'state': 'ready',
  'fileId': 7,
  'scenes': [
    {'section': 1, 'start': 0, 'endSection': 1, 'end': 10, 'from': 0.1, 'to': 0.11},
  ],
  'sections': [
    {'section': 1, 'chars': 1000},
  ],
};

void main() {
  late List<String> checked;
  late SceneListenCheck saved;

  setUp(() {
    checked = [];
    saved = SceneSkip.instance.listenCheck;
    SceneSkip.instance.listenCheck = SceneListenCheck(
      canListen: (id) async {
        checked.add(id);
        return false;
      },
      stillOn: () async => true,
    );
  });
  tearDown(() => SceneSkip.instance.listenCheck = saved);

  Future<void> signIn(WidgetTester tester, Map<String, dynamic>? item, {Map<String, Object> status = _status}) async {
    final api = _Api(
      item,
      MockClient((req) async => req.url.path == '/api/v1/books/42/scene-skip'
          ? http.Response(jsonEncode(status), 200, headers: {'content-type': 'application/json'})
          : http.Response('{"message":"nope"}', 404)),
    );
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>.value(
      value: _SignedIn(api),
      child: MaterialApp(navigatorKey: rootNavigatorKey, home: const SizedBox()),
    ));
  }

  testWidgets('a downloaded book with scenes gets its listening check', (tester) async {
    SharedPreferences.setMockInitialValues({SceneSkipSettings.key: true});
    await signIn(tester, epubBook());
    await tester.runAsync(() => SceneSkip.instance.getReady('42'));
    expect(checked, ['42']);
  });

  testWidgets('a download that pins scene ends leaves a book that is not playing alone', (tester) async {
    SharedPreferences.setMockInitialValues({SceneSkipSettings.key: true});
    final pins = _Pins();
    SceneSkip.instance.listenCheck = pins;
    await signIn(tester, epubBook());
    await tester.runAsync(() => SceneSkip.instance.getReady('42'));
    expect(pins.asked, ['42']);
    expect(SceneSkip.instance.playback.value, isNull);
  });

  testWidgets('nothing to check without the setting, an EPUB, or scenes', (tester) async {
    SharedPreferences.setMockInitialValues({SceneSkipSettings.key: false});
    await signIn(tester, epubBook());
    await tester.runAsync(() => SceneSkip.instance.getReady('42'));

    SharedPreferences.setMockInitialValues({SceneSkipSettings.key: true});
    await tester.runAsync(() => SceneSkip.instance.getReady('not-a-number'));

    await signIn(tester, {'id': '42', 'media': <String, dynamic>{}});
    await tester.runAsync(() => SceneSkip.instance.getReady('42'));

    await signIn(tester, epubBook(), status: {'state': 'ready', 'scenes': <Object>[]});
    await tester.runAsync(() => SceneSkip.instance.getReady('42'));

    await signIn(tester, null);
    await tester.runAsync(() => SceneSkip.instance.getReady('42'));
    expect(checked, isEmpty);
  });

  testWidgets('without a speech model the real check opens nothing', (tester) async {
    SharedPreferences.setMockInitialValues({SceneSkipSettings.key: true});
    SceneSkip.instance.listenCheck = saved;
    await signIn(tester, epubBook());
    await tester.runAsync(() => SceneSkip.instance.getReady('42'));
    SceneSkip.instance.onDownloads();
  });

  testWidgets('the playing book checks the scenes ahead and leaves placing alone when none are pinned', (tester) async {
    SharedPreferences.setMockInitialValues({SceneSkipSettings.key: true});
    await signIn(tester, epubBook());
    final api = _Api(epubBook(), MockClient((_) async => http.Response('{}', 404)));
    await tester.runAsync(() => SceneSkip.instance.listenThenPlace(
          api,
          '42',
          epubBook(),
          epubBook()['media']['ebookFile'] as Map<String, dynamic>,
          SceneSkipStatus.fromJson(_status),
        ));
    expect(checked, ['42']);

    SceneSkip.instance.listenCheck = SceneListenCheck(canListen: (_) async => throw StateError('x'), stillOn: () async => true);
    await tester.runAsync(() => SceneSkip.instance.listenThenPlace(
          api,
          '42',
          epubBook(),
          epubBook()['media']['ebookFile'] as Map<String, dynamic>,
          SceneSkipStatus.fromJson(_status),
        ));
  });
}
