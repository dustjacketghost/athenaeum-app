import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/book_requests.dart';
import '../site_icons.dart';
import 'release_check.dart';

/// Dawson's Stacks: the fork's request fields Absorb doesn't read.
extension StacksRequestFields on BookRequest {
  /// One of [stacksTrackingStatuses], the automatic-only check_failed, or null.
  String? get trackingStatus => raw['trackingStatus'] as String?;

  /// The tracking status follows the release date rather than a choice.
  bool get trackingAuto => raw['trackingStatusAuto'] == true;

  /// The full release date as YYYY-MM-DD, when known.
  DateTime? get releaseDate {
    final value = raw['publishedDate'];
    return value is String ? DateTime.tryParse(value) : null;
  }

  /// "The Expanse #6.5", the name alone without a number, or null for a
  /// standalone book.
  String? get seriesLine {
    final name = seriesName;
    if (name == null) return null;
    final index = seriesIndex;
    if (index == null) return name;
    return '$name #${index == index.truncate() ? index.truncate() : index}';
  }
}

/// The statuses that can be set by hand.
const stacksTrackingStatuses = ['format_not_available', 'not_yet_released', 'missing', 'grabbed'];

String stacksTrackingLabel(String? status) => switch (status) {
      'format_not_available' => 'Format Not Available',
      'check_failed' => "Couldn't Check",
      'not_yet_released' => 'Not Yet Released',
      'missing' => 'Missing',
      'grabbed' => 'Grabbed',
      _ => 'None',
    };

/// The web's Status column shows the tracking status while a request is only
/// waiting: approved, or failed when nothing downloads by itself.
bool stacksShowsTracking(String status, bool automaticDownloads) =>
    status == 'approved' || (status == 'failed' && !automaticDownloads);

/// Who may change a request's tracking status, as on the website.
bool stacksCanTrack(BookRequest r, {required String? userId, required bool canManage, required bool canSelfFulfil}) {
  if (r.status == 'available') return false;
  if (canManage) return true;
  if (userId == null) return false;
  return '${r.userId}' == userId || (canSelfFulfil && '${r.fulfillerUserId}' == userId);
}

/// Folds an e-book and audiobook asked for together into one row, in list
/// order, as the website does.
List<List<BookRequest>> stacksPairRows(List<BookRequest> items) {
  final byId = {for (final r in items) r.id: r};
  final used = <int>{};
  final rows = <List<BookRequest>>[];
  for (final r in items) {
    if (used.contains(r.id)) continue;
    used.add(r.id);
    final companion = r.companionRequestId == null ? null : byId[r.companionRequestId];
    if (companion != null && !used.contains(companion.id)) {
      used.add(companion.id);
      final halves = [r, companion]..sort((a, b) => a.mediaKind == 'ebook' ? -1 : (b.mediaKind == 'ebook' ? 1 : 0));
      rows.add(halves);
    } else {
      rows.add([r]);
    }
  }
  return rows;
}

Color stacksMediaColor(BuildContext context, String mediaKind) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (mediaKind) {
    'audiobook' => dark ? const Color(0xFFB48CF0) : const Color(0xFF8A55D6),
    'ebook' => dark ? const Color(0xFF6AA8F0) : const Color(0xFF3D7FD6),
    _ => Theme.of(context).colorScheme.onSurfaceVariant,
  };
}

IconData stacksMediaIcon(String mediaKind) =>
    mediaKind == 'audiobook' ? SiteIcons.headphones : SiteIcons.bookOpen;

Color stacksTrackingColor(BuildContext context, String? status) {
  final dark = Theme.of(context).brightness == Brightness.dark;
  return switch (status) {
    'format_not_available' => dark ? const Color(0xFFF0B45A) : const Color(0xFFB7791F),
    'not_yet_released' => dark ? const Color(0xFF6AA8F0) : const Color(0xFF2B6CB0),
    'missing' => Theme.of(context).colorScheme.error,
    'grabbed' => dark ? const Color(0xFF68C98A) : const Color(0xFF2F855A),
    _ => Theme.of(context).colorScheme.onSurfaceVariant,
  };
}

/// One row of the request list, laid out like the website's phone list: the
/// cover (both for a pair), title, author and formats, when it was asked
/// for, then a status line and a release date for each format.
class StacksRequestRow extends StatelessWidget {
  final List<BookRequest> halves;
  final Widget Function(BookRequest r, double width, double height) cover;
  final String requested;
  final String? requester;
  final bool automaticDownloads;
  final String Function(String status) statusLabel;
  final Color Function(String status) statusColor;
  final String Function(BookRequest r) outcome;
  final bool Function(BookRequest r) canTrack;
  final void Function(BookRequest r, String? choice) onTrack;

  /// Looks a request's release date up again.
  final void Function(BookRequest r) onCheckRelease;
  final void Function(BookRequest r) onOpen;
  final Set<int> busy;

  /// The next step for a half (approve, find a release), or null.
  final Widget? Function(BookRequest r) step;

  const StacksRequestRow({
    super.key,
    required this.halves,
    required this.cover,
    required this.requested,
    required this.requester,
    required this.automaticDownloads,
    required this.statusLabel,
    required this.statusColor,
    required this.outcome,
    required this.canTrack,
    required this.onTrack,
    required this.onCheckRelease,
    required this.onOpen,
    required this.busy,
    required this.step,
  });

  bool get _pair => halves.length > 1;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final first = halves.first;
    final muted = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    final steps = [
      for (final h in halves)
        if (!busy.contains(h.id))
          if (step(h) case final w?) (h, w),
    ];

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onOpen(first),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _covers(),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(first.title,
                    maxLines: 2, overflow: TextOverflow.ellipsis, style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: 2),
                if (first.seriesLine case final series?)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 1),
                    child: Text(series, maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                  ),
                Row(children: [
                  if (first.authors.isNotEmpty) ...[
                    Flexible(child: Text(first.authors.join(', '), maxLines: 1, overflow: TextOverflow.ellipsis, style: muted)),
                    Text('  ·  ', style: muted),
                  ],
                  for (final h in halves) ...[
                    Icon(stacksMediaIcon(h.mediaKind), size: 13, color: stacksMediaColor(context, h.mediaKind)),
                    const SizedBox(width: 3),
                  ],
                  Text(_pair ? 'Both formats' : (first.mediaKind == 'audiobook' ? 'Audiobook' : 'Ebook'), style: muted),
                ]),
                for (final h in halves)
                  if (h.narrator case final narrator?)
                    Padding(
                      padding: const EdgeInsets.only(top: 3, bottom: 1),
                      child: Row(children: [
                        Icon(LucideIcons.mic, size: 13, color: cs.primary, semanticLabel: 'Narrator'),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Text(narrator,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: tt.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
                        ),
                      ]),
                    ),
                const SizedBox(height: 2),
                Text(requester == null ? requested : '$requester · $requested',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: muted),
                const SizedBox(height: 8),
                for (final h in halves) _statusLine(context, h),
                const SizedBox(height: 4),
                for (final h in halves) _releaseLine(context, h),
                if (steps.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 6, children: [
                    for (final (h, w) in steps)
                      _pair
                          ? Row(mainAxisSize: MainAxisSize.min, children: [
                              Icon(stacksMediaIcon(h.mediaKind), size: 14, color: stacksMediaColor(context, h.mediaKind)),
                              const SizedBox(width: 4),
                              w,
                            ])
                          : w,
                  ]),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _covers() {
    if (!_pair) return ClipRRect(borderRadius: BorderRadius.circular(4), child: cover(halves.first, 36, 54));
    return SizedBox(
      width: 44,
      height: 58,
      child: Stack(children: [
        Positioned(
            right: 0, bottom: 0, child: ClipRRect(borderRadius: BorderRadius.circular(4), child: cover(halves[1], 34, 34))),
        Positioned(
            left: 0, top: 0, child: ClipRRect(borderRadius: BorderRadius.circular(4), child: cover(halves[0], 30, 46))),
      ]),
    );
  }

  Widget _statusLine(BuildContext context, BookRequest h) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final tracking = stacksShowsTracking(h.status, automaticDownloads);
    final downloading = h.status == 'downloading' && h.download != null;
    final text = tracking ? null : outcome(h);
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(children: [
        Icon(stacksMediaIcon(h.mediaKind), size: 14, color: stacksMediaColor(context, h.mediaKind)),
        const SizedBox(width: 8),
        if (busy.contains(h.id))
          const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
        else if (tracking)
          Row(mainAxisSize: MainAxisSize.min, children: [
            _TrackingPill(request: h, editable: canTrack(h), onTrack: onTrack),
            if (h.releaseDate == null && h.canCheckRelease && canTrack(h))
              ReleaseCheckButton(request: h, onPressed: () => onCheckRelease(h)),
          ])
        else
          _Pill(label: statusLabel(h.status), color: statusColor(h.status), dot: true),
        if (downloading) ...[
          const SizedBox(width: 8),
          SizedBox(
            width: 48,
            child: LinearProgressIndicator(
              value: h.download!.progressPercent / 100,
              minHeight: 5,
              borderRadius: BorderRadius.circular(3),
            ),
          ),
        ],
        if (text != null && text != statusLabel(h.status)) ...[
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: tt.bodySmall?.copyWith(color: h.status == 'failed' ? cs.error : cs.onSurfaceVariant)),
          ),
        ] else
          const Spacer(),
      ]),
    );
  }

  Widget _releaseLine(BuildContext context, BookRequest h) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final date = h.releaseDate;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(children: [
        Icon(stacksMediaIcon(h.mediaKind), size: 14, color: stacksMediaColor(context, h.mediaKind)),
        const SizedBox(width: 8),
        Text('Released ${date == null ? 'N/A' : DateFormat.yMMMd().format(date)}',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      ]),
    );
  }
}

class _Pill extends StatelessWidget {
  final String label;
  final Color color;
  final bool dot;
  final bool sparkle;
  final bool dashed;
  final bool chevron;
  const _Pill({
    required this.label,
    required this.color,
    this.dot = false,
    this.sparkle = false,
    this.dashed = false,
    this.chevron = false,
  });

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Container(
      height: 22,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: dashed ? Colors.transparent : color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: color.withValues(alpha: dashed ? 0.5 : 0.4)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (sparkle)
          Icon(SiteIcons.sparkles, size: 12, color: color)
        else if (dot)
          Container(width: 6, height: 6, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        if (sparkle || dot) const SizedBox(width: 5),
        Text(label, style: tt.labelMedium?.copyWith(color: color, fontWeight: FontWeight.w600, height: 1)),
        if (chevron) ...[const SizedBox(width: 2), Icon(SiteIcons.chevronDown, size: 14, color: color)],
      ]),
    );
  }
}

/// The tracking status, as a pill that opens a menu when it may be changed.
class _TrackingPill extends StatelessWidget {
  final BookRequest request;
  final bool editable;
  final void Function(BookRequest r, String? choice) onTrack;
  const _TrackingPill({required this.request, required this.editable, required this.onTrack});

  @override
  Widget build(BuildContext context) {
    final status = request.trackingStatus;
    final color = stacksTrackingColor(context, status);
    final pill = _Pill(
      label: stacksTrackingLabel(status),
      color: color,
      dot: !request.trackingAuto,
      sparkle: request.trackingAuto,
      dashed: status == null,
      chevron: editable,
    );
    if (!editable) {
      return status == null
          ? Text('-', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))
          : Tooltip(message: request.trackingAuto ? 'Set automatically from the release date' : '', child: pill);
    }
    return PopupMenuButton<String>(
      tooltip: 'Tracking status',
      padding: EdgeInsets.zero,
      onSelected: (value) => onTrack(request, value == 'none' ? null : value),
      itemBuilder: (context) => [
        const PopupMenuItem(enabled: false, height: 28, child: Text('AUTOMATIC')),
        CheckedPopupMenuItem(
          value: 'auto',
          checked: request.trackingAuto,
          child: Text(request.trackingAuto ? stacksTrackingLabel(status) : 'Automatic (from release date)'),
        ),
        const PopupMenuDivider(),
        const PopupMenuItem(enabled: false, height: 28, child: Text('SET BY HAND')),
        CheckedPopupMenuItem(
          value: 'none',
          checked: !request.trackingAuto && status == null,
          child: const Text('None'),
        ),
        for (final s in stacksTrackingStatuses)
          CheckedPopupMenuItem(
            value: s,
            checked: !request.trackingAuto && status == s,
            child: Text(stacksTrackingLabel(s)),
          ),
      ],
      child: pill,
    );
  }
}
