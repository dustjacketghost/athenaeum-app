import 'reading_status.dart';

/// How long after a finish a Mark Not Finished takes it back instead of
/// starting a reread.
const undoFinishWindow = Duration(hours: 24);

/// The finished read a Mark Not Finished should take back: the newest
/// closed read, when it was finished or skimmed today and changed within
/// [undoFinishWindow] of [now], and no read is still open. Null when there
/// is none, and then the finish is older and the book is being read again.
Map<String, dynamic>? recentFinish(List<Map<String, dynamic>> attempts, DateTime now) {
  if (attempts.any((a) => a['outcome'] == null)) return null;
  Map<String, dynamic>? newest;
  for (final a in attempts) {
    if (newest == null || _closedAfter(a, newest)) newest = a;
  }
  if (newest == null || (newest['outcome'] != 'completed' && newest['outcome'] != 'skimmed')) return null;
  final changed = DateTime.tryParse('${newest['updatedAt']}');
  if (changed == null || now.difference(changed) > undoFinishWindow) return null;
  // A rating or a date edit also touches an old read, so it must also have
  // ended today: here, or in UTC when the server keeps its dates that way.
  final today = {_day(now.toLocal()), _day(now.toUtc())};
  if (!today.contains(newest['endedOn'])) return null;
  return newest;
}

String _day(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

bool _closedAfter(Map<String, dynamic> a, Map<String, dynamic> b) {
  final byDay = '${a['endedOn'] ?? ''}'.compareTo('${b['endedOn'] ?? ''}');
  if (byDay != 0) return byDay > 0;
  return ((a['id'] as num?) ?? 0) > ((b['id'] as num?) ?? 0);
}

/// Mark Not Finished right after a finish undoes it, so an accidental Mark
/// Finished leaves no read behind: a read that was already under way opens
/// again, and one the finish made up on its own is deleted, which puts the
/// book back to its status from before it was ever opened. Returns false,
/// changing nothing, when there was no recent finish.
Future<bool> undoRecentFinish(
  String bookId, {
  required Future<List<Map<String, dynamic>>> Function() attempts,
  required Future<void> Function(int attemptId) reopen,
  required Future<void> Function(int attemptId) delete,
  required Future<String?> Function() statusNow,
  DateTime? now,
}) async {
  final account = ReadStatusMemory.accountKey();
  final at = now ?? DateTime.now();
  final finish = recentFinish(await attempts(), at);
  final id = (finish?['id'] as num?)?.toInt();
  if (finish == null || id == null) return false;
  if (finish['startedOn'] != null) {
    await reopen(id);
  } else {
    // Deleting cannot be undone, so the read itself must be new: an edit
    // never moves when it was made.
    final made = DateTime.tryParse('${finish['createdAt']}');
    if (made == null || at.difference(made) > undoFinishWindow) return false;
    await delete(id);
  }
  String? status;
  try {
    status = await statusNow();
  } catch (_) {
    // The finish is already taken back: only the status to show is unknown.
  }
  if (status != null) {
    ReadStatusMemory.remember(bookId, status, account: account);
  } else {
    ReadStatusMemory.forget(bookId, account: account);
  }
  return true;
}
