import 'package:flutter/material.dart';

import '../../l10n/app_localizations.dart';
import '../../services/bookorbit_match.dart';
import 'match_word_picker.dart';
import 'match_word_picks.dart';
import 'taxonomy_lists.dart';

/// Whether the Tags row has anything to show: a pick, or tags from the
/// results the book doesn't have yet.
bool showMatchTags(MatchWordPicks words, List<MatchCandidate> sources, List<String> currentTags) {
  if (words.tagsWhole != null || words.picksFor(WordKind.tag) != null) return true;
  return offersNewWords(sources, WordKind.tag, currentTags);
}

/// The compare view's Tags row, which Absorb's match view doesn't have: the
/// book's tags, the compared result's, Keep / Merge / Replace, and the word
/// picker for tags from every likely result.
class MatchTagsCard extends StatelessWidget {
  const MatchTagsCard({
    super.key,
    required this.words,
    required this.active,
    required this.alternatives,
    required this.currentTags,
    required this.providerKeys,
    required this.providerLabel,
  });

  final MatchWordPicks words;
  final MatchCandidate active;
  final List<MatchCandidate> alternatives;
  final List<String> currentTags;
  final List<String> providerKeys;
  final String Function(String key) providerLabel;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final whole = words.tagsWhole;
    final picks = words.picksFor(WordKind.tag);
    final picked = whole != null || picks != null;
    final offered = candidateWords(whole ?? active, WordKind.tag);
    final incoming = picks != null ? picks.map((p) => p.word).join(', ') : offered.join(', ');
    final now = currentTags.join(', ');
    final nowKeys = {for (final t in currentTags) pickerKey(t)};
    final offeredKeys = {for (final t in offered) pickerKey(t)};
    final (kindLabel, kindColor) = offered.isEmpty
        ? (l.bomatchKindNone, cs.onSurfaceVariant)
        : currentTags.isEmpty
            ? (l.bomatchKindNew, Colors.green)
            : nowKeys.length == offeredKeys.length && nowKeys.containsAll(offeredKeys)
                ? (l.bomatchKindSame, cs.onSurfaceVariant)
                : (l.bomatchKindChange, Colors.orange);
    final decision = picked ? (words.mergeTags ? 'merge' : 'replace') : 'keep';
    final canUse = offered.isNotEmpty || picked;

    Widget tag(String text, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
          child: Text(text, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color)),
        );

    return Container(
      key: const Key('matchTagsCard'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: picked ? cs.primary.withValues(alpha: 0.5) : Colors.transparent),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(l.tagsLabel, style: tt.labelLarge?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(width: 6),
          tag(kindLabel, kindColor),
          if (whole != null && whole.key != active.key) ...[
            const SizedBox(width: 4),
            tag(l.bomatchFrom(providerLabel(whole.provider)), cs.primary),
          ],
        ]),
        const SizedBox(height: 6),
        Text(l.bomatchNow, style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
        Text(now.isEmpty ? l.bomatchEmpty : now,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: tt.bodySmall?.copyWith(
              color: now.isEmpty ? cs.onSurfaceVariant : cs.onSurface,
              fontStyle: now.isEmpty ? FontStyle.italic : null,
            )),
        const SizedBox(height: 6),
        Text(picks != null ? 'Your picks' : providerLabel((whole ?? active).provider),
            style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant)),
        Text(incoming.isEmpty ? l.bomatchEmpty : incoming,
            maxLines: 3, overflow: TextOverflow.ellipsis, style: tt.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
        if (canUse) ...[
          const SizedBox(height: 8),
          SegmentedButton<String>(
            key: const Key('matchTagsDecision'),
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: [
              ButtonSegment(value: 'keep', label: Text(l.bomatchKeep)),
              ButtonSegment(value: 'merge', label: Text(l.bomatchMerge)),
              ButtonSegment(value: 'replace', label: Text(l.bomatchReplace)),
            ],
            selected: {decision},
            onSelectionChanged: (s) {
              final next = s.first;
              if (next == 'keep') {
                words.takeTags(null);
                words.dropPicks(WordKind.tag);
                return;
              }
              if (!picked) words.takeTags(active);
              words.setMergeTags(next == 'merge');
            },
          ),
        ],
        MatchWordBox(
          controller: words,
          row: WordKind.tag,
          sources: [active, ...alternatives],
          selection: words.selection(WordKind.tag, whole),
          providerKeys: providerKeys,
          providerLabel: providerLabel,
          onPicks: (next) => words.setPicks(WordKind.tag, next),
        ),
      ]),
    );
  }
}
