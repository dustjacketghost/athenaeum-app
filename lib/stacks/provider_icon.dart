import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:xml/xml.dart';

/// A book site's logo from the server's `/assets/provider-icons/`, drawn the
/// way a browser draws it. Shows [fallback] while loading or if it fails.
class ProviderIcon extends StatelessWidget {
  final String url;
  final Map<String, String>? headers;
  final double size;
  final Widget fallback;
  const ProviderIcon({
    super.key,
    required this.url,
    this.headers,
    this.size = 14,
    required this.fallback,
  });

  @override
  Widget build(BuildContext context) => SvgPicture(
    ProviderSvgLoader(url, headers: headers),
    width: size,
    height: size,
    placeholderBuilder: (_) => fallback,
    errorBuilder: (_, __, ___) => fallback,
  );
}

/// Loads an SVG over the network and applies its `<style>` class rules, which
/// flutter_svg ignores. Without this the Apple Books logo, whose colours are
/// all in class rules, draws as a solid black circle.
class ProviderSvgLoader extends SvgNetworkLoader {
  const ProviderSvgLoader(super.url, {super.headers, super.httpClient});

  @override
  String provideSvg(Uint8List? message) =>
      inlineSvgClassStyles(super.provideSvg(message));

  @override
  bool operator ==(Object other) =>
      other is ProviderSvgLoader && super == other;

  @override
  int get hashCode => Object.hash(ProviderSvgLoader, super.hashCode);
}

final _ruleRe = RegExp(r'([^{}]+)\{([^{}]*)\}');
final _commentRe = RegExp(r'/\*.*?\*/', dotAll: true);

/// Copies simple `.class { prop: value }` rules from an SVG's `<style>`
/// blocks onto the elements that use those classes, as attributes. An
/// element's own inline `style` still wins, as it does in a browser. SVGs
/// without `<style>`, or that don't parse, come back unchanged.
String inlineSvgClassStyles(String svg) {
  if (!svg.contains('<style')) return svg;
  final XmlDocument doc;
  try {
    doc = XmlDocument.parse(svg);
  } on XmlException {
    return svg;
  }
  final styles = doc.descendantElements
      .where((e) => e.localName == 'style')
      .toList();
  final rules = <String, Map<String, String>>{};
  for (final style in styles) {
    final css = style.innerText.replaceAll(_commentRe, '');
    for (final m in _ruleRe.allMatches(css)) {
      final decls = _declarations(m.group(2)!);
      for (final selector in m.group(1)!.split(',').map((s) => s.trim())) {
        if (!RegExp(r'^\.[\w-]+$').hasMatch(selector)) continue;
        rules.putIfAbsent(selector.substring(1), () => {}).addAll(decls);
      }
    }
  }
  if (rules.isEmpty) return svg;
  for (final el in doc.descendantElements) {
    final classes =
        el.getAttribute('class')?.split(RegExp(r'\s+')) ?? const <String>[];
    final own = _declarations(el.getAttribute('style') ?? '');
    for (final c in classes) {
      for (final d in (rules[c] ?? const <String, String>{}).entries) {
        if (!own.containsKey(d.key)) el.setAttribute(d.key, d.value);
      }
    }
  }
  for (final style in styles) {
    style.remove();
  }
  // flutter_svg reads attributes by local name, so an editor's namespace
  // declaration such as Illustrator's xmlns:x would be taken as the x
  // position. Drop them, and the DOCTYPE that defines their entities.
  doc.children.whereType<XmlDoctype>().toList().forEach((d) => d.remove());
  doc.rootElement.attributes.removeWhere(
    (a) => a.name.prefix == 'xmlns' && a.name.local != 'xlink',
  );
  return doc.toXmlString();
}

Map<String, String> _declarations(String block) => {
  for (final part in block.split(';'))
    if (part.contains(':'))
      part.substring(0, part.indexOf(':')).trim(): part
          .substring(part.indexOf(':') + 1)
          .trim(),
};
