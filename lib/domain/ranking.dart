typedef RankedEntry = ({String id, double average, int position});

/// Standard competition ranking: equal averages share a position and the next
/// position is skipped (90, 80, 80, 70 -> 1, 2, 2, 4).
/// Averages are compared to 2 decimal places so float noise cannot split a tie.
List<RankedEntry> rankByAverage(Map<String, double> averages) {
  int key(double v) => (v * 100).round();

  final entries = averages.entries.toList()
    ..sort((a, b) {
      final c = key(b.value).compareTo(key(a.value));
      return c != 0 ? c : a.key.compareTo(b.key);
    });

  final out = <RankedEntry>[];
  for (var i = 0; i < entries.length; i++) {
    final tied = i > 0 && key(entries[i].value) == key(entries[i - 1].value);
    out.add((
      id: entries[i].key,
      average: entries[i].value,
      position: tied ? out[i - 1].position : i + 1,
    ));
  }
  return out;
}
