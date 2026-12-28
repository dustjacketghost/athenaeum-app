/// Athenaeum: the scenes a scan found in a book, opened from the Scene skip
/// card, with where each one sits in the audio when the book is playing.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/chromecast_service.dart';
import '../brand/title_font.dart';
import '../site_icons.dart';
import 'scene_skip.dart';

Future<void> showSceneList(BuildContext context, {required SceneSkipStatus status, required String itemId}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      builder: (ctx, scroll) => SceneList(status: status, itemId: itemId, scrollController: scroll),
    ),
  );
}

/// [seconds] as h:mm:ss, or m:ss under an hour.
String sceneTime(double seconds) {
  final s = seconds.round();
  final h = s ~/ 3600;
  final m = (s % 3600) ~/ 60;
  final sec = (s % 60).toString().padLeft(2, '0');
  return h > 0 ? '$h:${m.toString().padLeft(2, '0')}:$sec' : '$m:$sec';
}

/// Where skipping stands for this book, in a few words, and whether that is
/// a problem.
({String text, bool ok}) sceneSkipLine(SceneSkipPlayback? playback, String itemId, {required bool casting}) {
  if (playback == null || playback.itemId != itemId) return (text: 'Times show while this book plays', ok: true);
  switch (playback.phase) {
    case SceneSkipPhase.off:
      return (text: 'Skip sex scenes is off in Settings', ok: false);
    case SceneSkipPhase.checking:
      return (text: 'Placing the scenes in the audio...', ok: true);
    case SceneSkipPhase.noEpub:
      return (text: 'No EPUB on this book to skip with', ok: false);
    case SceneSkipPhase.waiting:
      return (text: 'Not picked up yet, checking again soon', ok: false);
    case SceneSkipPhase.noScenes:
      return (text: 'Nothing to skip', ok: true);
    case SceneSkipPhase.unplaced:
      return (text: "Couldn't place the scenes in the audio", ok: false);
    case SceneSkipPhase.skipping:
      if (casting) return (text: "Not skipping while casting", ok: false);
      return (text: 'Skipping these scenes', ok: true);
  }
}

class SceneList extends StatelessWidget {
  final SceneSkipStatus status;
  final String itemId;
  final ScrollController? scrollController;

  /// Where skipping stands; the app's own when left out.
  final ValueListenable<SceneSkipPlayback?>? playback;
  final bool Function()? casting;

  /// Plays a scene from its start; the app's own when left out.
  final Future<void> Function(String itemId, int scene)? onListen;

  const SceneList({super.key, required this.status, required this.itemId, this.scrollController, this.playback, this.casting, this.onListen});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<SceneSkipPlayback?>(
      valueListenable: playback ?? SceneSkip.instance.playback,
      builder: (context, now, _) {
        final cs = Theme.of(context).colorScheme;
        final tt = Theme.of(context).textTheme;
        final isCasting = (casting ?? () => ChromecastService().isCasting)();
        final line = sceneSkipLine(now, itemId, casting: isCasting);
        final placed = now != null && now.itemId == itemId && now.phase == SceneSkipPhase.skipping ? now.placedFor(status.scenes) : null;
        final count = status.scenes.length;
        return ListView(
          controller: scrollController,
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          children: [
            Text(count == 1 ? '1 scene found' : '$count scenes found', style: tt.sectionTitle?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Row(
              key: const ValueKey('scene-list-state'),
              children: [
                Icon(line.ok ? SiteIcons.shieldCheck : SiteIcons.triangleAlert, size: 16, color: line.ok ? cs.primary : cs.error),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(line.text, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ),
              ],
            ),
            const SizedBox(height: 12),
            for (var i = 0; i < count; i++)
              _SceneTile(
                key: ValueKey('scene-row-$i'),
                number: i + 1,
                scene: status.scenes[i],
                chapter: status.sectionTitles[status.scenes[i].section],
                placed: placed != null && i < placed.length ? placed[i] : null,
                onListen: placed != null && !isCasting && i < placed.length && placed[i] != null
                    ? () => unawaited((onListen ?? SceneSkip.instance.listenTo)(itemId, i))
                    : null,
              ),
          ],
        );
      },
    );
  }
}

class _SceneTile extends StatefulWidget {
  final int number;
  final SkipScene scene;
  final String? chapter;
  final SkipRange? placed;
  final VoidCallback? onListen;

  const _SceneTile({super.key, required this.number, required this.scene, this.chapter, this.placed, this.onListen});

  @override
  State<_SceneTile> createState() => _SceneTileState();
}

class _SceneTileState extends State<_SceneTile> {
  bool _open = false;

  void _toggle() => setState(() => _open = !_open);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final scene = widget.scene;
    final placed = widget.placed;
    final where = ['Scene ${widget.number}', widget.chapter ?? '${(scene.from * 100).round()}% in'].join(' · ');
    final time = placed == null ? null : '${placed.rough ? 'about ' : ''}${sceneTime(placed.start)} to ${sceneTime(placed.end)}';
    final quote = tt.bodySmall?.copyWith(fontStyle: FontStyle.italic, height: 1.4);
    final label = tt.labelSmall?.copyWith(color: cs.onSurfaceVariant);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: _toggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(where, maxLines: 1, overflow: TextOverflow.ellipsis, style: tt.titleSmall),
                  if (time != null) Text(time, key: ValueKey('scene-time-${widget.number - 1}'), style: label),
                  const SizedBox(height: 4),
                  Text('"${scene.first}"', maxLines: _open ? null : 2, overflow: _open ? null : TextOverflow.ellipsis, style: quote),
                  if (_open && scene.last.isNotEmpty && scene.last != scene.first) ...[
                    const SizedBox(height: 4),
                    Text('Ends', style: label),
                    Text('"${scene.last}"', style: quote),
                  ],
                ],
              ),
            ),
            if (widget.onListen != null)
              IconButton(
                key: ValueKey('scene-listen-${widget.number - 1}'),
                tooltip: 'Listen to this scene',
                icon: Icon(SiteIcons.headphones, size: 20, color: cs.primary),
                onPressed: widget.onListen,
              ),
          ],
        ),
      ),
    );
  }
}
