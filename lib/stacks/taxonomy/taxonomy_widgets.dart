import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'age_groups.dart';
import 'genre_icons.dart';
import 'taxonomy_display.dart';
import 'taxonomy_icon_bodies.dart';

/// One of the genre or age group icons Hads picked, drawn from its SVG.
/// Falls back to the app's genre icon when [icon] is not one of them.
class TaxonomyIcon extends StatelessWidget {
  const TaxonomyIcon({super.key, required this.icon, required this.size, required this.color});

  final String? icon;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final body = icon == null ? null : taxonomyIconBodies[icon];
    if (body == null) return Icon(Icons.tag_rounded, size: size, color: color);
    return SvgPicture.string(
      '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24">$body</svg>',
      width: size,
      height: size,
      colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
      excludeFromSemantics: true,
    );
  }
}

/// The badge colour for an age group: the book page's accent turned a step
/// along the colour wheel per age group, so each group keeps its own colour in
/// every theme, getting deeper with age like on the website.
Color ageGroupColor(Color accent, int slot, Brightness brightness) {
  const turns = [-38.0, -14.0, 12.0, 36.0];
  final hsl = HSLColor.fromColor(accent);
  final dark = brightness == Brightness.dark;
  final lightness = dark ? 0.78 - slot * 0.05 : 0.50 - slot * 0.05;
  return hsl
      .withHue((hsl.hue + turns[slot.clamp(0, 3)]) % 360)
      .withSaturation(hsl.saturation.clamp(0.45, 0.85))
      .withLightness(lightness.clamp(0.2, 0.85))
      .toColor();
}

/// A book's age group as a coloured pill (book details). Shows nothing when
/// the book has none or the list hasn't loaded yet.
class AgeGroupBadge extends StatefulWidget {
  const AgeGroupBadge({super.key, required this.ageGroupId, required this.accent});

  final Object? ageGroupId;
  final Color accent;

  @override
  State<AgeGroupBadge> createState() => _AgeGroupBadgeState();
}

class _AgeGroupBadgeState extends State<AgeGroupBadge> {
  @override
  void initState() {
    super.initState();
    // A book with no genres or tags never builds the section that loads the saved modes.
    TaxonomyDisplay.ensureLoaded();
  }

  @override
  Widget build(BuildContext context) {
    final ageGroupId = widget.ageGroupId;
    final accent = widget.accent;
    return ValueListenableBuilder<List<AgeGroup>>(
      valueListenable: AgeGroupMemory.groups,
      builder: (context, _, __) {
        final group = AgeGroupMemory.byId(ageGroupId);
        if (group == null) return const SizedBox.shrink();
        return ValueListenableBuilder<TaxonomyMode>(
          valueListenable: TaxonomyDisplay.ageBadge,
          builder: (context, mode, _) {
            final color = ageGroupColor(accent, AgeGroupMemory.slotOf(group), Theme.of(context).brightness);
            return Semantics(
              label: 'Age group: ${group.name}',
              excludeSemantics: true,
              child: Container(
                key: ValueKey('age-group-badge-${group.id}'),
                padding: EdgeInsets.symmetric(horizontal: mode.showsText ? 12 : 9, vertical: 6),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: color.withValues(alpha: 0.45)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (mode.showsIcon) TaxonomyIcon(icon: group.icon, size: 15, color: color),
                    if (mode.showsIcon && mode.showsText) const SizedBox(width: 6),
                    if (mode.showsText)
                      Text(
                        group.name,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color),
                      ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

/// Book details' genres and tags, apart from the other details: a labelled
/// row of genre pills with Hads' icons, then the tags folded away under a
/// "Tags" bar that opens them.
class BookGenresAndTags extends StatefulWidget {
  const BookGenresAndTags({
    super.key,
    required this.genres,
    required this.tags,
    required this.accent,
    this.onGenre,
    this.onTag,
  });

  final List<String> genres;
  final List<String> tags;
  final Color accent;
  final ValueChanged<String>? onGenre;
  final ValueChanged<String>? onTag;

  @override
  State<BookGenresAndTags> createState() => _BookGenresAndTagsState();
}

class _BookGenresAndTagsState extends State<BookGenresAndTags> {
  bool _tagsOpen = false;

  @override
  void initState() {
    super.initState();
    TaxonomyDisplay.ensureLoaded();
  }

  void _toggleTags() => setState(() => _tagsOpen = !_tagsOpen);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final label = tt.labelSmall?.copyWith(color: cs.onSurfaceVariant, letterSpacing: 1.1, fontWeight: FontWeight.w600);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.genres.isNotEmpty) ...[
          Text('GENRES', style: label),
          const SizedBox(height: 8),
          ValueListenableBuilder<TaxonomyMode>(
            valueListenable: TaxonomyDisplay.genrePills,
            builder: (context, mode, _) => Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final genre in widget.genres)
                  _GenrePill(
                    key: ValueKey('genre-pill-$genre'),
                    name: genre,
                    mode: mode,
                    accent: widget.accent,
                    onTap: widget.onGenre == null ? null : () => widget.onGenre!(genre),
                  ),
              ],
            ),
          ),
        ],
        if (widget.tags.isNotEmpty) ...[
          if (widget.genres.isNotEmpty) const SizedBox(height: 12),
          Material(
            color: cs.onSurface.withValues(alpha: 0.04),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
              side: BorderSide(color: cs.onSurface.withValues(alpha: 0.1)),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              key: const ValueKey('tags-toggle'),
              onTap: _toggleTags,
              child: Semantics(
                button: true,
                expanded: _tagsOpen,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(
                    children: [
                      Icon(Icons.local_offer_outlined, size: 16, color: cs.onSurfaceVariant),
                      const SizedBox(width: 8),
                      Text(
                        'Tags',
                        style: tt.bodyMedium?.copyWith(color: cs.onSurface, fontWeight: FontWeight.w500),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                        decoration: BoxDecoration(
                          color: cs.onSurface.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          '${widget.tags.length}',
                          style: tt.labelSmall?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
                        ),
                      ),
                      const Spacer(),
                      AnimatedRotation(
                        turns: _tagsOpen ? 0.5 : 0,
                        duration: const Duration(milliseconds: 180),
                        child: Icon(Icons.expand_more_rounded, size: 20, color: cs.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: !_tagsOpen
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final tag in widget.tags)
                          _TagPill(
                            key: ValueKey('tag-pill-$tag'),
                            name: tag,
                            onTap: widget.onTag == null ? null : () => widget.onTag!(tag),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ],
    );
  }
}

class _GenrePill extends StatelessWidget {
  const _GenrePill({super.key, required this.name, required this.mode, required this.accent, this.onTap});

  final String name;
  final TaxonomyMode mode;
  final Color accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final child = Container(
      padding: EdgeInsets.symmetric(horizontal: mode.showsText ? 12 : 9, vertical: 7),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (mode.showsIcon) TaxonomyIcon(icon: genreIconFor(name), size: 15, color: accent),
          if (mode.showsIcon && mode.showsText) const SizedBox(width: 6),
          if (mode.showsText)
            Flexible(
              child: Text(
                name,
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500, color: cs.onSurface),
              ),
            ),
        ],
      ),
    );
    return Semantics(
      label: name,
      button: onTap != null,
      onTap: onTap,
      excludeSemantics: true,
      child: mode.showsText
          ? GestureDetector(onTap: onTap, child: child)
          : Tooltip(
              message: name,
              child: GestureDetector(onTap: onTap, child: child),
            ),
    );
  }
}

class _TagPill extends StatelessWidget {
  const _TagPill({super.key, required this.name, this.onTap});

  final String name;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: cs.onSurface.withValues(alpha: 0.14)),
        ),
        child: Text(name, style: TextStyle(fontSize: 12.5, color: cs.onSurface.withValues(alpha: 0.85))),
      ),
    );
  }
}

/// Settings > Library: how the age group badge and genre pills show.
class TaxonomyDisplaySettingTile extends StatefulWidget {
  const TaxonomyDisplaySettingTile({super.key});

  @override
  State<TaxonomyDisplaySettingTile> createState() => _TaxonomyDisplaySettingTileState();
}

class _TaxonomyDisplaySettingTileState extends State<TaxonomyDisplaySettingTile> {
  @override
  void initState() {
    super.initState();
    TaxonomyDisplay.ensureLoaded().then((_) {
      if (mounted) setState(() {});
    });
  }

  Widget _picker(
    String title,
    String subtitle,
    ValueNotifier<TaxonomyMode> value,
    Future<void> Function(TaxonomyMode) save,
    String keyName,
  ) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: tt.titleSmall),
          const SizedBox(height: 2),
          Text(subtitle, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: ValueListenableBuilder<TaxonomyMode>(
              valueListenable: value,
              builder: (context, mode, _) => SegmentedButton<TaxonomyMode>(
                key: ValueKey(keyName),
                showSelectedIcon: false,
                segments: [
                  for (final option in TaxonomyMode.values)
                    ButtonSegment(
                      value: option,
                      label: FittedBox(fit: BoxFit.scaleDown, child: Text(option.label, maxLines: 1)),
                    ),
                ],
                selected: {mode},
                onSelectionChanged: (selected) => save(selected.first),
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _picker(
        'Age group badge',
        'On book details, beside the title',
        TaxonomyDisplay.ageBadge,
        TaxonomyDisplay.setAgeBadge,
        'age-badge-mode',
      ),
      _picker(
        'Genre pills',
        'On book details, with your genre icons',
        TaxonomyDisplay.genrePills,
        TaxonomyDisplay.setGenrePills,
        'genre-pill-mode',
      ),
    ],
  );
}
