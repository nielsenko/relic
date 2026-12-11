import 'package:benchmark_site/src/model.dart';

/// The columns of a data file, in the order the fixtures fill them.
const columns = [
  'pass',
  'round',
  'target',
  'route',
  'connections',
  'load',
  'offeredRps',
  'rps',
  'meanMs',
  'p50Ms',
  'p75Ms',
  'p90Ms',
  'p99Ms',
  'p999Ms',
  'p9999Ms',
  'maxMs',
  'cores',
  'napiCores',
  'instr',
  'cycles',
  'kernelInstr',
  'kernelCycles',
  'errors',
  'nonOk',
  'errorKinds',
  'scheduleLagMs',
  'rateRatio',
  'ways',
  'filled',
  'cv',
  'runs',
  'runCores',
  'runInstr',
  'roundRates',
  'samples',
  'curve',
];

/// A row of a data file: a run of [target] on [route] that offered
/// [load] of a saturation rate of [rate] requests a second.
///
/// A row at full load carries the two closed-loop runs, 1 percent either
/// side of [rate]. A row of the rounds combined carries a latency curve
/// of four points that ends at [p99] milliseconds. [more] sets other
/// columns by name.
List<Object?> run(
  String target, {
  String pass = 'http',
  int round = 0,
  String route = 'plaintext',
  double load = 1.0,
  double rate = 100000,
  double p99 = 1.0,
  Map<String, Object?> more = const {},
}) {
  final full = load == 1.0;
  final cells = <String, Object?>{
    'pass': pass,
    'round': round,
    'target': target,
    'route': route,
    'connections': 64,
    'load': load,
    'offeredRps': rate * load,
    'rps': rate * load * 0.95,
    'p50Ms': p99 / 10,
    'p99Ms': p99,
    'p999Ms': p99 * 4,
    'maxMs': p99 * 8,
    'cores': 0.99,
    'errors': 0,
    'ways': 1,
    'filled': true,
    if (full) ...{
      'runs': [rate * 0.99, rate * 1.01],
      'runCores': [0.98, 1.0],
      'runInstr': [20000, 22000],
    },
    if (round == 0) ...{
      'samples': 1000,
      'curve': [20, p99 * 100, p99 * 500, p99 * 1000],
    },
    ...more,
  };
  return [for (final column in columns) cells[column]];
}

/// A target as a data file describes it.
Map<String, Object?> target(
  String name, {
  String family = 'ours',
  String mode = 'JIT',
  int ways = 1,
  bool tls = false,
}) => {
  'name': name,
  'what': 'the $name server',
  'mode': mode,
  'fam': family,
  'iso': ways,
  'tls': tls,
};

/// A machine as a data file holds it.
Map<String, Object?> machine(
  String id, {
  required List<Map<String, Object?>> targets,
  required List<List<Object?>> rows,
  List<Map<String, Object?>> webSockets = const [],
  List<Map<String, Object?>> kernel = const [],
  List<Map<String, Object?>> micro = const [],
}) => {
  'id': id,
  'label': 'The $id machine',
  'setup': {
    'instance': '$id-standard-8',
    'cpu': 'Example CPU',
    'cpus': 8,
    'oneThreadPerCore': true,
    'image': 'Example Linux 1.0',
    'kernel': '7.0.0',
    'network': 'veth',
    'veth': {
      'servers': '0-2',
      'load': '3-5',
      'napi': ['6', '7'],
    },
    'loadTool': 'loader 1.2.3',
    'connections': 64,
    'seconds': 5,
    'saturationRuns': 2,
    'loadThreads': 4,
    'loads': [0.5, 0.75, 1.0],
    'counters': true,
    'software': [
      ['dart', '3.14.0'],
    ],
  },
  'targets': targets,
  'rows': rows,
  'webSockets': webSockets,
  'kernel': kernel,
  'micro': micro,
};

/// The sweep of a data file with [machines] and two families: `ours` in
/// the first palette slot and the neutral `other`.
Sweep sweep(List<Map<String, Object?>> machines) => Sweep.fromJson({
  'format': 1,
  'title': 'Example Sweep',
  'when': '1 January 2026',
  'note': null,
  'curveStep': 0.125,
  'columns': columns,
  'families': [
    {'id': 'other', 'label': 'the others', 'palette': null},
    {'id': 'ours', 'label': 'ours (the example server)', 'palette': 0},
  ],
  'machines': machines,
});
