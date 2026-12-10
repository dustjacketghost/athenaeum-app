import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'series_recap.dart';

/// Recap text whose names can be tapped to see who someone is and how they
/// are tied to the book's main characters.
class RecapText extends StatefulWidget {
  final String text;
  final List<RecapPerson> people;
  final TextStyle? style;

  /// Opens an earlier book's Constellations from a name's sheet.
  final void Function(int bookId)? onOpenConstellations;

  const RecapText(this.text, {super.key, required this.people, this.style, this.onOpenConstellations});

  @override
  State<RecapText> createState() => _RecapTextState();
}

class _RecapTextState extends State<RecapText> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _clear() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final cs = Theme.of(context).colorScheme;
    final segments = recapSegments(widget.text, widget.people);
    final nameStyle = TextStyle(
      color: cs.primary,
      decoration: TextDecoration.underline,
      decorationStyle: TextDecorationStyle.dotted,
      decorationColor: cs.primary,
    );
    return Text.rich(
      TextSpan(children: [
        for (final segment in segments)
          if (segment.person == null)
            TextSpan(text: segment.text)
          else
            _name(segment, nameStyle),
      ]),
      style: widget.style,
    );
  }

  TextSpan _name(RecapSegment segment, TextStyle style) {
    final recognizer = TapGestureRecognizer()..onTap = () => _show(segment.person!);
    _recognizers.add(recognizer);
    return TextSpan(text: segment.text, style: style, recognizer: recognizer);
  }

  void _show(RecapPerson person) => showRecapPersonSheet(context, person, onOpenConstellations: widget.onOpenConstellations);
}

Future<void> showRecapPersonSheet(BuildContext context, RecapPerson person, {void Function(int bookId)? onOpenConstellations}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetContext) {
      final cs = Theme.of(sheetContext).colorScheme;
      final tt = Theme.of(sheetContext).textTheme;
      final ties = person.ties.take(recapPersonMaxTies).toList();
      final bookId = person.bookId;
      return SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(person.name, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
            if (person.note != null) ...[
              const SizedBox(height: 6),
              Text(person.note!, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant, height: 1.4)),
            ],
            const SizedBox(height: 12),
            if (ties.isEmpty)
              Text('The story guide lists no ties for them.', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant))
            else
              for (final tie in ties)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(border: Border(top: BorderSide(color: cs.onSurface.withValues(alpha: 0.08)))),
                  child: Row(children: [
                    Expanded(child: Text(tie.text, style: tt.bodyMedium)),
                    if (tie.bookNumber != null)
                      Text('Book ${tie.bookNumber}', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
                  ]),
                ),
            if (person.bookNumber != null) ...[
              const SizedBox(height: 8),
              Text('As of the end of book ${person.bookNumber}', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
            ],
            if (onOpenConstellations != null && bookId != null) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.of(sheetContext).pop();
                    onOpenConstellations(bookId);
                  },
                  child: Text(person.latestBookNumber == null ? 'Open in Constellations' : 'Open book ${person.latestBookNumber} in Constellations'),
                ),
              ),
            ],
          ]),
        ),
      );
    },
  );
}
