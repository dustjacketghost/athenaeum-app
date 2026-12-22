/// Athenaeum: the website's Book Dock chips, and what each asks the server.
enum BookDockView {
  all('All', {}),
  onHold('On hold', {'hold': 'held'}),
  working('Working', {'status': 'pending'}),
  ready('Ready', {'hold': 'clear'}),
  error('Error', {'status': 'error'}),
  merged('Merged', {'hold': 'merged'});

  final String label;
  final Map<String, String> filter;
  const BookDockView(this.label, this.filter);
}

/// How many Book Dock files sit under each chip.
class BookDockCounts {
  final Map<BookDockView, int> _counts;
  const BookDockCounts(this._counts);

  int of(BookDockView view) => _counts[view] ?? 0;
  int get total => of(BookDockView.all);

  /// From `GET /book-dock/summary`. The chips add up the server's counts per
  /// dock, as the website does: its overall "ready" also has files on hold.
  factory BookDockCounts.fromSummary(Map<String, dynamic> json) {
    int read(Object? from, String key) => from is Map ? (from[key] as num?)?.toInt() ?? 0 : 0;
    final docks = json['docks'];
    if (docks is! List) {
      return BookDockCounts({
        for (final v in [BookDockView.working, BookDockView.ready, BookDockView.error]) v: read(json, v.name),
        BookDockView.all: read(json, 'total'),
      });
    }
    return BookDockCounts({
      for (final v in BookDockView.values)
        v: docks.fold(0, (sum, dock) => sum + read(dock, v == BookDockView.all ? 'total' : v.name)),
    });
  }
}
