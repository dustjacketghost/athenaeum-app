import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../widgets/adaptive_modal.dart';
import '../../widgets/expressive.dart';
import '../../widgets/overlay_toast.dart';
import '../brand/title_font.dart';
import '../dates.dart';
import 'session_draft.dart';
import 'timeline_book_picker.dart';
import 'timeline_edits.dart';
import 'timeline_models.dart';
import 'timeline_time.dart';
import 'timeline_widgets.dart';

/// Adds a session by hand. [timelineEdits] tells once it is saved.
Future<void> showAddSession(
  BuildContext context, {
  required BookOrbitApiService api,
  required TimelineClock clock,
  required List<TimelineBook> recent,
  TimelineBook? book,
  String? day,
}) => _show(context, _SessionForm(api: api, clock: clock, recent: recent, book: book, day: day));

/// Changes one recorded session. [timelineEdits] tells once it is saved.
Future<void> showEditSession(
  BuildContext context, {
  required BookOrbitApiService api,
  required TimelineClock clock,
  required TimelineBook book,
  required TimelineSession session,
  required bool listening,
}) => _show(context, _SessionForm(api: api, clock: clock, book: book, session: session, listening: listening));

Future<void> _show(BuildContext context, Widget form) => showAppSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => form,
);

/// A sheet with a title, fields, why it couldn't be saved, and one button.
class SessionSheetFrame extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final String action;
  final bool danger;
  final bool busy;
  final String? error;
  final VoidCallback? onAction;
  const SessionSheetFrame({
    super.key,
    required this.title,
    required this.children,
    required this.action,
    required this.onAction,
    this.danger = false,
    this.busy = false,
    this.error,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final error = this.error;
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: const TextStyle(fontFamily: stacksTitleFont, fontSize: 18, fontWeight: FontWeight.w700)),
            const SizedBox(height: 14),
            ...children,
            if (error != null) ...[
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(error, style: TextStyle(fontSize: 13, color: cs.error)),
              ),
            ],
            const SizedBox(height: 18),
            FilledButton(
              style: danger ? FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError) : null,
              onPressed: busy ? null : onAction,
              child: busy
                  ? const SizedBox(width: 20, height: 20, child: AdaptiveSpinner(strokeWidth: 2))
                  : Text(action),
            ),
          ],
        ),
      ),
    );
  }
}

/// A date and a time side by side, each opening its picker.
class SessionStartFields extends StatelessWidget {
  final TimelineClock clock;
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  const SessionStartFields({super.key, required this.clock, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final today = clock.dayOf(DateTime.now());
    return Row(
      children: [
        Expanded(
          child: _Field(
            label: 'Date',
            value: weekdayDay(dayKey(value), today),
            icon: Icons.calendar_today_rounded,
            onTap: () async {
              final last = parseDay(today);
              final picked = await showDatePicker(
                context: context,
                initialDate: value.isAfter(last) ? last : value,
                firstDate: DateTime(1970),
                lastDate: last,
              );
              if (picked != null) {
                onChanged(DateTime(picked.year, picked.month, picked.day, value.hour, value.minute));
              }
            },
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _Field(
            label: 'Starts at',
            value: clock.timeOfWall(value),
            icon: Icons.schedule_rounded,
            onTap: () async {
              final picked = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(value));
              if (picked != null) {
                onChanged(DateTime(value.year, value.month, value.day, picked.hour, picked.minute));
              }
            },
          ),
        ),
      ],
    );
  }
}

class _Field extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final VoidCallback onTap;
  const _Field({required this.label, required this.value, required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: InputDecorator(
        decoration: _box(label).copyWith(suffixIcon: Icon(icon, size: 18)),
        child: Text(value, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    ),
  );
}

InputDecoration _box(String label, {String? suffix}) => InputDecoration(
  labelText: label,
  suffixText: suffix,
  isDense: true,
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
);

/// The book a session belongs to.
class SessionBookLine extends StatelessWidget {
  final TimelineBook? book;
  final bool listening;
  final VoidCallback? onTap;
  const SessionBookLine({super.key, required this.book, this.listening = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final book = this.book;
    return Material(
      color: cs.surfaceContainerHigh.withValues(alpha: 0.6),
      borderRadius: BorderRadius.circular(12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              TimelineCover(book: book, listening: listening, height: 48),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      book?.title ?? 'Choose a book',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    if (book != null && book.authors.isNotEmpty)
                      Text(
                        book.authors.join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                      ),
                  ],
                ),
              ),
              if (onTap != null) Icon(Icons.expand_more_rounded, size: 20, color: cs.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}

class _SessionForm extends StatefulWidget {
  final BookOrbitApiService api;
  final TimelineClock clock;
  final List<TimelineBook> recent;
  final TimelineBook? book;
  final TimelineSession? session;
  final bool listening;
  final String? day;
  const _SessionForm({
    required this.api,
    required this.clock,
    this.recent = const [],
    this.book,
    this.session,
    this.listening = false,
    this.day,
  });

  @override
  State<_SessionForm> createState() => _SessionFormState();
}

class _SessionFormState extends State<_SessionForm> {
  late TimelineBook? _book = widget.book;
  late final _draft = SessionDraft(
    widget.clock,
    original: widget.session,
    pageCount: _book?.pageCount,
    day: widget.day,
  );
  late final _hours = TextEditingController(text: _draft.hours);
  late final _minutes = TextEditingController(text: _draft.minutes);
  late final _percent = TextEditingController(text: _draft.percent);
  late final _page = TextEditingController(text: _draft.page);
  late final _pages = TextEditingController(text: _draft.pages);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_hours, _minutes, _percent, _page, _pages]) {
      c.dispose();
    }
    super.dispose();
  }

  void _edit(VoidCallback change) => setState(() {
    change();
    _error = null;
  });

  void _progressShown() {
    _percent.text = _draft.percent;
    _page.text = _draft.page;
    _pages.text = _draft.pages;
  }

  Future<void> _chooseBook() async {
    final picked = await pickTimelineBook(context, api: widget.api, recent: widget.recent);
    if (picked == null || !mounted) return;
    _edit(() {
      _book = picked;
      _draft.usePageCount(picked.pageCount);
      _progressShown();
    });
  }

  Future<void> _save() async {
    final book = _book;
    final problem = book == null ? 'Choose a book first.' : _draft.error;
    if (problem != null) return setState(() => _error = problem);
    final session = widget.session;
    final changes = _draft.changes;
    if (session != null && changes.isEmpty) return Navigator.pop(context);
    setState(() {
      _busy = true;
      _error = null;
    });
    final failed = session == null
        ? await widget.api.stacksAddSession(
            book!.id,
            startedAt: _draft.startedAt,
            minutes: _draft.totalMinutes!,
            endProgress: _draft.endProgress,
          )
        : await widget.api.stacksEditSession(book!.id, session.id, changes);
    if (failed == null) timelineEdits.value++;
    if (!mounted) return;
    if (failed != null) {
      return setState(() {
        _busy = false;
        _error = failed;
      });
    }
    showOverlayToast(context, session == null ? 'Session added' : 'Session changed', icon: Icons.check_rounded);
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final adding = widget.session == null;
    final ends = _draft.endedAt;
    final otherDay = ends != null && widget.clock.dayOf(ends) != dayKey(_draft.start);
    Widget number(
      TextEditingController c,
      String label,
      ValueChanged<String> set, {
      String? suffix,
      bool decimal = false,
    }) => TextField(
      controller: c,
      enabled: !_busy,
      keyboardType: TextInputType.numberWithOptions(decimal: decimal),
      decoration: _box(label, suffix: suffix),
      onChanged: (v) => _edit(() => set(v)),
    );
    return SessionSheetFrame(
      title: adding ? 'Add session' : 'Edit session',
      action: adding ? 'Add' : 'Save',
      busy: _busy,
      error: _error,
      onAction: _save,
      children: [
        SessionBookLine(book: _book, listening: widget.listening, onTap: adding && !_busy ? _chooseBook : null),
        const SizedBox(height: 16),
        SessionStartFields(clock: widget.clock, value: _draft.start, onChanged: (v) => _edit(() => _draft.start = v)),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(child: number(_hours, 'Hours', (v) => _draft.hours = v)),
            const SizedBox(width: 10),
            Expanded(child: number(_minutes, 'Minutes', (v) => _draft.minutes = v)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                ends == null
                    ? ''
                    : 'Ends ${otherDay ? '${shortDay(widget.clock.dayOf(ends))}, ' : ''}${widget.clock.time(ends)}',
                style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            if (_draft.inPages) ...[
              Expanded(child: number(_page, 'Page at the end', (v) => _draft.page = v)),
              const SizedBox(width: 10),
              Expanded(child: number(_pages, 'of', (v) => _draft.pages = v)),
            ] else
              Expanded(
                child: number(_percent, 'Progress at the end', (v) => _draft.percent = v, suffix: '%', decimal: true),
              ),
            const SizedBox(width: 10),
            SegmentedButton<bool>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 4)),
              segments: const [
                ButtonSegment(value: false, label: Text('%')),
                ButtonSegment(value: true, label: Text('Page')),
              ],
              selected: {_draft.inPages},
              onSelectionChanged: _busy
                  ? null
                  : (v) => _edit(() {
                      _draft.showIn(pages: v.first);
                      _progressShown();
                    }),
            ),
          ],
        ),
      ],
    );
  }
}
