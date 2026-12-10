import 'dart:convert';

import 'package:absorb/services/server_backend.dart';
import 'package:absorb/services/setup_link_service.dart';
import 'package:absorb/stacks/signin/bookorbit_only.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _payload(String backend) => {
      'setup': true,
      'version': 1,
      'accounts': [
        {
          'backend': backend,
          'serverUrl': 'https://books.example.com',
          'username': 'reader',
          'token': 'abc123',
        },
      ],
    };

void main() {
  test('sign-in screens always use BookOrbit', () {
    expect(signInBackend(ServerBackend.audiobookshelf), ServerBackend.bookorbit);
    expect(signInBackend(ServerBackend.bookorbit), ServerBackend.bookorbit);
  });

  test('an Audiobookshelf setup link is refused', () {
    expect(
      () => SetupLinkService.parsePayload(_payload('abs')),
      throwsA(isA<SetupLinkException>().having((e) => e.message, 'message', bookOrbitOnlyMessage)),
    );
  });

  test('a BookOrbit setup link still works', () {
    final data = SetupLinkService.parsePayload(_payload('bookorbit'));
    expect(data.backend, ServerBackend.bookorbit);
    expect(data.username, 'reader');
  });

  test('only BookOrbit saved accounts may be signed in to', () {
    expect(signInAllowed(ServerBackend.bookorbit), isTrue);
    expect(signInAllowed(ServerBackend.audiobookshelf), isFalse);
  });

  test('a refused Audiobookshelf link says why; other bad links stay generic', () {
    final abs = Uri(
      scheme: SetupLinkService.scheme,
      host: SetupLinkService.host,
      pathSegments: [base64Url.encode(utf8.encode(jsonEncode(_payload('abs')))).replaceAll('=', '')],
    );
    final good = SetupLinkService.createLink(_payload('bookorbit'));
    expect(loginLinkRefusal(abs.toString()), bookOrbitOnlyMessage);
    expect(loginLinkRefusal(good.toString()), isNull);
    expect(loginLinkRefusal('not a link'), isNull);
    expect(setupLinkErrorMessage(const SetupLinkException(bookOrbitOnlyMessage), 'generic'), bookOrbitOnlyMessage);
    expect(setupLinkErrorMessage(const SetupLinkException('Setup link could not be decoded'), 'generic'), 'generic');
    expect(setupLinkErrorMessage(Exception('x'), 'generic'), 'generic');
  });

  test('a setup file only signs in to its BookOrbit accounts', () {
    final picked = importedSignIns([
      {'serverUrl': 'https://abs.test', 'username': 'a', 'backend': 'audiobookshelf'},
      {'serverUrl': 'https://orbit.test', 'username': 'b', 'backend': 'bookorbit'},
      'junk',
    ]);
    expect(picked, [(serverUrl: 'https://orbit.test', username: 'b')]);
    expect(importedSignIns([{'serverUrl': 'https://abs.test', 'username': 'a'}]), isEmpty);
    expect(importedSignIns(null), isEmpty);
  });
}
