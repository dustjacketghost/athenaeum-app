import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../l10n/app_localizations.dart';
import '../../services/bookorbit_mapper.dart';
import '../../services/bookorbit_match.dart';
import '../../widgets/overlay_toast.dart';
import '../brand/title_font.dart';
import 'match_word_picks.dart';
import 'taxonomy_lists.dart';

/// Site colours the mapper doesn't list, from the website's provider colours.
const _moreProviderColors = {'audnexus': 0xFFFF5ADD, 'audiobookdb': 0xFFC2410C};

Color providerColor(String key, ColorScheme cs) {
  final value = BookOrbitMapper.providerColors[key] ?? _moreProviderColors[key];
  return value == null ? cs.onSurfaceVariant : Color(value);
}

/// Short site marks, one letter unless two sites share it.
Map<String, String> providerMarks(Iterable<String> keys, String Function(String key) label) {
  final all = keys.where((k) => k.isNotEmpty).toSet();
  String first(String k) => label(k).isEmpty ? '?' : label(k).substring(0, 1).toUpperCase();
  final counts = <String, int>{};
  for (final k in all) {
    counts[first(k)] = (counts[first(k)] ?? 0) + 1;
  }
  return {
    for (final k in all)
      k: (counts[first(k)] ?? 0) > 1 && label(k).length > 1 ? label(k).substring(0, 2) : first(k),
  };
}

/// One combined list of every word the search results offer for a Genres or
/// Tags row, grouped by where the words land, each with small marks for the
/// sites that gave it. Tapping a word picks or unpicks it; a picked word is
/// highlighted. The sparkles button picks every word two or more sites agree
/// on. Words not on the lists open a menu to decide them, for accounts that
/// may change the lists.
class MatchWordBox extends StatefulWidget {
  const MatchWordBox({
    super.key,
    required this.controller,
    required this.row,
    required this.sources,
    required this.selection,
    required this.providerKeys,
    required this.providerLabel,
    required this.onPicks,
  });

  final MatchWordPicks controller;
  final WordKind row;

  /// The result being compared first, then the other likely matches.
  final List<MatchCandidate> sources;
  final List<MatchWordPick> selection;

  /// Every enabled site, so a site keeps the same mark in both rows.
  final List<String> providerKeys;
  final String Function(String key) providerLabel;
  final ValueChanged<List<MatchWordPick>> onPicks;

  @override
  State<MatchWordBox> createState() => _MatchWordBoxState();
}

class _MatchWordBoxState extends State<MatchWordBox> {
  MatchWordPicks get _c => widget.controller;

  String _sectionLabel(AppLocalizations l, WordKind kind) => switch (kind) {
        WordKind.genre => l.genresLabel,
        WordKind.tag => l.tagsLabel,
        WordKind.age => 'Age group',
      };

  Future<void> _choosePick(BankOffWord entry) async {
    final current = entry.choices.where((c) => isPicked(widget.selection, c)).firstOrNull;
    final choice = await showModalBottomSheet<WordTarget>(
      context: context,
      showDragHandle: true,
      builder: (context) => _PickOneSheet(entry: entry, current: current),
    );
    if (choice == null || !mounted) return;
    var next = widget.selection;
    if (current != null) next = togglePick(next, current, entry.candidates);
    if (current != choice) next = togglePick(next, choice, entry.candidates);
    widget.onPicks(next);
  }

  Future<void> _decide(BankOffWord entry) async {
    final decision = await showModalBottomSheet<WordDecision>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => WordDecideSheet(word: entry.word, targets: _c.overview?.targets ?? const []),
    );
    if (decision == null || !mounted) return;
    final failed = await _c.decide(entry.word, decision);
    if (!mounted) return;
    if (failed != null) {
      showOverlayToast(context, failed.isEmpty ? 'Could not save that change to your lists.' : failed,
          icon: Icons.error_outline_rounded);
      return;
    }
    showOverlayToast(context, switch (decision) {
      AddAsGenre() => '"${entry.word}" added to your genres',
      AddAsTag() => '"${entry.word}" added to your tags',
      SameAs(:final targets) => '"${entry.word}" now means ${targets.join(' + ')}',
      LeaveOut() => '"${entry.word}" will be left off every book',
    });
    final after = _c.classify(entry.word, widget.row);
    if (after.state != LandingState.listed) return;
    var next = widget.selection;
    for (final target in after.targets) {
      if (!isPicked(next, target)) next = togglePick(next, target, entry.candidates);
    }
    widget.onPicks(next);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    if (!_c.ready) return const SizedBox.shrink();
    final bank = _c.bank(widget.row, widget.sources);
    if (bank.isEmpty) return const SizedBox.shrink();
    final agreed = agreedWords(bank);
    final marks = providerMarks(
      [...widget.providerKeys, for (final s in widget.sources) s.provider],
      widget.providerLabel,
    );
    final other = widget.row == WordKind.tag ? WordKind.genre : WordKind.tag;
    final sections = [
      for (final kind in [widget.row, other, WordKind.age])
        if (bank.words.any((w) => w.kind == kind)) (kind: kind, words: [for (final w in bank.words) if (w.kind == kind) w]),
    ];
    final showTitles = sections.length > 1 || bank.pick.isNotEmpty || bank.unknown.isNotEmpty;
    final titleStyle = tt.labelSmall?.copyWith(
      color: cs.onSurfaceVariant,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
      fontSize: 10.5,
    );

    Widget title(String text) => SizedBox(
          height: 32,
          child: Align(alignment: Alignment.centerLeft, child: Text(text.toUpperCase(), style: titleStyle)),
        );

    Widget agreeButton() => Tooltip(
          message: 'Pick words 2+ sites agree on (${agreed.length})',
          child: IconButton.outlined(
            key: const Key('matchWordAgree'),
            onPressed: () => widget.onPicks(addWords(widget.selection, agreed)),
            icon: const Icon(LucideIcons.sparkles, size: 16),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 32, height: 32),
            padding: EdgeInsets.zero,
            style: IconButton.styleFrom(
              side: BorderSide(color: cs.outlineVariant),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            ),
          ),
        );

    Widget badges(List<String> providers, {required bool onPicked}) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final p in providers)
              Padding(
                padding: const EdgeInsets.only(left: 2),
                child: _SiteMark(
                  mark: marks[p] ?? '?',
                  color: providerColor(p, cs),
                  label: widget.providerLabel(p),
                  backing: onPicked ? cs.surfaceContainerHigh : null,
                ),
              ),
          ],
        );

    final children = <Widget>[];
    for (var i = 0; i < sections.length; i++) {
      final section = sections[i];
      final withAgree = i == 0 && agreed.isNotEmpty;
      if (showTitles || withAgree) {
        children.add(SizedBox(
          height: 32,
          child: Row(children: [
            if (showTitles) Text(_sectionLabel(l, section.kind).toUpperCase(), style: titleStyle),
            const Spacer(),
            if (withAgree) agreeButton(),
          ]),
        ));
        children.add(const SizedBox(height: 4));
      }
      children.add(Wrap(spacing: 6, runSpacing: 6, children: [
        for (final word in section.words)
          _WordChip(
            key: ValueKey('matchWord-${word.kind.name}-${pickerKey(word.name)}'),
            label: word.name,
            picked: isPicked(widget.selection, word.target),
            tooltip: word.from.isEmpty ? null : 'From ${word.from.join(', ')}',
            trailing: badges(word.providers, onPicked: isPicked(widget.selection, word.target)),
            onTap: () => widget.onPicks(togglePick(widget.selection, word.target, word.candidates)),
          ),
      ]));
      children.add(const SizedBox(height: 10));
    }
    if (sections.isEmpty && agreed.isNotEmpty) children.add(Align(alignment: Alignment.centerRight, child: agreeButton()));

    if (bank.pick.isNotEmpty) {
      children
        ..add(title('Pick one'))
        ..add(const SizedBox(height: 4))
        ..add(Wrap(spacing: 6, runSpacing: 6, children: [
          for (final entry in bank.pick)
            Builder(builder: (context) {
              final chosen = entry.choices.where((c) => isPicked(widget.selection, c)).firstOrNull;
              return _WordChip(
                key: ValueKey('matchWordPick-${pickerKey(entry.word)}'),
                label: chosen == null ? entry.word : '${entry.word}: ${chosen.name}',
                picked: chosen != null,
                trailing: badges(entry.providers, onPicked: chosen != null),
                onTap: () => _choosePick(entry),
              );
            }),
        ]))
        ..add(const SizedBox(height: 10));
    }

    if (bank.unknown.isNotEmpty) {
      children
        ..add(title('Not on your lists'))
        ..add(const SizedBox(height: 4))
        ..add(Wrap(spacing: 6, runSpacing: 6, children: [
          for (final entry in bank.unknown)
            _WordChip(
              key: ValueKey('matchWordUnknown-${pickerKey(entry.word)}'),
              label: entry.word,
              picked: false,
              dashed: true,
              trailing: badges(entry.providers, onPicked: false),
              onTap: _c.canDecide && !_c.busy ? () => _decide(entry) : null,
            ),
        ]))
        ..add(const SizedBox(height: 10));
    }

    if (bank.dropped.isNotEmpty) {
      children.add(Tooltip(
        message: 'Left out by your translations',
        child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Icon(Icons.block_rounded, size: 13, color: cs.onSurfaceVariant),
          for (final word in bank.dropped)
            Text(word,
                style: tt.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                  decoration: TextDecoration.lineThrough,
                )),
        ]),
      ));
    }
    while (children.isNotEmpty && children.last is SizedBox) {
      children.removeLast();
    }

    return Container(
      key: Key('matchWordBox-${widget.row.name}'),
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
      decoration: BoxDecoration(
        color: cs.surfaceContainer,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
    );
  }
}

class _SiteMark extends StatelessWidget {
  const _SiteMark({required this.mark, required this.color, required this.label, this.backing});

  final String mark;
  final Color color;
  final String label;
  final Color? backing;

  @override
  Widget build(BuildContext context) {
    final badge = Container(
      height: 18,
      constraints: const BoxConstraints(minWidth: 18),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(mark, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w700, color: color, height: 1)),
    );
    return Semantics(
      label: label,
      excludeSemantics: true,
      child: backing == null
          ? badge
          : DecoratedBox(
              decoration: BoxDecoration(color: backing, borderRadius: BorderRadius.circular(9)),
              child: badge,
            ),
    );
  }
}

class _WordChip extends StatelessWidget {
  const _WordChip({
    super.key,
    required this.label,
    required this.picked,
    required this.trailing,
    required this.onTap,
    this.tooltip,
    this.dashed = false,
  });

  final String label;
  final bool picked;
  final Widget trailing;
  final VoidCallback? onTap;
  final String? tooltip;
  final bool dashed;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fg = picked ? cs.onPrimary : (onTap == null ? cs.onSurfaceVariant : cs.onSurface);
    final shape = StadiumBorder(
      side: picked
          ? BorderSide.none
          : BorderSide(color: dashed ? Colors.amber.withValues(alpha: 0.7) : cs.outlineVariant),
    );
    Widget chip = Material(
      color: picked ? cs.primary : cs.surface,
      shape: dashed ? null : shape,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          height: 32,
          padding: const EdgeInsets.only(left: 10, right: 4),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: TextStyle(fontSize: 12.5, color: fg)),
            const SizedBox(width: 4),
            trailing,
          ]),
        ),
      ),
    );
    if (dashed) {
      chip = CustomPaint(
        foregroundPainter: _DashedStadium(Colors.amber.withValues(alpha: 0.7)),
        child: ClipRRect(borderRadius: BorderRadius.circular(16), child: chip),
      );
    }
    return Semantics(
      button: true,
      selected: picked,
      child: tooltip == null ? chip : Tooltip(message: tooltip!, child: chip),
    );
  }
}

class _DashedStadium extends CustomPainter {
  const _DashedStadium(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final path = Path()..addRRect(RRect.fromRectAndRadius(rect.deflate(0.5), Radius.circular(size.height / 2)));
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final metric in path.computeMetrics()) {
      for (double d = 0; d < metric.length; d += 7) {
        canvas.drawPath(metric.extractPath(d, d + 4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_DashedStadium old) => old.color != color;
}

class _PickOneSheet extends StatelessWidget {
  const _PickOneSheet({required this.entry, this.current});

  final BankOffWord entry;
  final WordTarget? current;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return SafeArea(
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('"${entry.word}"', style: tt.sectionTitle?.copyWith(fontWeight: FontWeight.w600)),
        ),
        for (final choice in entry.choices)
          ListTile(
            key: ValueKey('matchWordChoice-${pickerKey(choice.name)}'),
            title: Text(choice.name),
            selected: choice == current,
            selectedTileColor: cs.primary.withValues(alpha: 0.12),
            onTap: () => Navigator.pop(context, choice),
          ),
        const SizedBox(height: 8),
      ]),
    );
  }
}

/// The choices for a word that is not on the lists, like the website's quick
/// decide menu: add it as a genre or tag, make it the same as list words, or
/// exclude it from every book. Saves to the lists straight away.
class WordDecideSheet extends StatefulWidget {
  const WordDecideSheet({super.key, required this.word, required this.targets});

  final String word;
  final List<WordTarget> targets;

  @override
  State<WordDecideSheet> createState() => _WordDecideSheetState();
}

class _WordDecideSheetState extends State<WordDecideSheet> {
  static const _maxTargets = 5;

  bool _same = false;
  final _search = TextEditingController();
  String _query = '';
  final List<WordTarget> _picked = [];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  IconData _kindIcon(WordKind kind) => switch (kind) {
        WordKind.genre => Icons.category_rounded,
        WordKind.tag => Icons.sell_rounded,
        WordKind.age => LucideIcons.users,
      };

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final heading = Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
      child: Text('"${widget.word}"', style: tt.sectionTitle?.copyWith(fontWeight: FontWeight.w600)),
    );
    if (!_same) {
      Widget row(Key key, IconData icon, String label, VoidCallback onTap, {bool more = false}) => ListTile(
            key: key,
            leading: Icon(icon, size: 20, color: cs.onSurfaceVariant),
            title: Text(label),
            trailing: more ? Icon(Icons.chevron_right_rounded, color: cs.onSurfaceVariant) : null,
            onTap: onTap,
          );
      return SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          heading,
          row(const Key('wordDecideGenre'), Icons.category_rounded, 'Add as genre',
              () => Navigator.pop(context, const AddAsGenre())),
          row(const Key('wordDecideTag'), Icons.sell_rounded, 'Add as tag',
              () => Navigator.pop(context, const AddAsTag())),
          row(const Key('wordDecideSame'), LucideIcons.equal, 'Same as...', () => setState(() => _same = true),
              more: true),
          row(const Key('wordDecideExclude'), Icons.block_rounded, 'Exclude',
              () => Navigator.pop(context, const LeaveOut())),
          const SizedBox(height: 8),
        ]),
      );
    }

    final matches = [
      for (final t in widget.targets)
        if (matchesQuery(t.name, _query)) t,
    ];
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            IconButton(
              tooltip: 'Back',
              onPressed: () => setState(() => _same = false),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(
              child: Text('"${widget.word}" is the same as...',
                  style: tt.sectionTitle?.copyWith(fontWeight: FontWeight.w600)),
            ),
          ]),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              key: const Key('wordDecideSearch'),
              controller: _search,
              autofocus: true,
              onChanged: (v) => setState(() => _query = v),
              decoration: InputDecoration(
                hintText: 'Search your lists',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          if (_picked.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Wrap(spacing: 6, runSpacing: 6, children: [
                for (final t in _picked)
                  InputChip(
                    label: Text(t.name),
                    onDeleted: () => setState(() => _picked.remove(t)),
                  ),
              ]),
            ),
          Flexible(
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * 0.45),
              child: matches.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text('No list words match.', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                    )
                  : ListView(shrinkWrap: true, children: [
                      for (final t in matches)
                        ListTile(
                          key: ValueKey('wordDecideTarget-${pickerKey(t.name)}'),
                          dense: true,
                          leading: Icon(_kindIcon(t.kind), size: 18, color: cs.onSurfaceVariant),
                          title: Text(t.name),
                          selected: _picked.contains(t),
                          selectedTileColor: cs.primary.withValues(alpha: 0.12),
                          enabled: _picked.contains(t) || _picked.length < _maxTargets,
                          onTap: () => setState(() {
                            if (!_picked.remove(t)) _picked.add(t);
                          }),
                        ),
                    ]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: FilledButton(
              key: const Key('wordDecideSave'),
              onPressed: _picked.isEmpty
                  ? null
                  : () => Navigator.pop(context, SameAs([for (final t in _picked) t.name])),
              child: const Text('Save'),
            ),
          ),
        ]),
      ),
    );
  }
}
