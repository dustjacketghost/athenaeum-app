/// What marking a book Abandoned did to the rest of its series.
class SeriesDrop {
  /// The later books, now Not Interested.
  final List<String> bookIds;

  /// The series was followed in New Releases until now.
  final bool unfollowed;

  const SeriesDrop({this.bookIds = const [], this.unfollowed = false});

  /// Null when nothing changed.
  static SeriesDrop? fromJson(Map<dynamic, dynamic> json) {
    final ids = [for (final id in (json['markedBookIds'] as List?) ?? const []) '$id'];
    final unfollowed = json['unfollowed'] == true;
    return ids.isEmpty && !unfollowed ? null : SeriesDrop(bookIds: ids, unfollowed: unfollowed);
  }

  /// The parts of the Abandoned toast about the series, short so the whole
  /// toast fits a phone.
  List<String> get toastParts => [
        if (bookIds.length == 1) '1 later book Not Interested',
        if (bookIds.length > 1) '${bookIds.length} later books Not Interested',
        if (unfollowed) 'series unfollowed',
      ];
}
