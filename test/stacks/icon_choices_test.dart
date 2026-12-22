import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// An icon missing from choices.json is drawn as it comes, with no error
/// anywhere, so a new screen can quietly miss the icons Hads chose.
void main() {
  final choices = jsonDecode(File('scripts/stacks/icons/choices.json').readAsStringSync()) as Map<String, dynamic>;

  Set<String> used(String folder, String set) => {
        for (final file in Directory(folder).listSync(recursive: true))
          if (file is File && file.path.endsWith('.dart'))
            for (final match in RegExp('\\b$set\\.(\\w+)').allMatches(file.readAsStringSync())) match.group(1)!,
      };
  Set<String> chosen(String group) => (choices[group] as Map<String, dynamic>).keys.toSet();

  test('every Lucide icon in the app has a choice', () {
    expect(used('lib', 'LucideIcons').difference(chosen('lucide')), isEmpty);
  });

  test('every site icon in the app has a choice', () {
    expect(used('lib', 'SiteIcons').difference(chosen('site')), isEmpty);
  });

  test("every Material icon in the Athenaeum's own screens has a choice", () {
    // The dot of a picked option has no choice, on purpose. Material draws
    // "off" and "unchecked" from one glyph, which does have one.
    const without = {'radio_button_checked_rounded', 'radio_button_off_rounded'};
    expect(used('lib/stacks', 'Icons').difference(chosen('material')).difference(without), isEmpty);
  });

  test('every choice has its outline', () {
    final outlines = jsonDecode(File('scripts/stacks/icons/outlines.json').readAsStringSync()) as Map<String, dynamic>;
    final wanted = {for (final group in choices.values) ...(group as Map<String, dynamic>).values.cast<String>()};
    expect(wanted.difference(outlines.keys.toSet()), isEmpty);
  });
}
