import 'package:absorb/stacks/series/series_books.dart';

Map<String, dynamic> book(String key, String title, num? index,
        {String status = 'missing',
        List<String> missingFormats = const ['ebook', 'audiobook'],
        String? releasedOn,
        String? comingOn,
        bool comingSoon = false,
        int? ownedBookId,
        int? requestId}) =>
    {
      'key': key,
      'title': title,
      'authors': ['Samantha Shannon'],
      'seriesIndex': index,
      'coverUrl': null,
      'releasedOn': releasedOn,
      'comingOn': comingOn,
      'comingSoon': comingSoon,
      'status': status,
      'missingFormats': status == 'missing' ? missingFormats : <String>[],
      'ownedBookId': ownedBookId,
      'requestId': requestId,
    };

Map<String, dynamic> boneSeason() => {
      'seriesName': 'The Bone Season',
      'seriesId': 12,
      'formats': ['ebook', 'audiobook'],
      'sources': {'hardcover': true, 'audible': true},
      'failedSources': <String>[],
      'books': [
        book('a', 'The Bone Season', 1, status: 'owned', ownedBookId: 101, releasedOn: '2013-08-20'),
        book('b', 'The Mime Order', 2, status: 'owned', ownedBookId: 102, releasedOn: '2015-01-27'),
        book('c', 'The Song Rising', 3, missingFormats: ['audiobook'], releasedOn: '2017-03-07'),
        book('d', 'The Mask Falling', 4, status: 'requested', requestId: 7, releasedOn: '2021-01-26'),
        book('e', 'The Dark Mirror', 5, releasedOn: '2026-06-02'),
        book('f', 'Book Six', 6, comingSoon: true, comingOn: '2027-09-14'),
      ],
    };

class FakeSeriesClient implements SeriesBooksClient {
  Map<String, dynamic> data;
  bool allowedValue;
  bool canRequestValue;
  SeriesFollow? followed;
  final follows = <({SeriesTarget target, int? seriesId, bool autoRequest})>[];
  final requests = <List<String>>[];
  int loads = 0;
  bool failLoadsAfterRequest = false;
  FakeSeriesClient(this.data, {this.allowedValue = true, this.canRequestValue = true, this.followed});

  @override
  Future<bool> allowed() async => allowedValue;
  @override
  Future<bool> canRequest() async => canRequestValue;
  @override
  Future<SeriesBooksResult> load(SeriesTarget target) async {
    loads++;
    if (failLoadsAfterRequest && requests.isNotEmpty) throw Exception('offline');
    return SeriesBooksResult.fromJson(data);
  }

  @override
  Future<({List<String> requested, List<String> failed})> request(SeriesTarget target, List<String> keys) async {
    requests.add(keys);
    for (final b in data['books'] as List) {
      if (keys.contains(b['key'])) {
        b['status'] = 'requested';
        b['missingFormats'] = <String>[];
      }
    }
    return (requested: keys, failed: <String>[]);
  }

  @override
  Future<SeriesFollow?> findFollow(String name) async => followed;
  @override
  Future<SeriesFollow> follow(SeriesTarget target, {int? seriesId, bool autoRequest = false}) async {
    follows.add((target: target, seriesId: seriesId, autoRequest: autoRequest));
    return followed = SeriesFollow(55, autoRequest: autoRequest);
  }

  @override
  Future<SeriesFollow> setAutoRequest(int followId, bool autoRequest) async =>
      followed = SeriesFollow(followId, autoRequest: autoRequest);
  @override
  Future<void> unfollow(int id) async => followed = null;
}
