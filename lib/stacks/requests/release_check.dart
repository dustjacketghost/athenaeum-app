import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../services/book_requests.dart';
import '../site_icons.dart';
import 'stacks_request_row.dart';

/// What one book site said when asked for a request's release date.
class ReleaseCheckSite {
  final String label;

  /// found, no_date, not_found or failed.
  final String result;
  final DateTime? date;
  final String? outcome;
  final String? reason;
  final int? httpStatus;

  ReleaseCheckSite.fromJson(Map<String, dynamic> json)
      : label = json['label'] as String? ?? '${json['provider'] ?? ''}',
        result = json['result'] as String? ?? 'failed',
        date = json['date'] is String ? DateTime.tryParse(json['date'] as String) : null,
        outcome = json['outcome'] as String?,
        reason = json['problem'] is Map ? json['problem']['reason'] as String? : null,
        httpStatus = json['problem'] is Map ? (json['problem']['httpStatus'] as num?)?.toInt() : null;

  /// A short label, as on the website.
  String get text => switch (result) {
        'found' => '$label: ${date == null ? 'found' : DateFormat.yMMMd().format(date!)}',
        'no_date' => '$label: no date',
        'not_found' => '$label: not found',
        _ => switch (reason) {
            'bot_check' => '$label: bot check',
            'refused' => httpStatus == null ? '$label: refused' : '$label: refused ($httpStatus)',
            'unreadable' => '$label: unreadable page',
            _ => switch (outcome) {
                'timeout' => '$label: timed out',
                'throttled' => '$label: rate limited',
                _ => '$label: unreachable',
              },
          },
      };
}

extension StacksReleaseCheck on BookRequest {
  /// Older servers have no release check and leave the field out altogether.
  bool get canCheckRelease => raw.containsKey('releaseCheck');

  List<ReleaseCheckSite> get releaseCheckSites {
    final check = raw['releaseCheck'];
    final sites = check is Map ? check['sites'] : null;
    return [
      if (sites is List)
        for (final site in sites)
          if (site is Map) ReleaseCheckSite.fromJson(Map<String, dynamic>.from(site)),
    ];
  }

  /// How the check that just finished went, for a short message.
  String get releaseCheckMessage {
    final sites = releaseCheckSites;
    final date = releaseDate;
    if (date != null && sites.any((s) => s.result == 'found')) return 'Release date: ${DateFormat.yMMMd().format(date)}';
    if (sites.isEmpty) return 'No book sites are on';
    final failed = sites.where((s) => s.result == 'failed');
    if (failed.isEmpty) return 'No site lists this format';
    return failed.map((s) => s.text).join(' · ');
  }
}

/// Asks the book sites for the release date again. Holding it lists what each
/// one said last time.
class ReleaseCheckButton extends StatelessWidget {
  final BookRequest request;
  final VoidCallback onPressed;
  const ReleaseCheckButton({super.key, required this.request, required this.onPressed});

  @override
  Widget build(BuildContext context) => IconButton(
        onPressed: onPressed,
        tooltip: ['Check again', for (final s in request.releaseCheckSites) s.text].join('\n'),
        icon: Icon(SiteIcons.refreshCw, size: 15, color: Theme.of(context).colorScheme.onSurfaceVariant),
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints.tightFor(width: 36, height: 28),
        style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
      );
}

/// What each site said, one line each with a coloured dot.
class ReleaseCheckAnswers extends StatelessWidget {
  final BookRequest request;
  const ReleaseCheckAnswers({super.key, required this.request});

  @override
  Widget build(BuildContext context) {
    final sites = request.releaseCheckSites;
    if (sites.isEmpty) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Release date', style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 4),
        for (final site in sites)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 6,
                height: 6,
                margin: const EdgeInsets.only(top: 6, right: 8),
                decoration: BoxDecoration(color: _dot(context, site.result), shape: BoxShape.circle),
              ),
              Expanded(child: Text(site.text, style: tt.bodySmall)),
            ]),
          ),
      ]),
    );
  }
}

/// The same tones as the statuses: a date is good news, a refusal needs a look.
Color _dot(BuildContext context, String result) => switch (result) {
      'found' => stacksTrackingColor(context, 'grabbed'),
      'no_date' => stacksTrackingColor(context, 'not_yet_released'),
      'failed' => stacksTrackingColor(context, 'format_not_available'),
      _ => Theme.of(context).colorScheme.outline,
    };
