import 'dart:async';

import 'package:flutter/material.dart';

import '../../services/api_service.dart';
import '../../widgets/adaptive_modal.dart';
import 'timeline_models.dart';
import 'timeline_widgets.dart';

/// The book a session was with: the ones read lately, or any by search.
Future<TimelineBook?> pickTimelineBook(
  BuildContext context, {
  required BookOrbitApiService api,
  required List<TimelineBook> recent,
}) => showAppSheet<TimelineBook>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  builder: (_) => FractionallySizedBox(
    heightFactor: 0.85,
    child: _BookPicker(api: api, recent: recent),
  ),
);

class _BookPicker extends StatefulWidget {
  final BookOrbitApiService api;
  final List<TimelineBook> recent;
  const _BookPicker({required this.api, required this.recent});

  @override
  State<_BookPicker> createState() => _BookPickerState();
}

class _BookPickerState extends State<_BookPicker> {
  Timer? _typing;
  int _searches = 0;
  String _text = '';
  bool _busy = false;
  bool _failed = false;
  List<TimelineBook> _found = const [];

  @override
  void dispose() {
    _typing?.cancel();
    super.dispose();
  }

  void _typed(String text) {
    _typing?.cancel();
    _searches++;
    setState(() {
      _text = text.trim();
      _busy = _text.isNotEmpty;
      _failed = false;
      if (_text.isEmpty) _found = const [];
    });
    if (_text.isNotEmpty) _typing = Timer(const Duration(milliseconds: 350), _search);
  }

  Future<void> _search() async {
    final search = ++_searches;
    List<TimelineBook>? found;
    try {
      found = await widget.api.stacksFindBooks(_text);
    } catch (e) {
      debugPrint('[Stacks] timeline book search: $e');
    }
    if (!mounted || search != _searches) return;
    setState(() {
      _busy = false;
      _failed = found == null;
      _found = found ?? const [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final books = _text.isEmpty ? widget.recent : _found;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              autofocus: widget.recent.isEmpty,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search books',
                prefixIcon: const Icon(Icons.search_rounded),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(28)),
              ),
              onChanged: _typed,
            ),
          ),
          SizedBox(height: 10, child: _busy ? const Center(child: LinearProgressIndicator(minHeight: 2)) : null),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                if (_text.isEmpty && books.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
                    child: Text('Read lately', style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant)),
                  ),
                for (final b in books)
                  ListTile(
                    leading: SizedBox(
                      width: 36,
                      child: Center(child: TimelineCover(book: b, listening: false, height: 50)),
                    ),
                    title: Text(b.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: b.authors.isEmpty
                        ? null
                        : Text(b.authors.join(', '), maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () => Navigator.pop(context, b),
                  ),
                if (_text.isNotEmpty && !_busy && books.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(28),
                    child: Text(
                      _failed ? "Couldn't search. Try again." : 'No books found',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
