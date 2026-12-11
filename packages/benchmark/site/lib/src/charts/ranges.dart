import 'dart:math' as math;

import 'package:jaspr/jaspr.dart';

import 'svg.dart';

/// One row of a [ranges] chart: a dot between two ticks.
final class Range {
  final String name;

  /// The colour of the dot.
  final String colour;

  /// The values of the ticks either side, where they are known.
  final double? low;
  final double? high;

  /// The value of the dot.
  final double middle;

  /// The figure after the tick on the right.
  final String label;

  /// What a pointer on the row shows.
  final String hint;

  const Range(
    this.name, {
    required this.colour,
    required this.middle,
    required this.label,
    required this.hint,
    this.low,
    this.high,
  });
}

/// A row each of [rows] in their order: its middle as a dot between two
/// ticks at its low and its high, on a log scale of milliseconds.
///
/// [label] names the chart for a screen reader. Returns null without
/// rows.
Component? ranges(List<Range> rows, {required String label}) {
  if (rows.isEmpty) return null;
  const left = 200.0, right = 72.0, rowHeight = 24.0, top = 8.0;
  const bottom = 22.0, width = 880.0, plotWidth = width - left - right;
  final height = top + rows.length * rowHeight + bottom;
  final scale = logScale(
    [
      for (final row in rows) ...[row.low, row.middle, row.high].nonNulls,
    ].where((value) => value > 0),
    left,
    plotWidth,
  );
  final x = scale.x;

  Component drawn(int index, Range row) {
    final y = top + index * rowHeight + 4;
    final centre = y + (rowHeight - 8) / 2;
    final ends = [row.low, row.middle, row.high].nonNulls;
    final from = ends.reduce(math.min);
    final to = ends.reduce(math.max);
    return svgElement(
      'g',
      const {'class': 'row'},
      [
        hint(row.hint),
        svgElement('rect', {
          'x': '0',
          'y': (y - 4).toStringAsFixed(1),
          'width': '$width',
          'height': '$rowHeight',
          'fill': 'transparent',
        }),
        svgText('name', left - 10, centre + 4, row.name, anchor: 'end'),
        segment('grid', x(from), centre, x(to), centre),
        segment('lat-tick', x(from), centre - 5, x(from), centre + 5),
        segment('lat-tick', x(to), centre - 5, x(to), centre + 5),
        svgElement('circle', {
          'cx': x(row.middle).toStringAsFixed(1),
          'cy': centre.toStringAsFixed(1),
          'r': '5.0',
          'fill': row.colour,
        }),
        svgText('val', x(to) + 10, centre + 4, row.label),
      ],
    );
  }

  return chart(
    width: width,
    height: height,
    label: label,
    children: [
      ...millisecondAxis(scale, top: top, bottom: height - bottom),
      for (final (i, row) in rows.indexed) drawn(i, row),
      segment('base', left, top, left, height - bottom),
    ],
  );
}
