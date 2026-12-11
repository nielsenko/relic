import 'dart:math' as math;

import 'package:jaspr/jaspr.dart';

import '../format.dart';
import 'svg.dart';

/// A part of a stacked [Bar]: its length on the axis, the colour that
/// fills it and what a pointer on it shows.
typedef BarPart = ({double value, String fill, String hint});

/// One bar of a [bars] chart.
final class Bar {
  /// The length of the bar on the axis.
  final double value;

  /// The colour or the pattern that fills a bar without [parts].
  final String fill;

  /// The figure after the end of the bar.
  final String label;

  /// What a pointer on the bar shows.
  final String hint;

  /// One standard deviation either side of [value], drawn as a taper
  /// that fades out over both.
  final double deviation;

  /// Where a notch crosses the bar, or null for none.
  final double? notch;

  /// Where the full part of the bar ends and a pale part runs on to
  /// [value], or null for a bar that is full throughout.
  final double? split;

  /// Small print after [label], a part each.
  final List<String> notes;

  /// The parts the bar is stacked from, left to right, or empty for a
  /// bar of one [fill].
  final List<BarPart> parts;

  const Bar(
    this.value, {
    required this.fill,
    required this.label,
    required this.hint,
    this.deviation = 0,
    this.notch,
    this.split,
    this.notes = const [],
  }) : parts = const [];

  /// A bar of [parts], as long as they are together.
  Bar.stacked(
    this.parts, {
    required this.label,
    required this.hint,
    this.notes = const [],
  }) : value = parts.fold(0.0, (sum, part) => sum + part.value),
       fill = 'none',
       deviation = 0,
       notch = null,
       split = null;
}

/// A row of a [bars] chart: a name and its bars, one under the other.
typedef BarRow = ({String name, List<Bar> bars});

/// The measures of a [bars] chart in user units: its width, the room for
/// the names on the left and for the labels on the right, the height of
/// a bar and how many rules its axis has at most.
enum BarLayout {
  /// A chart across its panel.
  wide(width: 880, left: 200, right: 150, barHeight: 16, rules: 13),

  /// A chart of a grid of small charts.
  narrow(width: 430, left: 150, right: 64, barHeight: 12, rules: 6);

  const BarLayout({
    required this.width,
    required this.left,
    required this.right,
    required this.barHeight,
    required this.rules,
  });

  final double width;
  final double left;
  final double right;
  final double barHeight;
  final int rules;
}

/// The distance between two rules of an axis that ends at [most]: the
/// smallest of 1, 2.5 and 5 times a power of ten that needs [rules]
/// rules at most.
double _step(double most, int rules) {
  var power = math.pow(10.0, (math.log(most / rules) / math.ln10).floor());
  while (true) {
    for (final factor in const [1, 2.5, 5]) {
      if (most / (factor * power) <= rules) return factor * power.toDouble();
    }
    power *= 10;
  }
}

/// The path of a bar from ([x], [y]) with its right corners rounded.
String roundedRight(double x, double y, double w, double h) {
  final r = [4.0, w / 2, h / 2].reduce(math.min);
  String c(double v) => coordinate(v);
  return 'M${c(x)},${c(y)} H${c(x + w - r)} a${c(r)},${c(r)} 0 0 1 '
      '${c(r)},${c(r)} V${c(y + h - r)} a${c(r)},${c(r)} 0 0 1 '
      '-${c(r)},${c(r)} H${c(x)} Z';
}

/// The segments of a bar of [parts] at [y] on the scale [x], a gap of
/// two units between two of them and the right corners of the last one
/// rounded.
Iterable<Component> _stacked(
  List<BarPart> parts,
  double Function(double value) x,
  double y,
  double barHeight,
) sync* {
  var start = 0.0;
  for (final (index, part) in parts.indexed) {
    final from = x(start) + (index == 0 ? 0 : 1);
    start += part.value;
    final last = index == parts.length - 1;
    final width = math.max(0.0, x(start) - from - (last ? 0 : 1));
    yield svgElement(
      last ? 'path' : 'rect',
      {
        'class': 'bar',
        if (last)
          'd': roundedRight(from, y, width, barHeight)
        else ...{
          'x': coordinate(from),
          'y': coordinate(y),
          'width': coordinate(width),
          'height': coordinate(barHeight),
        },
        'fill': part.fill,
      },
      [hint(part.hint)],
    );
  }
}

/// Horizontal bars on an axis from zero, a row each of [rows] in their
/// order, with the name of the row before its bars.
///
/// [tick] labels a rule of the axis, given the distance between two
/// rules. [label] names the chart for a screen reader. Returns null
/// without rows.
Component? bars(
  List<BarRow> rows, {
  required String label,
  required String Function(double tick, double step) tick,
  BarLayout layout = BarLayout.wide,
}) {
  if (rows.isEmpty) return null;
  final BarLayout(:width, :left, :right, :barHeight, :rules) = layout;
  final plotWidth = width - left - right;
  const top = 8.0, bottom = 22.0, barGap = 2.0, rowGap = 8.0;
  double heightOf(BarRow row) =>
      row.bars.length * (barHeight + barGap) - barGap + rowGap;
  final height = top + rows.map(heightOf).fold(0.0, (a, b) => a + b) + bottom;
  final most = rows
      .expand((row) => row.bars)
      .map((bar) => bar.value)
      .reduce(math.max);
  final step = _step(most, rules);
  final axisEnd = math.max(1, (most / step).ceil()) * step;
  double x(double value) => left + value / axisEnd * plotWidth;

  // The bar at [y], whose band reaches [above] up and [below] down to
  // the edges a pointer finds it between, with the [name] of its row on
  // the line at [nameLine].
  Component drawn(
    Bar bar,
    double y, {
    required double above,
    required double below,
    String? name,
    double nameLine = 0,
  }) {
    final middle = y + barHeight / 2 + 4;
    final solid = math.max(0.0, x(bar.value - bar.deviation) - left);
    final taper = bar.deviation > 0
        ? x(math.min(axisEnd, bar.value + bar.deviation)) - (left + solid)
        : 0.0;
    final notch = bar.notch;
    final split = bar.split;
    return svgElement(
      'g',
      const {'class': 'row'},
      [
        hint(bar.hint),
        svgElement('rect', {
          'x': '0',
          'y': coordinate(y - above),
          'width': coordinate(width),
          'height': coordinate(above + barHeight + below),
          'fill': 'transparent',
        }),
        if (name != null)
          svgText('name', left - 10, nameLine, name, anchor: 'end'),
        if (bar.parts.isNotEmpty)
          ..._stacked(bar.parts, x, y, barHeight)
        else if (split != null) ...[
          svgElement('rect', {
            'class': 'bar',
            'x': coordinate(left),
            'y': coordinate(y),
            'width': coordinate(math.max(0, x(split) - left - 1)),
            'height': coordinate(barHeight),
            'fill': bar.fill,
          }),
          svgElement('path', {
            'class': 'bar pale',
            'd': roundedRight(
              x(split) + 1,
              y,
              math.max(0, left + solid - x(split) - 1),
              barHeight,
            ),
            'fill': bar.fill,
          }),
        ] else if (taper > 0) ...[
          svgElement('rect', {
            'class': 'bar',
            'x': coordinate(left),
            'y': coordinate(y),
            'width': coordinate(solid),
            'height': coordinate(barHeight),
            'fill': bar.fill,
          }),
          svgElement('rect', {
            'class': 'bar',
            'x': coordinate(left + solid),
            'y': coordinate(y),
            'width': coordinate(taper),
            'height': coordinate(barHeight),
            'fill': bar.fill,
            'mask': 'url(#fade-mask)',
          }),
        ] else
          svgElement('path', {
            'class': 'bar',
            'd': roundedRight(left, y, solid, barHeight),
            'fill': bar.fill,
          }),
        if (notch != null)
          segment('notch', x(notch), y - 2, x(notch), y + barHeight + 2),
        svgText(
          'val',
          left + solid + taper + 6,
          middle,
          bar.label,
          more: [
            for (final note in bar.notes)
              svgElement('tspan', const {'class': 'open'}, [.text(' $note')]),
          ],
        ),
      ],
    );
  }

  final drawnRows = <Component>[];
  var y = top + rowGap / 2;
  for (final row in rows) {
    final last = row.bars.length - 1;
    final nameLine = y + (heightOf(row) - rowGap) / 2 + 4;
    for (final (index, bar) in row.bars.indexed) {
      drawnRows.add(
        drawn(
          bar,
          y,
          above: index == 0 ? rowGap / 2 : barGap / 2,
          below: index == last ? rowGap / 2 : barGap / 2,
          name: index == 0 ? row.name : null,
          nameLine: nameLine,
        ),
      );
      y += barHeight + barGap;
    }
    y += rowGap - barGap;
  }

  return chart(
    width: width,
    height: height,
    label: label,
    children: [
      for (var rule = 0.0; rule <= axisEnd + step / 2; rule += step) ...[
        segment('grid', x(rule), top, x(rule), height - bottom),
        svgText(
          'tick',
          x(rule),
          height - 6,
          tick(rule, step),
          anchor: 'middle',
        ),
      ],
      ...drawnRows,
      segment('base', left, top, left, height - bottom),
    ],
  );
}
