import 'package:flutter/material.dart';

import '../../services/book_requests.dart';
import '../../services/bookorbit_mapper.dart';
import '../../services/bookorbit_match.dart';
import '../releases/new_releases.dart';
import '../releases/release_store_badges.dart';

/// Athenaeum: links a request search result's sources to their book pages.

/// The page [record] came from. The server sends it for most sources; Audible
/// gives only its id, which the page address is made from. Null when neither
/// makes a web address.
String? requestSourceUrl(MatchCandidate record) {
  final uri = Uri.tryParse('${record.raw['sourceUrl'] ?? ''}'.trim());
  if (uri != null && (uri.isScheme('https') || uri.isScheme('http')) && uri.host.isNotEmpty) return '$uri';
  final id = record.providerId.trim();
  return id.isEmpty ? null : BookOrbitMapper.providerUrl(_siteOf(record.provider), id);
}

/// One logo per source, in the order they answered. A source with several
/// editions opens the one whose ISBN the request sends, else its first.
List<StoreLink> requestSourceLinks(BookRequestWork work, String Function(String provider) providerLabel) {
  final sent = work.isbn;
  return [
    for (final provider in work.providers)
      StoreLink.fromBadge(
        {...BookOrbitMapper.providerBadge(_siteOf(provider)), 'label': providerLabel(provider)},
        _editionUrl([for (final r in work.records) if (r.provider == provider) r], sent) ?? '',
      ),
  ];
}

String? _editionUrl(List<MatchCandidate> records, String? sent) {
  String? first;
  for (final r in records) {
    final url = requestSourceUrl(r);
    if (url == null) continue;
    if (sent != null && canonicalRequestIsbn(r.isbn10, r.isbn13) == sent) return url;
    first ??= url;
  }
  return first;
}

/// Audnexus answers with Audible's books and ids.
String _siteOf(String provider) => provider == 'audnexus' ? 'audible' : provider;

/// The source logos on a search result; tapping one opens its book page.
class RequestSourceLogos extends StatelessWidget {
  final BookRequestWork work;
  final String Function(String provider) providerLabel;
  final StoreIcons? icons;
  final void Function(String url)? onOpen;

  const RequestSourceLogos({super.key, required this.work, required this.providerLabel, this.icons, this.onOpen});

  @override
  Widget build(BuildContext context) =>
      ReleaseStoreBadges(links: requestSourceLinks(work, providerLabel), icons: icons, onOpen: onOpen);
}
