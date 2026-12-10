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
}
