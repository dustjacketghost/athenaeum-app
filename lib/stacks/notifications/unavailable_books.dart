/// Athenaeum: the books a "Book unavailable" notification is about. Follows
/// the website's shared types (packages/types/src/maintenance.ts).
library;

/// The most the server names in one notification and looks up at once.
const maxUnavailableBooks = 100;

/// A book as the notification named it, which outlasts the book itself.
typedef UnavailableBookRef = ({int id, String title});

/// The books [meta] names. Empty for a notification from before it did.
List<UnavailableBookRef> unavailableBookRefs(String type, Map<String, dynamic> meta) {
  final books = meta['books'];
  if (type != 'books_unavailable' || books is! List) return const [];
  return [
    for (final b in books.whereType<Map>())
      if (b['id'] is int && b['title'] is String) (id: b['id'] as int, title: b['title'] as String),
  ].take(maxUnavailableBooks).toList();
}

/// How such a book is doing now.
class UnavailableBook {
  final int id;
  final String? title;
  final List<String> authors;
  final String? libraryName;
  final List<String> formats;

  /// False once its files are found again.
  final bool missing;
  final bool canRemove;

  const UnavailableBook({
    required this.id,
    this.title,
    this.authors = const [],
    this.libraryName,
    this.formats = const [],
    this.missing = true,
    this.canRemove = false,
  });

  static UnavailableBook? fromJson(Map<String, dynamic> j) {
    final id = j['id'];
    if (id is! int) return null;
    List<String> words(Object? list) => list is List ? list.whereType<String>().toList() : const [];
    return UnavailableBook(
      id: id,
      title: j['title'] as String?,
      authors: words(j['authors']),
      libraryName: j['libraryName'] as String?,
      formats: words(j['formats']),
      missing: j['missing'] == true,
      canRemove: j['canRemove'] == true,
    );
  }

  /// "Ann Leckie · Fiction · EPUB"
  String get details => [
    authors.join(', '),
    libraryName ?? '',
    formats.map((f) => f.toUpperCase()).join(', '),
  ].where((s) => s.isNotEmpty).join(' · ');
}
