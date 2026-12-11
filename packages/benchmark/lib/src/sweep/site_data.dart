import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:path/path.dart' as p;

import '../hdr.dart';
import 'kernel_report.dart';
import 'report.dart';

/// The step between two ticks of the nines axis of a latency curve.
const curveStep = 0.125;

/// The columns of a measurement row of the data file, in order.
///
/// `pass` is `http` or `async` and `round` is 0 for the rounds combined.
/// The `runs` columns hold the closed-loop runs and stand on the rows at
/// full load. `curve` is the [latencyCurve] of the `samples` requests the
/// run timed, on the combined rows.
const measurementColumns = [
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

/// One machine of a sweep: the directory its run wrote, an id for the
/// data file and the label a reader sees.
final class MachineRun {
  final String id;
  final String label;
  final Directory run;

  const MachineRun(this.id, this.label, this.run);

  /// The machine of [run], named after the maker of its CPU and its
  /// instance type in machine.txt: the id `intel` and the label
  /// `Intel, c4-standard-48`, say. Where machine.txt names neither, the
  /// name of the directory is the id and the label.
  factory MachineRun.of(Directory run) {
    final facts = _facts(File(p.join(run.path, 'machine.txt')));
    final maker = _cpuMaker(facts);
    final instance = facts['instance']?.split(' ').last;
    final named = [
      ?maker,
      if (instance != null && instance.isNotEmpty) instance,
    ];
    final directory = p.basename(run.path);
    return MachineRun(
      maker?.toLowerCase() ?? directory,
      named.isEmpty ? directory : named.join(', '),
      run,
    );
  }
}

/// The maker of the CPU that the [facts] of machine.txt describe, or null
/// when they do not tell.
String? _cpuMaker(Map<String, String> facts) {
  final cpu = (facts['model name'] ?? facts['cpu'] ?? '').toLowerCase();
  if (cpu.contains('intel')) return 'Intel';
  if (cpu.contains('amd')) return 'AMD';
  final machine = facts['machine'] ?? '';
  if (machine.contains('aarch64') || machine.contains('arm64')) return 'Arm';
  return null;
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// The days the runs of [machines] took, from the first boot in a
/// boots.txt to the last end in a complete.txt, in UTC: `9 Dec 2026`,
/// `9 and 10 Dec 2026` or `30 Nov to 2 Dec 2026`. Null when no run has
/// either file.
String? _sweepDays(List<MachineRun> machines) {
  final times = [
    for (final machine in machines)
      for (final name in const ['boots.txt', 'complete.txt'])
        if (File(p.join(machine.run.path, name)) case final file
            when file.existsSync())
          for (final line in file.readAsLinesSync())
            ?DateTime.tryParse(line.split(' ').first)?.toUtc(),
  ]..sort();
  if (times.isEmpty) return null;
  final first = DateTime.utc(
    times.first.year,
    times.first.month,
    times.first.day,
  );
  final last = DateTime.utc(times.last.year, times.last.month, times.last.day);
  String day(DateTime date, {bool month = true, bool year = true}) => [
    date.day,
    if (month) _months[date.month - 1],
    if (year) date.year,
  ].join(' ');
  if (first == last) return day(first);
  final between = last.difference(first).inDays == 1 ? 'and' : 'to';
  final sameYear = first.year == last.year;
  final sameMonth = sameYear && first.month == last.month;
  return '${day(first, month: !sameMonth, year: !sameYear)} $between '
      '${day(last)}';
}

/// The latency curve of [histogram], in the unit of its values.
///
/// The curve reads the value at each tick of the nines axis,
/// x = -log10(1 - p), in steps of [curveStep] from the smallest value at
/// x = 0 up to the last tick the count reaches. The largest value closes
/// the curve and stands at x = log10(count). An empty histogram has no
/// curve.
List<int> latencyCurve(Histogram histogram) {
  final total = histogram.total;
  if (total == 0) return const [];
  final ranks = <int>[];
  for (var tick = 0; math.pow(10, tick * curveStep) <= total; tick++) {
    final share = 1 - math.pow(10, -tick * curveStep);
    ranks.add(math.max(1, (share * total).ceil()));
  }
  return histogram.valuesAtRanks([...ranks, total]);
}

/// [value] rounded to [digits] decimals, or null when it is no number.
num? _rounded(Object? value, int digits) => switch (value) {
  final num number when digits == 0 => number.round(),
  final num number => double.parse(number.toStringAsFixed(digits)),
  _ => null,
};

List<num>? _roundedList(Object? values, int digits) => values is List
    ? [for (final value in values) ?_rounded(value, digits)]
    : null;

/// The measurement [m] of http_load as a row of [measurementColumns], for
/// the target [name] in [pass] and [round].
///
/// The row holds a latency curve when [withCurve] is set and [m] has a
/// histogram.
List<Object?> measurementRow(
  Map<String, dynamic> m, {
  required String pass,
  required int round,
  required String name,
  required bool withCurve,
}) {
  final kinds = (m['errorsByKind'] as Map<String, dynamic>?) ?? const {};
  final encoded = m['histogram'];
  final histogram = withCurve && encoded is String
      ? Histogram.decode(encoded)
      : null;
  final atFullLoad = m['load'] == 1.0;
  final runs = atFullLoad ? _roundedList(m['saturationRuns'], 0) : null;
  final hasRuns = runs != null && runs.isNotEmpty;
  final errorKinds = [
    for (final MapEntry(:key, :value) in kinds.entries)
      if (value is num && value != 0) '$key $value',
  ].join(', ');
  return [
    pass,
    round,
    name,
    m['workload'],
    m['connections'],
    m['load'],
    _rounded(m['offeredRps'], 0),
    _rounded(m['rps'], 0),
    for (final key in const [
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
    ])
      _rounded(m[key], 3),
    for (final key in const [
      'instructionsPerRequest',
      'cyclesPerRequest',
      'kernelInstructionsPerRequest',
      'kernelCyclesPerRequest',
    ])
      _rounded(m[key], 0),
    m['errors'],
    m['nonOk'],
    errorKinds.isEmpty ? null : errorKinds,
    _rounded(m['scheduleLagMs'], 3),
    _rounded(m['rateRatio'], 4),
    m['ways'],
    m['saturationFilled'],
    hasRuns ? _rounded(m['saturationCv'], 4) : null,
    hasRuns ? runs : null,
    hasRuns ? _roundedList(m['saturationCores'], 3) : null,
    hasRuns ? _roundedList(m['saturationInstructionsPerRequest'], 0) : null,
    hasRuns ? _roundedList(m['roundSaturation'], 0) : null,
    histogram?.total,
    histogram == null ? null : latencyCurve(histogram),
  ];
}

/// The measurements of http_load in [file], or none when it holds
/// anything else.
List<Map<String, dynamic>> _measurements(File file) {
  final Object? decoded;
  try {
    decoded = jsonDecode(file.readAsStringSync());
  } on FormatException {
    return const [];
  }
  if (decoded is! List) return const [];
  final rows = <Map<String, dynamic>>[];
  for (final row in decoded) {
    if (row is! Map<String, dynamic> || !row.containsKey('offeredRps')) {
      return const [];
    }
    rows.add(row);
  }
  return rows;
}

/// The `key: value` lines of [file], the first of each key.
Map<String, String> _facts(File file) {
  if (!file.existsSync()) return const {};
  final facts = <String, String>{};
  for (final line in file.readAsLinesSync()) {
    final at = line.indexOf(':');
    if (at <= 0) continue;
    facts.putIfAbsent(
      line.substring(0, at).trim(),
      () => line.substring(at + 1).trim(),
    );
  }
  return facts;
}

/// The facts of machine.txt that describe the machine and the load, which
/// the software list leaves out.
const _machineFacts = {
  'machine',
  'model name',
  'cpu',
  'cores',
  'smt',
  'image',
  'kernel',
  'net',
  'load',
  'pmu',
  'instance',
  'governor',
  'zrk',
  'oha',
};

final _version = RegExp(r'\d+\.\d+[\w.+-]*');
final _vethLayout = RegExp(
  r'servers on CPUs (\S+), load tools on (\S+), '
  r'NAPI on (\S+) for vsrv and (\S+) for vcli',
);

int? _loadSetting(String load, String name) {
  final match = RegExp('--$name=(\\d+)').firstMatch(load);
  return match == null ? null : int.parse(match.group(1)!);
}

/// What the run in [run] says about its machine, its network, its load
/// tool and the software of it that [keep] takes.
Map<String, Object?> _setup(
  Directory run,
  bool Function(String software) keep,
) {
  final facts = _facts(File(p.join(run.path, 'machine.txt')));
  String? fact(String key) => facts[key]?.isEmpty ?? true ? null : facts[key];
  final netFile = File(p.join(run.path, 'net.txt'));
  final layout = fact('net') == 'veth' && netFile.existsSync()
      ? _vethLayout.firstMatch(netFile.readAsStringSync())
      : null;
  final load = fact('load') ?? '';
  final loads = RegExp(r'--loads=(\S+)').firstMatch(load)?.group(1);
  return {
    'instance': fact('instance')?.split(' ').last,
    'cpu': fact('model name') ?? fact('cpu'),
    'cpus': int.tryParse(fact('cores') ?? ''),
    'oneThreadPerCore': fact('smt') != null && fact('smt') != 'on',
    'image': fact('image'),
    'kernel': fact('kernel'),
    'network': fact('net'),
    'veth': layout == null
        ? null
        : {
            'servers': layout[1],
            'load': layout[2],
            'napi': [layout[3], layout[4]],
          },
    'loadTool': fact('zrk') ?? fact('oha'),
    'connections': _loadSetting(load, 'connections'),
    'seconds': _loadSetting(load, 'seconds'),
    'saturationRuns': _loadSetting(load, 'saturation-runs'),
    'loadThreads':
        _loadSetting(load, 'load-threads') ?? _loadSetting(load, 'oha-threads'),
    'loads': loads?.split(',').map(double.parse).toList(),
    'counters': fact('pmu')?.startsWith('yes') ?? false,
    'software': [
      for (final MapEntry(:key, :value) in facts.entries)
        if (!_machineFacts.contains(key) && keep(key))
          [
            key,
            key == 'relic'
                ? value
                : _version.firstMatch(value)?.group(0) ?? value,
          ],
    ],
  };
}

/// The runs of the `.ws.jsonl` file [file]: its echo runs and its run of
/// idle connections.
Map<String, Object?> _webSocket(String target, File file) {
  final echo = <Object?>[];
  Object? idle;
  for (final line in file.readAsLinesSync()) {
    if (line.trim().isEmpty) continue;
    final run = jsonDecode(line) as Map<String, dynamic>;
    if (run['mode'] == 'idle') {
      idle = run;
    } else {
      echo.add(run);
    }
  }
  return {'target': target, 'echo': echo, 'idle': idle};
}

/// The tables of the kernel report [markdown] with their titles and the
/// paragraphs above them, with the rows whose first cell, the server,
/// [keep] takes.
///
/// A column is `right` when the report aligns it right, as it does
/// numbers.
List<Map<String, Object?>> kernelTables(
  String markdown, {
  bool Function(String server)? keep,
}) {
  final tables = <Map<String, Object?>>[];
  Map<String, Object?>? table;
  var inCode = false;
  for (final line in const LineSplitter().convert(markdown)) {
    if (line.startsWith('```')) {
      inCode = !inCode;
    } else if (inCode || line.trim().isEmpty) {
      continue;
    } else if (line.startsWith('## ')) {
      table = {
        'title': line.substring(3),
        'notes': <String>[],
        'head': <String>[],
        'right': <bool>[],
        'rows': <List<String>>[],
      };
      tables.add(table);
    } else if (table == null) {
      continue;
    } else if (line.startsWith('|')) {
      final cells = [for (final cell in line.trim().split('|')) cell.trim()]
          .sublist(1);
      cells.removeLast();
      final head = table['head']! as List<String>;
      if (head.isEmpty) {
        head.addAll(cells);
      } else if (cells.every((cell) => RegExp(r'^:?-+:?$').hasMatch(cell))) {
        (table['right']! as List<bool>).addAll(
          cells.map((cell) => cell.endsWith(':')),
        );
      } else if (keep?.call(cells.first) ?? true) {
        (table['rows']! as List<List<String>>).add(cells);
      }
    } else {
      (table['notes']! as List<String>).add(line);
    }
  }
  return tables;
}

/// The families of the implementations of the micro benchmarks that are
/// not Relic's own.
const _microFamilies = {
  'map_store': 'ioadapter',
  'routingkit': 'other',
  'spanner': 'other',
};

/// The micro benchmarks of the run in [run], from the files bench_press
/// saved in its micro directory: a row an implementation of a group, with
/// its figures a unit of work under `aot` and `jit` for each build that
/// ran it.
///
/// The figures of a build are the mean time in nanoseconds, the
/// coefficient of variation, the mean of the user-mode instructions when
/// the run counted them and the count of samples.
List<Map<String, Object?>> _micro(Directory run) {
  final rows = <(Object?, Object?), Map<String, Object?>>{};
  for (final mode in const ['aot', 'jit']) {
    final file = File(p.join(run.path, 'micro', '$mode.json'));
    if (!file.existsSync()) continue;
    if (jsonDecode(file.readAsStringSync()) case {
      'benchmarks': final List<dynamic> benchmarks,
    }) {
      for (final bench in benchmarks.cast<Map<String, dynamic>>()) {
        final name = bench['name'] as String;
        final group = (bench['coordinates'] as Map?)?['group'];
        final throughput = bench['throughput'] as Map<String, dynamic>;
        final amount = throughput['amount'] as num;
        final metrics = bench['metrics'] as Map<String, dynamic>;
        final instructions =
            (bench['counters'] as Map?)?['instructions_per_op'];
        final row = rows.putIfAbsent(
          (group, name),
          () => {
            'group': group,
            'name': name,
            'unit': (throughput['unit'] as String).replaceFirst(
              RegExp(r's$'),
              '',
            ),
            'fam': _microFamilies[name] ?? 'zio',
            'baseline': false,
          },
        );
        if (bench['is_baseline'] == true) row['baseline'] = true;
        row[mode] = {
          'ns': _rounded((metrics['mean_ns'] as num) / amount, 3),
          'cv': _rounded(metrics['cv'], 4),
          'instructions': instructions is List && instructions.isNotEmpty
              ? _rounded(
                  instructions.cast<num>().reduce((a, b) => a + b) /
                      instructions.length /
                      amount,
                  1,
                )
              : null,
          'samples': bench['samples'],
        };
      }
    }
  }
  return rows.values.toList();
}

/// The family labels and palette slots the report gives the families of
/// this package's own servers.
const _knownFamilies = <String, (String, int)>{
  'zio': ('relic-native (Relic on zio)', 0),
  'ioadapter': ('relic-io (Relic IOAdapter on dart:io)', 1),
};

/// The family of the servers the report draws in its neutral colour.
const _neutralFamily = 'other';

/// [names] as a list in a sentence: `a`, `a and b`, `a, b and c`.
String _listed(List<String> names) => names.length < 2
    ? names.join()
    : '${names.sublist(0, names.length - 1).join(', ')} and ${names.last}';

/// The data file of the report site for the runs of [machines].
///
/// [title] heads the page, [when] says when the sweep ran and [note] is a
/// paragraph for the top of the page. Without [when], the file has the
/// days from the first boot to the last end of the runs, where they
/// recorded them.
///
/// Targets, WebSocket targets, kernel rows and software whose name
/// [exclude] matches stay out of the file. When [only] is given, the
/// targets, WebSocket targets and kernel rows whose name it does not match
/// stay out as well. With [public], so do the servers in [private]. The
/// software of servers with no target in the file stays out too. The
/// micro benchmarks stay as they are.
///
/// When the file holds a server in [private], its note begins by saying
/// so.
/// The targets of the file are those of the HTTP runs, the WebSocket runs
/// and the kernel step. The file also holds the micro benchmarks of each
/// machine.
///
/// Returns the data and the targets the report has no description of.
/// Their HTTP runs are left out, and their WebSocket runs and kernel rows
/// stay in the file.
({Map<String, Object?> data, List<String> undescribed}) siteData(
  List<MachineRun> machines, {
  required String title,
  String? when,
  String? note,
  RegExp? exclude,
  RegExp? only,
  bool public = false,
  Set<String> private = privateServers,
}) {
  bool excluded(String name) => exclude?.hasMatch(name) ?? false;
  bool isPrivate(String target) => private.contains(serverStem(target));
  bool kept(String target) =>
      !excluded(target) &&
      (only?.hasMatch(target) ?? true) &&
      !(public && isPrivate(target));
  final held = <String>{};
  final undescribed = <String>{};
  final families = <String, List<String>>{};
  final machineData = <Map<String, Object?>>[];
  for (final machine in machines) {
    final described = <String, Map<String, Object?>?>{};
    Map<String, Object?>? describe(String target) =>
        described.putIfAbsent(target, () {
          final description = describeTarget(target);
          if (description == null) undescribed.add(target);
          return description;
        });

    final rounds = [
      for (final entry in machine.run.listSync())
        if (entry is Directory)
          ?int.tryParse(
            RegExp(r'^round-(\d+)$')
                    .firstMatch(p.basename(entry.path))
                    ?.group(1) ??
                '',
          ),
    ]..sort();
    final rows = <List<Object?>>[];
    for (final (pass, sub) in const [('http', ''), ('async', 'async')]) {
      for (final round in [0, ...rounds]) {
        final directory = Directory(
          p.join(machine.run.path, round == 0 ? '' : 'round-$round', sub),
        );
        if (!directory.existsSync()) continue;
        // A run may hold all.json, the merge of the other files.
        final files = [
          for (final entry in directory.listSync())
            if (entry is File &&
                entry.path.endsWith('.json') &&
                p.basename(entry.path) != 'all.json' &&
                kept(p.basenameWithoutExtension(entry.path)))
              entry,
        ]..sort((a, b) => a.path.compareTo(b.path));
        for (final file in files) {
          final measurements = _measurements(file);
          if (measurements.isEmpty) continue;
          final byTarget = <String, List<Map<String, dynamic>>>{};
          for (final m in measurements) {
            byTarget.putIfAbsent(m['target'] as String, () => []).add(m);
          }
          for (final MapEntry(key: target, value: ofTarget)
              in byTarget.entries) {
            if (!kept(target)) continue;
            final description = describe(target);
            if (description == null) continue;
            for (final m in ofTarget) {
              rows.add(
                measurementRow(
                  m,
                  pass: pass,
                  round: round,
                  name: description['name']! as String,
                  withCurve: round == 0,
                ),
              );
            }
          }
        }
      }
    }
    final webSocketFiles = [
      for (final entry in machine.run.listSync())
        if (entry is File && entry.path.endsWith('.ws.jsonl')) entry,
    ]..sort((a, b) => a.path.compareTo(b.path));
    final webSockets = [
      for (final file in webSocketFiles)
        if (p.basename(file.path) case final name)
          if (name.substring(0, name.length - 9) case final target
              when kept(target))
            _webSocket(describe(target)?['name'] as String? ?? target, file),
    ];
    final kernelDirectory = Directory(p.join(machine.run.path, 'kernel'));
    final kernel = kernelDirectory.existsSync()
        ? kernelTables(kernelReport(kernelDirectory), keep: kept)
        : const <Map<String, Object?>>[];
    for (final table in kernel) {
      if ((table['head']! as List<String>).firstOrNull != 'server') continue;
      for (final row in table['rows']! as List<List<String>>) {
        describe(row.first);
      }
    }
    final targets = described.values.nonNulls.toList();
    for (final target in targets) {
      families
          .putIfAbsent(target['fam']! as String, () => [])
          .add(serverStem(target['name']! as String));
    }
    final servers = {
      for (final target in targets) serverStem(target['name']! as String),
    };
    held.addAll(servers.where(private.contains));
    bool keepSoftware(String name) =>
        !excluded(name) && (serversUsing(name)?.any(servers.contains) ?? true);
    machineData.add({
      'id': machine.id,
      'label': machine.label,
      'setup': _setup(machine.run, keepSoftware),
      'targets': targets,
      'rows': rows,
      'webSockets': webSockets,
      'kernel': kernel,
      'micro': [
        for (final row in _micro(machine.run))
          if (!excluded(row['name']! as String)) row,
      ],
    });
  }
  // The package's own families keep their slots. The rest take the slots
  // after them in the order of their ids, and the neutral family none.
  var nextSlot = _knownFamilies.length;
  final familyData = [
    for (final id in families.keys.toList()..sort())
      {
        'id': id,
        'label':
            _knownFamilies[id]?.$1 ??
            (families[id]!.toSet().toList()..sort()).join(', '),
        'palette': id == _neutralFamily
            ? null
            : _knownFamilies[id]?.$2 ?? nextSlot++,
      },
  ];
  final notes = [
    if (held.isNotEmpty)
      'Not for sharing: the page holds the private results of '
          '${_listed(held.toList()..sort())}.',
    ?note,
  ];
  return (
    data: {
      'format': 1,
      'title': title,
      'when': when ?? _sweepDays(machines),
      'note': notes.isEmpty ? null : notes.join(' '),
      'curveStep': curveStep,
      'columns': measurementColumns,
      'families': familyData,
      'machines': machineData,
    },
    undescribed: undescribed.toList()..sort(),
  );
}
