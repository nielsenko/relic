import 'package:jaspr/jaspr.dart';

import '../figures.dart';
import '../format.dart';
import 'svg.dart';

/// The change of the saturation rate from one target to another on each
/// GET route, a group of three bars a pair of [pairs].
///
/// The axis runs from minus to plus [limit] percent and a bar past it
/// stops at the edge. [title] names the chart for a screen reader.
/// Returns null without pairs.
Component? deltaChart(
  List<(TargetFigures from, TargetFigures to)> pairs, {
  required String title,
  required double limit,
}) {
  if (pairs.isEmpty) return null;
  const left = 200.0, right = 40.0, groupHeight = 16.0 * 3 + 12, top = 8.0;
  const bottom = 22.0, width = 880.0, plotWidth = width - left - right;
  final height = top + pairs.length * groupHeight + bottom;
  double x(double percent) =>
      left + (percent + limit) / (2 * limit) * plotWidth;
  String signed(double percent) =>
      '${percent >= 0 ? '+' : ''}${percent.toStringAsFixed(0)}%';
  return chart(
    width: width,
    height: height,
    label: title,
    children: [
      for (var tick = -3; tick <= 3; tick++) ...[
        segment(
          tick == 0 ? 'base' : 'grid',
          x(tick * limit / 3),
          top,
          x(tick * limit / 3),
          height - bottom,
        ),
        svgText(
          'tick',
          x(tick * limit / 3),
          height - 6,
          signed(tick * limit / 3),
          anchor: 'middle',
        ),
      ],
      for (final (group, (from, to)) in pairs.indexed) ...[
        svgText(
          'name',
          left - 10,
          top + group * groupHeight + 6 + 28,
          from.name,
          anchor: 'end',
        ),
        for (final (index, route) in getRoutes.indexed)
          if ((from[route]?.rate, to[route]?.rate)
              case (final double before, final double after) when before > 0)
            _bar(
              route: route,
              from: from,
              to: to,
              percent: (after / before - 1) * 100,
              y: top + group * groupHeight + 6 + index * 16,
              x: x,
              limit: limit,
              signed: signed,
            ),
      ],
    ],
  );
}

Component _bar({
  required String route,
  required TargetFigures from,
  required TargetFigures to,
  required double percent,
  required double y,
  required double Function(double) x,
  required double limit,
  required String Function(double) signed,
}) {
  final zero = x(0);
  final end = x(percent.clamp(-limit, limit));
  final text = '$route ${signed(percent)}';
  final rising = percent >= 0;
  // The label stands beside the end of its bar, or across the zero line
  // when the bar ends too near the edge of the plot to leave room for it.
  const room = 110.0;
  final beside = rising ? end + room <= x(limit) : end - room >= x(-limit);
  return svgElement(
    'g',
    const {'class': 'row'},
    [
      hint(
        '${to.name} against ${from.name}\n'
        '$route ${thousands(to[route]!.rate!)} against '
        '${thousands(from[route]!.rate!)}, ${signed(percent)}',
      ),
      svgElement('rect', {
        'x': coordinate(end < zero ? end : zero),
        'y': coordinate(y),
        'width': coordinate((end - zero).abs()),
        'height': '12',
        'fill': rising ? 'var(--up)' : 'var(--down)',
      }),
      rising == beside
          ? svgText('val', (beside ? end : zero) + 6, y + 10, text)
          : svgText(
              'val',
              (beside ? end : zero) - 6,
              y + 10,
              text,
              anchor: 'end',
            ),
    ],
  );
}
