import 'dart:async';

import 'package:flutter/material.dart';

import 'cover_rating_pill.dart';
import 'personal_rating.dart';

/// Loads and saves one book's personal rating so the "My rating" line and
/// the rating sheet always agree. Saves run one at a time and always end on
/// the latest selection.
class PersonalRatingController extends ChangeNotifier {
  final RatingClient client;
  final int bookId;
  PersonalRatingController({required this.client, required this.bookId});

  RatingScale scale = RatingScale.five;

  /// What the server last confirmed.
  double? _acked;

  /// The latest selection, which the server should end up holding.
  double? _wanted;
  double? shown;
  bool loaded = false;
  bool failed = false;
  bool saving = false;
  String? error;
  Timer? _debounce;
  bool _disposed = false;
  bool _inFlight = false;
  Future<void>? _loading;

  /// Completes once the first load (or the latest retry) has finished.
  Future<void> get ready => _loading ?? load();

  bool _loadActive = false;

  /// Reuses a load still running, so two quick retries can't race.
  Future<void> load() {
    if (_loadActive && _loading != null) return _loading!;
    _loadActive = true;
    return _loading = _load().whenComplete(() => _loadActive = false);
  }

  Future<void> _load() async {
    failed = false;
    _notify();
    try {
      final results = await Future.wait<Object?>([client.scale(), client.rating(bookId)]);
      if (_disposed) return;
      scale = RatingScale.of(results[0] as String);
      RatingMemory.rememberScale(scale);
      _acked = results[1] as double?;
      _wanted = _acked;
      shown = _acked;
      loaded = true;
    } catch (e) {
      debugPrint('[Stacks] personal rating: $e');
      failed = true;
    }
    _notify();
  }

  /// Shows [stars] without saving, while a finger drags along the stars.
  void preview(double? stars) {
    shown = stars;
    _notify();
  }

  void commit(double? stars, {Duration delay = Duration.zero}) {
    _debounce?.cancel();
    _wanted = stars;
    preview(stars);
    _debounce = Timer(delay, _flush);
  }

  void nudge(int quarters) {
    final next = (shown ?? 0) + quarters * scale.step;
    commit(next <= 0 ? null : scale.snap(next), delay: const Duration(milliseconds: 700));
  }

  void clear() => commit(null);

  Future<void> _flush() async {
    _debounce = null;
    if (_inFlight) return;
    _inFlight = true;
    // Keeps going after dispose so the latest choice still reaches the server.
    while (_wanted != _acked) {
      final target = _wanted;
      final account = RatingMemory.accountSource();
      saving = true;
      error = null;
      _notify();
      try {
        await client.save(bookId, target);
        _acked = target;
        RatingMemory.remember('$bookId', target, account: account);
      } catch (e) {
        debugPrint('[Stacks] save rating: $e');
        if (_wanted == target) {
          _wanted = _acked;
          shown = _acked;
          error = "Couldn't save your rating. Try again.";
          break;
        }
      }
    }
    _inFlight = false;
    saving = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _debounce?.cancel();
    // A committed edit still waiting out its delay is sent anyway, so closing
    // the book's page right after rating doesn't lose it.
    if (loaded && !_inFlight && _wanted != _acked) {
      final target = _wanted;
      final account = RatingMemory.accountSource();
      client
          .save(bookId, target)
          .then((_) => RatingMemory.remember('$bookId', target, account: account))
          .catchError((Object e) => debugPrint('[Stacks] save rating on close: $e'));
    }
    super.dispose();
  }
}

/// "My rating": the label, stars (or points) in quarter steps, minus and plus
/// buttons, and Clear. Tap or drag along the row to rate.
class PersonalRatingEditor extends StatefulWidget {
  final PersonalRatingController controller;
  const PersonalRatingEditor({super.key, required this.controller});

  @override
  State<PersonalRatingEditor> createState() => _PersonalRatingEditorState();
}

class _PersonalRatingEditorState extends State<PersonalRatingEditor> {
  PersonalRatingController get _c => widget.controller;

  @override
  void initState() {
    super.initState();
    _c.addListener(_changed);
  }

  @override
  void dispose() {
    _c.removeListener(_changed);
    super.dispose();
  }

  void _changed() {
    final message = _c.error;
    if (message != null) {
      _c.error = null;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(message)));
    }
    if (mounted) setState(() {});
  }

  void _minus() => _c.nudge(-1);
  void _plus() => _c.nudge(1);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final shown = _c.shown;
    final scale = _c.scale;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: 'My rating  ',
                      style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                    ),
                    if (_c.loaded)
                      TextSpan(
                        text: scale.label(shown),
                        style: tt.bodyMedium?.copyWith(
                          color: shown == null ? cs.onSurfaceVariant : cs.onSurface,
                          fontWeight: shown == null ? FontWeight.w400 : FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                  ],
                ),
                key: const ValueKey('rating-label'),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const Spacer(),
            if (_c.saving) const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            if (_c.loaded && shown != null && !_c.saving)
              TextButton(
                onPressed: _c.clear,
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: cs.onSurfaceVariant),
                child: const Text('Clear'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        if (!_c.loaded)
          const SizedBox(height: 32)
        else
          Row(
            children: [
              Expanded(
                child: RatingIcons(scale: scale, stars: shown, onPreview: _c.preview, onPick: _c.commit),
              ),
              IconButton(
                tooltip: 'Lower by a quarter',
                visualDensity: VisualDensity.compact,
                onPressed: shown == null ? null : _minus,
                icon: const Icon(Icons.remove_rounded, size: 20),
              ),
              IconButton(
                tooltip: 'Raise by a quarter',
                visualDensity: VisualDensity.compact,
                onPressed: shown == scale.snap(5) ? null : _plus,
                icon: const Icon(Icons.add_rounded, size: 20),
              ),
            ],
          ),
      ],
    );
  }
}

/// Opens the rating editor in a bottom sheet.
Future<void> showPersonalRatingSheet(BuildContext context, PersonalRatingController controller) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 12, 16),
        child: PersonalRatingEditor(controller: controller),
      ),
    ),
  );
}

/// After a book is marked finished, asks for a rating when it has none yet.
Future<void> askForRatingAfterFinish(BuildContext context, PersonalRatingController controller, String title) async {
  if (!controller.loaded || controller.failed || controller.shown != null) return;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 12, 8),
        child: _FinishedRatingPrompt(controller: controller, title: title),
      ),
    ),
  );
}

class _FinishedRatingPrompt extends StatelessWidget {
  final PersonalRatingController controller;
  final String title;
  const _FinishedRatingPrompt({required this.controller, required this.title});

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(title.isEmpty ? 'Finished! How was it?' : 'Finished! How was $title?',
          style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      PersonalRatingEditor(controller: controller),
      Align(
        alignment: Alignment.centerRight,
        child: ListenableBuilder(
          listenable: controller,
          builder: (context, _) => TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(controller.shown == null ? 'Not now' : 'Done'),
          ),
        ),
      ),
    ]);
  }
}

const ratingGold = Color(0xFFF5B301);

/// A row of stars, each filled in quarters. Tapping or dragging picks a
/// rating rounded up to the next quarter of an icon.
class RatingIcons extends StatelessWidget {
  final RatingScale scale;
  final double? stars;
  final ValueChanged<double?> onPreview;
  final ValueChanged<double?> onPick;
  const RatingIcons({
    super.key,
    required this.scale,
    required this.stars,
    required this.onPreview,
    required this.onPick,
  });

  static const _gold = ratingGold;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final size = (width / scale.icons).clamp(14.0, 34.0);
        final rowWidth = size * scale.icons;
        double at(Offset local) => scale.atFraction(local.dx / rowWidth);
        return Semantics(
          label: 'Your rating',
          value: scale.label(stars),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (d) => onPick(at(d.localPosition)),
            onHorizontalDragUpdate: (d) => onPreview(at(d.localPosition)),
            onHorizontalDragEnd: (_) => onPick(stars),
            child: SizedBox(
              width: rowWidth,
              height: size + 4,
              child: Row(
                children: [
                  for (var i = 0; i < scale.icons; i++)
                    RatingStar(size: size, fill: scale.fillOf(i, stars), on: _gold, off: cs.outlineVariant),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class RatingStar extends StatelessWidget {
  final double size;
  final double fill;
  final Color on;
  final Color off;
  const RatingStar({super.key, required this.size, required this.fill, required this.on, required this.off});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          Icon(Icons.star_rounded, size: size, color: off),
          ClipRect(
            clipper: _Fraction(fill),
            child: Icon(Icons.star_rounded, size: size, color: on),
          ),
        ],
      ),
    );
  }
}

class _Fraction extends CustomClipper<Rect> {
  final double fraction;
  const _Fraction(this.fraction);

  @override
  Rect getClip(Size size) {
    return Rect.fromLTWH(0, 0, size.width * fraction, size.height);
  }

  @override
  bool shouldReclip(_Fraction old) => old.fraction != fraction;
}
