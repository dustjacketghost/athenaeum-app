import 'package:flutter/material.dart';

import '../../services/playback_history_service.dart';

/// The entries ticked for deletion in Playback History. Null [picked] is the
/// normal list, with no checkboxes.
class HistorySelection {
  Set<PlaybackEvent>? picked;

  bool get active => picked != null;
  int get count => picked?.length ?? 0;
  bool has(PlaybackEvent event) => picked?.contains(event) ?? false;

  void start() => picked = {};
  void stop() => picked = null;

  void toggle(PlaybackEvent event) {
    final set = picked;
    if (set == null) return;
    if (!set.remove(event)) set.add(event);
  }

  /// Whether every one of [shown] is ticked; null when only some are.
  bool? allOf(List<PlaybackEvent> shown) {
    if (shown.isEmpty || count == 0) return false;
    return shown.every(has) ? true : null;
  }

  void toggleAll(List<PlaybackEvent> shown) {
    if (!active) return;
    picked = allOf(shown) == true ? {} : {...shown};
  }

  /// Unticks what is no longer on screen, so nothing hidden is deleted.
  void keepOnly(List<PlaybackEvent> shown) => picked?.retainAll(shown.toSet());
}

/// Asks before the ticked entries go: this log can't be brought back.
Future<bool> confirmHistoryDelete(BuildContext context, int count) async {
  final cs = Theme.of(context).colorScheme;
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(count == 1 ? 'Delete this entry?' : 'Delete $count entries?'),
      content: const Text("This can't be undone. Your sessions and stats stay as they are."),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(backgroundColor: cs.error, foregroundColor: cs.onError),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  return ok == true;
}
