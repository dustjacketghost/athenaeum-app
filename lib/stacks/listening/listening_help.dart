import '../../services/api_service.dart';

/// Dawson's Stacks: the questions reading help can be asked: in the player
/// about the book being heard, or in the reader about the words selected.
enum ListeningAsk {
  /// The last few minutes heard.
  whatHappened,

  /// Who or what a name is, so far.
  whoIs,

  /// What happens in the passage selected in the reader.
  explain,
}

/// The server's reading help, from `app-info`.
class ListeningHelpInfo {
  final bool enabled;
  final bool careful;
  final int? passageTokens;
  const ListeningHelpInfo({required this.enabled, required this.careful, this.passageTokens});

  factory ListeningHelpInfo.fromJson(Map<String, dynamic> json) => ListeningHelpInfo(
        enabled: json['enabled'] == true,
        careful: json['careful'] == true,
        passageTokens: (json['passageTokens'] as num?)?.toInt(),
      );
}

/// The server calls listening help makes, so the sheet can be tried with
/// made-up answers.
abstract class ListeningHelpClient {
  /// Null when the server has no reading help at all.
  Future<ListeningHelpInfo?> info();
  Stream<Map<String, dynamic>> ask(Map<String, dynamic> request);
}

class BookOrbitListeningHelpClient implements ListeningHelpClient {
  final BookOrbitApiService api;
  const BookOrbitListeningHelpClient(this.api);

  @override
  Future<ListeningHelpInfo?> info() async {
    final json = await api.stacksReadingHelpInfo();
    return json == null ? null : ListeningHelpInfo.fromJson(json);
  }

  @override
  Stream<Map<String, dynamic>> ask(Map<String, dynamic> request) => api.stacksReadingHelp(request);
}

/// Why the ebook gave nothing to ask about.
enum PrepareProblem {
  /// The name doesn't come up anywhere before the listener's spot.
  notYet,

  /// Too little of the book heard to say anything.
  tooEarly,

  /// The ebook couldn't be opened or read.
  unreadable,
}

/// The passages for one question, from the ebook up to the listening spot.
class PreparedAsk {
  final List<String> passages;

  /// The spot was worked out from how far through the audiobook the listener
  /// is, not from the words just heard, so it may be a little early.
  final bool estimated;

  /// The word that found the passages, when it isn't the whole name asked.
  final String? matched;
  final PrepareProblem? problem;

  const PreparedAsk({this.passages = const [], this.estimated = false, this.matched, this.problem});
}

/// Finds the listener's spot in the ebook and picks passages for [ask],
/// within [budget] characters. [onStep] says what it is doing, for the sheet.
typedef PrepareAsk = Future<PreparedAsk> Function(
  ListeningAsk ask,
  String? term,
  int budget,
  void Function(String step) onStep,
);

/// The request body for `POST /reading-help`.
Map<String, dynamic> readingHelpRequest({
  required ListeningAsk ask,
  required int fileId,
  required String language,
  required List<String> passages,
  String? term,
  bool careful = false,
}) =>
    {
      'kind': switch (ask) {
        ListeningAsk.whoIs => 'term',
        ListeningAsk.whatHappened => 'recap-stop',
        ListeningAsk.explain => 'recap-note',
      },
      'fileId': fileId,
      'language': language,
      if (careful) 'careful': true,
      if (ask == ListeningAsk.whoIs) 'term': term,
      if (ask == ListeningAsk.whoIs) 'scope': 'book',
      'passages': passages,
    };

/// The server's catch-all wording, which says nothing a listener can act on.
const _genericReasons = {'The AI provider could not answer', 'Internal server error'};
const _providerPrefix = 'The AI provider could not answer: ';

/// What to tell the listener for a reading help error code. [reason] is the
/// server's own words, shown when the code alone would only say "try again".
String readingHelpErrorText(String? code, [String? reason]) => switch (code) {
      'READING_HELP_OFF' =>
        'Reading help is turned off on your server. Turn it on in the website under Settings > AI > Features > Reading help.',
      'READING_HELP_CAREFUL_OFF' => 'Your server has no Careful model set, so there is no more careful answer.',
      'READING_HELP_BUDGET' => "This month's AI budget is used up.",
      'READING_HELP_READER_CAP' => "You've used this month's share of reading help.",
      'READING_HELP_TIMEOUT' => 'The AI took too long to answer. Try again.',
      'READING_HELP_REFUSED' => 'The AI declined to answer about this part of the book.',
      'READING_HELP_TOO_LONG' => 'That was more text than the AI model takes.',
      'READING_HELP_MISSING' => "Your server doesn't have listening help yet. Update your Athenaeum server and try again.",
      'READING_HELP_SIGNED_OUT' => 'Your sign-in to the server ran out. Sign out of the app and back in, then try again.',
      'READING_HELP_NO_ACCESS' => "Your account on the server can't open this book's ebook.",
      'READING_HELP_NOT_ALLOWED' => "Reading help isn't turned on for your account. Ask the server's admin to turn it on.",
      'AI_ALLOWANCE_USED_UP' => _allowanceText(reason),
      'READING_HELP_UNREACHABLE' => "Couldn't reach your server. Check your connection and try again.",
      _ => _withReason(reason),
    };

/// The server's own words name the day the allowance comes back.
String _allowanceText(String? reason) {
  final text = (reason ?? '').replaceFirst(RegExp(r'\s*\(HTTP \d+\)$'), '').trim();
  return text.isNotEmpty ? text : 'Your AI allowance for this month is used up. It resets on the 1st of next month.';
}

String _withReason(String? reason) {
  var text = reason?.trim() ?? '';
  if (text.startsWith(_providerPrefix)) text = text.substring(_providerPrefix.length).trim();
  if (text.isEmpty || _genericReasons.contains(text)) return "The AI couldn't answer. Try again.";
  return "The AI couldn't answer: $text";
}
