import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:absorb/stacks/brand/title_font.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('titles use the title font, and buttons and lists do not', () {
    final tt = ThemeData(textTheme: stacksTitleTextTheme).textTheme;
    expect(tt.headlineMedium?.fontFamily, stacksTitleFont);
    expect(tt.titleLarge?.fontFamily, stacksTitleFont);
    expect(tt.titleMedium?.fontFamily, isNot(stacksTitleFont));
    expect(tt.labelLarge?.fontFamily, isNot(stacksTitleFont));
    expect(tt.sectionTitle?.fontFamily, stacksTitleFont);
    expect(tt.sectionTitle?.fontSize, tt.titleMedium?.fontSize);
    expect(tt.cardTitle?.fontFamily, stacksTitleFont);
    expect(tt.cardTitle?.fontSize, tt.titleSmall?.fontSize);
  });

  test('the title font is bundled, larger, and never thickened', () async {
    final font = await rootBundle.load('assets/fonts/athenaeum_titles.ttf');
    int table(String tag) {
      for (var i = 0; i < font.getUint16(4); i++) {
        final at = 12 + i * 16;
        if (String.fromCharCodes([for (var c = 0; c < 4; c++) font.getUint8(at + c)]) == tag) return font.getUint32(at + 8);
      }
      return fail('no $tag table');
    }

    expect(font.getUint16(table('OS/2') + 4), 900);
    expect(font.getUint16(table('head') + 18), 1862);
  });
}
