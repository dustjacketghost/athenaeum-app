import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../services/book_requests.dart';
import '../../services/bookorbit_match.dart';
import '../timeline/timeline_time.dart' show timelineLength;

/// One recording of a book: who reads it, and how to tell it from another.
typedef RequestRecording = ({String narrator, String detail, String coverUrl});

const _maxRecordings = 6;

/// Whether two spellings name one reader: "R.C. Bray" and "R C Bray" are one.
bool isSameNarrator(String? a, String? b) {
  final name = normalizeWorkToken(a ?? '');
  return name.isNotEmpty && name == normalizeWorkToken(b ?? '');
}

RequestRecording requestRecording({
  required String narrator,
  int? seconds,
  String year = '',
  String source = '',
  String coverUrl = '',
}) => (
  narrator: narrator,
  detail: [
    if (seconds != null && seconds >= 60) timelineLength(seconds),
    if (year.isNotEmpty) year,
    if (source.isNotEmpty) source,
  ].join(' \u00b7 '),
  coverUrl: coverUrl,
);

/// The recordings the search found, one per lead narrator as on the website,
/// best result first.
List<RequestRecording> requestRecordings(
  Iterable<MatchCandidate> records, {
  required String Function(String provider) providerLabel,
}) {
  final found = <String, List<MatchCandidate>>{};
  for (final r in records) {
    final name = r.narrators.firstOrNull;
    if (name == null) continue;
    final known = found.keys.where((k) => isSameNarrator(k, name)).firstOrNull;
    if (known != null) {
      found[known]!.add(r);
    } else if (found.length < _maxRecordings) {
      found[name] = [r];
    }
  }
  int? seconds(MatchCandidate r) => (r.raw['durationSeconds'] as num?)?.toInt();
  return [
    for (final MapEntry(key: name, value: same) in found.entries)
      if (same.firstWhere((r) => (seconds(r) ?? 0) > 0, orElse: () => same.first) case final best)
        requestRecording(
          narrator: name,
          seconds: seconds(best),
          year: best.year,
          source: providerLabel(best.provider),
          coverUrl: [best, ...same].map((r) => r.coverUrl).firstWhere((u) => u.startsWith('http'), orElse: () => ''),
        ),
  ];
}

/// What to say when the audiobook asked for joined a request already made for
/// another recording, as only one is looked for. Null where nothing was lost.
String? joinedNarratorText(BookRequestSubmitResult result, String? asked) {
  final looking = result.request?.narrator;
  if (!result.subscribed || asked == null || isSameNarrator(looking, asked)) return null;
  return looking == null
      ? 'Added you to the existing audiobook request, which takes any narrator'
      : 'Added you to the existing audiobook request, which asks for $looking';
}

/// Who should read it. Any narrator until the line is opened and someone is
/// picked, so asking for a book stays one tap.
class RequestNarratorPicker extends StatefulWidget {
  final List<RequestRecording> recordings;

  /// Null for any narrator.
  final ValueChanged<String?> onChanged;
  const RequestNarratorPicker({super.key, required this.recordings, required this.onChanged});

  @override
  State<RequestNarratorPicker> createState() => _RequestNarratorPickerState();
}

class _RequestNarratorPickerState extends State<RequestNarratorPicker> {
  final _typed = TextEditingController();
  bool _open = false;

  /// The recording picked; a typed name counts when none is.
  RequestRecording? _picked;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  String? get _name {
    final typed = _typed.text.trim().replaceAll(RegExp(r'\s+'), ' ');
    return _picked?.narrator ?? (typed.isEmpty ? null : typed);
  }

  void _pick(RequestRecording? recording) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _picked = recording;
      _typed.clear();
      _open = false;
    });
    widget.onChanged(_name);
  }

  void _onTyped(String _) {
    setState(() => _picked = null);
    widget.onChanged(_name);
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final name = _name;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          expanded: _open,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _open = !_open),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'Narrator',
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
              child: Row(
                children: [
                  Icon(
                    name == null ? LucideIcons.users : LucideIcons.mic,
                    size: 17,
                    color: name == null ? cs.onSurfaceVariant : cs.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(child: Text(name ?? 'Any narrator', maxLines: 1, overflow: TextOverflow.ellipsis)),
                  Icon(
                    _open ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                    size: 20,
                    color: cs.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_open) ...[
          const SizedBox(height: 8),
          _recording(cs, null),
          for (final r in widget.recordings) _recording(cs, r),
          TextField(
            controller: _typed,
            maxLength: 255,
            textCapitalization: TextCapitalization.words,
            decoration: InputDecoration(
              hintText: 'Someone else',
              counterText: '',
              isDense: true,
              prefixIcon: const Icon(LucideIcons.mic, size: 17),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onChanged: _onTyped,
          ),
        ],
      ],
    );
  }

  Widget _recording(ColorScheme cs, RequestRecording? r) {
    final on = r == null ? _name == null : _picked == r;
    final blank = ColoredBox(
      color: cs.surfaceContainerHighest,
      child: Icon(r == null ? LucideIcons.users : Icons.headphones_rounded, size: 20, color: cs.onSurfaceVariant),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: on ? cs.primary.withValues(alpha: 0.14) : cs.surfaceContainerHigh,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: on ? cs.primary : Colors.transparent, width: 1.5),
        ),
        child: Semantics(
          selected: on,
          child: InkWell(
            onTap: () => _pick(r),
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(7),
                    child: SizedBox.square(
                      dimension: 44,
                      child: r == null || r.coverUrl.isEmpty
                          ? blank
                          // Covers come from the sources' own servers, so no account headers.
                          : CachedNetworkImage(
                              imageUrl: r.coverUrl,
                              fit: BoxFit.cover,
                              placeholder: (_, _) => blank,
                              errorWidget: (_, _, _) => blank,
                            ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r?.narrator ?? 'Any narrator',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                        ),
                        if (r != null && r.detail.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            r.detail,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(
                    on ? Icons.check_circle_rounded : Icons.circle_outlined,
                    size: 21,
                    color: on ? cs.primary : cs.onSurfaceVariant.withValues(alpha: 0.5),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
