import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/api_service.dart';
import '../../widgets/adaptive_modal.dart';
import '../../widgets/book_detail_sheet.dart' show showBookDetailSheet;
import '../../widgets/overlay_toast.dart';
import 'timeline_day_card.dart' show TimelineHighlights;
import 'timeline_models.dart';
import 'timeline_session_form.dart';
import 'timeline_time.dart';
import 'timeline_widgets.dart';

/// What a sitting was made of, and what can be done about it.
///
/// [onChanged] runs after its sessions changed, [onOnlyBook] narrows the
/// Timeline to its book and is left out where that is already so.
Future<void> showTimelineSitting(
  BuildContext context, {
  required BookOrbitApiService api,
  required TimelineSitting sitting,
  required TimelineBook? book,
  required TimelineClock clock,
  required String day,
  required String today,
  required VoidCallback onChanged,
  VoidCallback? onOnlyBook,
}) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => _SittingSheet(
    api: api,
    sitting: sitting,
    book: book ?? TimelineBook(id: sitting.bookId, title: 'Untitled', hasCover: false),
    clock: clock,
    day: day,
    today: today,
    page: context,
    onChanged: onChanged,
    onOnlyBook: onOnlyBook,
  ),
);

class _SittingSheet extends StatelessWidget {
  final BookOrbitApiService api;
  final TimelineSitting sitting;
  final TimelineBook book;
  final TimelineClock clock;
  final String day;
  final String today;

  /// The page the sheet opened from, for what opens once it closed.
  final BuildContext page;
  final VoidCallback onChanged;
  final VoidCallback? onOnlyBook;
  const _SittingSheet({
    required this.api,
    required this.sitting,
    required this.book,
    required this.clock,
    required this.day,
    required this.today,
    required this.page,
    required this.onChanged,
    required this.onOnlyBook,
  });

  /// Closes this sheet and opens the next one from the page behind it.
  Future<void> _then(BuildContext context, Future<bool> Function(BuildContext page) next) async {
    Navigator.pop(context);
    if (page.mounted && await next(page)) onChanged();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dim = TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant, fontFeatures: tabular);
    final progress = timelineProgress(sitting.progressFrom, sitting.progressTo);
    final whole = sitting.titleDay;
    final onOnlyBook = this.onOnlyBook;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () {
                Navigator.pop(context);
                if (page.mounted) showBookDetailSheet(page, '${book.id}');
              },
              child: Row(
                children: [
                  TimelineCover(
                    book: book,
                    listening: sitting.listening,
                    height: sitting.listening ? 64 : 78,
                    radius: 8,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          book.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700, height: 1.25),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${weekdayDay(day, today)} \u00b7 ${clock.span(sitting.startedAt, sitting.endedAt)}',
                          style: dim,
                        ),
                        const SizedBox(height: 5),
                        Wrap(
                          spacing: 12,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            TimelineKindTime(listening: sitting.listening, seconds: sitting.seconds),
                            Text(progress.isEmpty ? 'No progress' : progress, style: dim),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant),
                ],
              ),
            ),
            for (final m in sitting.milestones) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  TimelineMilestoneChip(m),
                  if (timelineStory(m) case final story when story.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    Expanded(child: Text(story, style: dim)),
                  ],
                ],
              ),
            ],
            if (whole != null && whole.sittings > 1) ...[
              const SizedBox(height: 10),
              Text(
                '${timelineLength(whole.seconds)} with this book ${day == today ? 'today' : 'that day'}, '
                'in ${plural(whole.sittings, 'sitting')}',
                style: dim,
              ),
            ],
            const SizedBox(height: 12),
            Divider(height: 1, color: cs.outlineVariant),
            for (final s in sitting.sessions) _part(context, s),
            Divider(height: 1, color: cs.outlineVariant),
            if (sitting.highlights.isNotEmpty) ...[
              const SizedBox(height: 14),
              TimelineHighlights(sitting.highlights, count: sitting.highlightCount),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                _act(
                  cs,
                  LucideIcons.calendarClock,
                  'Move',
                  () => _then(context, (page) => _showMove(page, api, sitting, book, clock)),
                ),
                if (onOnlyBook != null) ...[
                  const SizedBox(width: 8),
                  _act(cs, Icons.filter_list_rounded, 'Only this book', () {
                    Navigator.pop(context);
                    onOnlyBook();
                  }),
                ],
                const SizedBox(width: 8),
                _act(
                  cs,
                  LucideIcons.trash2,
                  'Delete',
                  () => _then(context, (page) => _showDelete(page, api, sitting, book, clock, today)),
                  danger: true,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _part(BuildContext context, TimelineSession s) {
    final cs = Theme.of(context).colorScheme;
    final device = timelineDevices[s.device] ?? timelineDevices['unknown']!;
    final progress = timelineProgress(s.progressFrom, s.progressTo);
    return Row(
      children: [
        Tooltip(
          message: device,
          child: Icon(_deviceIcon(s.device), size: 16, color: cs.onSurfaceVariant, semanticLabel: device),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(clock.span(s.startedAt, s.endedAt), style: const TextStyle(fontSize: 13, fontFeatures: tabular)),
        ),
        if (progress.isNotEmpty)
          Text(
            progress,
            style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant, fontFeatures: tabular),
          ),
        const SizedBox(width: 12),
        Text(
          timelineLength(s.secondsOnDay),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, fontFeatures: tabular),
        ),
        IconButton(
          tooltip: 'Edit session',
          visualDensity: VisualDensity.compact,
          icon: Icon(Icons.edit_outlined, size: 17, color: cs.primary),
          onPressed: () => _then(
            context,
            (page) =>
                showEditSession(page, api: api, clock: clock, book: book, session: s, listening: sitting.listening),
          ),
        ),
      ],
    );
  }

  Widget _act(ColorScheme cs, IconData icon, String label, VoidCallback onTap, {bool danger = false}) => Expanded(
    child: Material(
      color: cs.surfaceContainerHigh,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 19, color: danger ? cs.error : cs.primary),
              const SizedBox(height: 4),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: danger ? cs.error : null),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

IconData _deviceIcon(String device) => switch (device) {
  'android' => Icons.phone_android_rounded,
  'ios' => Icons.phone_iphone_rounded,
  'watchos' => Icons.watch_rounded,
  'web' => Icons.language_rounded,
  'koreader' || 'kobo' => Icons.tablet_android_rounded,
  'manual' => Icons.edit_note_rounded,
  _ => Icons.devices_rounded,
};

/// "Started Dec 3, 20 days" beside a Finished chip; empty for a start.
String timelineStory(TimelineMilestone m) {
  final (start, end, days) = (m.startedOn, m.endedOn, m.days);
  if (m.kind == TimelineMilestoneKind.started || start == null || end == null) return '';
  if (start == end) return 'Started this day';
  return 'Started ${shortDay(start)}${days == null ? '' : ', ${plural(days, 'day')}'}';
}

Future<bool> _showMove(
  BuildContext context,
  BookOrbitApiService api,
  TimelineSitting sitting,
  TimelineBook book,
  TimelineClock clock,
) async =>
    await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _MoveSheet(api: api, sitting: sitting, book: book, clock: clock),
    ) ??
    false;

class _MoveSheet extends StatefulWidget {
  final BookOrbitApiService api;
  final TimelineSitting sitting;
  final TimelineBook book;
  final TimelineClock clock;
  const _MoveSheet({required this.api, required this.sitting, required this.book, required this.clock});

  @override
  State<_MoveSheet> createState() => _MoveSheetState();
}

class _MoveSheetState extends State<_MoveSheet> {
  late final DateTime _from = widget.sitting.wholeStart;
  late final DateTime _shown = () {
    final d = widget.clock.wall(_from);
    return DateTime(d.year, d.month, d.day, d.hour, d.minute);
  }();
  late DateTime _to = _shown;
  bool _busy = false;
  String? _error;

  Future<void> _move() async {
    if (_to == _shown) return Navigator.pop(context, false);
    final target = widget.clock.instant(_to);
    // Every part keeps its distance to the first, so the last one decides
    // whether this reaches into the future.
    final last = widget.sitting.sessions.map((s) => s.startedAt).fold(_from, (a, b) => b.isAfter(a) ? b : a);
    if (target.add(last.difference(_from)).isAfter(DateTime.now())) {
      return setState(() => _error = 'A session cannot start in the future.');
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final failed = await widget.api.stacksMoveSessions(widget.book.id, [
      for (final s in widget.sitting.sessions) s.id,
    ], target);
    if (!mounted) return;
    if (failed != null) {
      return setState(() {
        _busy = false;
        _error = failed;
      });
    }
    showOverlayToast(context, 'Sitting moved', icon: Icons.check_rounded);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sitting;
    final parts = s.sessions.length;
    return SessionSheetFrame(
      title: 'Move sitting',
      action: 'Move',
      busy: _busy,
      error: _error,
      onAction: _move,
      children: [
        SessionBookLine(book: widget.book, listening: s.listening),
        const SizedBox(height: 12),
        _facts(
          context,
          '${timelineLength(s.wholeSeconds)}${parts > 1 ? ' in $parts parts' : ''}, '
          '${widget.clock.span(s.wholeStart, s.wholeEnd)}. The time spent stays the same.'
          '${s.crossesMidnight ? ' This sitting crosses midnight, so both days change.' : ''}',
        ),
        const SizedBox(height: 16),
        SessionStartFields(
          clock: widget.clock,
          value: _to,
          onChanged: (v) => setState(() {
            _to = v;
            _error = null;
          }),
        ),
      ],
    );
  }
}

Widget _facts(BuildContext context, String text) =>
    Text(text, style: TextStyle(fontSize: 13, height: 1.45, color: Theme.of(context).colorScheme.onSurfaceVariant));

Future<bool> _showDelete(
  BuildContext context,
  BookOrbitApiService api,
  TimelineSitting sitting,
  TimelineBook book,
  TimelineClock clock,
  String today,
) async =>
    await showAppSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _DeleteSheet(api: api, sitting: sitting, book: book, clock: clock, today: today),
    ) ??
    false;

class _DeleteSheet extends StatefulWidget {
  final BookOrbitApiService api;
  final TimelineSitting sitting;
  final TimelineBook book;
  final TimelineClock clock;
  final String today;
  const _DeleteSheet({
    required this.api,
    required this.sitting,
    required this.book,
    required this.clock,
    required this.today,
  });

  @override
  State<_DeleteSheet> createState() => _DeleteSheetState();
}

class _DeleteSheetState extends State<_DeleteSheet> {
  bool _busy = false;
  String? _error;

  Future<void> _delete() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final failed = await widget.api.stacksDeleteSessions(widget.book.id, [
      for (final s in widget.sitting.sessions) s.id,
    ]);
    if (!mounted) return;
    if (failed != null) {
      return setState(() {
        _busy = false;
        _error = failed;
      });
    }
    showOverlayToast(context, 'Sitting deleted', icon: Icons.check_rounded);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.sitting;
    final parts = s.sessions.length;
    return SessionSheetFrame(
      title: 'Delete sitting?',
      action: 'Delete',
      danger: true,
      busy: _busy,
      error: _error,
      onAction: _delete,
      children: [
        SessionBookLine(book: widget.book, listening: s.listening),
        const SizedBox(height: 12),
        _facts(
          context,
          '${widget.clock.span(s.wholeStart, s.wholeEnd)} on ${weekdayDay(widget.clock.dayOf(s.wholeStart), widget.today)}, '
          '${timelineLength(s.wholeSeconds)}${parts > 1 ? ' in $parts parts' : ''}. '
          'It also leaves Stats and the streak. This cannot be undone.'
          '${s.crossesMidnight ? ' It crosses midnight, so both days change.' : ''}',
        ),
      ],
    );
  }
}
