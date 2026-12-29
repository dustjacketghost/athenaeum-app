/// What the Fonts page shows of the book it previews the fonts on.
class RecentBook {
  const RecentBook({
    required this.id,
    required this.title,
    this.author = '',
    this.narrator = '',
    this.series = '',
    this.progress = 0,
    this.audio = false,
  });

  /// From a library item and its progress, both as the app's screens get them.
  factory RecentBook.fromItem(Map<String, dynamic> item, Map<String, dynamic> progress) {
    final media = item['media'] as Map? ?? const {};
    final meta = media['metadata'] as Map? ?? const {};
    return RecentBook(
      id: '${item['id']}',
      title: '${meta['title'] ?? ''}',
      author: '${meta['authorName'] ?? ''}',
      narrator: '${meta['narratorName'] ?? ''}',
      series: '${meta['seriesName'] ?? ''}',
      progress: (progress['progress'] as num?)?.toDouble() ?? 0,
      audio: (media['audioFiles'] as List? ?? const []).isNotEmpty || media['narration'] != null,
    );
  }

  final String id;
  final String title;
  final String author;
  final String narrator;
  final String series;

  /// 0 to 1.
  final double progress;
  final bool audio;

  /// "Continue  42%" partway through, else what starts the book.
  String get button {
    final percent = (progress * 100).round();
    if (percent > 0 && percent < 100) return 'Continue  $percent%';
    return audio ? 'Play' : 'Read';
  }
}
