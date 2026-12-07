Map<String, dynamic> _at(int s) => {'s': s, 'o': 0, 'q': 'x'};
Map<String, dynamic> _through(int s, String text) => {
  'through': {'s': s, 'end': true},
  'text': text,
};

Map<String, dynamic> _entity(String key, String name, String kind, int s, [Map<String, dynamic> extra = const {}]) => {
  'key': key,
  'name': name,
  'kind': kind,
  'names': [
    {'text': name, 'at': _at(s)},
  ],
  'joins': [],
  'lines': [],
  'fixed': false,
  ...extra,
};

Map<String, dynamic> _tie(String a, String type, String b, int s, [int count = 1]) => {
  'key': '$a|$type|$b',
  'a': a,
  'type': type,
  'b': b,
  'label': type.replaceAll('_', ' '),
  'at': _at(s),
  'quotes': [_at(s)],
  'count': count,
  'fixed': false,
};

/// The web's constellations.test.ts guide.
final testGuide = <String, dynamic>{
  'sections': [
    {'s': 0, 'title': null, 'chars': 10, 'h': 'a'},
    {'s': 1, 'title': 'Chapter 1', 'chars': 10, 'h': 'b'},
    {'s': 2, 'title': 'Chapter 2', 'chars': 10, 'h': 'c'},
    {'s': 3, 'title': 'Chapter 3', 'chars': 10, 'h': 'd'},
  ],
  'entities': [
    _entity('mara', 'Mara Vell', 'character', 1, {
      'lines': [_through(1, 'A farm girl'), _through(3, 'Keeper of Corrin')],
      'profiles': [_through(1, 'Mara left home.'), _through(3, 'Mara held the light.')],
    }),
    _entity('ilse', 'Ilse Dunmore', 'character', 1, {
      'names': [
        {'text': 'the old keeper', 'at': _at(1)},
        {'text': 'Ilse Dunmore', 'at': _at(2)},
      ],
    }),
    _entity('tomas', 'Tomas Reed', 'character', 2, {
      'joins': [
        {
          'key': 'ferryman',
          'name': 'the Ferryman',
          'names': [
            {'text': 'the Ferryman', 'at': _at(1)},
          ],
          'lines': [_through(1, 'A stranger on the bay')],
          'at': _at(3),
        },
      ],
    }),
    _entity('corrin', 'Corrin', 'place', 1),
  ],
  'ties': [
    _tie('ilse', 'teaches', 'mara', 1, 3),
    _tie('mara', 'friend_of', 'tomas', 2, 2),
    _tie('mara', 'lives_at', 'corrin', 3),
  ],
  'summaries': [_through(1, 'Mara arrives.'), _through(2, 'She meets Tomas.'), _through(3, 'Ilse is lost.')],
};
