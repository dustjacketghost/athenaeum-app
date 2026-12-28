/// Athenaeum: scanning a book for scenes by hand, from the book page's
/// Overview tab or the Now Playing card, as the website's book page does.
/// A scan asked for here runs even when the book is outside the scan rule.
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/auth_provider.dart';
import '../../services/api_service.dart' show BookOrbitApiService, StacksApiException;
import '../admin/ai_allowance_section.dart' show formatAiDollars;
import '../brand/title_font.dart';
import '../dates.dart';
import '../site_icons.dart';
import 'scene_list.dart';
import 'scene_skip.dart';

export 'scene_skip.dart' show BookOrbitSceneSkipClient, SceneSkipClient;

String _shortDate(DateTime d) => '${monthNames[d.month - 1].substring(0, 3)} ${d.day}, ${d.year}';

/// The card's one line: how far a scan got, or what the kept one found.
String sceneScanLine(SceneSkipStatus status) {
  switch (status.state) {
    case 'running':
      return 'Scanning · ${status.done} of ${status.total} passages';
    case 'failed':
      return 'Scan failed: ${status.error ?? 'no reason given'}';
    case 'ready':
      final count = status.scenes.length;
      return [
        count == 0 ? 'No scenes found' : (count == 1 ? '1 scene found' : '$count scenes found'),
        if (status.cost != null) formatAiDollars(status.cost!),
        if (status.model != null) status.model!,
        if (status.scannedAt != null) _shortDate(status.scannedAt!),
      ].join(' · ');
  }
  return status.matchesRule ? 'Not scanned yet' : 'Not scanned · outside the scan rule';
}

/// What a scan would cost, in the website's words.
String sceneScanEstimateText(SceneSkipEstimate estimate) {
  final size = '${estimate.passages} passages on ${estimate.model ?? 'the Sensitive model'}.';
  final cost = estimate.cost;
  if (cost == null) return "The cost can't be worked out because the model has no prices. $size";
  final basis = estimate.basis == 'history'
      ? 'Based on ${estimate.scans} earlier ${estimate.scans == 1 ? 'scan' : 'scans'} on this model.'
      : "Worked out from the model's prices.";
  return 'About ${formatAiDollars(cost)}. $size $basis';
}

bool _finished(SceneSkipStatus? s) => s?.state == 'ready' || s?.state == 'failed';

/// The card's icon: its own for a clear book, for one with scenes found and
/// for a failed scan, and the crossed-out eye before a scan, like the
/// website's card.
IconData sceneScanIcon(SceneSkipStatus status) {
  if (status.state == 'failed') return SiteIcons.alertTriangle;
  if (status.state != 'ready') return SiteIcons.eyeOff;
  return status.scenes.isEmpty ? SiteIcons.shieldCheck : SiteIcons.shieldAlert;
}

String _errorText(Object e) {
  if (e is StacksApiException && (e.message ?? '').trim().isNotEmpty) return e.message!.trim();
  return 'The server could not be reached. Try again in a moment.';
}

/// Asks whether to scan [bookId], with what it would cost, and starts the
/// scan when the answer is yes. [status] is the book's scan status when the
/// caller has it; the dialog reads it otherwise. Answers with the status the
/// scan started with, or null when nothing started.
Future<SceneSkipStatus?> askSceneScan(
  BuildContext context, {
  required SceneSkipClient client,
  required int bookId,
  required String itemId,
  int? fileId,
  SceneSkipStatus? status,
}) => showDialog<SceneSkipStatus>(
  context: context,
  builder: (_) => SceneScanDialog(client: client, bookId: bookId, itemId: itemId, fileId: fileId, status: status),
);

/// The Now Playing card's Scan for scenes button: the same question as the
/// book page's, for the book on the card. [ebookFile] picks which EPUB, as
/// playing the book does.
Future<void> openSceneScan(BuildContext context, {required String itemId, Map<String, dynamic>? ebookFile}) async {
  final api = context.read<AuthProvider>().apiService;
  final bookId = int.tryParse(itemId);
  if (api is! BookOrbitApiService || bookId == null) return;
  await askSceneScan(context, client: BookOrbitSceneSkipClient(api), bookId: bookId, itemId: itemId, fileId: int.tryParse('${ebookFile?['ino']}'));
}

class SceneScanDialog extends StatefulWidget {
  final SceneSkipClient client;
  final int bookId;
  final String itemId;
  final int? fileId;
  final SceneSkipStatus? status;

  const SceneScanDialog({super.key, required this.client, required this.bookId, required this.itemId, this.fileId, this.status});

  @override
  State<SceneScanDialog> createState() => _SceneScanDialogState();
}

class _SceneScanDialogState extends State<SceneScanDialog> {
  SceneSkipStatus? _status;
  SceneSkipEstimate? _estimate;
  String? _error;
  bool _starting = false;

  @override
  void initState() {
    super.initState();
    _status = widget.status;
    unawaited(_load());
  }

  Future<void> _load() async {
    try {
      final status = _status ?? await widget.client.status(widget.bookId, widget.fileId);
      if (!mounted) return;
      setState(() => _status = status);
      if (status.fileId == null || status.state == 'running') return;
      final estimate = await widget.client.estimate(widget.bookId, status.fileId);
      if (mounted) setState(() => _estimate = estimate);
    } catch (e) {
      if (mounted) setState(() => _error = _errorText(e));
    }
  }

  Future<void> _scan() async {
    final status = _status;
    if (status == null) return;
    setState(() {
      _starting = true;
      _error = null;
    });
    try {
      final started = await widget.client.scan(widget.bookId, status.fileId, again: _finished(status), anyway: true);
      SceneSkip.instance.scanStarted(widget.itemId);
      if (mounted) Navigator.pop(context, started);
    } catch (e) {
      if (mounted) {
        setState(() {
          _starting = false;
          _error = _errorText(e);
        });
      }
    }
  }

  void _close() => Navigator.pop(context);

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final status = _status;
    final estimate = _estimate;
    final noEpub = status != null && status.fileId == null;
    final running = status?.state == 'running';
    final canStart = status != null && !noEpub && !running && estimate != null && !_starting;
    final muted = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant, height: 1.4);

    final lines = <Widget>[
      if (noEpub)
        Text('This book has no EPUB to scan.', style: tt.bodyMedium)
      else if (status != null)
        Text(sceneScanLine(status), key: const ValueKey('scene-scan-status'), style: tt.bodyMedium),
      if (!noEpub && !running) ...[
        const SizedBox(height: 8),
        if (estimate != null)
          Text(sceneScanEstimateText(estimate), key: const ValueKey('scene-scan-estimate'), style: muted)
        else if (_error == null)
          Text('Working out the cost...', style: muted),
        if (estimate != null && !estimate.matchesRule) ...[
          const SizedBox(height: 6),
          Text("The app wouldn't scan this book on its own, because it doesn't meet the scan rule.", style: muted),
        ],
      ],
      if (_error != null) ...[const SizedBox(height: 8), Text(_error!, style: tt.bodySmall?.copyWith(color: cs.error))],
    ];

    return AlertDialog(
      title: Text(_finished(status) ? 'Scan again' : 'Scan for scenes'),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: lines),
      actions: [
        TextButton(onPressed: _close, child: Text(running || noEpub ? 'Close' : 'Not now')),
        if (!running && !noEpub)
          FilledButton(
            key: const ValueKey('scene-scan-start'),
            onPressed: canStart ? _scan : null,
            child: _starting
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_finished(status) ? 'Scan again' : 'Scan'),
          ),
      ],
    );
  }
}

/// The Scene skip card on the book page's Overview tab: what the kept scan
/// found, or how far a running one has got, with a button to scan.
class SceneScanCard extends StatefulWidget {
  final SceneSkipClient client;
  final int bookId;
  final String itemId;
  final int? fileId;

  /// How often a running scan is checked on.
  final Duration poll;

  const SceneScanCard({super.key, required this.client, required this.bookId, required this.itemId, this.fileId, this.poll = const Duration(seconds: 15)});

  @override
  State<SceneScanCard> createState() => _SceneScanCardState();
}

class _SceneScanCardState extends State<SceneScanCard> {
  SceneSkipStatus? _status;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final status = await widget.client.status(widget.bookId, widget.fileId);
      if (mounted) _show(status);
    } catch (e) {
      debugPrint('[SceneScan] ${widget.bookId}: $e');
    }
  }

  void _show(SceneSkipStatus status) {
    setState(() => _status = status);
    _timer?.cancel();
    if (status.state == 'running') _timer = Timer(widget.poll, _load);
    if (status.state == 'ready' && status.scenes.isNotEmpty) SceneSkip.instance.scanReady(widget.itemId, status.scenes);
  }

  Future<void> _ask() async {
    final started = await askSceneScan(
      context,
      client: widget.client,
      bookId: widget.bookId,
      itemId: widget.itemId,
      fileId: _status?.fileId ?? widget.fileId,
      status: _status,
    );
    if (started != null && mounted) _show(started);
  }

  void _openList() {
    final status = _status;
    if (status == null) return;
    unawaited(showSceneList(context, status: status, itemId: widget.itemId));
  }

  @override
  Widget build(BuildContext context) {
    final status = _status;
    if (status == null || status.fileId == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final running = status.state == 'running';
    final failed = status.state == 'failed';
    final finished = _finished(status);
    final line = sceneScanLine(status);
    final hasScenes = status.state == 'ready' && status.scenes.isNotEmpty;
    return Container(
      key: const ValueKey('scene-scan-card'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 6, 4, 6),
      decoration: BoxDecoration(
        color: cs.onSurface.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: cs.onSurface.withValues(alpha: 0.08)),
      ),
      child: Row(
        children: [
          if (running)
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
          else
            Icon(sceneScanIcon(status), size: 18, color: failed ? cs.error : cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: InkWell(
              key: const ValueKey('scene-scan-open-list'),
              borderRadius: BorderRadius.circular(8),
              onTap: hasScenes ? _openList : null,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Scene skip', style: tt.cardTitle?.copyWith(fontWeight: FontWeight.w600)),
                  Row(
                    children: [
                      Flexible(
                        child: Text(
                          line,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: tt.bodySmall?.copyWith(color: hasScenes ? cs.primary : cs.onSurfaceVariant),
                        ),
                      ),
                      if (hasScenes) Icon(SiteIcons.chevronRight, size: 16, color: cs.primary),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (running)
            const SizedBox(height: 48)
          else
            IconButton(
              key: const ValueKey('scene-scan-button'),
              tooltip: finished ? 'Scan again' : 'Scan for scenes',
              icon: Icon(finished ? SiteIcons.refreshCw : SiteIcons.search, size: 20, color: cs.onSurfaceVariant),
              onPressed: _ask,
            ),
        ],
      ),
    );
  }
}
