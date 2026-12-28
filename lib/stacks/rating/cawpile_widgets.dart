import 'package:flutter/material.dart';

import '../../widgets/overlay_toast.dart';
import '../brand/title_font.dart';
import '../site_icons.dart';
import 'cawpile.dart';

const _handDot = Color(0xFFF59E0B);

Color _onColor(Color color) =>
    ThemeData.estimateBrightnessForColor(color) == Brightness.dark ? Colors.white : const Color(0xFF111111);

/// A 1-10 score in the theme colour: stronger the higher it is.
Color _tintFor(Color color, int value) => color.withValues(alpha: 0.12 + value * 0.025);

/// The website's icon for each CAWPILE slot, the same for both variants.
const cawpileSlotIcons = <String, IconData>{
  'c': SiteIcons.drama,
  'a': SiteIcons.cloudSun,
  'w': SiteIcons.penLine,
  'p': SiteIcons.signpost,
  'i': SiteIcons.hatGlasses,
  'l': SiteIcons.puzzle,
  'e': SiteIcons.smile,
};

/// One CAWPILE slot's icon in a small box, tinted by its score, grey before it has one.
class CawpileSlotIcon extends StatelessWidget {
  final String slot;
  final int? value;
  final Color color;
  final double size;
  const CawpileSlotIcon({super.key, required this.slot, required this.value, required this.color, this.size = 22});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final v = value;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: v == null ? cs.surfaceContainerHighest : _tintFor(color, v),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Icon(cawpileSlotIcons[slot], size: size * 0.72, color: v == null ? cs.onSurfaceVariant : color),
    );
  }
}

/// The CAWPILE line on a book's page, under "My rating". Before scoring, the
/// website's dashed chip; once scored, a "CAWPILE 6.3" pill that unfolds to
/// show all seven scores. Shows nothing while the account switch is off.
class CawpileLine extends StatelessWidget {
  final CawpileController controller;
  final Color? color;

  /// Shown first on the same row, which then starts at the left.
  final Widget? leading;
  const CawpileLine({super.key, required this.controller, this.color, this.leading});

  Widget _alone() => leading == null
      ? const SizedBox.shrink()
      : Align(alignment: AlignmentDirectional.centerStart, child: leading);

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([controller, controller.rating]),
      builder: (context, _) {
        if (!controller.loaded || !controller.enabled) return _alone();
        final c = color ?? Theme.of(context).colorScheme.primary;
        if (controller.saved == null) {
          if (controller.locked) return _alone();
          return Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: cawpileBeside(
              leading,
              CawpileEmptyChip(
                color: c,
                onTap: () => showCawpileSheet(context, controller, color: color),
              ),
            ),
          );
        }
        return CawpileBreakdown(
          controller: controller,
          color: c,
          leading: leading,
          onEdit: () => showCawpileSheet(context, controller, color: color),
        );
      },
    );
  }
}

/// The website's empty chip: seven grey slot icons and a plus, dashed edge.
class CawpileEmptyChip extends StatelessWidget {
  final Color color;
  final VoidCallback onTap;
  final String? label;
  const CawpileEmptyChip({super.key, required this.color, required this.onTap, this.label});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Rate with CAWPILE',
      excludeSemantics: true,
      child: InkWell(
        key: const ValueKey('cawpile-chip'),
        onTap: onTap,
        borderRadius: BorderRadius.circular(7),
        child: CustomPaint(
          painter: _DashedBorder(color: cs.outline, radius: 7),
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: label == null ? 7 : 12, vertical: label == null ? 4 : 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final slot in cawpileSlots) ...[
                  CawpileSlotIcon(slot: slot, value: null, color: color, size: label == null ? 22 : 20),
                  const SizedBox(width: 2),
                ],
                const SizedBox(width: 5),
                if (label == null)
                  Icon(Icons.add_rounded, size: 14, color: cs.onSurfaceVariant)
                else
                  Flexible(
                    child: Text(
                      label!,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: cs.onSurface),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorder extends CustomPainter {
  final Color color;
  final double radius;
  const _DashedBorder({required this.color, required this.radius});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    final path = Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(radius)).deflate(0.5));
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 7) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => old.color != color || old.radius != radius;
}

/// "CAWPILE 6.3" that unfolds into the seven scores as bars, with Edit scores.
/// [chip] centred, or after [leading] on a row that starts at the left.
Widget cawpileBeside(Widget? leading, Widget chip) => leading == null
    ? Center(child: chip)
    : Align(
        alignment: AlignmentDirectional.centerStart,
        child: Wrap(
          spacing: 10,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [leading, chip],
        ),
      );

class CawpileBreakdown extends StatefulWidget {
  final CawpileController controller;
  final Color color;
  final VoidCallback onEdit;
  final Widget? leading;
  const CawpileBreakdown({
    super.key,
    required this.controller,
    required this.color,
    required this.onEdit,
    this.leading,
  });

  @override
  State<CawpileBreakdown> createState() => _CawpileBreakdownState();
}

class _CawpileBreakdownState extends State<CawpileBreakdown> {
  bool _open = false;

  void _toggle() => setState(() => _open = !_open);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final rating = widget.controller.saved!;
    final color = widget.color;
    final score = formatCawpileScore(rating.score);
    final pill = Semantics(
      button: true,
      expanded: _open,
      label: 'CAWPILE score $score out of 10${widget.controller.changedByHand ? ', stars changed by hand' : ''}',
      excludeSemantics: true,
      child: InkWell(
        key: const ValueKey('cawpile-pill'),
        onTap: _toggle,
        borderRadius: BorderRadius.circular(14),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: cs.onSurface.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: cs.onSurface.withValues(alpha: 0.12)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('CAWPILE', style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant, letterSpacing: 0.3)),
                  const SizedBox(width: 5),
                  Text(
                    score,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: color,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(
                    _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 16,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
            ),
            if (widget.controller.changedByHand)
              Positioned(
                right: -2,
                top: -2,
                child: Container(
                  key: const ValueKey('cawpile-hand-dot'),
                  width: 9,
                  height: 9,
                  decoration: BoxDecoration(
                    color: _handDot,
                    shape: BoxShape.circle,
                    border: Border.all(color: cs.surface, width: 2),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          cawpileBeside(widget.leading, pill),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: !_open
                ? const SizedBox(width: double.infinity)
                : Container(
                    key: const ValueKey('cawpile-bars'),
                    width: double.infinity,
                    margin: const EdgeInsets.only(top: 6, bottom: 4),
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                    decoration: BoxDecoration(
                      color: cs.onSurface.withValues(alpha: 0.04),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: cs.onSurface.withValues(alpha: 0.10)),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        for (final slot in cawpileSlots)
                          _BarRow(slot: slot, variant: rating.variant, value: rating.scores[slot]!, color: color),
                        Row(
                          children: [
                            Text(
                              cawpileVariantLabel(rating.variant),
                              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                            ),
                            const Spacer(),
                            if (!widget.controller.locked)
                              TextButton.icon(
                                key: const ValueKey('cawpile-edit'),
                                onPressed: widget.onEdit,
                                style: TextButton.styleFrom(
                                  foregroundColor: color,
                                  visualDensity: VisualDensity.compact,
                                ),
                                icon: const Icon(Icons.edit_rounded, size: 14),
                                label: const Text(
                                  'Edit scores',
                                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

class _BarRow extends StatelessWidget {
  final String slot;
  final String variant;
  final int value;
  final Color color;
  const _BarRow({required this.slot, required this.variant, required this.value, required this.color});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final name = cawpileSlotNames[variant]![slot]!;
    return Semantics(
      label: '$name $value out of 10',
      excludeSemantics: true,
      child: SizedBox(
        height: 27,
        child: Row(
          children: [
            CawpileSlotIcon(slot: slot, value: value, color: color, size: 22),
            const SizedBox(width: 8),
            SizedBox(
              width: 104,
              child: Text(name, style: TextStyle(fontSize: 12.5, color: cs.onSurface)),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: value / 10,
                  minHeight: 7,
                  color: color,
                  backgroundColor: cs.surfaceContainerHighest,
                ),
              ),
            ),
            SizedBox(
              width: 24,
              child: Text(
                '$value',
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Opens the scoring sheet: all seven categories at once, like the website's
/// phone layout. With [offerNumber] a small button leads to a plain rating
/// instead; the answer is true when it was tapped.
Future<bool> showCawpileSheet(
  BuildContext context,
  CawpileController controller, {
  Color? color,
  String? heading,
  bool offerNumber = false,
}) async {
  final wantsNumber = await showModalBottomSheet<bool>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.88),
        child: CawpileEditor(controller: controller, color: color, heading: heading, offerNumber: offerNumber),
      ),
    ),
  );
  return wantsNumber ?? false;
}

class CawpileEditor extends StatefulWidget {
  final CawpileController controller;
  final Color? color;

  /// Shown over the title, like "Finished! How was Piranesi?".
  final String? heading;
  final bool offerNumber;
  const CawpileEditor({super.key, required this.controller, this.color, this.heading, this.offerNumber = false});

  @override
  State<CawpileEditor> createState() => _CawpileEditorState();
}

class _CawpileEditorState extends State<CawpileEditor> {
  CawpileController get _c => widget.controller;
  late String _variant = _c.saved?.variant ?? 'fiction';
  late final Map<String, int?> _draft = {for (final s in cawpileSlots) s: _c.saved?.scores[s]};

  int get _done => _draft.values.where((v) => v != null).length;
  Map<String, int>? get _complete =>
      _done == cawpileSlots.length ? {for (final s in cawpileSlots) s: _draft[s]!} : null;

  void _pick(String slot, int value) => setState(() => _draft[slot] = value);
  void _setVariant(String variant) => setState(() => _variant = variant);

  Future<void> _run(Future<bool> Function() call, {required bool close, required String failed}) async {
    final navigator = Navigator.of(context);
    final ok = await call();
    if (!ok) {
      showNavigatorOverlayToast(navigator, failed, icon: Icons.error_outline_rounded);
      return;
    }
    if (close && navigator.mounted) navigator.pop();
  }

  void _save() {
    final scores = _complete;
    if (scores == null) return;
    _run(() => _c.save(_variant, scores), close: true, failed: 'The CAWPILE rating could not be saved.');
  }

  void _remove() => _run(_c.remove, close: true, failed: 'The CAWPILE rating could not be removed.');
  void _useNumber() => Navigator.of(context).pop(true);
  void _match() => _run(_c.match, close: false, failed: 'The CAWPILE rating could not be saved.');

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = widget.color ?? cs.primary;
    return ListenableBuilder(
      listenable: Listenable.merge([_c, _c.rating]),
      builder: (context, _) {
        final complete = _complete;
        final score = complete == null ? null : cawpileScore(complete);
        final busy = _c.busy;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.heading case final heading?) ...[
                Text(heading, style: const TextStyle(fontFamily: stacksTitleFont, fontSize: 17, fontWeight: FontWeight.w700)),
                const SizedBox(height: 8),
              ],
              Row(
                children: [
                  const Expanded(
                    child: Text('Rate with CAWPILE', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                  ),
                  _VariantSwitch(variant: _variant, color: color, onChanged: _setVariant),
                  if (widget.offerNumber) ...[
                    const SizedBox(width: 8),
                    _NumberButton(max: _c.rating.scale.max, onTap: busy == null ? _useNumber : null),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              for (final slot in cawpileSlots)
                _ScoreRow(slot: slot, variant: _variant, value: _draft[slot], color: color, onPick: _pick),
              const SizedBox(height: 6),
              Text.rich(
                TextSpan(
                  children: [
                    const TextSpan(text: 'Score each one from 1 to 10. Tap '),
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: Icon(Icons.info_outline_rounded, size: 13, color: cs.onSurfaceVariant),
                    ),
                    const TextSpan(text: ' to see what a category means.'),
                  ],
                ),
                style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
              ),
              if (_c.changedByHand) ...[
                const SizedBox(height: 8),
                _HandNote(controller: _c, busy: busy, onMatch: _match),
              ],
              const SizedBox(height: 8),
              Divider(height: 1, color: cs.outlineVariant),
              const SizedBox(height: 10),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text.rich(
                        key: const ValueKey('cawpile-total'),
                        TextSpan(
                          children: [
                            TextSpan(
                              text: score == null ? '$_done/${cawpileSlots.length}' : formatCawpileScore(score),
                              style: TextStyle(
                                fontFamily: stacksTitleFont, fontSize: 27,
                                fontWeight: FontWeight.w800,
                                color: score == null ? cs.onSurfaceVariant : color,
                              ),
                            ),
                            if (score != null)
                              TextSpan(
                                text: '/10',
                                style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                              ),
                          ],
                        ),
                      ),
                      if (score == null) ...[
                        const SizedBox(width: 10),
                        Text(
                          'Score all seven to save',
                          style: TextStyle(fontSize: 11, color: cs.onSurfaceVariant),
                        ),
                      ],
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (_c.saved != null) ...[
                        OutlinedButton(
                          key: const ValueKey('cawpile-remove'),
                          onPressed: busy == null ? _remove : null,
                          child: busy == CawpileAction.remove ? const _Spinner() : const Text('Remove'),
                        ),
                        const SizedBox(width: 6),
                      ],
                      FilledButton(
                        key: const ValueKey('cawpile-save'),
                        onPressed: complete != null && busy == null ? _save : null,
                        style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: _onColor(color)),
                        child: busy == CawpileAction.save ? _Spinner(color: _onColor(color)) : const Text('Save'),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

class _Spinner extends StatelessWidget {
  final Color? color;
  const _Spinner({this.color});

  @override
  Widget build(BuildContext context) =>
      SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: color));
}

/// "/10" or "/5" beside the title: rate with a plain number instead.
class _NumberButton extends StatelessWidget {
  final int max;
  final VoidCallback? onTap;
  const _NumberButton({required this.max, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Tooltip(
      message: 'Rate out of $max instead',
      child: Semantics(
        button: true,
        label: 'Rate out of $max instead',
        excludeSemantics: true,
        onTap: onTap,
        child: InkWell(
          key: const ValueKey('cawpile-number'),
          onTap: onTap,
          borderRadius: BorderRadius.circular(9),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 8),
            decoration: BoxDecoration(
              border: Border.all(color: cs.outlineVariant),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              '/$max',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cs.onSurface),
            ),
          ),
        ),
      ),
    );
  }
}

class _VariantSwitch extends StatelessWidget {
  final String variant;
  final Color color;
  final ValueChanged<String> onChanged;
  const _VariantSwitch({required this.variant, required this.color, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        border: Border.all(color: cs.outlineVariant),
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final kind in cawpileVariants)
            Semantics(
              button: true,
              selected: kind == variant,
              child: InkWell(
                key: ValueKey('cawpile-kind-$kind'),
                onTap: () => onChanged(kind),
                borderRadius: BorderRadius.circular(7),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: kind == variant ? color : null,
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Text(
                    cawpileVariantLabel(kind),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: kind == variant ? _onColor(color) : cs.onSurface,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ScoreRow extends StatelessWidget {
  final String slot;
  final String variant;
  final int? value;
  final Color color;
  final void Function(String slot, int value) onPick;
  const _ScoreRow({
    required this.slot,
    required this.variant,
    required this.value,
    required this.color,
    required this.onPick,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final name = cawpileSlotNames[variant]![slot]!;
    final v = value;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              CawpileSlotIcon(slot: slot, value: v, color: color, size: 26),
              const SizedBox(width: 8),
              Text(name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
              Semantics(
                button: true,
                label: 'What $name means',
                excludeSemantics: true,
                child: InkWell(
                  key: ValueKey('cawpile-info-$slot'),
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => showCawpileInfo(context, variant, slot),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                    child: Icon(Icons.info_outline_rounded, size: 16, color: cs.onSurfaceVariant),
                  ),
                ),
              ),
              const Spacer(),
              Text(
                v == null ? '·' : '$v',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: v == null ? cs.onSurfaceVariant : color,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Row(
            children: [
              for (var step = 1; step <= 10; step++) ...[
                if (step > 1) const SizedBox(width: 3),
                Expanded(
                  child: Semantics(
                    button: true,
                    selected: v == step,
                    label: '$name $step',
                    excludeSemantics: true,
                    child: Material(
                      color: v != null && step <= v ? color : cs.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                      child: InkWell(
                        key: ValueKey('cawpile-$slot-$step'),
                        borderRadius: BorderRadius.circular(6),
                        onTap: () => onPick(slot, step),
                        child: SizedBox(
                          height: 32,
                          child: Center(
                            child: Text(
                              '$step',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: v != null && step <= v ? _onColor(color) : cs.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }
}

/// What a category means and how to score it, the website's info popup.
Future<void> showCawpileInfo(BuildContext context, String variant, String slot) {
  final name = cawpileSlotNames[variant]![slot]!;
  final (meaning, rate) = cawpileSlotInfo[variant]![slot]!;
  return showDialog<void>(
    context: context,
    builder: (context) {
      final cs = Theme.of(context).colorScheme;
      return AlertDialog(
        title: Text('What $name means', style: const TextStyle(fontFamily: stacksTitleFont, fontSize: 17, fontWeight: FontWeight.w700)),
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(meaning, style: const TextStyle(fontSize: 14, height: 1.4)),
            const SizedBox(height: 10),
            Text(rate, style: TextStyle(fontSize: 13.5, height: 1.4, color: cs.onSurfaceVariant)),
            const SizedBox(height: 10),
            Text(cawpileScaleGuide, style: TextStyle(fontSize: 12.5, height: 1.4, color: cs.onSurfaceVariant)),
          ],
        ),
        actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Got it'))],
      );
    },
  );
}

class _HandNote extends StatelessWidget {
  final CawpileController controller;
  final CawpileAction? busy;
  final VoidCallback onMatch;
  const _HandNote({required this.controller, required this.busy, required this.onMatch});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final shown = controller.rating.shown;
    final text = shown == null
        ? 'Stars were removed by hand.'
        : 'Stars were set to ${controller.rating.scale.label(shown)} by hand.';
    return Container(
      key: const ValueKey('cawpile-hand-note'),
      padding: const EdgeInsets.fromLTRB(10, 6, 6, 6),
      decoration: BoxDecoration(
        color: _handDot.withValues(alpha: 0.15),
        border: Border.all(color: _handDot.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: TextStyle(fontSize: 12, color: cs.onSurface)),
          ),
          OutlinedButton(
            key: const ValueKey('cawpile-match'),
            onPressed: busy == null ? onMatch : null,
            style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
            child: busy == CawpileAction.match ? const _Spinner() : const Text('Match CAWPILE'),
          ),
        ],
      ),
    );
  }
}
