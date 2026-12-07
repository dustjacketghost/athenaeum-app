import 'package:absorb/stacks/requests/request_format_policy.dart';
import 'package:flutter_test/flutter_test.dart';

const pairKinds = ['audiobook', 'ebook', 'both'];

void main() {
  test('no default keeps the app choice and every format', () {
    final p = RequestFormatPolicy.fromJson({'defaultFormat': null, 'locked': false});
    expect(p.startKind(pairKinds, 'audiobook'), 'audiobook');
    expect(p.allowedKinds(pairKinds), pairKinds);
    expect(p.allowsSingle('ebook'), isTrue);
  });

  test('a default starts there, unlocked keeps every format', () {
    final p = RequestFormatPolicy.fromJson({'defaultFormat': 'ebook', 'locked': false});
    expect(p.startKind(pairKinds, 'audiobook'), 'ebook');
    expect(p.allowedKinds(pairKinds), pairKinds);
    expect(p.allowsSingle('audiobook'), isTrue);
  });

  test('pair maps to both', () {
    final p = RequestFormatPolicy.fromJson({'defaultFormat': 'pair', 'locked': true});
    expect(p.startKind(pairKinds, 'audiobook'), 'both');
    expect(p.allowedKinds(pairKinds), ['both']);
    expect(p.allowsSingle('audiobook'), isTrue);
  });

  test('locked offers only the default and blocks the other single format', () {
    final p = RequestFormatPolicy.fromJson({'defaultFormat': 'audiobook', 'locked': true});
    expect(p.allowedKinds(pairKinds), ['audiobook']);
    expect(p.allowsSingle('ebook'), isFalse);
    expect(p.allowsSingle('audiobook'), isTrue);
  });

  test('a lock without a default, or a default the server does not take, changes nothing', () {
    expect(RequestFormatPolicy.fromJson({'defaultFormat': null, 'locked': true}).allowedKinds(pairKinds), pairKinds);
    final old = RequestFormatPolicy.fromJson({'defaultFormat': 'pair', 'locked': true});
    expect(old.allowedKinds(const ['audiobook', 'ebook', 'comic']), const ['audiobook', 'ebook', 'comic']);
    expect(old.startKind(const ['audiobook', 'ebook', 'comic'], 'audiobook'), 'audiobook');
    expect(RequestFormatPolicy.fromJson('nope').defaultFormat, isNull);
  });
}
