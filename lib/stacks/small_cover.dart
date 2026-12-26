import 'package:cached_network_image/cached_network_image.dart';
import 'package:cached_network_image_platform_interface/cached_network_image_platform_interface.dart'
    show ImageRenderMethodForWeb;
import 'package:flutter/material.dart';

import '../widgets/absorbing_shared.dart' show BlurPaddedCover, softCover;

/// Athenaeum: a book's cover at the start of a list row. A square audiobook
/// cover keeps its shape, and a missing one shows a plain book.
class SmallCover extends StatelessWidget {
  final String? url;
  final Map<String, String> headers;
  const SmallCover({super.key, required this.url, required this.headers});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final url = this.url;
    final blank = ColoredBox(
      color: cs.surfaceContainerHighest,
      child: Icon(Icons.menu_book_rounded, size: 20, color: cs.onSurfaceVariant.withValues(alpha: 0.4)),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: SizedBox(
        width: 46,
        height: 69,
        child: url == null
            ? blank
            : BlurPaddedCover(
                blurChild: softCover(url, headers: headers),
                child: CachedNetworkImage(
                  imageRenderMethodForWeb: ImageRenderMethodForWeb.HttpGet,
                  imageUrl: url,
                  httpHeaders: headers,
                  fit: BoxFit.contain,
                  placeholder: (_, _) => blank,
                  errorWidget: (_, _, _) => blank,
                ),
              ),
      ),
    );
  }
}
