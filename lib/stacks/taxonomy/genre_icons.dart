/// The icon Hads picked for each genre on the Icon picks page ("Genres and age
/// groups" tab), matched the same way as on the website
/// (`client/src/features/age-groups/lib/genre-icons.ts`). Genres come from
/// book sites as free text, so a name is matched whole first and then by the
/// words in it ("Paranormal Romance" gets the moon). Null when nothing fits.
const List<(List<String>, String)> _genreIcons = [
  (['litrpg', 'gamelit'], 'hugeicons:dices'),
  (['self-help', 'self help', 'personal growth', 'self-improvement'], 'hugeicons:sprout'),
  (['non-fiction', 'nonfiction', 'non fiction'], 'hugeicons:brain-02'),
  (['memoir', 'biography', 'autobiography'], 'iconoven:signature'),
  (['science fiction', 'sci-fi', 'scifi', 'sf'], 'iconoven:galaxy-spiral'),
  (['realistic fiction', 'realistic'], 'hugeicons:home-03'),
  (['literary fiction', 'literary'], 'solar:feather-linear'),
  (['paranormal', 'supernatural'], 'solar:moon-stars-linear'),
  (['fantasy'], 'hugeicons:potion'),
  (['romance', 'romantic'], 'solar:heart-linear'),
  (['mystery', 'mysteries', 'detective', 'crime'], 'hugeicons:search-01'),
  (['thriller', 'thrillers', 'suspense'], 'iconoven:crosshair'),
  (['horror'], 'hugeicons:knife-01'),
  (['historical', 'history'], 'iconoven:column-greek'),
  (['adventure', 'adventures'], 'hugeicons:hot-air-balloon'),
];

bool _hasWords(String text, String phrase) =>
    RegExp('(^|[^a-z0-9])${RegExp.escape(phrase)}(\$|[^a-z0-9])').hasMatch(text);

String? genreIconFor(String name) {
  final text = name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  if (text.isEmpty) return null;
  for (final (keywords, icon) in _genreIcons) {
    if (keywords.contains(text)) return icon;
  }
  for (final (keywords, icon) in _genreIcons) {
    if (keywords.any((keyword) => _hasWords(text, keyword))) return icon;
  }
  return null;
}
