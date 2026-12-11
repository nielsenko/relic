import 'dart:math' as math;

import 'model.dart';

/// The three GET routes of the http pass, in the order the page shows
/// them.
const getRoutes = ['plaintext', 'headers', 'browser'];

/// What the charts show of one target on one route, from its runs of the
/// rounds combined. Rates are in thousands of requests a second.
final class RouteFigures {
  /// The run at each offered rate, by its share of the saturation rate.
  final Map<double, Measurement> byLoad;

  RouteFigures(this.byLoad);

  Measurement? get _full => byLoad[1.0];

  /// The saturation rate: the mean of the closed-loop runs.
  double? get rate => _thousands(_full?.offeredRps);

  /// What the open-loop run at [load] delivered.
  double? delivered(double load) => _thousands(byLoad[load]?.rps);

  /// The cores the server kept busy at saturation.
  double? get cores => _full?.cores;

  /// Whether the closed loop filled the server, or null when unknown.
  bool? get filled => _full?.filled;

  /// The requests that failed in the open-loop run at the saturation
  /// rate, and the answers there that were not a 200.
  int get errors => _full?.errors ?? 0;
  int get nonOk => _full?.nonOk ?? 0;

  /// How many closed-loop runs the rate is the mean of.
  int get runs => _full?.runs?.length ?? 0;

  /// One standard deviation of the closed-loop runs.
  double? get deviation => switch (_full?.runs) {
    final runs? when runs.isNotEmpty => _deviation(runs) / 1000,
    _ => null,
  };

  /// The saturation rate of each round, with more than one round.
  List<double> get rounds => switch (_full?.roundRates) {
    final rates? when rates.length > 1 => [for (final r in rates) r / 1000],
    _ => const [],
  };

  /// How far apart the rounds are, as a share of their mean.
  double? get roundSpread {
    final rates = rounds;
    if (rates.isEmpty) return null;
    final mean = rates.reduce((a, b) => a + b) / rates.length;
    return (rates.reduce(math.max) - rates.reduce(math.min)) / mean;
  }

  /// Thousands of instructions a request, the mean of the closed-loop
  /// runs.
  double? get instructions => switch (_full?.runInstr) {
    final runs? when runs.isNotEmpty =>
      runs.reduce((a, b) => a + b) / runs.length / 1000,
    _ => null,
  };

  /// Thousands of cycles a request in the open-loop run at the
  /// saturation rate.
  double? get cycles => _thousands(_full?.cycles);

  /// The share of the instructions of that run spent in the kernel.
  double? get kernelShare => switch ((_full?.kernelInstr, _full?.instr)) {
    (final kernel?, final all?) when all > 0 => kernel / all,
    _ => null,
  };

  /// One standard deviation of [instructions].
  double? get instructionsDeviation => switch (_full?.runInstr) {
    final runs? when runs.isNotEmpty => _deviation(runs) / 1000,
    _ => null,
  };

  static double? _thousands(double? value) =>
      value == null ? null : value / 1000;

  /// The population standard deviation of [values].
  static double _deviation(List<double> values) {
    final mean = values.reduce((a, b) => a + b) / values.length;
    var squares = 0.0;
    for (final value in values) {
      squares += (value - mean) * (value - mean);
    }
    return math.sqrt(squares / values.length);
  }
}

/// A target with its figures on every route it ran.
final class TargetFigures {
  final Target target;
  final Map<String, RouteFigures> routes;

  const TargetFigures(this.target, this.routes);

  String get name => target.name;

  /// The figures on [route], or null when the target did not run it.
  RouteFigures? operator [](String route) => routes[route];
}

/// The figures of the targets of [machine] in [pass], the fastest on
/// /plaintext first.
List<TargetFigures> figuresOf(Machine machine, {String pass = 'http'}) {
  final byTarget = <String, Map<String, Map<double, Measurement>>>{};
  for (final m in machine.measurements) {
    if (m.pass != pass || m.round != 0) continue;
    byTarget
            .putIfAbsent(m.target, () => {})
            .putIfAbsent(m.route, () => {})[m.load] =
        m;
  }
  final figures = [
    for (final MapEntry(key: name, value: routes) in byTarget.entries)
      if (machine.target(name) case final target?)
        TargetFigures(target, {
          for (final MapEntry(key: route, value: byLoad) in routes.entries)
            route: RouteFigures(byLoad),
        }),
  ];
  double rate(TargetFigures f) => f['plaintext']?.rate ?? 0;
  return figures..sort((a, b) => rate(b).compareTo(rate(a)));
}
