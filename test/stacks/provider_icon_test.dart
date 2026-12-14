import 'dart:convert';
import 'dart:ui' as ui;

import 'package:absorb/stacks/provider_icon.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

// Shaped like the server's apple-books.svg: an Illustrator export whose
// colours live only in <style> class rules.
const appleBooks = '''<?xml version="1.0" encoding="utf-8"?>
<!DOCTYPE svg PUBLIC "-//W3C//DTD SVG 1.1//EN" "http://www.w3.org/Graphics/SVG/1.1/DTD/svg11.dtd" [
	<!ENTITY ns_extend "http://ns.adobe.com/Extensibility/1.0/">
]>
<svg version="1.1" xmlns:x="&ns_extend;" xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" x="0px" y="0px" viewBox="0 0 100 100">
<style type="text/css">
	/* Illustrator classes */
	.st0{fill:url(#g1);}
	.st1, .st2{fill:#EEEEEE;}
	.st2{opacity:0.5;}
</style>
<linearGradient id="g1" gradientUnits="userSpaceOnUse" x1="50" y1="0" x2="50" y2="100">
	<stop offset="0" style="stop-color:#FFBB1C"/>
	<stop offset="1" style="stop-color:#AE1A00"/>
</linearGradient>
<circle class="st0" cx="50" cy="50" r="50"/>
<rect class="st1" fill="#000000" x="40" y="40" width="20" height="20"/>
<rect class="st2 other" fill="#000000" style="fill:#123456" x="0" y="0" width="5" height="5"/>
</svg>''';

Future<List<int>> pixel(String svg, int x, int y) async {
  final info = await vg.loadPicture(SvgStringLoader(svg), null);
  final image = await info.picture.toImage(100, 100);
  final bytes = (await image.toByteData(format: ui.ImageByteFormat.rawRgba))!;
  final i = (y * 100 + x) * 4;
  return [
    bytes.getUint8(i),
    bytes.getUint8(i + 1),
    bytes.getUint8(i + 2),
    bytes.getUint8(i + 3),
  ];
}

void main() {
  group('inlineSvgClassStyles', () {
    test('moves class rules onto the elements and drops <style>', () {
      final out = inlineSvgClassStyles(appleBooks);
      expect(out, isNot(contains('<style')));
      expect(
        out,
        contains(
          '<circle class="st0" cx="50" cy="50" r="50" fill="url(#g1)"/>',
        ),
      );
      expect(out, contains('<rect class="st1" fill="#EEEEEE" x="40"'));
    });

    test("an element's own inline style still wins", () {
      final out = inlineSvgClassStyles(appleBooks);
      expect(
        out,
        contains('<rect class="st2 other" fill="#000000" style="fill:#123456"'),
      );
      expect(out, contains('opacity="0.5"'));
    });

    test(
      "drops the editor's DOCTYPE and namespace declarations, keeps xlink",
      () {
        final out = inlineSvgClassStyles(appleBooks);
        expect(out, isNot(contains('DOCTYPE')));
        expect(out, isNot(contains('xmlns:x=')));
        expect(out, contains('xmlns:xlink='));
        expect(out, contains('xmlns="http://www.w3.org/2000/svg"'));
      },
    );

    test('SVGs without <style>, or that do not parse, come back unchanged', () {
      const plain =
          '<svg xmlns="http://www.w3.org/2000/svg"><path class="a" d="M0 0h1"/></svg>';
      expect(inlineSvgClassStyles(plain), plain);
      const broken = '<svg><style>.a{fill:red}</style><path class="a"></svg>';
      expect(inlineSvgClassStyles(broken), broken);
    });

    test('the Apple Books logo draws in colour instead of black', () async {
      final before = await pixel(appleBooks, 50, 20);
      expect(before.take(3), [0, 0, 0]);
      final after = await pixel(inlineSvgClassStyles(appleBooks), 50, 20);
      expect(after[0], greaterThan(150));
      expect(after[3], 255);
    });
  });

  test(
    'ProviderSvgLoader fetches with the headers and cleans the SVG',
    () async {
      final seen = <String, String>{};
      final client = MockClient((req) async {
        seen.addAll(req.headers);
        return http.Response.bytes(utf8.encode(appleBooks), 200);
      });
      const headers = {'Authorization': 'x'};
      final loader = ProviderSvgLoader(
        'http://orbit.test/a.svg',
        headers: headers,
        httpClient: client,
      );
      final svg = loader.provideSvg(await loader.prepareMessage(null));
      expect(seen['Authorization'], 'x');
      expect(svg, contains('fill="url(#g1)"'));
      expect(
        loader,
        const ProviderSvgLoader('http://orbit.test/a.svg', headers: headers),
      );
      expect(
        loader.hashCode,
        const ProviderSvgLoader(
          'http://orbit.test/a.svg',
          headers: headers,
        ).hashCode,
      );
      expect(
        loader ==
            const SvgNetworkLoader('http://orbit.test/a.svg', headers: headers),
        isFalse,
      );
    },
  );

  testWidgets(
    'ProviderIcon draws through the cleaning loader with the fallback',
    (tester) async {
      late BuildContext context;
      await tester.pumpWidget(
        Builder(
          builder: (c) {
            context = c;
            return const SizedBox();
          },
        ),
      );
      const icon = ProviderIcon(
        url: 'http://orbit.test/a.svg',
        headers: {'A': 'b'},
        size: 20,
        fallback: Text('AB'),
      );
      final svg = icon.build(context) as SvgPicture;
      expect(
        svg.bytesLoader,
        const ProviderSvgLoader('http://orbit.test/a.svg', headers: {'A': 'b'}),
      );
      expect([svg.width, svg.height], [20, 20]);
      expect(svg.placeholderBuilder!(context), isA<Text>());
      expect(svg.errorBuilder!(context, 'x', StackTrace.empty), isA<Text>());
    },
  );
}
