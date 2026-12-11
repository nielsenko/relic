/// [value] in thousands with one decimal, as in `143.4k`.
String thousands(double value) => '${value.toStringAsFixed(1)}k';

/// [value] with a comma between every three digits of its whole part and
/// [digits] decimals.
String grouped(num value, [int digits = 0]) {
  final text = value.toStringAsFixed(digits);
  final point = text.indexOf('.');
  final whole = point < 0 ? text : text.substring(0, point);
  final sign = whole.startsWith('-') ? '-' : '';
  final figures = whole.substring(sign.length);
  final groups = <String>[];
  for (var end = figures.length; end > 0; end -= 3) {
    groups.insert(0, figures.substring(end < 3 ? 0 : end - 3, end));
  }
  return '$sign${groups.join(',')}${point < 0 ? '' : text.substring(point)}';
}

/// A latency of [ms] milliseconds with three significant decimals under
/// ten, two under a hundred and one above.
String latency(double ms) => ms.toStringAsFixed(
  ms < 10
      ? 3
      : ms < 100
      ? 2
      : 1,
);

/// [share] as a whole percentage.
String percent(double share) => '${(share * 100).round()}%';

/// [value] as an SVG coordinate, with one decimal at most.
String coordinate(double value) {
  final text = value.toStringAsFixed(1);
  return text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
}
