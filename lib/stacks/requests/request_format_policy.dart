/// The server's request format setting (Settings > Requests on the website):
/// which format a request starts on, and whether requesters may pick another.
class RequestFormatPolicy {
  /// `ebook`, `audiobook`, `pair`, or null for no default.
  final String? defaultFormat;
  final bool locked;
  const RequestFormatPolicy({this.defaultFormat, this.locked = false});

  static const none = RequestFormatPolicy();

  factory RequestFormatPolicy.fromJson(Object? json) {
    if (json is! Map) return none;
    final f = json['defaultFormat'];
    return RequestFormatPolicy(
      defaultFormat: f is String && const ['ebook', 'audiobook', 'pair'].contains(f) ? f : null,
      locked: json['locked'] == true,
    );
  }

  /// The app calls a pair `both`.
  String? get _kind => defaultFormat == 'pair' ? 'both' : defaultFormat;

  /// The format the request search starts on, from the kinds the server takes.
  String startKind(List<String> kinds, String fallback) {
    final k = _kind;
    return k != null && kinds.contains(k) ? k : fallback;
  }

  /// The formats a requester may pick. A lock only counts with a default set.
  List<String> allowedKinds(List<String> kinds) {
    final k = _kind;
    if (!locked || k == null || !kinds.contains(k)) return kinds;
    return [k];
  }

  /// Whether asking for just [mediaKind] (a book's missing format) is allowed.
  bool allowsSingle(String mediaKind) =>
      !locked || defaultFormat == null || defaultFormat == 'pair' || defaultFormat == mediaKind;
}
