import 'dart:async';

import 'package:flutter/material.dart';

import '../site_icons.dart';
import 'listening_help.dart';
import 'listening_passages.dart';
import 'read_aloud.dart';

/// Dawson's Stacks: "Listening help" in the player. Asks reading help "What
/// just happened?" or "Who is ...?" about the audiobook being heard, using
/// only the ebook's text up to the listener's spot.
Future<void> showListeningHelpSheet(
  BuildContext context, {
  required ListeningHelpClient client,
  required int fileId,
  required String title,
  required PrepareAsk prepare,
  String? selection,
  ListeningAsk? autoAsk,
}) {
  final language = Localizations.maybeLocaleOf(context)?.toLanguageTag() ?? 'en';
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(ctx).bottom),
      child: ListeningHelpPanel(
          client: client, fileId: fileId, title: title, prepare: prepare, language: language, selection: selection, autoAsk: autoAsk),
    ),
  );
}

class ListeningHelpPanel extends StatefulWidget {
  final ListeningHelpClient client;
  final int fileId;
  final String title;
  final PrepareAsk prepare;
  final String language;

  /// The words selected in the reader. Set, the panel asks about them
  /// instead of about the book being heard.
  final String? selection;

  /// Asked as soon as the panel opens, as "Where was I?" does.
  final ListeningAsk? autoAsk;

  /// Reads answers aloud; the phone's voice unless a test gives another.
  final ReadAloud? readAloud;

  const ListeningHelpPanel({
    super.key,
    required this.client,
    required this.fileId,
    required this.title,
    required this.prepare,
    this.language = 'en',
    this.selection,
    this.autoAsk,
    this.readAloud,
  });

  @override
  State<ListeningHelpPanel> createState() => _ListeningHelpPanelState();
}

class _ListeningHelpPanelState extends State<ListeningHelpPanel> {
  final _term = TextEditingController();
  ListeningHelpInfo? _info;
  bool _infoLoaded = false;
  bool _busy = false;
  String? _step;
  String _answer = '';
  String? _error;
  String? _note;
  bool _done = false;
  bool _askedCarefully = false;
  ({ListeningAsk ask, String? term, PreparedAsk prepared})? _last;
  StreamSubscription<Map<String, dynamic>>? _stream;

  @override
  void initState() {
    super.initState();
    _loadInfo();
  }

  ReadAloud get _reader => widget.readAloud ?? ReadAloud.instance;

  @override
  void dispose() {
    if (_answer.isNotEmpty && _reader.isSpeaking(_answer)) _reader.stop();
    _stream?.cancel();
    _term.dispose();
    super.dispose();
  }

  Future<void> _loadInfo() async {
    ListeningHelpInfo? info;
    try {
      info = await widget.client.info();
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _info = info;
      _infoLoaded = true;
    });
    final ask = widget.autoAsk;
    if (ask != null && info != null && info.enabled) _start(ask, null);
  }

  void _whatHappened() => _start(ListeningAsk.whatHappened, null);

  void _whoIsSelection() => _start(ListeningAsk.whoIs, _selectionTerm);

  void _explainSelection() => _start(ListeningAsk.explain, null);

  String get _selectionTerm =>
      (widget.selection ?? '').trim().replaceAll(RegExp(r'''^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$''', unicode: true), '');

  void _whoIs() {
    final term = _term.text.trim();
    if (term.isEmpty) return;
    FocusScope.of(context).unfocus();
    _start(ListeningAsk.whoIs, term);
  }

  Future<void> _start(ListeningAsk ask, String? term) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _answer = '';
      _error = null;
      _note = null;
      _done = false;
      _askedCarefully = false;
      _step = widget.selection == null ? 'Finding your spot in the ebook...' : 'Reading the pages so far...';
    });
    PreparedAsk prepared;
    try {
      prepared = await widget.prepare(ask, term, passageBudget(_info?.passageTokens), _onStep);
    } catch (_) {
      prepared = const PreparedAsk(problem: PrepareProblem.unreadable);
    }
    if (!mounted) return;
    final problem = prepared.problem;
    if (problem != null) {
      setState(() {
        _busy = false;
        _step = null;
        _error = switch (problem) {
          PrepareProblem.notYet => '"$term" hasn\'t come up in the book yet, as far as you\'ve listened.',
          PrepareProblem.tooEarly => "You haven't heard enough of the book yet for a recap.",
          PrepareProblem.unreadable => "Couldn't read the ebook for this book.",
        };
      });
      return;
    }
    _last = (ask: ask, term: term, prepared: prepared);
    _send(careful: false);
  }

  void _onStep(String step) {
    if (mounted) setState(() => _step = step);
  }

  void _askCarefully() {
    if (_busy || _last == null) return;
    setState(() {
      _busy = true;
      _answer = '';
      _error = null;
      _done = false;
      _askedCarefully = true;
    });
    _send(careful: true);
  }

  void _send({required bool careful}) {
    final last = _last!;
    final notes = [
      if (last.prepared.estimated && widget.selection == null) 'Your spot was estimated from how far through the audiobook you are.',
      if (last.prepared.matched != null && last.prepared.matched!.toLowerCase() != last.term?.toLowerCase())
        'Found as "${last.prepared.matched}".',
    ];
    setState(() {
      _step = careful ? 'Asking more carefully...' : 'Asking...';
      _note = notes.isEmpty ? null : notes.join(' ');
    });
    final request = readingHelpRequest(
      ask: last.ask,
      fileId: widget.fileId,
      language: widget.language,
      passages: last.prepared.passages,
      term: last.term,
      careful: careful,
    );
    _stream?.cancel();
    _stream = widget.client.ask(request).listen(
          _onEvent,
          onError: _onStreamError,
          onDone: _onStreamDone,
        );
  }

  void _onEvent(Map<String, dynamic> event) {
    if (!mounted) return;
    switch (event['type']) {
      case 'delta':
        setState(() {
          _answer += '${event['text'] ?? ''}';
          _step = null;
        });
      case 'done':
        setState(() {
          _answer = '${event['text'] ?? _answer}';
          _done = true;
          _busy = false;
          _step = null;
        });
      case 'error':
        setState(() {
          _error = readingHelpErrorText(event['errorCode'] as String?, event['message'] as String?);
          _busy = false;
          _step = null;
        });
    }
  }

  void _onStreamError(Object _) {
    if (!mounted) return;
    setState(() {
      _error = readingHelpErrorText('READING_HELP_UNREACHABLE');
      _busy = false;
      _step = null;
    });
  }

  void _onStreamDone() {
    if (!mounted || !_busy) return;
    setState(() {
      _busy = false;
      _step = null;
      if (!_done && _error == null) _error = readingHelpErrorText(null);
    });
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(widget.selection == null ? 'Listening help' : 'Reading help', style: tt.titleLarge),
          const SizedBox(height: 2),
          Text(widget.title, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant), maxLines: 1, overflow: TextOverflow.ellipsis),
          const SizedBox(height: 4),
          Text(
              widget.selection == null
                  ? 'Uses only what you have heard so far, so nothing is spoiled.'
                  : 'Uses only the pages up to here, so nothing is spoiled.',
              style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
          const SizedBox(height: 16),
          ..._body(cs, tt),
        ],
      ),
    );
  }

  List<Widget> _body(ColorScheme cs, TextTheme tt) {
    if (!_infoLoaded) return const [Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))];
    final info = _info;
    if (info == null || !info.enabled) {
      return [
        Text(readingHelpErrorText(info == null ? 'READING_HELP_MISSING' : 'READING_HELP_OFF'),
            style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant)),
      ];
    }
    return [
      if (widget.selection != null) ..._selectionActions(tt, cs) else ..._listeningActions(),
      const SizedBox(height: 16),
      ..._result(info, tt, cs),
    ];
  }

  List<Widget> _selectionActions(TextTheme tt, ColorScheme cs) {
    final term = _selectionTerm;
    return [
      Text('"${widget.selection!.trim()}"',
          style: tt.bodyMedium?.copyWith(fontStyle: FontStyle.italic), maxLines: 4, overflow: TextOverflow.ellipsis),
      const SizedBox(height: 12),
      if (isTermSelection(widget.selection!) && term.isNotEmpty) ...[
        FilledButton.tonalIcon(
          onPressed: _busy ? null : _whoIsSelection,
          icon: const Icon(SiteIcons.userSearch),
          label: Text('Who or what is "$term"?', maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
        const SizedBox(height: 8),
      ],
      FilledButton.tonalIcon(
        onPressed: _busy ? null : _explainSelection,
        icon: const Icon(SiteIcons.lightbulb),
        label: const Text('Explain this passage'),
      ),
    ];
  }

  List<Widget> _listeningActions() {
    return [
      FilledButton.tonalIcon(
        onPressed: _busy ? null : _whatHappened,
        icon: const Icon(SiteIcons.rotateCcw),
        label: const Text('What just happened?'),
      ),
      const SizedBox(height: 12),
      TextField(
        controller: _term,
        enabled: !_busy,
        textInputAction: TextInputAction.search,
        textCapitalization: TextCapitalization.words,
        onSubmitted: (_) => _whoIs(),
        decoration: InputDecoration(
          labelText: 'Who is...?',
          hintText: 'A name, place or thing',
          border: const OutlineInputBorder(),
          suffixIcon: IconButton(
            tooltip: 'Ask',
            icon: const Icon(SiteIcons.send),
            onPressed: _busy ? null : _whoIs,
          ),
        ),
      ),
    ];
  }

  List<Widget> _result(ListeningHelpInfo info, TextTheme tt, ColorScheme cs) {
    return [
      if (_step != null)
        Row(children: [
          const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
          const SizedBox(width: 10),
          Expanded(child: Text(_step!, style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant))),
        ]),
      if (_answer.isNotEmpty) ...[
        if (_step != null) const SizedBox(height: 12),
        SelectableText(_answer, style: tt.bodyLarge),
      ],
      if (_error != null) ...[
        const SizedBox(height: 8),
        Text(_error!, style: tt.bodyMedium?.copyWith(color: cs.error)),
      ],
      if (_note != null && (_done || _answer.isNotEmpty)) ...[
        const SizedBox(height: 8),
        Text(_note!, style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
      ],
      if (_done) ...[
        const SizedBox(height: 4),
        Wrap(spacing: 4, children: [
          ReadAloudButton(text: _answer, readAloud: widget.readAloud),
          if (info.careful && !_askedCarefully)
            TextButton.icon(
              onPressed: _askCarefully,
              icon: const Icon(SiteIcons.messageCircleQuestionMark),
              label: const Text('Ask more carefully'),
            ),
        ]),
      ],
    ];
  }
}
