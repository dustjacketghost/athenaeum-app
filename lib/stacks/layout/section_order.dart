/// The order someone chose, with whatever was added to [all] since then put
/// where it starts out: right after the section before it.
List<String> mergeSectionOrder(List<String> chosen, List<String> all) {
  final order = [
    for (final id in chosen)
      if (all.contains(id)) id,
  ];
  for (final (i, id) in all.indexed) {
    if (!order.contains(id)) order.insert(i == 0 ? 0 : order.indexOf(all[i - 1]) + 1, id);
  }
  return order;
}
