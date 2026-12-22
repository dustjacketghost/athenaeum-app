part of 'api_service.dart';

/// Dawson's Stacks: the fork's story guide and recap routes. Answers are raw
/// JSON; lib/stacks/story parses them.
class StacksApiException implements Exception {
  final int status;
  final String? message;
  final Object? body;
  const StacksApiException(this.status, this.message, this.body);
  @override
  String toString() => 'Story HTTP $status: ${message ?? ''}';
}

extension StacksStoryApi on BookOrbitApiService {
  Future<T> _stacks<T>(Future<T> Function() call) async {
    try {
      return await call();
    } on _BoHttpError catch (e) {
      Object? body;
      try {
        body = jsonDecode(e.body);
      } catch (_) {}
      throw StacksApiException(e.status, e.serverMessage, body);
    }
  }

  /// `GET /books/:id`, the raw book as BookOrbit sends it.
  Future<Map<String, dynamic>> stacksBook(int bookId) =>
      _stacks(() async => await _boGet('/books/$bookId') as Map<String, dynamic>);

  Future<Map<String, dynamic>> stacksStoryGuideStatus(int bookId, {int? fileId}) => _stacks(() async =>
      await _boGet('/books/$bookId/story-guide', fileId == null ? null : {'fileId': fileId}) as Map<String, dynamic>);

  /// Build, update or rebuild. A refusal (409) still answers with the status.
  Future<Map<String, dynamic>> stacksStoryGuideBuild(int bookId, int? fileId, String kind) => _stacks(() async =>
      await _boPost('/books/$bookId/story-guide', {if (fileId != null) 'fileId': fileId, 'kind': kind})
          as Map<String, dynamic>);

  /// `retry` (Try again, Continue, Resume) or `cancel` (Cancel build, Dismiss).
  Future<Map<String, dynamic>> stacksStoryGuideJob(int bookId, int? fileId, String action) => _stacks(() async =>
      await _boPost('/books/$bookId/story-guide/$action', {if (fileId != null) 'fileId': fileId})
          as Map<String, dynamic>);

  Future<Map<String, dynamic>> stacksStoryGuideMatch(int bookId, int? fileId, bool use) => _stacks(() async =>
      await _boPost('/books/$bookId/story-guide/match', {if (fileId != null) 'fileId': fileId, 'use': use})
          as Map<String, dynamic>);

  /// `GET /books/:id/series-recap`: earlier books of each series, with recaps.
  Future<Map<String, dynamic>> stacksSeriesRecap(int bookId) =>
      _stacks(() async => await _boGet('/books/$bookId/series-recap') as Map<String, dynamic>);

  /// `POST /books/:id/story-recap`: writes the book's recap from its guide.
  Future<Map<String, dynamic>> stacksWriteRecap(int bookId) =>
      _stacks(() async => await _boPost('/books/$bookId/story-recap', const {}, const Duration(minutes: 3)) as Map<String, dynamic>);

  /// `POST /books/:id/series/:seriesId/story-so-far`: one recap of the series' earlier books.
  Future<Map<String, dynamic>> stacksWriteStorySoFar(int bookId, int seriesId) => _stacks(() async =>
      await _boPost('/books/$bookId/series/$seriesId/story-so-far', const {}, const Duration(minutes: 3))
          as Map<String, dynamic>);

  /// `GET /books/:id/story-guide/content`: the whole guide, from this book or a linked edition.
  Future<Map<String, dynamic>> stacksStoryGuideContent(int bookId) =>
      _stacks(() async => await _boGet('/books/$bookId/story-guide/content') as Map<String, dynamic>);

  /// `GET /books/:id/how-it-ends`: the summary of the unread rest of a book, or how far it has got.
  Future<Map<String, dynamic>> stacksHowItEnds(int bookId) =>
      _stacks(() async => await _boGet('/books/$bookId/how-it-ends') as Map<String, dynamic>);

  /// What writing it from chapter [from] would cost, as `cost` in dollars. The
  /// server opens the ebook for it, which can take a moment.
  Future<Map<String, dynamic>> stacksHowItEndsEstimate(int bookId, {int? from}) => _stacks(() async =>
      await _boGet('/books/$bookId/how-it-ends/estimate', {if (from != null) 'from': '$from'}, const Duration(minutes: 1))
          as Map<String, dynamic>);

  /// Starts writing it from chapter [from], or from where the reader stopped. Answers with the status.
  Future<Map<String, dynamic>> stacksWriteHowItEnds(int bookId, {int? from}) => _stacks(() async =>
      await _boPost('/books/$bookId/how-it-ends', {if (from != null) 'from': from}, const Duration(minutes: 1))
          as Map<String, dynamic>);
}

/// Dawson's Stacks: reading help, the fork's route without App Attest.
extension StacksReadingHelpApi on BookOrbitApiService {
  /// `app-info`'s `readingHelp`: `enabled`, `careful` and `passageTokens`.
  /// Null when the server doesn't offer it.
  Future<Map<String, dynamic>?> stacksReadingHelpInfo() async {
    final info = await _boGet('/app-info');
    final help = info is Map ? info['readingHelp'] : null;
    return help is Map<String, dynamic> ? help : null;
  }

  /// `POST /reading-help`: the answer's events as the server sends them
  /// (`delta`, then `done` or `error`). A refusal before the answer starts
  /// arrives as an `error` event too.
  Stream<Map<String, dynamic>> stacksReadingHelp(Map<String, dynamic> request) async* {
    await _ensureFreshAccessToken();
    final send = http.Request('POST', _boUri('/reading-help'))
      ..headers.addAll({..._headers, 'Accept': 'text/event-stream'})
      ..body = jsonEncode(request);
    final client = _httpClient ?? http.Client();
    try {
      final response = await client.send(send).timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) {
        final body = await response.stream.bytesToString();
        final e = _BoHttpError(response.statusCode, body, body);
        yield {
          'type': 'error',
          'errorCode': e.serverCode ??
              switch (response.statusCode) {
                401 => 'READING_HELP_SIGNED_OUT',
                403 when (e.serverMessage ?? '').contains('reading_help_access') => 'READING_HELP_NOT_ALLOWED',
                403 => 'READING_HELP_NO_ACCESS',
                404 => 'READING_HELP_MISSING',
                _ => 'READING_HELP_PROVIDER',
              },
          'message': e.serverMessage == null ? 'HTTP ${response.statusCode}' : '${e.serverMessage} (HTTP ${response.statusCode})',
        };
        return;
      }
      // Careful models think a while; the server sends a keep-alive line meanwhile.
      final lines = response.stream
          .transform(utf8.decoder)
          .transform(const LineSplitter())
          .timeout(const Duration(minutes: 3));
      await for (final line in lines) {
        if (!line.startsWith('data:')) continue;
        Object? event;
        try {
          event = jsonDecode(line.substring(5).trim());
        } catch (_) {
          continue;
        }
        if (event is Map<String, dynamic>) yield event;
      }
    } finally {
      if (_httpClient == null) client.close();
    }
  }

  /// Athenaeum: the recap "Previously..." reads before a later book of a series.
  Future<Map<String, dynamic>> stacksPreviously(int bookId) =>
      _stacks(() async => await _boGet('/books/$bookId/previously') as Map<String, dynamic>);

  /// The recap read aloud by the server's voice, as MP3. The server makes it
  /// on the first ask, which can take a minute for a long recap.
  Future<Uint8List> stacksPreviouslyAudio(int bookId) => _stacks(() async {
        final r = await _authGet(_boUri('/books/$bookId/previously/audio'), timeout: const Duration(minutes: 3));
        if (r.statusCode != 200 || r.bodyBytes.isEmpty) throw _BoHttpError(r.statusCode, r.body);
        return r.bodyBytes;
      });

  /// Athenaeum: which server voice reads recaps and "Listen" answers aloud.
  Future<Map<String, dynamic>> stacksRecapVoice() =>
      _stacks(() async => await _boGet('/recap-audio/voice') as Map<String, dynamic>);

  /// Any text read aloud by the server's voice, as MP3. Made on the first ask
  /// and kept, so asking again costs nothing.
  Future<Uint8List> stacksSpeak(String text) => _stacks(() async {
        final r = await _authPost(_boUri('/recap-audio/speak'),
            body: jsonEncode({'text': text}), timeout: const Duration(minutes: 3));
        if (!_audioArrived(r)) throw _BoHttpError(r.statusCode, r.body);
        return r.bodyBytes;
      });

  /// Athenaeum: every voice the server offers, from each text-to-speech
  /// provider the admin turned on (only the voices the admin picked).
  Future<List<dynamic>> stacksTtsVoices() =>
      _stacks(() async => await _boGet('/tts/voices') as List<dynamic>);

  /// Picks the voice for recaps and "Listen" buttons only; the website's
  /// read-aloud voice stays as it is. Answers like [stacksRecapVoice].
  Future<Map<String, dynamic>> stacksSetRecapVoice(String providerId, String voiceId) => _stacks(() async =>
      await _boPut('/recap-audio/voice', {'providerId': providerId, 'voiceId': voiceId}) as Map<String, dynamic>);

  /// Goes back to reading recaps with the website's read-aloud voice.
  Future<Map<String, dynamic>> stacksClearRecapVoice() =>
      _stacks(() async => await _boDelete('/recap-audio/voice') as Map<String, dynamic>);

  /// A short sample of a voice, as MP3.
  Future<Uint8List> stacksTtsPreview(String providerId, String voiceId) => _stacks(() async {
        final r = await _authPost(_boUri('/tts/preview'),
            body: jsonEncode({'providerId': providerId, 'voiceId': voiceId}), timeout: const Duration(minutes: 1));
        if (!_audioArrived(r)) throw _BoHttpError(r.statusCode, r.body);
        return r.bodyBytes;
      });

  /// Athenaeum: the scenes to skip in the audiobook, found in the book's EPUB.
  Future<Map<String, dynamic>> stacksSceneSkip(int bookId, {int? fileId}) => _stacks(() async =>
      await _boGet('/books/$bookId/scene-skip', fileId == null ? null : {'fileId': fileId}) as Map<String, dynamic>);

  /// Starts the server's scan of the EPUB for scenes to skip. Answers with the status.
  /// [again] replaces a finished scan; [anyway] scans a book outside the scan rule.
  Future<Map<String, dynamic>> stacksSceneSkipScan(int bookId, {int? fileId, bool again = false, bool anyway = false}) =>
      _stacks(() async => await _boPost('/books/$bookId/scene-skip', {
            if (fileId != null) 'fileId': fileId,
            if (again) 'again': true,
            if (anyway) 'anyway': true,
          }) as Map<String, dynamic>);

  /// What a scan of the book's EPUB would cost.
  Future<Map<String, dynamic>> stacksSceneSkipEstimate(int bookId, {int? fileId}) => _stacks(() async =>
      await _boGet('/books/$bookId/scene-skip/estimate', fileId == null ? null : {'fileId': fileId}) as Map<String, dynamic>);

  /// The server answers these POSTs with 201, not 200, so any success counts.
  bool _audioArrived(http.Response r) => r.statusCode >= 200 && r.statusCode < 300 && r.bodyBytes.isNotEmpty;
}
