import 'package:flutter/foundation.dart';

import '../../services/api_service.dart';
import '../account/request_languages.dart';

/// Athenaeum: hides request search results that only come in another
/// language, as the website's Book Requests search does. A translation is a
/// different book to request, so it waits behind a "Show" link.

/// Three-letter codes providers send for the languages the list names.
const _threeLetterCodes = {
  'eng': 'en', 'ger': 'de', 'deu': 'de', 'fre': 'fr', 'fra': 'fr', 'spa': 'es',
  'ita': 'it', 'dut': 'nl', 'nld': 'nl', 'por': 'pt', 'rus': 'ru', 'jpn': 'ja',
  'chi': 'zh', 'zho': 'zh', 'pol': 'pl', 'swe': 'sv', 'dan': 'da', 'nor': 'no',
  'nob': 'nb', 'nno': 'nn', 'fin': 'fi', 'cze': 'cs', 'ces': 'cs', 'gre': 'el',
  'ell': 'el', 'rum': 'ro', 'ron': 'ro', 'kor': 'ko', 'tur': 'tr', 'ukr': 'uk',
  'hun': 'hu', 'ara': 'ar', 'heb': 'he', 'hin': 'hi', 'ind': 'id', 'vie': 'vi',
  'tha': 'th', 'cat': 'ca', 'slo': 'sk', 'slk': 'sk', 'slv': 'sl', 'hrv': 'hr',
  'srp': 'sr', 'bul': 'bg', 'ice': 'is', 'isl': 'is', 'per': 'fa', 'fas': 'fa',
  'lat': 'la',
};

/// Names a language goes by in its own tongue, which some stores send.
const _ownNames = {
  'deutsch': 'de', 'français': 'fr', 'francais': 'fr', 'español': 'es', 'espanol': 'es',
  'italiano': 'it', 'nederlands': 'nl', 'português': 'pt', 'portugues': 'pt',
  'русский': 'ru', '日本語': 'ja', '中文': 'zh', 'polski': 'pl', 'svenska': 'sv',
  'dansk': 'da', 'norsk': 'no', 'suomi': 'fi', 'čeština': 'cs', 'ελληνικά': 'el',
  'română': 'ro', '한국어': 'ko', 'türkçe': 'tr', 'українська': 'uk', 'magyar': 'hu',
};

Map<String, String>? _englishNames;

/// No single language: never counts as another one.
const _noLanguage = {'und', 'mul', 'mis', 'zxx'};

/// The two-letter code a provider's stated language means ("de" for "German",
/// "ger", "de-DE" or "Deutsch"), or null when it is empty or not understood.
String? statedLanguageCode(String? value) {
  final text = value?.trim().toLowerCase() ?? '';
  if (text.isEmpty) return null;
  final names = _englishNames ??= {
    for (final e in requestLanguageNames.entries) e.value.toLowerCase(): e.key,
  };
  final named = names[text] ?? _ownNames[text];
  if (named != null) return named;
  final subtag = text.split(RegExp(r'[-_]')).first;
  if (_noLanguage.contains(subtag)) return null;
  if (requestLanguageNames.containsKey(subtag) || _threeLetterCodes.containsValue(subtag)) return subtag;
  return _threeLetterCodes[subtag];
}

enum WorkLanguage { match, unknown, other }

/// Whether a work is in [requested]: `other` only when a source states a
/// language and none states the requested one, so a work no source describes
/// stays visible.
WorkLanguage workLanguage(Iterable<String> stated, String? requested) {
  final want = statedLanguageCode(requested);
  if (want == null) return WorkLanguage.unknown;
  var other = false;
  for (final s in stated) {
    final code = statedLanguageCode(s);
    if (code == null) continue;
    if (code == want) return WorkLanguage.match;
    other = true;
  }
  return other ? WorkLanguage.other : WorkLanguage.unknown;
}

/// The works to list for [requested], and how many were held back for
/// being in another language. [showOthers] lists them all, still counting.
({List<T> shown, int hidden}) filterByLanguage<T>(
  List<T> works,
  Iterable<String> Function(T work) languagesOf,
  String? requested, {
  bool showOthers = false,
}) {
  final shown = <T>[];
  var hidden = 0;
  for (final work in works) {
    if (workLanguage(languagesOf(work), requested) == WorkLanguage.other) {
      hidden++;
      if (!showOthers) continue;
    }
    shown.add(work);
  }
  return (shown: shown, hidden: hidden);
}

/// The account's request language from the website, or null when none is
/// set or the server can't say.
Future<String?> loadAccountRequestLanguage(ApiService api) async {
  if (api is! BookOrbitApiService) return null;
  try {
    return await api.stacksRequestLanguage();
  } catch (e) {
    debugPrint('[Stacks] request language: $e');
    return null;
  }
}
