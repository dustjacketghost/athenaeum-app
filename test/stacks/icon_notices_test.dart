import 'dart:convert';
import 'dart:io';

import 'package:absorb/stacks/brand/stacks_brand.dart';
import 'package:absorb/stacks/taxonomy/taxonomy_icon_bodies.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _notices = 'scripts/stacks/icons/NOTICES.txt';

void main() {
  final entries = File(_notices).readAsStringSync().split('\n${'-' * 80}\n');

  test('every icon family the app draws has its own license entry', () {
    final choices = jsonDecode(File('scripts/stacks/icons/choices.json').readAsStringSync()) as Map<String, dynamic>;
    final used = <String>{
      for (final group in choices.values)
        for (final id in (group as Map<String, dynamic>).values) (id as String).split(':').first,
      for (final id in taxonomyIconBodies.keys) id.split(':').first,
    };
    final named = <String>{
      for (final entry in entries)
        for (final line in entry.split('\n\n').first.split('\n'))
          if (RegExp(r'^Icons: .+ \(([a-z0-9-]+)\)$').firstMatch(line) case final match?) match.group(1)!,
    };
    expect(named.difference(used), isEmpty);
    expect(used.difference(named), isEmpty);
  });

  test('each entry is names, a blank line, then a text, as Flutter reads it', () {
    for (final entry in entries) {
      final split = entry.indexOf('\n\n');
      expect(split, greaterThan(0), reason: entry.split('\n').first);
      expect(entry.substring(0, split).split('\n'), everyElement(startsWith('Icons')));
      expect(entry.substring(split + 2).trim(), isNotEmpty);
    }
  });

  test('the build packs the notices into the app', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('  licenses:\n    - $_notices\n'));
  });

  testWidgets('Settings > Licenses opens the license list', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: StacksLicensesCard())));
    await tester.tap(find.text('Licenses'));
    await tester.pumpAndSettle();
    expect(find.byType(LicensePage), findsOneWidget);
    expect(find.text('Athenaeum'), findsWidgets);
  });
}
