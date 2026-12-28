import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../providers/library_provider.dart';
import '../../services/api_service.dart';
import '../../widgets/absorb_page_header.dart';
import '../../widgets/expressive.dart';
import '../../widgets/overlay_toast.dart';
import '../brand/title_font.dart';
import '../layout/header_pill.dart';
import 'timeline_calendar.dart';
import 'timeline_controller.dart';
import 'timeline_day_card.dart';
import 'timeline_edits.dart';
import 'timeline_filter_sheet.dart';
import 'timeline_models.dart';
import 'timeline_session_form.dart';
import 'timeline_sitting_sheet.dart';
import 'timeline_time.dart';
import 'timeline_widgets.dart';

/// Athenaeum: the website's Timeline, every reading day with its sittings. The
/// month on top opens a calendar of covers.
class TimelineScreen extends StatefulWidget {
  /// Narrowed to this book from the start.
  final TimelineBook? book;
  const TimelineScreen({super.key, this.book});

  static Future<void> open(BuildContext context, {TimelineBook? book}) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => TimelineScreen(book: book)));

  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen> {
  TimelineController? _timeline;
  final _scroll = ScrollController(keepScrollOffset: false);
  final _viewport = GlobalKey();
  final _shown = <int, BuildContext>{};
  final _search = TextEditingController();
  Timer? _typing;
  bool _searching = false;

  /// The book the list is narrowed to, kept for its title.
  TimelineBook? _onlyBook;

  /// The day at the top when the list opens; a new view starts from it.
  String? _anchor;
  int _view = 0;
  int _lists = 0;
  final _topDay = ValueNotifier<String?>(null);

  /// Set while the calendar is open.
  String? _month;
  String? _selected;

  @override
  void initState() {
    super.initState();
    _onlyBook = widget.book;
    final api = context.read<AuthProvider>().apiService;
    if (api is BookOrbitApiService) {
      _timeline = TimelineController(api)
        ..load(TimelineFilters(bookId: _onlyBook?.id))
        ..addListener(_onData);
      timelineEdits.addListener(_onEdited);
    }
  }

  @override
  void dispose() {
    timelineEdits.removeListener(_onEdited);
    _typing?.cancel();
    _timeline?.dispose();
    _scroll.dispose();
    _search.dispose();
    _topDay.dispose();
    super.dispose();
  }

  void _onData() {
    if (!mounted) return;
    final timeline = _timeline!;
    setState(() {
      if (timeline.lists != _lists) {
        _lists = timeline.lists;
        _startAt(null);
        if (_month != null) _openCalendar();
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) => _findTop());
  }

  void _startAt(String? day) {
    _anchor = day;
    _view++;
    _shown.clear();
    _topDay.value = day;
  }

  /// The first row that is still in view names the month in the bar.
  void _findTop() {
    if (!mounted || _month != null) return;
    final box = _viewport.currentContext?.findRenderObject();
    final rows = _timeline!.rows;
    if (box is! RenderBox || !box.hasSize) return;
    int? top;
    for (final MapEntry(key: index, value: row) in _shown.entries) {
      if (index >= rows.length || (top != null && index > top) || !row.mounted) continue;
      final render = row.findRenderObject();
      if (render is! RenderBox || !render.attached || !render.hasSize) continue;
      if (render.localToGlobal(Offset(0, render.size.height), ancestor: box).dy > 1) top = index;
    }
    if (top == null) return;
    final day =
        rows.skip(top).whereType<TimelineDayRow>().firstOrNull ?? rows.take(top).whereType<TimelineDayRow>().lastOrNull;
    _topDay.value = day?.day.day;
  }

  void _toggleCalendar() => setState(() {
    if (_month == null) {
      _openCalendar();
      return;
    }
    // Back to the list, at the day that was picked.
    final day = _selected;
    _month = _selected = null;
    _startAt(day);
    WidgetsBinding.instance.addPostFrameCallback((_) => _findTop());
  });

  void _openCalendar() {
    final days = _timeline!.calendar?.days ?? const <TimelineCalendarDay>[];
    final day = _topDay.value ?? days.lastOrNull?.day ?? _timeline!.calendar?.today;
    if (day == null) return;
    _selected = day;
    _month = day.substring(0, 7);
  }

  /// To the month beside this one, on its last day with something on it.
  void _step(int months) {
    final month = addMonths(_month!, months);
    if (!_canShow(month)) return;
    setState(() {
      _month = month;
      _selected = _timeline!.calendar!.days.where((d) => d.day.startsWith(month)).lastOrNull?.day;
    });
  }

  bool _canShow(String month) {
    final calendar = _timeline?.calendar;
    final first = calendar?.days.firstOrNull?.day;
    return first != null &&
        month.compareTo(first.substring(0, 7)) >= 0 &&
        month.compareTo(calendar!.today.substring(0, 7)) <= 0;
  }

  void _filter(TimelineFilters next) => _timeline?.load(next);

  void _onTyped(String text) {
    setState(() {});
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 350), _applySearch);
  }

  void _applySearch() {
    final timeline = _timeline;
    final text = _search.text.trim();
    if (!mounted || timeline == null || text == timeline.filters.search) return;
    _filter(timeline.filters.copyWith(search: text.length > 200 ? text.substring(0, 200) : text));
  }

  void _toggleSearch() {
    setState(() => _searching = !_searching);
    if (_searching) return;
    _typing?.cancel();
    _search.clear();
    _applySearch();
  }

  void _clearFilters() {
    _typing?.cancel();
    _search.clear();
    setState(() {
      _searching = false;
      _onlyBook = null;
    });
    _filter(TimelineFilters(oldestFirst: _timeline!.filters.oldestFirst));
  }

  void _narrowTo(TimelineBook? book) {
    setState(() => _onlyBook = book);
    _filter(_timeline!.filters.copyWith(bookId: () => book?.id));
  }

  void _openFilters() {
    final timeline = _timeline;
    if (timeline == null) return;
    showTimelineFilters(
      context,
      filters: timeline.filters,
      libraries: {
        for (final l in context.read<LibraryProvider>().libraries)
          if (l is Map) ?int.tryParse('${l['id']}'): '${l['name']}',
      },
      // The search or the book may have changed since the sheet opened.
      onChanged: (f) => _filter(
        timeline.filters.copyWith(
          libraryId: () => f.libraryId,
          medium: () => f.medium,
          device: () => f.device,
          oldestFirst: f.oldestFirst,
        ),
      ),
    );
  }

  TimelineClock _clock(BuildContext context) =>
      TimelineClock(_timeline?.calendar?.timezone ?? 'UTC', hours24: MediaQuery.alwaysUse24HourFormatOf(context));

  Future<void> _add() async {
    final timeline = _timeline;
    if (timeline?.calendar == null) return;
    await showAddSession(
      context,
      api: timeline!.api,
      clock: _clock(context),
      recent: timeline.recentBooks,
      book: _onlyBook,
      day: _month == null ? null : _selected,
    );
  }

  void _onEdited() => unawaited(_refresh());

  Future<void> _refresh() async {
    final answered = await _timeline?.refresh() ?? true;
    if (!answered && mounted) {
      showOverlayToast(context, "Couldn't reach the server", icon: Icons.cloud_off_rounded);
    }
  }

  void _openSitting(TimelineSitting sitting, String day) {
    final timeline = _timeline!;
    final book = timeline.books[sitting.bookId];
    showTimelineSitting(
      context,
      api: timeline.api,
      sitting: sitting,
      book: book,
      clock: _clock(context),
      day: day,
      today: timeline.calendar?.today ?? day,
      onOnlyBook: timeline.filters.bookId != null || book == null ? null : () => _narrowTo(book),
    );
  }

  Future<void> _showMore(String day) async {
    final answered = await _timeline!.loadFullDay(day);
    if (!answered && mounted) {
      showOverlayToast(context, 'This day could not be loaded.', icon: Icons.error_outline_rounded);
    }
  }

  @override
  Widget build(BuildContext context) {
    final timeline = _timeline;
    final calendar = timeline?.calendar;
    final hasDays = calendar != null && calendar.days.isNotEmpty;
    return PopScope(
      // Back closes the calendar first, as it opened over the list.
      canPop: _month == null || !hasDays,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && _month != null) _toggleCalendar();
      },
      child: Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: SafeArea(
          bottom: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                children: [
                  _header(context),
                  if (_searching) _searchBar(context),
                  if (_onlyBook case final book?) _bookChip(book),
                  if (hasDays)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                      child: ValueListenableBuilder<String?>(
                        valueListenable: _topDay,
                        builder: (_, top, _) {
                          final month = _month;
                          final day =
                              top ?? (timeline!.filters.oldestFirst ? calendar.days.first : calendar.days.last).day;
                          return TimelineMonthBar(
                            month: timeline!.monthOf(month ?? day.substring(0, 7)),
                            open: month != null,
                            onTap: _toggleCalendar,
                            onOlder: month != null && _canShow(addMonths(month, -1)) ? () => _step(-1) : null,
                            onNewer: month != null && _canShow(addMonths(month, 1)) ? () => _step(1) : null,
                          );
                        },
                      ),
                    ),
                  SizedBox(
                    height: 2,
                    child: (timeline?.loading ?? false) && calendar != null
                        ? const LinearProgressIndicator(minHeight: 2)
                        : null,
                  ),
                  Expanded(
                    child: RefreshIndicator(
                      onRefresh: _refresh,
                      child: !hasDays
                          ? _nothing(context)
                          : _month == null
                          ? _list(context)
                          : _calendar(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final narrowed = (_timeline?.filters.active ?? 0) > 0;
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 20, 0),
      child: Row(
        children: [
          IconButton(
            tooltip: MaterialLocalizations.of(context).backButtonTooltip,
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          Expanded(
            child: AbsorbPageHeader(
              title: 'Timeline',
              padding: const EdgeInsetsDirectional.only(start: 4),
              actions: [
                HeaderPill(
                  tooltip: _searching ? 'Close search' : 'Search books',
                  onTap: _toggleSearch,
                  child: Icon(Icons.search_rounded, color: _searching ? cs.primary : null),
                ),
                HeaderPill(
                  tooltip: 'Filters',
                  onTap: _openFilters,
                  child: Icon(Icons.tune_rounded, color: narrowed ? cs.primary : null),
                ),
                HeaderPill(tooltip: 'Add session', onTap: _add, child: const Icon(Icons.add_rounded)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _searchBar(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
    child: SearchBar(
      controller: _search,
      autoFocus: true,
      hintText: 'Search books',
      leading: const Padding(padding: EdgeInsets.only(left: 8), child: Icon(Icons.search_rounded)),
      trailing: [
        if (_search.text.isNotEmpty)
          IconButton(
            tooltip: 'Clear search',
            icon: const Icon(Icons.clear_rounded),
            onPressed: () {
              _search.clear();
              _onTyped('');
            },
          ),
      ],
      textInputAction: TextInputAction.search,
      padding: const WidgetStatePropertyAll(EdgeInsets.symmetric(horizontal: 8)),
      onChanged: _onTyped,
    ),
  );

  Widget _bookChip(TimelineBook book) => Padding(
    padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: InputChip(
        label: Text(book.title, overflow: TextOverflow.ellipsis),
        deleteButtonTooltipMessage: 'Show every book',
        onDeleted: () => _narrowTo(null),
        onPressed: () => _narrowTo(null),
      ),
    ),
  );

  Widget _list(BuildContext context) {
    final timeline = _timeline!;
    final rows = timeline.rows;
    final clock = _clock(context);
    final start = _anchorRow(rows);
    const middle = ValueKey('timeline-start');
    Widget row(int index) => Builder(
      builder: (row) {
        _shown[index] = row;
        return Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: _row(row, rows[index], clock));
      },
    );
    return NotificationListener<ScrollNotification>(
      key: _viewport,
      onNotification: (n) {
        _findTop();
        return false;
      },
      child: CustomScrollView(
        key: ValueKey(_view),
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        center: middle,
        slivers: [
          SliverList.builder(itemCount: start, itemBuilder: (_, i) => row(start - 1 - i)),
          SliverPadding(
            key: middle,
            padding: const EdgeInsets.only(top: 10),
            sliver: SliverList.builder(itemCount: rows.length - start, itemBuilder: (_, i) => row(start + i)),
          ),
          SliverToBoxAdapter(child: SizedBox(height: 24 + MediaQuery.paddingOf(context).bottom)),
        ],
      ),
    );
  }

  /// Where the list opens: the anchor day, or the nearest one after it.
  int _anchorRow(List<TimelineRow> rows) {
    final anchor = _anchor;
    if (anchor == null) return 0;
    final oldest = _timeline!.filters.oldestFirst;
    final index = rows.indexWhere(
      (r) => r is TimelineDayRow && (oldest ? r.day.day.compareTo(anchor) >= 0 : r.day.day.compareTo(anchor) <= 0),
    );
    return index < 0 ? 0 : index;
  }

  Widget _row(BuildContext context, TimelineRow row, TimelineClock clock) {
    final cs = Theme.of(context).colorScheme;
    switch (row) {
      case TimelineMonthRow(:final month):
        return Padding(
          padding: const EdgeInsets.fromLTRB(6, 12, 6, 12),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(
                    monthTitle(month.month),
                    style: const TextStyle(fontFamily: stacksTitleFont, fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ),
              ),
              Expanded(
                child: Text(
                  '${timelineLength(month.seconds)} \u00b7 ${plural(month.daysRead, 'day')}',
                  textAlign: TextAlign.end,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant, fontFeatures: tabular),
                ),
              ),
            ],
          ),
        );
      case TimelineGapRow(:final days):
        final filters = _timeline!.filters;
        final without = filters.active > 0 || filters.search.isNotEmpty
            ? 'without a match'
            : filters.bookId != null
            ? 'without this book'
            : 'without reading';
        final line = Expanded(child: Divider(color: cs.outlineVariant, indent: 16, endIndent: 16, height: 1));
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              line,
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 240),
                child: Text(
                  '${plural(days, 'day')} $without',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                ),
              ),
              line,
            ],
          ),
        );
      case TimelineDayRow(:final day):
        _timeline!.need(day.day);
        return Padding(padding: const EdgeInsets.only(bottom: 10), child: _dayCard(day.day, day.lines, clock));
    }
  }

  Widget _dayCard(String day, int lines, TimelineClock clock) => TimelineDayCard(
    key: ValueKey(day),
    timeline: _timeline!,
    clock: clock,
    day: day,
    lines: lines,
    onOpen: _openSitting,
    onMore: _showMore,
  );

  Widget _calendar(BuildContext context) {
    final month = _month!;
    final selected = _selected;
    _timeline!.needMonth(month);
    return GestureDetector(
      onHorizontalDragEnd: (drag) {
        final speed = drag.primaryVelocity ?? 0;
        if (speed.abs() < 200) return;
        final back = Directionality.of(context) == TextDirection.ltr ? speed > 0 : speed < 0;
        _step(back ? -1 : 1);
      },
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: EdgeInsets.fromLTRB(14, 14, 14, 24 + MediaQuery.paddingOf(context).bottom),
        children: [
          TimelineCalendarMonth(
            timeline: _timeline!,
            month: month,
            selected: selected ?? '',
            onSelect: (day) => setState(() => _selected = day),
          ),
          const SizedBox(height: 12),
          if (selected != null)
            _dayCard(
              selected,
              _timeline!.calendar!.days.where((d) => d.day == selected).firstOrNull?.lines ?? 1,
              _clock(context),
            ),
        ],
      ),
    );
  }

  Widget _nothing(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final timeline = _timeline;
    if (timeline != null && timeline.loading) return const Center(child: AdaptiveSpinner());
    final failed = timeline == null || timeline.failed;
    final narrowed = timeline?.filters.narrowed ?? false;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 80),
      children: [
        Icon(
          failed ? Icons.cloud_off_rounded : Icons.calendar_month_rounded,
          size: 44,
          color: cs.onSurfaceVariant.withValues(alpha: 0.5),
        ),
        const SizedBox(height: 14),
        Text(
          failed
              ? 'The Timeline could not be loaded'
              : narrowed
              ? 'No days match'
              : 'Nothing here yet',
          textAlign: TextAlign.center,
          style: const TextStyle(fontFamily: stacksTitleFont, fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        if (failed && timeline != null)
          Center(
            child: TextButton(onPressed: () => timeline.load(), child: const Text('Try again')),
          )
        else if (narrowed)
          Center(
            child: TextButton(onPressed: _clearFilters, child: const Text('Clear filters')),
          ),
      ],
    );
  }
}
