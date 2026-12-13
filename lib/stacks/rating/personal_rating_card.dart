import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../site_icons.dart';
import 'cawpile.dart';
import 'cawpile_widgets.dart';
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

  /// The latest choice, saved or on its way.
  double? get wanted => _wanted;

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

  /// Takes stars the server already holds, such as a CAWPILE save setting them.
  void confirm(double? stars) {
    _debounce?.cancel();
    _acked = stars;
    _wanted = stars;
    shown = stars;
    RatingMemory.remember('$bookId', stars, account: RatingMemory.accountSource());
    _notify();
  }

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

/// "My rating": the label and Clear, then how to rate. Out of 10, a field
/// takes a typed number like the website; out of 5, a row of stars in
/// quarter steps (tap or drag) with minus and plus buttons.
class PersonalRatingEditor extends StatefulWidget {
  final PersonalRatingController controller;

  /// Opens the keyboard straight away on the 10-point scale.
  final bool autofocus;
  const PersonalRatingEditor({super.key, required this.controller, this.autofocus = false});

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
        else if (scale.ten)
          TypedRatingField(controller: _c, autofocus: widget.autofocus)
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
                icon: const Icon(SiteIcons.minus, size: 20),
              ),
              IconButton(
                tooltip: 'Raise by a quarter',
                visualDensity: VisualDensity.compact,
                onPressed: shown == scale.snap(5) ? null : _plus,
                icon: const Icon(SiteIcons.plus, size: 20),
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
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 12, 16 + MediaQuery.viewInsetsOf(context).bottom),
        child: PersonalRatingEditor(controller: controller, autofocus: true),
      ),
    ),
  );
}

/// After a book is marked finished, asks for a rating when it has none yet.
/// With CAWPILE turned on, the prompt also offers to score it that way.
Future<void> askForRatingAfterFinish(BuildContext context, PersonalRatingController controller, String title,
    {CawpileController? cawpile}) async {
  if (!controller.loaded || controller.failed || controller.shown != null) return;
  final scores = cawpile ?? cawpileFor(controller);
  final owned = cawpile == null;
  if (owned) scores?.load();
  var openCawpile = false;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheet) => SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 12, 8 + MediaQuery.viewInsetsOf(sheet).bottom),
        child: _FinishedRatingPrompt(
          controller: controller,
          title: title,
          cawpile: scores,
          onCawpile: () {
            openCawpile = true;
            Navigator.of(sheet).pop();
          },
        ),
      ),
    ),
  );
  if (openCawpile && scores != null && context.mounted) await showCawpileSheet(context, scores);
  if (owned) scores?.dispose();
}

class _FinishedRatingPrompt extends StatelessWidget {
  final PersonalRatingController controller;
  final String title;
  final CawpileController? cawpile;
  final VoidCallback onCawpile;
  const _FinishedRatingPrompt({required this.controller, required this.title, required this.cawpile, required this.onCawpile});

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final scores = cawpile;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(title.isEmpty ? 'Finished! How was it?' : 'Finished! How was $title?',
          style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 8),
      PersonalRatingEditor(controller: controller, autofocus: true),
      if (scores != null)
        ListenableBuilder(
          listenable: Listenable.merge([scores, controller]),
          builder: (context, _) {
            if (!scores.enabled || scores.locked || scores.saved != null || controller.shown != null) {
              return const SizedBox.shrink();
            }
            return Padding(
              padding: const EdgeInsets.only(top: 14, right: 8),
              child: Column(children: [
                Row(children: [
                  Expanded(child: Divider(color: cs.outlineVariant)),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    child: Text('or', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant)),
                  ),
                  Expanded(child: Divider(color: cs.outlineVariant)),
                ]),
                const SizedBox(height: 10),
                CawpileEmptyChip(color: cs.primary, label: 'Rate with CAWPILE', onTap: onCawpile),
              ]),
            );
          },
        ),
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

/// The website's typed 10-point rating: 1 to 10 in steps of 0.5. Saves on
/// Done or when the field loses focus; an empty field removes the rating.
class TypedRatingField extends StatefulWidget {
  final PersonalRatingController controller;
  final bool autofocus;
  const TypedRatingField({super.key, required this.controller, this.autofocus = false});

  @override
  State<TypedRatingField> createState() => _TypedRatingFieldState();
}

class _TypedRatingFieldState extends State<TypedRatingField> {
  static const _hint = 'Type 1 to 10 in steps of 0.5. Leave it empty to remove the rating.';
  static const _invalid = 'Use a number from 1 to 10 in steps of 0.5, like 8.5';

  late final TextEditingController _text = TextEditingController(text: _shownText());
  final FocusNode _focus = FocusNode();
  bool _invalidText = false;
  double? _lastShown;

  PersonalRatingController get _c => widget.controller;

  String _shownText() {
    final shown = _c.shown;
    return shown == null ? '' : formatPoints(RatingScale.tenPoint.shown(shown));
  }

  @override
  void initState() {
    super.initState();
    _lastShown = _c.shown;
    _text.selection = TextSelection(baseOffset: 0, extentOffset: _text.text.length);
    _focus.addListener(_focusChanged);
    _c.addListener(_ratingChanged);
  }

  @override
  void dispose() {
    // Closing the sheet without pressing Done still keeps a typed rating.
    final typed = _typedRating();
    final controller = _c;
    if (typed != null && typed.stars != controller.wanted) {
      Future.microtask(() => controller.commit(typed.stars));
    } else if (typed == null && controller.shown != controller.wanted) {
      // An invalid draft is dropped, along with the preview of an earlier valid one.
      Future.microtask(() => controller.preview(controller.wanted));
    }
    _c.removeListener(_ratingChanged);
    _focus.removeListener(_focusChanged);
    _focus.dispose();
    _text.dispose();
    super.dispose();
  }

  /// Clear, or a failed save putting the old rating back, shows in the field.
  void _ratingChanged() {
    if (_c.shown == _lastShown) return;
    _lastShown = _c.shown;
    final typed = _typedRating();
    if (typed == null || typed.stars != _c.shown) {
      _text.text = _shownText();
      if (mounted) setState(() => _invalidText = false);
    }
  }

  void _focusChanged() {
    if (!_focus.hasFocus) _save();
  }

  /// The field's rating: null stars when empty, null when not a valid number.
  ({double? stars})? _typedRating() {
    final text = _text.text.trim();
    if (text.isEmpty) return (stars: null);
    final stars = parseTenPointRating(text);
    return stars == null ? null : (stars: stars);
  }

  /// A valid number shows in the "My rating" line while typing, unsaved.
  void _typed(String _) {
    if (_invalidText) setState(() => _invalidText = false);
    final typed = _typedRating();
    if (typed?.stars case final double stars when stars != _c.shown) {
      _lastShown = stars;
      _c.preview(stars);
    }
  }

  void _submitted(String _) => _save();

  void _save() {
    final typed = _typedRating();
    if (typed == null) {
      setState(() => _invalidText = true);
      return;
    }
    if (_invalidText) setState(() => _invalidText = false);
    if (typed.stars != _c.wanted || typed.stars != _c.shown) {
      _lastShown = typed.stars;
      _c.commit(typed.stars);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
        SizedBox(
          width: 76,
          child: TextField(
            key: const ValueKey('typed-rating'),
            controller: _text,
            focusNode: _focus,
            autofocus: widget.autofocus,
            textAlign: TextAlign.center,
            maxLength: 4,
            maxLengthEnforcement: MaxLengthEnforcement.none,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            textInputAction: TextInputAction.done,
            style: tt.titleMedium?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
            decoration: InputDecoration(
              hintText: '1-10',
              hintStyle: tt.titleMedium?.copyWith(color: cs.onSurfaceVariant.withValues(alpha: 0.5)),
              counterText: '',
              isDense: true,
              errorText: _invalidText ? '' : null,
              errorStyle: const TextStyle(height: 0, fontSize: 0),
              border: const OutlineInputBorder(),
              semanticCounterText: '',
            ),
            onChanged: _typed,
            onSubmitted: _submitted,
          ),
        ),
        const SizedBox(width: 8),
        Text('/10', style: tt.titleMedium?.copyWith(color: cs.onSurfaceVariant)),
      ]),
      const SizedBox(height: 6),
      Text(
        _invalidText ? _invalid : _hint,
        key: const ValueKey('typed-rating-hint'),
        style: tt.bodySmall?.copyWith(color: _invalidText ? cs.error : cs.onSurfaceVariant),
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
