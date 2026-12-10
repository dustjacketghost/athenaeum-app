import 'package:absorb/providers/auth_provider.dart';
import 'package:absorb/stacks/listening/reading_help_selection.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  test('reading help needs its permission, superusers always have it', () {
    expect(bookOrbitHasPermission({'isSuperuser': true, 'permissions': []}, 'reading_help_access'), isTrue);
    expect(bookOrbitHasPermission({'permissions': ['reading_help_access']}, 'reading_help_access'), isTrue);
    expect(bookOrbitHasPermission({'permissions': ['*']}, 'reading_help_access'), isTrue);
    expect(bookOrbitHasPermission({'permissions': ['library_download']}, 'reading_help_access'), isFalse);
    expect(bookOrbitHasPermission(null, 'reading_help_access'), isFalse);
  });

  test('an account that is not on BookOrbit may not use reading help', () {
    expect(AuthProvider().bookOrbitMayUseReadingHelp, isFalse);
  });

  testWidgets('the reader offers no reading help without the permission', (tester) async {
    bool? offered;
    await tester.pumpWidget(ChangeNotifierProvider<AuthProvider>(
      create: (_) => AuthProvider(),
      child: Builder(builder: (context) {
        offered = readingHelpOffered(context, {'ino': '7', 'ebookFormat': 'epub'});
        return const SizedBox();
      }),
    ));
    expect(offered, isFalse);
  });
}
