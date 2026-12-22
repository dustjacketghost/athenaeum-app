import '../../services/transcription_service.dart';

/// Runs [job], and while the phone's speech model is busy with another job
/// (scene skip's listening check, say) waits [wait] and tries again, up to
/// [tries] times in all, so the job isn't reported as failed for that.
Future<T> whenModelFree<T>(
  Future<T> Function() job, {
  int tries = 20,
  Duration wait = const Duration(seconds: 3),
}) async {
  for (var attempt = 1;; attempt++) {
    try {
      return await job();
    } on TranscriptionException catch (e) {
      if (e.kind != TranscriptionError.busy || attempt >= tries) rethrow;
      await Future<void>.delayed(wait);
    }
  }
}
