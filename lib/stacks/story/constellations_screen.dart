import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../providers/auth_provider.dart';
import '../../services/api_service.dart';
import '../listening/listening_spot.dart';
import 'constellations.dart';
import 'constellations_follow.dart';
import 'story_client.dart';

/// Where the last chapter the reader finished is kept, per book.
abstract class StoryProgressStore {
  Future<StoryProgress?> read(int bookId);
  Future<void> write(int bookId, StoryProgress? progress);
}

class PrefsStoryProgressStore implements StoryProgressStore {
  const PrefsStoryProgressStore();
  static String _key(int bookId) => 'stacks.storyProgress.$bookId';

  @override
  Future<StoryProgress?> read(int bookId) async =>
      StoryProgress.decode((await SharedPreferences.getInstance()).getString(_key(bookId)));

  @override
  Future<void> write(int bookId, StoryProgress? progress) async {
    final prefs = await SharedPreferences.getInstance();
    if (progress == null) {
      await prefs.remove(_key(bookId));
    } else {
      await prefs.setString(_key(bookId), progress.encode());
    }
  }
}

void openConstellations(BuildContext context, {required StoryClient client, required int bookId, String? title}) =>
    showConstellations(context, context.read<AuthProvider>().apiService, client: client, bookId: bookId, title: title);

void showConstellations(BuildContext context, ApiService? api,
    {required StoryClient client, required int bookId, String? title}) {
  final follow = api is BookOrbitApiService
      ? ListeningFollow.prefs(bookId, (fileId) => findListeningSection(api, '$bookId', fileId))
      : null;
  Navigator.of(context).push(
    MaterialPageRoute(
      builder: (_) => ConstellationsScreen(client: client, bookId: bookId, title: title, follow: follow),
    ),
  );
}

/// Dawson's Stacks: Constellations, who's who in a book up to the chapter the
/// reader says they finished, and nothing past it.
class ConstellationsScreen extends StatefulWidget {
  final StoryClient client;
  final int bookId;
  final String? title;
  final StoryProgressStore store;

  /// Following the audiobook's spot, where the book can be listened to.
  final ListeningFollow? follow;

  const ConstellationsScreen({
    super.key,
    required this.client,
    required this.bookId,
    this.title,
    this.store = const PrefsStoryProgressStore(),
    this.follow,
  });

  @override
  State<ConstellationsScreen> createState() => _ConstellationsScreenState();
}

class _ConstellationsScreenState extends State<ConstellationsScreen> {
  bool _loading = true;
  String? _error;
  bool _noGuide = false;
  Map? _guide;
  List<ChapterOption> _options = const [];
  StoryProgress? _progress;
  ConstellationView? _view;
  int? _guideFileId;
  bool _following = false;
  bool _finding = false;
  String? _followNote;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final results = await Future.wait([widget.client.guideContent(widget.bookId), widget.store.read(widget.bookId)]);
      final content = results[0] as Map<String, dynamic>;
      final guide = content['guide'];
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (guide is! Map) {
          _noGuide = true;
          return;
        }
        _guide = guide;
        _guideFileId = (content['fileId'] as num?)?.toInt();
        _options = chapterOptions(guide);
        _setProgress(results[1] as StoryProgress?);
      });
      final follow = widget.follow;
      if (follow != null && _guide != null && await follow.isOn()) await _catchUp();
    } on StacksApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        if (e.status == 404) {
          _noGuide = true;
        } else {
          _error = 'Could not load the story guide.';
        }
      });
    } catch (e) {
      debugPrint('[Stacks] constellations failed for ${widget.bookId}: $e');
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'Could not load the story guide.';
        });
      }
    }
  }

  void _setProgress(StoryProgress? progress) {
    final guide = _guide;
    final known = progress != null && (progress.isAll || _options.any((o) => o.s == progress.section));
    _progress = known ? progress : null;
    _view = guide != null && _progress != null ? constellationAt(guide, _progress!) : null;
  }

  Future<void> _pick() async {
    final picked = await showModalBottomSheet<StoryProgress>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) => _ChapterPicker(options: _options, current: _progress),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _setProgress(picked);
      _following = false;
      _followNote = null;
    });
    await widget.store.write(widget.bookId, picked);
    await widget.follow?.setOn(false);
  }

  /// Moves the chapter to the last one finished before the spot being heard,
  /// and keeps doing so each time the screen opens.
  Future<void> _catchUp() async {
    final follow = widget.follow;
    final fileId = _guideFileId;
    if (follow == null || _finding) return;
    setState(() {
      _finding = true;
      _followNote = null;
    });
    ListeningSection found;
    try {
      found = fileId == null
          ? (section: null, problem: "Couldn't tell which copy of the book the story guide was built from.")
          : await follow.find(fileId);
    } catch (e) {
      debugPrint('[Stacks] constellations could not find the listening spot for ${widget.bookId}: $e');
      found = (section: null, problem: "Couldn't find where you are in the audiobook.");
    }
    if (!mounted) return;
    final section = found.section;
    final finished = section == null ? null : lastFinishedBefore(_options, section);
    setState(() {
      _finding = false;
      if (section == null) {
        _followNote = found.problem;
        _following = false;
      } else if (finished == null) {
        _followNote = "You're still in the first chapter, so there's nothing to show yet.";
        _following = true;
      } else {
        _setProgress(StoryProgress.upTo(finished.s));
        _following = true;
      }
    });
    if (section == null) return;
    await follow.setOn(true);
    if (finished != null) await widget.store.write(widget.bookId, StoryProgress.upTo(finished.s));
  }

  Future<void> _stopFollowing() async {
    setState(() {
      _following = false;
      _followNote = null;
    });
    await widget.follow?.setOn(false);
  }

  String get _progressLabel {
    final p = _progress;
    if (p == null) return 'Choose a chapter';
    if (p.isAll) return 'The whole book (spoilers)';
    return _options.firstWhere((o) => o.s == p.section).label;
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Constellations'),
              if (widget.title != null)
                Text(
                  widget.title!,
                  style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  overflow: TextOverflow.ellipsis,
                ),
            ],
          ),
        ),
        body: _body(cs, tt),
      ),
    );
  }

  Widget _body(ColorScheme cs, TextTheme tt) {
    if (_loading) {
      return Center(
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
            const SizedBox(width: 10),
            Text('Loading the story guide...', style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
          ],
        ),
      );
    }
    if (_error != null) return _message(_error!, cs, tt, error: true);
    if (_noGuide) {
      return _message('This book has no story guide yet. Build one from the book\'s details, using its ebook.', cs, tt);
    }
    final view = _view;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(
            "Who's who in this book, and what has happened, up to the chapter you pick. Nothing past it is shown.",
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Material(
            color: cs.surfaceContainerHigh,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              key: const ValueKey('constellations-progress'),
              borderRadius: BorderRadius.circular(12),
              onTap: _pick,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    Icon(Icons.bookmark_rounded, size: 18, color: cs.primary),
                    const SizedBox(width: 10),
                    Text("I've finished", style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _progressLabel,
                        overflow: TextOverflow.ellipsis,
                        style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ),
                    Icon(Icons.unfold_more_rounded, color: cs.onSurfaceVariant),
                  ],
                ),
              ),
            ),
          ),
        ),
        if (widget.follow != null) _followRow(cs, tt),
        if (view == null)
          Expanded(child: _message('Pick the last chapter you finished to see the characters so far.', cs, tt))
        else ...[
          const SizedBox(height: 8),
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Characters'),
              Tab(text: 'Map'),
              Tab(text: 'Chapters'),
              Tab(text: 'Places & more'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _CharactersTab(view: view),
                _MapTab(view: view),
                _ChaptersTab(view: view),
                _OthersTab(view: view),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _message(String text, ColorScheme cs, TextTheme tt, {bool error = false}) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: tt.bodyMedium?.copyWith(color: error ? cs.error : cs.onSurfaceVariant),
      ),
    ),
  );
}

extension on _ConstellationsScreenState {
  Widget _followRow(ColorScheme cs, TextTheme tt) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 2, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (_finding)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
                  child: Row(children: [
                    const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                    const SizedBox(width: 8),
                    Text('Finding where you are in the audiobook...',
                        style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                )
              else if (_following) ...[
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: Icon(Icons.headphones_rounded, size: 16, color: cs.primary),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('Following your audiobook',
                      style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                ),
                TextButton(onPressed: _catchUp, child: const Text('Update')),
                TextButton(onPressed: _stopFollowing, child: const Text('Stop')),
              ] else
                TextButton.icon(
                  onPressed: _catchUp,
                  icon: const Icon(Icons.headphones_rounded, size: 18),
                  label: const Text('Follow my audiobook'),
                ),
            ],
          ),
          if (_followNote != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 0, 4),
              child: Text(_followNote!, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ),
        ],
      ),
    );
  }
}

class _ChapterPicker extends StatelessWidget {
  final List<ChapterOption> options;
  final StoryProgress? current;
  const _ChapterPicker({required this.options, required this.current});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final currentIndex = current == null
        ? -1
        : current!.isAll
        ? options.length
        : options.indexWhere((o) => o.s == current!.section);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.7,
      maxChildSize: 0.95,
      builder: (context, controller) => Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text('Which chapter did you finish last?', style: tt.titleMedium),
          ),
          Expanded(
            child: ListView.builder(
              controller: controller,
              itemCount: options.length + 1,
              itemBuilder: (context, i) {
                final whole = i == options.length;
                final selected = i == currentIndex;
                return ListTile(
                  selected: selected,
                  leading: whole
                      ? Icon(Icons.warning_amber_rounded, color: cs.error)
                      : SizedBox(
                          width: 28,
                          child: Text(
                            '${options[i].number}',
                            textAlign: TextAlign.end,
                            style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant),
                          ),
                        ),
                  title: Text(whole ? 'The whole book (spoilers)' : options[i].label),
                  trailing: selected ? Icon(Icons.check_rounded, color: cs.primary) : null,
                  onTap: () =>
                      Navigator.of(context).pop(whole ? const StoryProgress.all() : StoryProgress.upTo(options[i].s)),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _Chips extends StatelessWidget {
  final List<Connection> connections;
  const _Chips(this.connections);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final c in connections)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(
              color: cs.onSurface.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(c.text, style: tt.labelMedium),
          ),
      ],
    );
  }
}

class _EntityCard extends StatelessWidget {
  final EntityView entity;
  const _EntityCard(this.entity);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.08)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(entity.name, style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
          if (entity.aliases.isNotEmpty)
            Text('Also called ${entity.aliases.join(', ')}', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          if (entity.note != null) ...[
            const SizedBox(height: 6),
            Text(entity.note!, style: tt.bodyMedium?.copyWith(height: 1.4)),
          ],
          if (entity.connections.isNotEmpty) ...[const SizedBox(height: 8), _Chips(entity.connections)],
        ],
      ),
    );
  }
}

class _CharactersTab extends StatefulWidget {
  final ConstellationView view;
  const _CharactersTab({required this.view});

  @override
  State<_CharactersTab> createState() => _CharactersTabState();
}

class _CharactersTabState extends State<_CharactersTab> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final all = widget.view.characters;
    final shown = all.where((c) => matchesName(c, _query)).toList();
    final empty = all.isEmpty ? 'Nobody has appeared yet.' : (shown.isEmpty ? 'No character by that name yet.' : null);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        TextField(
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search_rounded),
            hintText: 'Find a character',
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
          onChanged: (value) => setState(() => _query = value),
        ),
        const SizedBox(height: 12),
        if (empty != null) Text(empty, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        for (final character in shown)
          Padding(padding: const EdgeInsets.only(bottom: 10), child: _EntityCard(character)),
      ],
    );
  }
}

class _MapTab extends StatefulWidget {
  final ConstellationView view;
  const _MapTab({required this.view});

  @override
  State<_MapTab> createState() => _MapTabState();
}

class _MapTabState extends State<_MapTab> {
  static const _width = 640.0, _height = 520.0;
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final map = constellationMap(widget.view.characters, width: _width, height: _height);
    if (map.nodes.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('No connections between characters yet.', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ],
      );
    }
    final selected = widget.view.characters.where((c) => c.key == _selected).firstOrNull;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        Text(
          'Lines join characters who are connected. Tap a star to see who they are.',
          style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 10),
        ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: AspectRatio(
            aspectRatio: _width / _height,
            child: LayoutBuilder(
              builder: (context, box) {
                final scale = box.maxWidth / _width;
                return GestureDetector(
                  key: const ValueKey('constellations-map'),
                  onTapUp: (details) {
                    final p = details.localPosition / scale;
                    MapNode? hit;
                    var best = double.infinity;
                    for (final node in map.nodes) {
                      final d = (Offset(node.x, node.y) - p).distance;
                      if (d < node.r + 28 && d < best) {
                        best = d;
                        hit = node;
                      }
                    }
                    setState(() => _selected = hit == null || hit.key == _selected ? null : hit.key);
                  },
                  child: CustomPaint(
                    size: Size(box.maxWidth, box.maxWidth * _height / _width),
                    painter: _StarsPainter(
                      nodes: map.nodes,
                      edges: map.edges,
                      selected: _selected,
                      scale: scale,
                      sky: Color.alphaBlend(cs.primary.withValues(alpha: 0.12), const Color(0xFF0E1320)),
                      star: const Color(0xFFF4F1EA),
                      accent: cs.primary,
                      textStyle: (tt.labelMedium ?? const TextStyle()).copyWith(color: const Color(0xFFE8E4DA)),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
        if (selected != null) ...[const SizedBox(height: 12), _EntityCard(selected)],
      ],
    );
  }
}

class _StarsPainter extends CustomPainter {
  final List<MapNode> nodes;
  final List<MapEdge> edges;
  final String? selected;
  final double scale;
  final Color sky;
  final Color star;
  final Color accent;
  final TextStyle textStyle;

  _StarsPainter({
    required this.nodes,
    required this.edges,
    required this.selected,
    required this.scale,
    required this.sky,
    required this.star,
    required this.accent,
    required this.textStyle,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = sky);
    final at = {for (final n in nodes) n.key: Offset(n.x, n.y) * scale};
    for (final edge in edges) {
      final lit = selected != null && (edge.from == selected || edge.to == selected);
      canvas.drawLine(
        at[edge.from]!,
        at[edge.to]!,
        Paint()
          ..color = lit ? accent : star.withValues(alpha: 0.3)
          ..strokeWidth = (0.75 + edge.weight * 0.25).clamp(0.75, 3.0) * scale * 1.4,
      );
    }
    for (final node in nodes) {
      final c = at[node.key]!;
      final r = node.r * scale * 1.3;
      canvas.drawCircle(c, r + 6 * scale, Paint()..color = accent.withValues(alpha: 0.22));
      canvas.drawCircle(c, r, Paint()..color = node.key == selected ? accent : star);
      final painter = TextPainter(
        text: TextSpan(
          text: node.name,
          style: textStyle.copyWith(shadows: [Shadow(color: sky, blurRadius: 4), Shadow(color: sky, blurRadius: 8)]),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        ellipsis: '…',
      )..layout(maxWidth: 140);
      final below = c.dy + r + 4;
      final y = below + painter.height > size.height ? c.dy - r - 4 - painter.height : below;
      final x = (c.dx - painter.width / 2).clamp(4.0, math.max(4.0, size.width - painter.width - 4)).toDouble();
      painter.paint(canvas, Offset(x, y));
    }
  }

  @override
  bool shouldRepaint(_StarsPainter old) => old.selected != selected || old.nodes != nodes || old.scale != scale;
}

class _ChaptersTab extends StatelessWidget {
  final ConstellationView view;
  const _ChaptersTab({required this.view});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    if (view.chapters.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('No chapter summaries up to here yet.', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ],
      );
    }
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: view.chapters.length,
      itemBuilder: (context, i) {
        final chapter = view.chapters[i];
        return Container(
          padding: const EdgeInsets.only(left: 12, bottom: 14),
          decoration: BoxDecoration(
            border: Border(left: BorderSide(color: cs.onSurface.withValues(alpha: 0.12))),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                chapter.label,
                style: tt.labelMedium?.copyWith(color: cs.onSurfaceVariant, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 2),
              Text(chapter.text, style: tt.bodyMedium?.copyWith(height: 1.4)),
            ],
          ),
        );
      },
    );
  }
}

class _OthersTab extends StatelessWidget {
  final ConstellationView view;
  const _OthersTab({required this.view});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    if (view.others.isEmpty) {
      return ListView(
        padding: const EdgeInsets.all(16),
        children: [Text('No places or other things yet.', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant))],
      );
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      children: [
        for (final (kind, entities) in view.others) ...[
          Padding(
            padding: const EdgeInsets.only(top: 4, bottom: 8),
            child: Text(
              kindLabel(kind).toUpperCase(),
              style: tt.labelSmall?.copyWith(
                color: cs.onSurfaceVariant,
                letterSpacing: 0.8,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          for (final entity in entities) Padding(padding: const EdgeInsets.only(bottom: 8), child: _EntityCard(entity)),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}
