import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../dates.dart';

/// What the attempt sheet did.
enum AttemptEditResult { saved, deleted }

/// Labels for a read's outcome, worded as the Reading log shows them. Null
/// is a read still in progress.
String attemptOutcomeLabel(String? outcome) => switch (outcome) {
      'completed' => 'Completed',
      'abandoned' => 'Abandoned',
      'skimmed' => 'Skimmed',
      _ => 'In progress',
    };

/// The outcomes a read can be given, as on the website: Completed or
/// Abandoned, plus Skimmed only for a read that already is (the status is
/// hidden), and In progress only for a read that is still open, so an old
/// read is never reopened beside the one under way.
List<String?> attemptOutcomeChoices(Map<String, dynamic> attempt) => [
      if (attempt['outcome'] == null) null,
      'completed',
      'abandoned',
      if (attempt['outcome'] == 'skimmed') 'skimmed',
    ];

/// The fields that changed, for the server's PATCH, or null when nothing did.
Map<String, dynamic>? attemptPatch(Map<String, dynamic> attempt, {String? startedOn, String? endedOn, String? outcome}) {
  final patch = <String, dynamic>{
    if (startedOn != _dayOf(attempt['startedOn'])) 'startedOn': startedOn,
    if (endedOn != _dayOf(attempt['endedOn'])) 'endedOn': endedOn,
    if (outcome != attempt['outcome']) 'outcome': outcome,
  };
  return patch.isEmpty ? null : patch;
}

/// Why the dates can't be saved, or null when they can.
String? attemptDatesProblem(String? startedOn, String? endedOn) =>
    startedOn != null && endedOn != null && endedOn.compareTo(startedOn) < 0
        ? 'The end date is before the start date.'
        : null;

String? _dayOf(Object? v) => v is String && v.length >= 10 ? v.substring(0, 10) : null;

/// Whether a read has sessions to delete with it. One in progress counts none
/// until its second, though the first belongs to it too.
bool attemptHasSessions(Map<String, dynamic> attempt) =>
    ((attempt['totalSessions'] as num?) ?? 0) > 0 || attempt['outcome'] == null;

/// Whether the book's saved place is where this read left it: the read in
/// progress, or else the one that ended last. Deleting such a read with its
/// sessions clears the place on the server.
bool attemptHoldsPlace(List<Map<String, dynamic>> attempts, Map<String, dynamic> attempt) {
  if (attempt['outcome'] == null) return true;
  String day(Map<String, dynamic> a) => '${a['endedOn'] ?? a['startedOn'] ?? ''}';
  int id(Map<String, dynamic> a) => (a['id'] as num?)?.toInt() ?? 0;
  return attempts.every((other) {
    if (other['id'] == attempt['id']) return true;
    if (other['outcome'] == null) return false;
    final order = day(other).compareTo(day(attempt));
    return order < 0 || (order == 0 && id(other) < id(attempt));
  });
}

/// Opens the sheet that edits or deletes one read of a book. [save] gets
/// only the changed fields; [delete] is told whether the read's sessions go
/// too, and is left out for accounts the website doesn't show its bin to.
Future<AttemptEditResult?> showAttemptSheet(
  BuildContext context, {
  required String title,
  required Map<String, dynamic> attempt,
  required Future<void> Function(Map<String, dynamic> patch) save,
  Future<void> Function(bool withSessions)? delete,
}) =>
    showModalBottomSheet<AttemptEditResult>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => AttemptEditorPanel(title: title, attempt: attempt, save: save, delete: delete),
    );

class AttemptEditorPanel extends StatefulWidget {
  final String title;
  final Map<String, dynamic> attempt;
  final Future<void> Function(Map<String, dynamic> patch) save;
  final Future<void> Function(bool withSessions)? delete;

  /// Today, for tests; the phone's date otherwise.
  final DateTime? today;

  const AttemptEditorPanel({
    super.key,
    required this.title,
    required this.attempt,
    required this.save,
    this.delete,
    this.today,
  });

  @override
  State<AttemptEditorPanel> createState() => _AttemptEditorPanelState();
}

class _AttemptEditorPanelState extends State<AttemptEditorPanel> {
  late String? _started = _dayOf(widget.attempt['startedOn']);
  late String? _ended = _dayOf(widget.attempt['endedOn']);
  late String? _outcome = widget.attempt['outcome'] as String?;
  bool _busy = false;
  String? _error;

  DateTime get _today => widget.today ?? DateTime.now();

  void _pickOutcome(String? outcome) {
    setState(() {
      // Closing a read in progress ends it today unless a day is picked.
      if (_outcome == null && outcome != null) _ended ??= dayKey(_today);
      if (outcome == null) _ended = null;
      _outcome = outcome;
      _error = null;
    });
  }

  Future<void> _pickDay({required bool start}) async {
    final current = DateTime.tryParse((start ? _started : _ended) ?? '');
    final today = DateTime(_today.year, _today.month, _today.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: current == null || current.isAfter(today) ? today : current,
      firstDate: DateTime(1900),
      lastDate: today,
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (start) {
        _started = dayKey(picked);
      } else {
        _ended = dayKey(picked);
      }
      _error = null;
    });
  }

  void _clearDay({required bool start}) => setState(() {
        if (start) {
          _started = null;
        } else {
          _ended = null;
        }
        _error = null;
      });

  Future<void> _save() async {
    final problem = attemptDatesProblem(_started, _ended);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    final patch = attemptPatch(widget.attempt, startedOn: _started, endedOn: _ended, outcome: _outcome);
    if (patch == null) {
      Navigator.of(context).pop();
      return;
    }
    await _run(() => widget.save(patch), AttemptEditResult.saved, "Couldn't save the changes. Try again.");
  }

  Future<void> _delete() async {
    var withSessions = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Delete ${widget.title.toLowerCase()}?'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('This can\'t be undone.'),
          if (attemptHasSessions(widget.attempt))
            StatefulBuilder(
              builder: (_, setTick) => CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                title: const Text('Delete its sessions too'),
                value: withSessions,
                onChanged: (v) => setTick(() => withSessions = v ?? false),
              ),
            ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await _run(() => widget.delete!(withSessions), AttemptEditResult.deleted, "Couldn't delete this attempt. Try again.");
  }

  Future<void> _run(Future<void> Function() call, AttemptEditResult result, String failure) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await call();
    } catch (e) {
      debugPrint('[Attempts] ${widget.attempt['id']}: $e');
      if (mounted) {
        setState(() {
          _busy = false;
          _error = failure;
        });
      }
      return;
    }
    if (mounted) Navigator.of(context).pop(result);
  }

  String _shown(String? day) {
    final d = DateTime.tryParse(day ?? '');
    if (d == null) return 'Not set';
    return DateFormat.yMMMd(Localizations.localeOf(context).toString()).format(d);
  }

  Widget _dayRow(String label, String? day, {required bool start}) {
    final cs = Theme.of(context).colorScheme;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      enabled: !_busy,
      leading: Icon(Icons.calendar_today_rounded, color: cs.onSurfaceVariant),
      title: Text(label),
      subtitle: Text(_shown(day)),
      onTap: () => _pickDay(start: start),
      trailing: day == null
          ? null
          : IconButton(
              tooltip: 'Clear $label',
              icon: const Icon(Icons.close_rounded),
              onPressed: _busy ? null : () => _clearDay(start: start),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Text(widget.title, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w600)),
        const SizedBox(height: 16),
        Text('Outcome', style: tt.labelLarge?.copyWith(color: cs.onSurfaceVariant)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final o in attemptOutcomeChoices(widget.attempt))
            ChoiceChip(
              label: Text(attemptOutcomeLabel(o)),
              selected: _outcome == o,
              onSelected: _busy ? null : (_) => _pickOutcome(o),
            ),
        ]),
        const SizedBox(height: 8),
        _dayRow('Started', _started, start: true),
        if (_outcome != null) _dayRow('Ended', _ended, start: false),
        if (_error != null) ...[
          const SizedBox(height: 4),
          Text(_error!, style: tt.bodyMedium?.copyWith(color: cs.error)),
        ],
        const SizedBox(height: 16),
        Row(children: [
          if (widget.delete != null)
            TextButton.icon(
              onPressed: _busy ? null : _delete,
              style: TextButton.styleFrom(foregroundColor: cs.error),
              icon: const Icon(Icons.delete_outline_rounded),
              label: const Text('Delete'),
            ),
          const Spacer(),
          TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Cancel')),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: _busy ? null : _save,
            child: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Save'),
          ),
        ]),
      ]),
    );
  }
}
