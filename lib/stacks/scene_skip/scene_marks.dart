import 'package:flutter/material.dart';

import '../site_icons.dart';
import 'scene_skip.dart';

/// The playing book's skipped scenes as soft shaded stretches over a bar that
/// shows [span] seconds from [from]. [band] is the stretch's height on a thin
/// line; without it the stretch fills a rounded pill.
class SceneStretches extends StatelessWidget {
  const SceneStretches({super.key, required this.itemId, required this.from, required this.span, required this.color, this.band});

  final String? itemId;
  final double from;
  final double span;
  final Color color;
  final double? band;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: ValueListenableBuilder<SceneSkipPlayback?>(
          valueListenable: SceneSkip.instance.playback,
          builder: (context, playback, _) {
            final ranges = sceneStretchesFor(playback, itemId);
            if (ranges.isEmpty || span <= 0) return const SizedBox.shrink();
            return CustomPaint(
              size: Size.infinite,
              painter: SceneStretchPainter(ranges: ranges, from: from, span: span, color: color, band: band),
            );
          },
        ),
      );
}

/// The ranges to shade for [itemId]: its placed scenes, merged, once they are
/// being skipped.
List<SkipRange> sceneStretchesFor(SceneSkipPlayback? playback, String? itemId) {
  if (playback == null || itemId == null || playback.itemId != itemId) return const [];
  if (playback.phase != SceneSkipPhase.skipping) return const [];
  return mergeSkipRanges(playback.placed);
}

class SceneStretchPainter extends CustomPainter {
  SceneStretchPainter({required this.ranges, required this.from, required this.span, required this.color, this.band});

  final List<SkipRange> ranges;
  final double from;
  final double span;
  final Color color;
  final double? band;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final pill = RRect.fromRectAndRadius(Offset.zero & size, Radius.circular(size.height / 2));
    final thick = band;
    if (thick == null) {
      canvas.save();
      canvas.clipRRect(pill);
    }
    for (final r in ranges) {
      final x0 = ((r.start - from) / span).clamp(0.0, 1.0) * size.width;
      var x1 = ((r.end - from) / span).clamp(0.0, 1.0) * size.width;
      if (x1 <= x0 && (r.end <= from || r.start >= from + span)) continue;
      if (thick != null) {
        if (x1 - x0 < thick) x1 = x0 + thick;
        final top = (size.height - thick) / 2;
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTRB(x0, top, x1, top + thick), Radius.circular(thick / 2)), paint);
      } else {
        canvas.drawRect(Rect.fromLTRB(x0, 0, x1, size.height), paint);
      }
    }
    if (thick == null) canvas.restore();
  }

  @override
  bool shouldRepaint(SceneStretchPainter old) =>
      old.ranges != ranges || old.from != from || old.span != span || old.color != color || old.band != band;
}

/// The countdown over the cover while a scene is about to be skipped: the
/// seconds left, Skip now and Let it play.
class SceneCountdownCover extends StatelessWidget {
  const SceneCountdownCover({super.key, required this.itemId, required this.accent});

  final String itemId;
  final Color accent;

  @override
  Widget build(BuildContext context) => Stack(
        fit: StackFit.expand,
        children: [
          ValueListenableBuilder<HeardScene?>(
            valueListenable: SceneSkip.instance.hearing,
            builder: (context, heard, _) => AnimatedSwitcher(
              duration: const Duration(milliseconds: 220),
              child: heard != null && heard.itemId == itemId
                  ? _SkipScenePill(key: const ValueKey('scene-skip-heard'), itemId: itemId, accent: accent)
                  : const SizedBox.shrink(),
            ),
          ),
          ValueListenableBuilder<SceneCountdown?>(
            valueListenable: SceneSkip.instance.countdown,
            builder: (context, countdown, _) {
              final showing = countdown != null && countdown.itemId == itemId;
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                child: showing ? _CountdownFace(key: const ValueKey('scene-countdown'), itemId: itemId, seconds: countdown.seconds, accent: accent) : const SizedBox.shrink(),
              );
            },
          ),
        ],
      );
}

/// Skip scene, low on the cover, while a scene the listener chose to hear plays.
class _SkipScenePill extends StatelessWidget {
  const _SkipScenePill({super.key, required this.itemId, required this.accent});

  final String itemId;
  final Color accent;

  void _skip() => SceneSkip.instance.skipHeard(itemId);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 18),
        child: FilledButton.icon(
          key: const ValueKey('scene-skip-heard-button'),
          onPressed: _skip,
          style: FilledButton.styleFrom(
            backgroundColor: cs.surface.withValues(alpha: 0.84),
            foregroundColor: cs.onSurface,
            shape: const StadiumBorder(),
          ),
          icon: Icon(SiteIcons.fastForward, size: 18, color: accent),
          label: const Text('Skip scene'),
        ),
      ),
    );
  }
}

class _CountdownFace extends StatelessWidget {
  const _CountdownFace({super.key, required this.itemId, required this.seconds, required this.accent});

  final String itemId;
  final int seconds;
  final Color accent;

  void _skipNow() => SceneSkip.instance.skipNow(itemId);
  void _letItPlay() => SceneSkip.instance.letItPlay(itemId);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final onAccent = ThemeData.estimateBrightnessForColor(accent) == Brightness.dark ? Colors.white : Colors.black;
    return Container(
      color: cs.surface.withValues(alpha: 0.84),
      alignment: Alignment.center,
      padding: const EdgeInsets.all(16),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Skipping a scene', style: TextStyle(color: cs.onSurface, fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 18),
            SizedBox(
              width: 124,
              height: 124,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  TweenAnimationBuilder<double>(
                    tween: Tween(end: seconds / sceneWarningLead),
                    duration: const Duration(milliseconds: 400),
                    builder: (context, value, _) => CircularProgressIndicator(
                      value: value,
                      strokeWidth: 7,
                      color: accent,
                      backgroundColor: cs.onSurface.withValues(alpha: 0.18),
                    ),
                  ),
                  Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text('$seconds',
                          key: const ValueKey('scene-countdown-seconds'),
                          style: TextStyle(color: cs.onSurface, fontSize: 52, fontWeight: FontWeight.w700, height: 1)),
                      Text('seconds', style: TextStyle(color: cs.onSurfaceVariant, fontSize: 13)),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                FilledButton.icon(
                  key: const ValueKey('scene-countdown-skip'),
                  onPressed: _skipNow,
                  style: FilledButton.styleFrom(backgroundColor: accent, foregroundColor: onAccent),
                  icon: const Icon(SiteIcons.fastForward, size: 18),
                  label: const Text('Skip now'),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  key: const ValueKey('scene-countdown-play'),
                  onPressed: _letItPlay,
                  style: OutlinedButton.styleFrom(foregroundColor: accent, side: BorderSide(color: accent)),
                  icon: const Icon(SiteIcons.headphones, size: 18),
                  label: const Text('Let it play'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
