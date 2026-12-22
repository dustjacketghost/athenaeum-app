import 'package:absorb/services/transcription_service.dart';
import 'package:absorb/stacks/scene_skip/model_wait.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('waits while the speech model is busy, then runs', () async {
    var calls = 0;
    final out = await whenModelFree(() async {
      calls++;
      if (calls < 3) throw TranscriptionException(TranscriptionError.busy);
      return 'heard';
    }, wait: Duration.zero);
    expect(out, 'heard');
    expect(calls, 3);
  });

  test('gives up after its tries, and passes other failures straight on', () async {
    var calls = 0;
    await expectLater(
      whenModelFree<void>(() async {
        calls++;
        throw TranscriptionException(TranscriptionError.busy);
      }, tries: 2, wait: Duration.zero),
      throwsA(isA<TranscriptionException>()),
    );
    expect(calls, 2);

    calls = 0;
    await expectLater(
      whenModelFree<void>(() async {
        calls++;
        throw TranscriptionException(TranscriptionError.empty);
      }, wait: Duration.zero),
      throwsA(isA<TranscriptionException>()),
    );
    expect(calls, 1);
  });
}
