import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import 'timeline_edits.dart';
import 'timeline_models.dart';
import 'timeline_screen.dart';
import 'timeline_sitting_sheet.dart';
import 'timeline_time.dart';
import 'timeline_widgets.dart';

typedef _Latest = ({TimelineDays page, List<({String day, TimelineSitting sitting})> sittings});

/// The last few sittings on Stats, with the way to the Timeline. Nothing at
/// all until the server has a Timeline with something on it.
class TimelineStatsSection extends StatefulWidget {
  final Widget title;

  /// Stats' own numbers: new ones ask for the sittings again.
  final Object? stats;
  const TimelineStatsSection({super.key, required this.title, required this.stats});

  @override
  State<TimelineStatsSection> createState() => _TimelineStatsSectionState();
}

class _TimelineStatsSectionState extends State<TimelineStatsSection> {
  static const _count = 3;

  /// The last answer, so the section doesn't drop in late every time.
  static (BookOrbitApiService, _Latest)? _kept;

  int _loads = 0;

  BookOrbitApiService? get _api {
    final api = context.read<AuthProvider>().apiService;
    return api is BookOrbitApiService ? api : null;
  }

  @override
  void initState() {
    super.initState();
    timelineEdits.addListener(_load);
    _load();
  }

  @override
  void dispose() {
    timelineEdits.removeListener(_load);
    super.dispose();
  }

  @override
  void didUpdateWidget(TimelineStatsSection old) {
    super.didUpdateWidget(old);
    if (!identical(old.stats, widget.stats)) _load();
  }

  Future<void> _load() async {
    final api = _api;
    if (api == null) return;
    final load = ++_loads;
    try {
      if (!await api.stacksTimelineAvailable()) return;
      final page = await api.stacksTimelineDays(const TimelineFilters(), limit: _count);
      if (!mounted || load != _loads) return;
      final sittings = [
        for (final d in page.days)
          for (final s in d.sittings) (day: d.day, sitting: s),
      ];
      setState(() => _kept = (api, (page: page, sittings: sittings.take(_count).toList())));
    } catch (e) {
      debugPrint('[Stacks] timeline on stats: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final kept = _kept;
    if (kept == null || !identical(kept.$1, _api) || kept.$2.sittings.isEmpty) return const SizedBox();
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: widget.title),
            InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => TimelineScreen.open(context),
              child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 0, 6),
                child: Row(
                  children: [
                    Text(
                      'See all',
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: cs.primary),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 18, color: cs.primary),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        _card(context, kept.$1, kept.$2),
        const SizedBox(height: 28),
      ],
    );
  }

  /// Each day under its name, as on the Timeline itself.
  Widget _card(BuildContext context, BookOrbitApiService api, _Latest latest) {
    final cs = Theme.of(context).colorScheme;
    final clock = TimelineClock(latest.page.timezone, hours24: MediaQuery.alwaysUse24HourFormatOf(context));
    final today = clock.dayOf(DateTime.now());
    final books = {for (final b in latest.page.books) b.id: b};
    final rows = latest.sittings;
    return TimelineCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, (:day, :sitting)) in rows.indexed) ...[
            if (i == 0 || rows[i - 1].day != day)
              Container(
                color: cs.surfaceContainerHigh.withValues(alpha: 0.7),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                child: Text(
                  dayHeading(day, today),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
                ),
              ),
            TimelineSittingRow(
              sitting: sitting,
              book: books[sitting.bookId],
              clock: clock,
              first: i == 0 || rows[i - 1].day != day,
              last: i == rows.length - 1 || rows[i + 1].day != day,
              onTap: () => showTimelineSitting(
                context,
                api: api,
                sitting: sitting,
                book: books[sitting.bookId],
                clock: clock,
                day: day,
                today: today,
                onOnlyBook: () => TimelineScreen.open(context, book: books[sitting.bookId]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
