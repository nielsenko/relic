import 'dart:math' as math;

import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../format.dart';
import '../model.dart';
import 'svg.dart';

double _log10(double value) => math.log(value) / math.ln10;

/// [text] without the zeros that end its decimals.
String _trimmed(String text) =>
    text.contains('.') ? text.replaceFirst(RegExp(r'\.?0+$'), '') : text;

/// The share of the requests that were faster at [nines] on the nines
/// axis, as in `99.9%` at 3.
String _share(int nines) =>
    '${(100 * (1 - math.pow(10, -nines))).toStringAsFixed(math.max(0, nines - 2))}%';

/// The latency of every request of [runs], one line a run: latency on a
/// log scale against the share of the requests that were faster, from
/// the fastest request on the left to the slowest at the end of the
/// line. Beside it the targets with their 99th percentile, the lowest
/// first.
///
/// [runs] are the runs of one route at one offered rate, each with a
/// curve. The line and the name of [lit] stand out. [onPick] hears the
/// target of a line or a name that is clicked, and [onHover] the target
/// of the name the pointer rests on, or null when it leaves. Returns
/// [empty] without runs.
Component distributionChart(
  Sweep sweep,
  Machine machine,
  List<Measurement> runs, {
  required Component empty,
  String? lit,
  void Function(String target)? onPick,
  void Function(String? target)? onHover,
}) {
  final data = [
    for (final run in runs)
      if ((run.curve, run.samples) case (final curve?, final samples?)
          when curve.isNotEmpty && samples > 0)
        (
          run: run,
          points: [
            for (final (index, value) in curve.indexed)
              (
                index < curve.length - 1
                    ? index * sweep.curveStep
                    : _log10(samples + 0.0),
                math.max(value, 1.0),
              ),
          ],
        ),
  ]..sort((one, other) => (one.run.p99Ms ?? 0).compareTo(other.run.p99Ms ?? 0));
  if (data.isEmpty) return empty;

  const width = 660.0, height = 430.0, left = 52.0, right = 10.0, top = 10.0;
  const bottom = 34.0, plotWidth = width - left - right;
  const plotHeight = height - top - bottom;
  final farthest = data.map((drawn) => drawn.points.last.$1).reduce(math.max);
  final values = [
    for (final drawn in data)
      for (final point in drawn.points) point.$2,
  ];
  final low = (_log10(values.reduce(math.min)) + 1e-9).floor();
  final high = math.max(
    low + 1,
    (_log10(values.reduce(math.max)) - 0.05).ceil(),
  );
  double x(double nines) => left + nines / farthest * plotWidth;
  double y(double microseconds) =>
      top +
      plotHeight -
      (_log10(microseconds) - low) / (high - low) * plotHeight;
  Family? familyOf(String target) =>
      sweep.family(machine.target(target)?.family ?? '');
  Map<String, EventCallback>? pick(String target) =>
      onPick == null ? null : {'click': (_) => onPick(target)};

  return div(classes: 'dist${lit == null ? '' : ' has-hl'}', [
    div([
      chart(
        width: width,
        height: height,
        label: 'Latency distribution by target',
        children: [
          for (var decade = low; decade <= high; decade++)
            for (final step in decade < high ? const [1, 2, 5] : const [1])
              if (step * math.pow(10.0, decade).toDouble()
                  case final value) ...[
                segment(
                  step == 1 ? 'grid' : 'grid minor',
                  left,
                  y(value),
                  width - right,
                  y(value),
                ),
                if (step == 1)
                  svgText(
                    'tick',
                    left - 6,
                    y(value) + 4,
                    '${_trimmed(latency(value / 1000))} ms',
                    anchor: 'end',
                  ),
              ],
          for (final (nines, text) in [
            (0.0, ''),
            (_log10(2), '50%'),
            for (var n = 1; n <= farthest; n++) (n + 0.0, _share(n)),
          ]) ...[
            segment('grid', x(nines), top, x(nines), top + plotHeight),
            svgText('tick', x(nines), height - 16, text, anchor: 'middle'),
          ],
          svgText(
            'tick',
            left + plotWidth / 2,
            height - 2,
            'share of the requests that were faster',
            anchor: 'middle',
          ),
          for (final drawn in data)
            Component.element(
              tag: 'polyline',
              classes: drawn.run.target == lit ? 'dl hl' : 'dl',
              attributes: {
                'points': [
                  for (final (nines, value) in drawn.points)
                    '${x(nines).toStringAsFixed(1)},'
                        '${y(value).toStringAsFixed(1)}',
                ].join(' '),
                'style':
                    'stroke:${familyOf(drawn.run.target)?.colour ?? 'var(--other)'}',
                if (machine.target(drawn.run.target)?.aot ?? false)
                  'stroke-dasharray': '5 3',
              },
              events: pick(drawn.run.target),
              children: [
                hint(
                  '${drawn.run.target}\n'
                  'p50 ${_latency(drawn.run.p50Ms)}, '
                  'p99 ${_latency(drawn.run.p99Ms)}, '
                  'p99.9 ${_latency(drawn.run.p999Ms)}, '
                  'slowest ${_latency(drawn.run.maxMs)} ms\n'
                  '${grouped(drawn.run.samples!)} requests timed'
                  '${drawn.run.rps == null ? '' : ' at ${grouped(drawn.run.rps!)} a second'}',
                ),
              ],
            ),
        ],
      ),
    ]),
    div([
      const p(classes: 'dhead', [
        span([.text('target')]),
        b([.text('p99 ms')]),
      ]),
      ol(classes: 'dnames', [
        for (final drawn in data)
          li(
            classes: drawn.run.target == lit ? 'hl' : null,
            events: {
              ...?pick(drawn.run.target),
              if (onHover != null) ...{
                'mouseenter': (_) => onHover(drawn.run.target),
                'mouseleave': (_) => onHover(null),
              },
            },
            [
              i(
                attributes: {
                  'style':
                      'background:${familyOf(drawn.run.target)?.colour ?? 'var(--other)'}',
                },
                const [],
              ),
              span([.text(drawn.run.target)]),
              b([.text(_latency(drawn.run.p99Ms))]),
            ],
          ),
      ]),
    ]),
  ]);
}

String _latency(double? ms) => ms == null ? '-' : latency(ms);
