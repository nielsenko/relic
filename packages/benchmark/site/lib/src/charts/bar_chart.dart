import 'package:jaspr/jaspr.dart';

import '../figures.dart';
import '../format.dart';
import '../model.dart';
import 'bars.dart';

/// What the bars of a [barChart] measure.
enum BarKind {
  /// The saturation rate on the chart's route, the fastest first.
  rate,

  /// The cores busy at saturation on /plaintext, the most first.
  cores,

  /// The instructions a request on the chart's route, the fewest first.
  instructions,
}

/// What a pointer on the row of [figures] shows: its figures on [route],
/// a line each.
String _details(TargetFigures figures, String route) {
  final target = figures.target;
  final on = figures[route]!;
  final plaintext = figures['plaintext']?.rate;
  return [
    target.name,
    '${target.what}, ${target.mode}',
    if (on.rate case final rate?)
      [
        '$route ${thousands(rate)}',
        if (on.deviation case final deviation?)
          'with a deviation of ${thousands(deviation)}',
        if (on.runs > 0) 'over ${on.runs} runs',
      ].join(' '),
    if (on.delivered(1.0) case final open?)
      [
        'open loop ${thousands(open)}',
        if (on.delivered(0.9) case final delivered?)
          'at 90% ${thousands(delivered)}',
        if (on.delivered(0.95) case final delivered?)
          'at 95% ${thousands(delivered)}',
      ].join(', '),
    if (on.cores case final cores?) 'cores ${cores.toStringAsFixed(2)}',
    if (on.instructions case final instructions?)
      '${thousands(instructions)} instructions a request',
    if ((on.cycles, on.kernelShare) case (final cycles?, final share?))
      'in the open loop ${thousands(cycles)} cycles a request, '
          '${percent(share)} of the instructions in the kernel',
    if (on.roundSpread case final spread?)
      'rounds ${on.rounds.map(thousands).join(' ')}, ${percent(spread)} apart',
    if (on.rate case final rate? when route != 'plaintext')
      if (plaintext != null && plaintext > 0)
        '${percent(rate / plaintext)} of its /plaintext rate',
    if (on.errors > 0) '${grouped(on.errors)} requests failed in the open loop',
    if (on.nonOk > 0) '${grouped(on.nonOk)} answers were not a 200',
  ].join('\n');
}

/// A horizontal bar a target of [figures], sorted by the bar.
///
/// A bar of [BarKind.rate] or [BarKind.instructions] tapers over one
/// standard deviation of the closed-loop runs either side of the mean. A
/// rate bar has a notch at what the open loop delivered at the saturation
/// rate. With [unfilled], a rate bar says so when the closed loop left
/// the server unfilled. Returns null when no target has a value.
Component? barChart(
  Sweep sweep,
  List<TargetFigures> figures, {
  required String route,
  BarKind kind = BarKind.rate,
  bool unfilled = false,
}) {
  final onRoute = kind == BarKind.cores ? 'plaintext' : route;
  double? valueOf(TargetFigures f) => switch (kind) {
    BarKind.rate => f[onRoute]?.rate,
    BarKind.cores => f[onRoute]?.cores,
    BarKind.instructions => f[onRoute]?.instructions,
  };
  final data = [
    for (final f in figures)
      if (valueOf(f) != null) f,
  ];
  if (data.isEmpty) return null;
  final descending = kind == BarKind.instructions ? -1 : 1;
  data.sort((a, b) => descending * valueOf(b)!.compareTo(valueOf(a)!));

  Bar barOf(TargetFigures figures) {
    final on = figures[onRoute]!;
    final value = valueOf(figures)!;
    final family = sweep.family(figures.target.family);
    final open = kind == BarKind.rate ? on.delivered(1.0) : null;
    final spread = kind == BarKind.rate ? on.roundSpread : null;
    return Bar(
      value,
      fill: figures.target.aot
          ? 'url(#${family?.hatch ?? 'hatch-other'})'
          : family?.colour ?? 'var(--other)',
      label: kind == BarKind.cores
          ? value.toStringAsFixed(2)
          : thousands(value),
      hint: _details(figures, onRoute),
      deviation: switch (kind) {
        BarKind.rate => on.deviation ?? 0.0,
        BarKind.instructions => on.instructionsDeviation ?? 0.0,
        BarKind.cores => 0.0,
      },
      notch: open,
      notes: [
        if (open != null && open < 0.9 * value) 'open loop ${thousands(open)}',
        if (spread != null && spread > 0.05) 'rounds ${percent(spread)} apart',
        if (unfilled && kind == BarKind.rate && on.filled == false) 'unfilled',
      ],
    );
  }

  return bars(
    [
      for (final f in data) (name: f.name, bars: [barOf(f)]),
    ],
    label: switch (kind) {
      BarKind.rate => 'Requests per second on $route by target',
      BarKind.cores => 'Cores busy at saturation by target',
      BarKind.instructions => 'Instructions a request on $route by target',
    },
    tick: (tick, step) => kind == BarKind.cores
        ? tick.toStringAsFixed(step < 0.5 ? 2 : 1)
        : '${coordinate(tick)}k',
  );
}
