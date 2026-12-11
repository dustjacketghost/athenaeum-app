import 'dart:io';
import 'dart:math';

import 'package:absorb/stacks/site_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// The ink a drawn icon covers, as a share of its box's width and height, and
/// how far from the left of the box it starts.
Future<({double width, double height, double left})> ink(WidgetTester tester, IconData icon) async {
  const box = 96.0;
  final key = GlobalKey();
  await tester.pumpWidget(Directionality(
    textDirection: TextDirection.ltr,
    child: Center(
      child: RepaintBoundary(
        key: key,
        child: ColoredBox(
          color: Colors.white,
          child: Icon(icon, size: box, color: Colors.black),
        ),
      ),
    ),
  ));
  final image = await tester.runAsync(() async {
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    final picture = await boundary.toImage();
    return (await picture.toByteData())!;
  });
  final pixels = image!.buffer.asUint8List();
  var left = box, right = 0.0, top = box, bottom = 0.0;
  for (var y = 0; y < box; y++) {
    for (var x = 0; x < box; x++) {
      if (pixels[(y * box.toInt() + x) * 4] > 128) continue;
      if (x < left) left = x.toDouble();
      if (x > right) right = x.toDouble();
      if (y < top) top = y.toDouble();
      if (y > bottom) bottom = y.toDouble();
    }
  }
  return (width: (right - left + 1) / box, height: (bottom - top + 1) / box, left: left / box);
}

void main() {
  setUpAll(() async {
    final site = FontLoader('AthenaeumIcons')
      ..addFont(Future.value(ByteData.sublistView(File('assets/fonts/athenaeum_icons.ttf').readAsBytesSync())));
    await site.load();
    final flutterRoot = Platform.environment['FLUTTER_ROOT'];
    if (flutterRoot == null) return;
    final material = File('$flutterRoot/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
    if (!material.existsSync()) return;
    final loader = FontLoader('MaterialIcons')..addFont(Future.value(ByteData.sublistView(material.readAsBytesSync())));
    await loader.load();
  });

  test('every icon has its own place in the font', () {
    final font = File('assets/fonts/athenaeum_icons.ttf');
    expect(font.existsSync(), isTrue);
    final source = File('lib/stacks/site_icons.dart').readAsStringSync();
    final codes = RegExp(r'IconData\((0x[0-9a-f]+), fontFamily: _font\)').allMatches(source).map((m) => m[1]).toList();
    expect(codes, isNotEmpty);
    expect(codes.toSet(), hasLength(codes.length));
    expect(SiteIcons.bookOpen.fontFamily, 'AthenaeumIcons');
    expect(File('pubspec.yaml').readAsStringSync(), contains('assets/fonts/athenaeum_icons.ttf'));
  });

  testWidgets('a website icon is drawn as large as the app icon it replaced', (tester) async {
    const pairs = <(IconData, IconData, String)>[
      (SiteIcons.search, Icons.search_rounded, 'search'),
      (SiteIcons.chevronDown, Icons.expand_more_rounded, 'chevronDown'),
      (SiteIcons.headphones, Icons.headphones_rounded, 'headphones'),
      (SiteIcons.square, Icons.stop_rounded, 'square'),
      (SiteIcons.skipForward, Icons.skip_next_rounded, 'skipForward'),
      (SiteIcons.circleAlert, Icons.error_outline_rounded, 'circleAlert'),
      (SiteIcons.sparkles, Icons.auto_awesome_rounded, 'sparkles'),
      // Not the shape of the icon they replaced: the same width would be taller.
      (SiteIcons.bookOpen, Icons.menu_book_rounded, 'bookOpen'),
      (SiteIcons.fastForward, Icons.fast_forward_rounded, 'fastForward'),
      (SiteIcons.quote, Icons.format_quote_rounded, 'quote'),
      (SiteIcons.cloudOff, Icons.cloud_off_rounded, 'cloudOff'),
    ];
    final materialDrawn = (await ink(tester, Icons.search_rounded)).width < 0.95;
    for (final (site, material, name) in pairs) {
      final ours = await ink(tester, site);
      expect(ours.width, lessThan(0.95), reason: '$name is drawn from the icon font, not as a missing-glyph box');
      if (!materialDrawn) continue;
      final theirs = await ink(tester, material);
      final longer = max(ours.width, ours.height) / max(theirs.width, theirs.height);
      final cover = (ours.width * ours.height) / (theirs.width * theirs.height);
      expect(longer, lessThanOrEqualTo(1.04), reason: '$name is no longer than the icon it replaced');
      expect(cover, lessThanOrEqualTo(1.08), reason: '$name covers no more than the icon it replaced');
      expect(cover, greaterThan(0.8), reason: '$name is not drawn noticeably smaller either');
      final middle = ours.left + ours.width / 2;
      final theirMiddle = theirs.left + theirs.width / 2;
      expect((middle - theirMiddle).abs(), lessThan(0.06), reason: '$name sits where the icon it replaced sat');
    }
  });
}
