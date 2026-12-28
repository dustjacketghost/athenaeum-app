/// Athenaeum: "How does it end?" for a book given up on. The server reads the
/// part of the ebook the reader never got to and writes how it ends and what
/// happened on the way there. Asked about when a book is marked Abandoned, and
/// kept on the book's page after that.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/api_service.dart';
import '../../widgets/absorbing_shared.dart' show CoverPlaceholder;
import '../book_page/tabbed_book_page.dart' show BlurredCoverBackdrop, CoverBackdropImage;
import '../brand/title_font.dart';
import '../listening/read_aloud.dart';
import '../site_icons.dart';

/// The server's answer about one book.
class HowItEnds {
  /// `none`, `running`, `ready` or `failed`.
  final String state;
  final bool hasEbook;
  final bool canWrite;

  /// How far the reader got, 0 to 1, or null for a book never started.
  final double? progress;

  /// The ebook's chapters. Empty until the server has looked inside it.
  final List<({int section, String? title})> sections;

  /// The chapter the reader stopped in.
  final int? stoppedIn;

  /// The chapter the kept summary starts from.
  final int? from;
  final String? ending;
  final List<String> story;
  final int done;
  final int total;

  /// How many parts the AI would not read.
  final int missed;
  final String? error;
  final DateTime? writtenAt;

  const HowItEnds({
    this.state = 'none',
    this.hasEbook = false,
    this.canWrite = false,
    this.progress,
    this.sections = const [],
    this.stoppedIn,
    this.from,
    this.ending,
    this.story = const [],
    this.done = 0,
    this.total = 0,
    this.missed = 0,
    this.error,
    this.writtenAt,
  });

  factory HowItEnds.fromJson(Map<String, dynamic> json) {
    int whole(Object? value) => value is num ? value.toInt() : 0;
    final sections = json['sections'];
    final story = json['story'];
    return HowItEnds(
      state: json['state'] is String ? json['state'] as String : 'none',
      hasEbook: json['hasEbook'] == true,
      canWrite: json['canWrite'] == true,
      progress: (json['progress'] as num?)?.toDouble(),
      sections: [
        if (sections is List)
          for (final s in sections)
            if (s is Map && s['section'] is num) (section: whole(s['section']), title: s['title'] as String?),
      ],
      stoppedIn: (json['stoppedIn'] as num?)?.toInt(),
      from: (json['from'] as num?)?.toInt(),
      ending: json['ending'] as String?,
      story: [if (story is List) ...story.whereType<String>()],
      done: whole(json['done']),
      total: whole(json['total']),
      missed: whole(json['missed']),
      error: json['error'] as String?,
      writtenAt: DateTime.tryParse('${json['writtenAt'] ?? ''}'),
    );
  }

  bool get running => state == 'running';
  bool get ready => state == 'ready' && ending != null;

  /// Whether to ask about this book as it is marked Abandoned: one that was
  /// started, has more to it, and has no summary yet.
  bool get worthOffering =>
      hasEbook && canWrite && (state == 'none' || state == 'failed') && (progress ?? 0) > 0 && progress! < 0.98;

  /// The whole summary as one text to read aloud.
  String get spoken => spokenRecap([ending ?? '', ...story].join('\n'));
}

/// The server calls, so the screens can be tried with made-up answers.
abstract class HowItEndsClient {
  Future<HowItEnds> status(int bookId);

  /// What writing it from there would cost in dollars, or null when the server
  /// has no prices to go by.
  Future<double?> estimate(int bookId, {int? from});

  /// Starts writing from chapter [from], or from where the reader stopped.
  Future<HowItEnds> write(int bookId, {int? from});
}

class BookOrbitHowItEndsClient implements HowItEndsClient {
  final BookOrbitApiService api;
  const BookOrbitHowItEndsClient(this.api);

  @override
  Future<HowItEnds> status(int bookId) async => HowItEnds.fromJson(await api.stacksHowItEnds(bookId));

  @override
  Future<double?> estimate(int bookId, {int? from}) async =>
      ((await api.stacksHowItEndsEstimate(bookId, from: from))['cost'] as num?)?.toDouble();

  @override
  Future<HowItEnds> write(int bookId, {int? from}) async =>
      HowItEnds.fromJson(await api.stacksWriteHowItEnds(bookId, from: from));
}

/// Tells the book page what the pop-up or the sheet just learned.
class HowItEndsNews extends ChangeNotifier {
  HowItEndsNews._();
  static final instance = HowItEndsNews._();

  int? bookId;
  HowItEnds? latest;

  void tell(int bookId, HowItEnds status) {
    this.bookId = bookId;
    latest = status;
    notifyListeners();
  }
}

String howItEndsError(Object error) {
  if (error is StacksApiException && (error.message ?? '').trim().isNotEmpty) return error.message!.trim();
  return 'The server could not be reached. Try again in a moment.';
}

/// The book page card's one line.
String howItEndsLine(HowItEnds status) {
  if (status.running) return _runningLine(status);
  if (status.ready) return 'Ready to read or listen to';
  if (!status.hasEbook) return 'Needs an ebook copy of this book';
  if (status.state == 'failed') return "Didn't work. Tap to try again";
  return "Get the part you didn't finish, spoilers and all";
}

String _runningLine(HowItEnds status) => status.total > 0 && status.done >= status.total
    ? 'Writing it up...'
    : 'Reading the rest · ${status.done} of ${status.total}';

/// An estimate in words: cents while it is cents.
String howItEndsCost(double? dollars) {
  if (dollars == null) return 'Cost unknown';
  if (dollars < 0.01) return 'Costs less than 1 cent';
  final cents = (dollars * 100).round();
  if (cents == 1) return 'Costs about 1 cent';
  return cents < 100 ? 'Costs about $cents cents' : 'Costs about \$${dollars.toStringAsFixed(2)}';
}

/// The estimate as one line. It never fails: a cost that can't be worked out
/// is no reason not to go ahead.
Future<String> _costLine(HowItEndsClient client, int bookId, {int? from}) async {
  try {
    return howItEndsCost(await client.estimate(bookId, from: from));
  } catch (e) {
    debugPrint('[HowItEnds] $bookId not priced: $e');
    return howItEndsCost(null);
  }
}

enum HowItEndsChoice { read, listen }

/// Asks, as the book is marked Abandoned, whether to find out what happens.
/// [stillAbandoned] is checked just before asking, in case that was undone.
Future<void> offerHowItEnds(
  NavigatorState? navigator,
  HowItEndsClient client,
  int bookId, {
  required bool Function() stillAbandoned,
  String? coverUrl,
  Map<String, String> coverHeaders = const {},
}) async {
  final HowItEnds status;
  try {
    status = await client.status(bookId).timeout(const Duration(seconds: 5));
  } catch (e) {
    debugPrint('[HowItEnds] $bookId not offered: $e');
    return;
  }
  if (!status.worthOffering || navigator == null || !navigator.mounted || !stillAbandoned()) return;
  final choice = await showDialog<HowItEndsChoice>(
    context: navigator.context,
    builder: (_) => HowItEndsOffer(client: client, bookId: bookId, coverUrl: coverUrl, coverHeaders: coverHeaders),
  );
  if (choice == null || !navigator.mounted) return;
  unawaited(showHowItEnds(
    navigator.context,
    client: client,
    bookId: bookId,
    status: status,
    start: true,
    listen: choice == HowItEndsChoice.listen,
  ));
}

/// The pop-up: the book's cover, the question, what it costs, and how to have it.
class HowItEndsOffer extends StatefulWidget {
  final HowItEndsClient client;
  final int bookId;
  final String? coverUrl;
  final Map<String, String> coverHeaders;

  const HowItEndsOffer({
    super.key,
    required this.client,
    required this.bookId,
    this.coverUrl,
    this.coverHeaders = const {},
  });

  @override
  State<HowItEndsOffer> createState() => _HowItEndsOfferState();
}

class _HowItEndsOfferState extends State<HowItEndsOffer> {
  late final Future<String> _cost = _costLine(widget.client, widget.bookId);

  void _notNow() => Navigator.pop(context);
  void _read() => Navigator.pop(context, HowItEndsChoice.read);
  void _listen() => Navigator.pop(context, HowItEndsChoice.listen);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final url = widget.coverUrl;
    final hasCover = url != null && url.isNotEmpty;
    return Dialog(
      key: const ValueKey('how-it-ends-offer'),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: Stack(children: [
          if (hasCover)
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: 190,
              child: BlurredCoverBackdrop(child: CoverBackdropImage(url: url, headers: widget.coverHeaders)),
            ),
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 28, 22, 12),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Container(
                height: 132,
                constraints: const BoxConstraints(minWidth: 88, maxWidth: 180),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 6)),
                  ],
                ),
                child: hasCover
                    ? CoverBackdropImage(url: url, headers: widget.coverHeaders, fit: BoxFit.contain)
                    : const SizedBox(width: 88, child: CoverPlaceholder()),
              ),
              const SizedBox(height: 20),
              Text(
                'Want to know what happens?',
                textAlign: TextAlign.center,
                style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              _CostPill(cost: _cost),
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _read,
                    icon: const Icon(SiteIcons.bookOpen, size: 18),
                    label: const Text('Read'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: _listen,
                    icon: const Icon(SiteIcons.headphones, size: 18),
                    label: const Text('Listen'),
                  ),
                ),
              ]),
              const SizedBox(height: 4),
              TextButton(
                onPressed: _notNow,
                style: TextButton.styleFrom(foregroundColor: cs.onSurfaceVariant),
                child: const Text('Not Now'),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}

class _CostPill extends StatelessWidget {
  final Future<String> cost;
  const _CostPill({required this.cost});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(99)),
      child: _CostText(cost: cost, color: cs.onSurface),
    );
  }
}

class _CostText extends StatelessWidget {
  final Future<String>? cost;
  final Color color;
  const _CostText({required this.cost, required this.color});

  @override
  Widget build(BuildContext context) => FutureBuilder<String>(
        future: cost,
        builder: (context, answer) => Text(
          answer.connectionState == ConnectionState.done ? answer.data ?? '' : 'Working out the cost...',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
        ),
      );
}

/// Opens the summary, or what it takes to get one. With [start] it begins
/// writing right away, from where the reader stopped, and with [listen] it
/// reads the summary aloud as soon as it is there.
Future<void> showHowItEnds(
  BuildContext context, {
  required HowItEndsClient client,
  required int bookId,
  HowItEnds? status,
  bool start = false,
  bool listen = false,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.6,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (_, scroll) => HowItEndsView(
        client: client,
        bookId: bookId,
        status: status,
        start: start,
        listen: listen,
        scrollController: scroll,
      ),
    ),
  );
}

/// The card on an Abandoned book's page.
class HowItEndsCard extends StatefulWidget {
  final HowItEndsClient client;
  final int bookId;

  /// How often a running summary is checked on.
  final Duration poll;

  const HowItEndsCard({super.key, required this.client, required this.bookId, this.poll = const Duration(seconds: 6)});

  @override
  State<HowItEndsCard> createState() => _HowItEndsCardState();
}

class _HowItEndsCardState extends State<HowItEndsCard> {
  HowItEnds? _status;
  Timer? _timer;

  /// Counts what was shown, so an answer that was overtaken is dropped.
  int _shown = 0;

  @override
  void initState() {
    super.initState();
    HowItEndsNews.instance.addListener(_heard);
    unawaited(_load());
  }

  @override
  void dispose() {
    HowItEndsNews.instance.removeListener(_heard);
    _timer?.cancel();
    super.dispose();
  }

  void _heard() {
    final news = HowItEndsNews.instance;
    if (news.bookId == widget.bookId && news.latest != null) _show(news.latest!);
  }

  Future<void> _load() async {
    final asked = _shown;
    try {
      final status = await widget.client.status(widget.bookId);
      if (mounted && asked == _shown) _show(status);
    } catch (e) {
      debugPrint('[HowItEnds] ${widget.bookId}: $e');
      if (mounted && (_status?.running ?? false)) _checkAgain();
    }
  }

  void _show(HowItEnds status) {
    if (!mounted) return;
    _shown++;
    setState(() => _status = status);
    _timer?.cancel();
    if (status.running) _checkAgain();
  }

  void _checkAgain() {
    _timer?.cancel();
    _timer = Timer(widget.poll, _load);
  }

  void _open() =>
      unawaited(showHowItEnds(context, client: widget.client, bookId: widget.bookId, status: _status));

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null) return const SizedBox.shrink();
    final opens = status.ready || status.running || (status.hasEbook && status.canWrite);
    // Someone who may not have summaries written has nothing to tap.
    if (!opens && status.hasEbook) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Material(
      color: cs.onSurface.withValues(alpha: 0.04),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: cs.onSurface.withValues(alpha: 0.08)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: const ValueKey('how-it-ends-card'),
        onTap: opens ? _open : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
          child: Row(children: [
            if (status.running)
              const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
            else
              Icon(LucideIcons.bookSearch, size: 18, color: opens ? cs.primary : cs.onSurfaceVariant),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('How does it end?', style: tt.cardTitle?.copyWith(fontWeight: FontWeight.w600)),
                Text(howItEndsLine(status), style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
              ]),
            ),
            if (opens) Icon(SiteIcons.chevronRight, size: 18, color: cs.onSurfaceVariant),
          ]),
        ),
      ),
    );
  }
}

/// The sheet: choose where to start, wait, then read or listen.
class HowItEndsView extends StatefulWidget {
  final HowItEndsClient client;
  final int bookId;
  final HowItEnds? status;
  final bool start;

  /// Reads the summary aloud once it has been written.
  final bool listen;
  final ScrollController? scrollController;
  final ReadAloud? readAloud;

  /// How often a running summary is checked on.
  final Duration poll;

  const HowItEndsView({
    super.key,
    required this.client,
    required this.bookId,
    this.status,
    this.start = false,
    this.listen = false,
    this.scrollController,
    this.readAloud,
    this.poll = const Duration(seconds: 3),
  });

  @override
  State<HowItEndsView> createState() => _HowItEndsViewState();
}

class _HowItEndsViewState extends State<HowItEndsView> {
  /// How many times to look again for the chapters of an ebook the server is
  /// opening for the first time.
  static const _chapterLooks = 5;

  HowItEnds? _status;
  Timer? _timer;
  String? _error;
  int? _from;
  bool _starting = false;
  bool _again = false;
  int _looks = 0;
  late bool _listen = widget.listen;

  /// The cost line for each chapter asked about; null is where the reader stopped.
  final _costs = <int?, Future<String>>{};

  ReadAloud get _reader => widget.readAloud ?? ReadAloud.instance;

  @override
  void initState() {
    super.initState();
    _status = widget.status;
    unawaited(widget.start ? _write() : _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    // Closed, there is no button left to stop it with.
    final status = _status;
    if (status != null && _reader.isSpeaking(status.spoken)) unawaited(_reader.stop());
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final status = await widget.client.status(widget.bookId);
      if (mounted && !_starting) _show(status);
    } catch (e) {
      debugPrint('[HowItEnds] ${widget.bookId}: $e');
      if (!mounted) return;
      if (_status == null) setState(() => _error = howItEndsError(e));
      if (_status?.running ?? false) _checkAgain();
    }
  }

  void _show(HowItEnds status) {
    setState(() {
      _status = status;
      _error = null;
    });
    HowItEndsNews.instance.tell(widget.bookId, status);
    final waitingForChapters = status.hasEbook && status.sections.isEmpty && _looks++ < _chapterLooks;
    if (status.running || waitingForChapters) _checkAgain();
    if (status.ready && _listen) {
      _listen = false;
      unawaited(_reader.speak(status.spoken));
    }
  }

  void _checkAgain() {
    _timer?.cancel();
    _timer = Timer(widget.poll, _load);
  }

  Future<void> _write() async {
    if (_starting) return;
    _timer?.cancel();
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final status = await widget.client.write(widget.bookId, from: _from);
      if (!mounted) {
        // Closed while it was starting: the book's page still has to follow it.
        HowItEndsNews.instance.tell(widget.bookId, status);
        return;
      }
      _starting = false;
      _again = false;
      _show(status);
    } catch (e) {
      if (mounted) {
        setState(() {
          _starting = false;
          _error = howItEndsError(e);
        });
      }
    }
  }

  void _read() {
    _listen = false;
    unawaited(_write());
  }

  void _writeAndListen() {
    _listen = true;
    unawaited(_write());
  }

  Future<String> _cost() => _costs[_from] ??= _costLine(widget.client, widget.bookId, from: _from);

  void _pickFrom(int? section) => setState(() => _from = section);

  void _toggleAgain() => setState(() => _again = !_again);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final status = _status;
    final ready = status != null && status.ready && !_starting;
    return ListView(
      controller: widget.scrollController,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
      children: [
        Row(children: [
          Expanded(child: Text('How does it end?', style: tt.sectionTitle?.copyWith(fontWeight: FontWeight.w600))),
          if (ready) ReadAloudButton(text: status.spoken, readAloud: widget.readAloud),
          if (ready && status.canWrite)
            IconButton(
              key: const ValueKey('how-it-ends-again'),
              tooltip: 'Write again',
              onPressed: _toggleAgain,
              icon: const Icon(SiteIcons.rotateCcw, size: 18),
            ),
        ]),
        const SizedBox(height: 12),
        if (_starting || (status?.running ?? false))
          ..._waiting(status, cs, tt)
        else if (status == null)
          if (_error == null) const Center(child: Padding(padding: EdgeInsets.all(24), child: CircularProgressIndicator()))
          else _problem(_error!, cs, tt)
        else ...[
          if (status.state == 'failed' && _error == null) _problem(status.error ?? "The summary couldn't be written.", cs, tt),
          if (_error != null) _problem(_error!, cs, tt),
          if ((!status.ready || _again) && status.canWrite) ..._ask(status, cs, tt),
          if (status.ready) ..._summary(status, cs, tt),
        ],
      ],
    );
  }

  Widget _problem(String text, ColorScheme cs, TextTheme tt) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Text(text, style: tt.bodyMedium?.copyWith(color: cs.error)),
      );

  List<Widget> _waiting(HowItEnds? status, ColorScheme cs, TextTheme tt) {
    final counted = !_starting && status != null && status.total > 0;
    return [
      LinearProgressIndicator(value: counted && status.done < status.total ? status.done / status.total : null),
      const SizedBox(height: 10),
      Text(counted ? _runningLine(status) : 'Opening the ebook...', style: tt.bodyMedium),
      const SizedBox(height: 4),
      Text(
          _listen
              ? "Keep this open and it'll start reading aloud when it's ready."
              : "You can close this. It keeps going, and it'll be on the book's page.",
          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
    ];
  }

  List<Widget> _ask(HowItEnds status, ColorScheme cs, TextTheme tt) {
    final chosen = _from ?? status.stoppedIn;
    return [
      if (status.sections.isNotEmpty) ...[
        DropdownButtonFormField<int>(
          key: const ValueKey('how-it-ends-from'),
          initialValue: status.sections.any((s) => s.section == chosen) ? chosen : null,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Start from', border: OutlineInputBorder()),
          items: [
            for (final (i, s) in status.sections.indexed)
              DropdownMenuItem(
                value: s.section,
                child: Text(
                  '${s.title ?? 'Part ${i + 1}'}${s.section == status.stoppedIn ? ' (where you stopped)' : ''}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _pickFrom,
        ),
        const SizedBox(height: 14),
      ],
      Row(children: [
        FilledButton.icon(
          key: const ValueKey('how-it-ends-write'),
          onPressed: _read,
          icon: Icon(status.ready ? SiteIcons.rotateCcw : SiteIcons.bookOpen, size: 18),
          label: Text(status.ready ? 'Write again' : 'Read'),
        ),
        if (!status.ready) ...[
          const SizedBox(width: 8),
          FilledButton.icon(
            key: const ValueKey('how-it-ends-listen'),
            onPressed: _writeAndListen,
            icon: const Icon(SiteIcons.headphones, size: 18),
            label: const Text('Listen'),
          ),
        ],
        const SizedBox(width: 12),
        Expanded(child: _CostText(cost: _cost(), color: cs.onSurfaceVariant)),
      ]),
      const SizedBox(height: 18),
    ];
  }

  List<Widget> _summary(HowItEnds status, ColorScheme cs, TextTheme tt) {
    final body = tt.bodyMedium?.copyWith(height: 1.5);
    final label = tt.labelSmall?.copyWith(color: cs.onSurfaceVariant, letterSpacing: 0.8, fontWeight: FontWeight.w600);
    final from = status.sections.where((s) => s.section == status.from).firstOrNull?.title;
    return [
      Container(
        width: double.infinity,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        decoration: BoxDecoration(color: cs.primary.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('THE ENDING', style: label),
          const SizedBox(height: 6),
          Text(status.ending!, style: body),
        ]),
      ),
      const SizedBox(height: 18),
      Text('WHAT YOU MISSED', style: label),
      for (final paragraph in status.story)
        Padding(padding: const EdgeInsets.only(top: 8), child: Text(paragraph, style: body)),
      const SizedBox(height: 14),
      Text(
        [
          if (from != null) 'From $from',
          if (status.writtenAt != null) 'Written ${DateFormat.yMMMd().format(status.writtenAt!.toLocal())}',
        ].join(' · '),
        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
      ),
      if (status.missed > 0)
        Text(
          "The AI wouldn't read ${status.missed} of ${status.total} parts, so something may be missing.",
          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
    ];
  }
}
