import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import 'new_releases.dart';

/// Where badge icons come from: the server's `/assets/provider-icons/`.
class StoreIcons {
  final String base;
  final Map<String, String> headers;
  const StoreIcons(this.base, [this.headers = const {}]);

  String url(String file) => '${base.replaceAll(RegExp(r'/+$'), '')}/assets/provider-icons/$file';
}

/// Small tappable badges that open a release's page on each book site, like
/// the ones on the website's New Releases page.
class ReleaseStoreBadges extends StatelessWidget {
  final List<StoreLink> links;
  final StoreIcons? icons;
  final void Function(String url)? onOpen;
  const ReleaseStoreBadges({super.key, required this.links, this.icons, this.onOpen});

  @override
  Widget build(BuildContext context) {
    if (links.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 4,
      runSpacing: 4,
      children: [for (final link in links) _StoreBadge(link: link, icons: icons, onOpen: onOpen ?? openStorePage)],
    );
  }
}

Future<void> openStorePage(String url) async {
  final uri = Uri.parse(url);
  try {
    if (await launchUrl(uri, mode: LaunchMode.externalNonBrowserApplication)) return;
  } catch (_) {}
  await launchUrl(uri, mode: LaunchMode.externalApplication);
}

class _StoreBadge extends StatelessWidget {
  final StoreLink link;
  final StoreIcons? icons;
  final void Function(String url) onOpen;
  const _StoreBadge({required this.link, required this.icons, required this.onOpen});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = Color(link.color);
    final mark = Text(
      link.mark,
      style: TextStyle(fontSize: 8, fontWeight: FontWeight.w700, color: cs.onSurface),
    );
    final file = link.icon;
    final source = icons;
    return Tooltip(
      message: link.label,
      child: Semantics(
        link: true,
        label: 'Open on ${link.label}',
        excludeSemantics: true,
        child: Material(
          color: color.withValues(alpha: 0.12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
            side: BorderSide(color: color.withValues(alpha: 0.4)),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => onOpen(link.url),
            child: SizedBox.square(
              dimension: 28,
              child: Center(
                child: file == null || source == null
                    ? mark
                    : SvgPicture.network(
                        source.url(file),
                        width: 14,
                        height: 14,
                        headers: source.headers,
                        placeholderBuilder: (_) => mark,
                        errorBuilder: (_, __, ___) => mark,
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
