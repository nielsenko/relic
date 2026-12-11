import 'dart:math' as math;

import 'package:jaspr/jaspr.dart';

import '../format.dart';
import '../model.dart';

/// An SVG element named [tag] with [attributes] and [children].
Component svgElement(
  String tag,
  Map<String, String> attributes, [
  List<Component> children = const [],
]) => Component.element(tag: tag, attributes: attributes, children: children);

/// A chart of [width] by [height] user units that scales to its panel.
Component chart({
  required double width,
  required double height,
  required String label,
  required List<Component> children,
}) => svgElement('svg', {
  'viewBox': '0 0 ${coordinate(width)} ${coordinate(height)}',
  'role': 'img',
  'aria-label': label,
}, children);

/// A line from ([x1], [y1]) to ([x2], [y2]) of the CSS class [classes].
Component segment(
  String classes,
  double x1,
  double y1,
  double x2,
  double y2, {
  String? stroke,
}) => svgElement('line', {
  'class': classes,
  'x1': coordinate(x1),
  'x2': coordinate(x2),
  'y1': coordinate(y1),
  'y2': coordinate(y2),
  'stroke': ?stroke,
});

/// The text [content] at ([x], [y]) of the CSS class [classes], which
/// ends at x with an [anchor] of `end` and is centred on it with
/// `middle`.
Component svgText(
  String classes,
  double x,
  double y,
  String content, {
  String? anchor,
  List<Component> more = const [],
}) => svgElement(
  'text',
  {
    'class': classes,
    'x': coordinate(x),
    'y': coordinate(y),
    'text-anchor': ?anchor,
  },
  [.text(content), ...more],
);

/// What a pointer resting on the enclosing element shows.
Component hint(String content) =>
    svgElement('title', const {}, [.text(content)]);

/// The gradient, the mask and the hatch patterns the charts of a page
/// share, one pattern for the AOT builds of each of [families].
Component chartDefinitions(List<Family> families) => svgElement(
  'svg',
  const {'class': 'definitions', 'aria-hidden': 'true'},
  [
    svgElement('defs', const {}, [
      svgElement(
        'linearGradient',
        const {'id': 'fade'},
        [
          svgElement('stop', const {'offset': '0', 'stop-color': '#fff'}),
          svgElement('stop', const {'offset': '1', 'stop-color': '#000'}),
        ],
      ),
      svgElement(
        'mask',
        const {'id': 'fade-mask', 'maskContentUnits': 'objectBoundingBox'},
        [
          svgElement('rect', const {
            'width': '1',
            'height': '1',
            'fill': 'url(#fade)',
          }),
        ],
      ),
      for (final family in families)
        svgElement(
          'pattern',
          {
            'id': family.hatch,
            'patternUnits': 'userSpaceOnUse',
            'width': '6',
            'height': '6',
            'patternTransform': 'rotate(135)',
          },
          [
            svgElement('rect', {
              'width': '6',
              'height': '6',
              'fill': family.colour,
            }),
            svgElement('rect', const {
              'width': '6',
              'height': '1.5',
              'fill': 'var(--surface)',
            }),
          ],
        ),
    ]),
  ],
);

/// A rule of the axis of [scale] at each of its ticks from [top] down to
/// [bottom], with a label in milliseconds below.
///
/// Over more than three decades only the ticks that start one have room
/// for a label.
List<Component> millisecondAxis(
  ({double Function(double) x, List<(double value, bool decade)> ticks})
  scale, {
  required double top,
  required double bottom,
}) {
  final crowded = scale.ticks.length > 10;
  return [
    for (final (tick, decade) in scale.ticks) ...[
      segment('grid', scale.x(tick), top, scale.x(tick), bottom),
      if (decade || !crowded)
        svgText(
          'tick',
          scale.x(tick),
          bottom + 16,
          '${tick < 1 ? tick.toStringAsFixed(tick < 0.1 ? 2 : 1) : tick.toStringAsFixed(0)} ms',
          anchor: 'middle',
        ),
    ],
  ];
}

/// A log scale over the decades that hold [values], from [left] over
/// [width], with a tick at 1, 2 and 5 of every decade. A tick knows
/// whether it starts a decade.
({double Function(double) x, List<(double value, bool decade)> ticks}) logScale(
  Iterable<double> values,
  double left,
  double width,
) {
  double log10(double v) => math.log(v) / math.ln10;
  final low = (log10(values.reduce(math.min)) + 1e-9).floor();
  final high = math.max(
    low + 1,
    (log10(values.reduce(math.max)) - 1e-9).ceil(),
  );
  final ticks = [
    for (var decade = low; decade < high; decade++)
      for (final step in const [1, 2, 5])
        (step * math.pow(10.0, decade).toDouble(), step == 1),
    (math.pow(10.0, high).toDouble(), true),
  ];
  return (
    x: (v) => left + (log10(v) - low) / (high - low) * width,
    ticks: ticks,
  );
}
