import 'dart:math' as math;

import 'package:jaspr/jaspr.dart';

import '../figures.dart';
import '../model.dart';
import 'ranges.dart';
import 'svg.dart';

/// Which percentiles a [latencyChart] draws.
enum LatencyKind {
  /// The 99th percentile at half, three quarters and 95 percent of the
  /// saturation rate, or at the full rate where no run offered 95.
  underLoad,

  /// The median, the 99th and the 99.9th percentile at three quarters of
  /// the saturation rate.
  atThreeQuarters,
}

String _milliseconds(double value) => '${value.toStringAsFixed(2)} ms';

String _orDash(double? value) => value == null ? '-' : _milliseconds(value);

/// The chosen percentiles of the open-loop runs on [route], a row a
/// target of [figures] on a log scale, sorted by the 99th percentile at
/// three quarters of the saturation rate.
///
/// Returns null when no target ran at that rate.
Component? latencyChart(
  Sweep sweep,
  List<TargetFigures> figures, {
  required String route,
  required LatencyKind kind,
}) {
  double? p99At(TargetFigures f, double load) => f[route]?.byLoad[load]?.p99Ms;
  final data = [
    for (final f in figures)
      if (p99At(f, 0.75) != null) f,
  ]..sort((a, b) => p99At(a, 0.75)!.compareTo(p99At(b, 0.75)!));
  if (data.isEmpty) return null;
  String colourOf(TargetFigures f) =>
      sweep.family(f.target.family)?.colour ?? 'var(--other)';
  if (kind == LatencyKind.atThreeQuarters) {
    return ranges([
      for (final f in data)
        if (f[route]!.byLoad[0.75] case final at?)
          Range(
            f.name,
            colour: colourOf(f),
            low: at.p50Ms,
            middle: at.p99Ms!,
            high: at.p999Ms,
            label: _milliseconds(at.p99Ms!),
            hint:
                '${f.name}\n${f.target.what}, ${f.target.mode}\n'
                'at 75%: p50 ${_orDash(at.p50Ms)}, '
                'p99 ${_milliseconds(at.p99Ms!)}, '
                'p99.9 ${_orDash(at.p999Ms)}',
          ),
    ], label: 'Latency on $route by target');
  }

  // The 99th percentile at half, three quarters and the top of the
  // offered rates: the hollow, the filled and the ringed point.
  List<double?> pointsOf(TargetFigures f) {
    final at = f[route]!.byLoad;
    return [at[0.5]?.p99Ms, at[0.75]?.p99Ms, (at[0.95] ?? at[1.0])?.p99Ms];
  }

  const left = 200.0, right = 72.0, rowHeight = 24.0, top = 8.0;
  const bottom = 22.0, width = 880.0, plotWidth = width - left - right;
  final height = top + data.length * rowHeight + bottom;
  final scale = logScale(
    [for (final f in data) ...pointsOf(f).nonNulls].where((value) => value > 0),
    left,
    plotWidth,
  );
  final x = scale.x;

  Component row(int index, TargetFigures f) {
    final [low, middle, high] = pointsOf(f);
    final y = top + index * rowHeight + 4;
    final centre = y + (rowHeight - 8) / 2;
    final colour = colourOf(f);
    Component dot(double value, double radius, {bool hollow = false}) =>
        svgElement('circle', {
          'cx': x(value).toStringAsFixed(1),
          'cy': centre.toStringAsFixed(1),
          'r': radius.toStringAsFixed(1),
          'fill': hollow ? 'var(--surface)' : colour,
          if (hollow) ...{'stroke': colour, 'stroke-width': '2'},
        });
    final drawn = [low, middle!, high].nonNulls;
    final from = drawn.reduce(math.min);
    final to = drawn.reduce(math.max);
    return svgElement(
      'g',
      const {'class': 'row'},
      [
        hint(
          '${f.name}\n${f.target.what}, ${f.target.mode}\n'
          'p99 at 50% ${_orDash(low)}, at 75% ${_milliseconds(middle)}, '
          'at the top ${_orDash(high)}',
        ),
        svgElement('rect', {
          'x': '0',
          'y': (y - 4).toStringAsFixed(1),
          'width': '$width',
          'height': '$rowHeight',
          'fill': 'transparent',
        }),
        svgText('name', left - 10, centre + 4, f.name, anchor: 'end'),
        segment('lat-line', x(from), centre, x(to), centre, stroke: colour),
        if (low != null) dot(low, 4, hollow: true),
        dot(middle, 4),
        if (high != null) ...[
          dot(high, 4),
          svgElement('circle', {
            'cx': x(high).toStringAsFixed(1),
            'cy': centre.toStringAsFixed(1),
            'r': '7',
            'fill': 'none',
            'stroke': colour,
            'stroke-width': '1.5',
          }),
        ],
        svgText('val', x(to) + 12, centre + 4, _milliseconds(high ?? middle)),
      ],
    );
  }

  return chart(
    width: width,
    height: height,
    label: 'Latency on $route by target',
    children: [
      ...millisecondAxis(scale, top: top, bottom: height - bottom),
      for (final (i, f) in data.indexed) row(i, f),
      segment('base', left, top, left, height - bottom),
    ],
  );
}
