typedef Change = ({String? left, String? right});

/// Bounded lookahead keeps large, unrelated responses linear in input lines.
List<Change> alignLines(List<String> a, List<String> b) {
  final rows = <Change>[];
  int i = 0, j = 0;
  while (i < a.length || j < b.length) {
    if (i >= a.length) {
      rows.add((left: null, right: b[j++]));
      continue;
    }
    if (j >= b.length) {
      rows.add((left: a[i++], right: null));
      continue;
    }
    if (a[i] != b[j]) {
      var skip = 0;
      for (int d = 1; d <= 32; d++) {
        if (i + d < a.length && a[i + d] == b[j]) {
          skip = -d;
          break;
        }
        if (j + d < b.length && a[i] == b[j + d]) {
          skip = d;
          break;
        }
      }
      if (skip != 0) {
        for (int k = 0; k < skip.abs(); k++) {
          rows.add(
            skip < 0
                ? (left: a[i++], right: null)
                : (left: null, right: b[j++]),
          );
        }
        continue;
      }
    }
    rows.add((left: a[i++], right: b[j++]));
  }
  return rows;
}
