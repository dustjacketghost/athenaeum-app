import 'package:absorb/providers/auth_provider.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('reading help needs its permission, superusers always have it', () {
    expect(bookOrbitHasPermission({'isSuperuser': true, 'permissions': []}, 'reading_help_access'), isTrue);
    expect(bookOrbitHasPermission({'permissions': ['reading_help_access']}, 'reading_help_access'), isTrue);
    expect(bookOrbitHasPermission({'permissions': ['*']}, 'reading_help_access'), isTrue);
    expect(bookOrbitHasPermission({'permissions': ['library_download']}, 'reading_help_access'), isFalse);
    expect(bookOrbitHasPermission(null, 'reading_help_access'), isFalse);
  });
}
