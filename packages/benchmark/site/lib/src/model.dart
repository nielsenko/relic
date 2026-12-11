/// The data of one sweep, as the `site-data` command of the bench tool
/// writes it.
final class Sweep {
  /// The title of the page.
  final String title;

  /// When the sweep ran, in words.
  final String? when;

  /// A paragraph for the top of the page.
  final String? note;

  /// The step between two ticks of the nines axis of a latency curve.
  final double curveStep;

  /// The families the targets fall in, each with its label and colour.
  final List<Family> families;

  /// The machines the sweep ran on, the one to show first at the front.
  final List<Machine> machines;

  Sweep._({
    required this.title,
    required this.when,
    required this.note,
    required this.curveStep,
    required this.families,
    required this.machines,
  });

  /// Reads the decoded JSON of a data file.
  factory Sweep.fromJson(Map<String, Object?> json) {
    final columns = (json['columns']! as List).cast<String>();
    final at = {for (final (i, column) in columns.indexed) column: i};
    return Sweep._(
      title: json['title']! as String,
      when: json['when'] as String?,
      note: json['note'] as String?,
      curveStep: (json['curveStep']! as num).toDouble(),
      families: [
        for (final family in (json['families']! as List).cast<Map>())
          Family(
            id: family['id'] as String,
            label: family['label'] as String,
            palette: family['palette'] as int?,
          ),
      ],
      machines: [
        for (final machine in (json['machines']! as List).cast<Map>())
          Machine._fromJson(machine.cast<String, Object?>(), at),
      ],
    );
  }

  /// The family with [id], or null when the data file has none.
  Family? family(String id) {
    for (final family in families) {
      if (family.id == id) return family;
    }
    return null;
  }

  /// The machine with [id], or the first one.
  Machine machine(String id) =>
      machines.firstWhere((m) => m.id == id, orElse: () => machines.first);
}

/// A group of targets that share a colour and a legend entry.
final class Family {
  final String id;
  final String label;

  /// The slot of the page's palette, or null for the neutral colour.
  final int? palette;

  const Family({required this.id, required this.label, required this.palette});

  /// The CSS colour of the family.
  String get colour => palette == null ? 'var(--other)' : 'var(--c$palette)';

  /// The id of the hatch pattern of the family's AOT builds.
  String get hatch => 'hatch-${palette ?? 'other'}';
}

/// One server the sweep measured.
final class Target {
  final String name;

  /// What runs, in a few words.
  final String what;

  /// `JIT`, `AOT` or `native`.
  final String mode;

  /// The id of its [Family].
  final String family;

  /// Its threads, executors or isolates.
  final int ways;

  /// Whether it serves HTTPS.
  final bool tls;

  const Target({
    required this.name,
    required this.what,
    required this.mode,
    required this.family,
    required this.ways,
    required this.tls,
  });

  bool get aot => mode == 'AOT';
}

/// One run of the load tool: a target on a route at an offered rate.
///
/// A figure the run does not have is null.
final class Measurement {
  final List<Object?> _cells;
  final Map<String, int> _at;

  const Measurement._(this._cells, this._at);

  /// The value of [column], one of the columns of the data file.
  Object? operator [](String column) => _cells[_at[column]!];

  double? _number(String column) => (this[column] as num?)?.toDouble();

  List<double>? _numbers(String column) => (this[column] as List?)
      ?.map((value) => (value as num).toDouble())
      .toList();

  /// `http` for the three GET routes, `async` for the routes that wait or
  /// read a body.
  String get pass => this['pass']! as String;

  /// The round, or 0 for the rounds combined.
  int get round => this['round']! as int;

  String get target => this['target']! as String;
  String get route => this['route']! as String;

  /// The offered rate as a share of the saturation rate.
  double get load => _number('load')!;

  double? get offeredRps => _number('offeredRps');
  double? get rps => _number('rps');
  double? get p50Ms => _number('p50Ms');
  double? get p99Ms => _number('p99Ms');
  double? get p999Ms => _number('p999Ms');
  double? get maxMs => _number('maxMs');
  double? get cores => _number('cores');
  double? get instr => _number('instr');
  double? get cycles => _number('cycles');
  double? get kernelInstr => _number('kernelInstr');

  /// The requests that failed, and the answers that were not a 200.
  int? get errors => this['errors'] as int?;
  int? get nonOk => this['nonOk'] as int?;
  int? get ways => this['ways'] as int?;

  /// Whether the closed loop filled the server, or null when unknown.
  bool? get filled => this['filled'] as bool?;

  /// The rates of the closed-loop runs, on the rows at full load.
  List<double>? get runs => _numbers('runs');

  /// The instructions a request of the closed-loop runs.
  List<double>? get runInstr => _numbers('runInstr');

  /// The saturation rate of each round.
  List<double>? get roundRates => _numbers('roundRates');

  /// How many requests the run timed, on the rows with a curve.
  int? get samples => this['samples'] as int?;

  /// Whether the run has a latency curve.
  bool get hasCurve => this['curve'] != null;

  /// The latency curve in microseconds, on the combined rows.
  List<double>? get curve => _numbers('curve');
}

/// The servers and load tools of one machine and everything measured
/// there.
final class Machine {
  final String id;
  final String label;
  final Setup setup;
  final List<Target> targets;
  final List<Measurement> measurements;
  final List<WebSocketRuns> webSockets;
  final List<KernelTable> kernel;
  final List<MicroBenchmark> micro;
  final Map<String, Target> _byName;

  Machine._({
    required this.id,
    required this.label,
    required this.setup,
    required this.targets,
    required this.measurements,
    required this.webSockets,
    required this.kernel,
    required this.micro,
  }) : _byName = {for (final target in targets) target.name: target};

  factory Machine._fromJson(
    Map<String, Object?> json,
    Map<String, int> at,
  ) => Machine._(
    id: json['id']! as String,
    label: json['label']! as String,
    setup: Setup._fromJson((json['setup']! as Map).cast()),
    targets: [
      for (final target in (json['targets']! as List).cast<Map>())
        Target(
          name: target['name'] as String,
          what: target['what'] as String,
          mode: target['mode'] as String,
          family: target['fam'] as String,
          ways: target['iso'] as int,
          tls: target['tls'] as bool,
        ),
    ],
    measurements: [
      for (final row in (json['rows']! as List).cast<List>())
        Measurement._(row, at),
    ],
    webSockets: [
      for (final runs in (json['webSockets']! as List).cast<Map>())
        WebSocketRuns(
          target: runs['target'] as String,
          echo: [
            for (final run in (runs['echo'] as List).cast<Map>()) run.cast(),
          ],
          idle: (runs['idle'] as Map?)?.cast(),
        ),
    ],
    kernel: [
      for (final table in (json['kernel']! as List).cast<Map>())
        KernelTable(
          title: table['title'] as String,
          notes: (table['notes'] as List).cast(),
          head: (table['head'] as List).cast(),
          right: (table['right'] as List).cast(),
          rows: [
            for (final row in (table['rows'] as List).cast<List>()) row.cast(),
          ],
        ),
    ],
    micro: [
      for (final bench in (json['micro'] as List? ?? const []).cast<Map>())
        MicroBenchmark._fromJson(bench.cast()),
    ],
  );

  /// The target named [name], or null when the machine ran none.
  Target? target(String name) => _byName[name];
}

/// What a run says about its machine, its network and its load tool.
final class Setup {
  /// The machine type.
  final String? instance;
  final String? cpu;
  final int? cpus;
  final bool oneThreadPerCore;
  final String? image;
  final String? kernel;

  /// `veth` when servers and load tools run in two network namespaces.
  final String? network;

  /// The CPUs of the servers, of the load tools and of the NAPI threads
  /// of each end of the veth pair.
  final ({String servers, String load, List<String> napi})? veth;

  /// The load tool and its version.
  final String? loadTool;
  final int? connections;
  final int? seconds;
  final int? saturationRuns;
  final int? loadThreads;

  /// The offered rates of the open-loop runs, as shares of the
  /// saturation rate.
  final List<double> loads;

  /// Whether the runs read the hardware counters.
  final bool counters;

  /// The versions of the software of the run, by name.
  final List<(String, String)> software;

  const Setup({
    this.instance,
    this.cpu,
    this.cpus,
    this.oneThreadPerCore = false,
    this.image,
    this.kernel,
    this.network,
    this.veth,
    this.loadTool,
    this.connections,
    this.seconds,
    this.saturationRuns,
    this.loadThreads,
    this.loads = const [],
    this.counters = false,
    this.software = const [],
  });

  factory Setup._fromJson(Map<String, Object?> json) {
    final veth = (json['veth'] as Map?)?.cast<String, Object?>();
    return Setup(
      instance: json['instance'] as String?,
      cpu: json['cpu'] as String?,
      cpus: json['cpus'] as int?,
      oneThreadPerCore: json['oneThreadPerCore'] as bool? ?? false,
      image: json['image'] as String?,
      kernel: json['kernel'] as String?,
      network: json['network'] as String?,
      veth: veth == null
          ? null
          : (
              servers: veth['servers']! as String,
              load: veth['load']! as String,
              napi: (veth['napi']! as List).cast<String>(),
            ),
      loadTool: json['loadTool'] as String?,
      connections: json['connections'] as int?,
      seconds: json['seconds'] as int?,
      saturationRuns: json['saturationRuns'] as int?,
      loadThreads: json['loadThreads'] as int?,
      loads: [
        for (final load in json['loads'] as List? ?? const [])
          (load as num).toDouble(),
      ],
      counters: json['counters'] as bool? ?? false,
      software: [
        for (final entry
            in (json['software'] as List? ?? const []).cast<List>())
          (entry[0] as String, entry[1] as String),
      ],
    );
  }
}

/// The WebSocket runs of one target: echo runs by message size and kind,
/// and a run of idle connections.
final class WebSocketRuns {
  final String target;
  final List<Map<String, Object?>> echo;
  final Map<String, Object?>? idle;

  const WebSocketRuns({required this.target, required this.echo, this.idle});
}

/// One table of the kernel step with the paragraphs above it.
final class KernelTable {
  final String title;
  final List<String> notes;
  final List<String> head;

  /// Which columns hold numbers and align right.
  final List<bool> right;
  final List<List<String>> rows;

  const KernelTable({
    required this.title,
    required this.notes,
    required this.head,
    required this.right,
    required this.rows,
  });
}

/// One implementation in a group of micro benchmarks, with its figures a
/// unit of work in each build that ran it.
final class MicroBenchmark {
  final String group;
  final String name;

  /// What one unit of work is, as in `lookup`.
  final String unit;

  /// The id of its [Family].
  final String family;

  /// Whether the group measures its speed against this one.
  final bool baseline;

  /// The figures of the AOT build and of the VM, where each ran.
  final MicroFigures? aot;
  final MicroFigures? jit;

  const MicroBenchmark({
    required this.group,
    required this.name,
    required this.unit,
    required this.family,
    this.baseline = false,
    this.aot,
    this.jit,
  });

  factory MicroBenchmark._fromJson(Map<String, Object?> json) {
    MicroFigures? figures(Object? build) => switch (build) {
      {'ns': final num ns, 'cv': final num cv, 'samples': final int samples} =>
        MicroFigures(
          ns: ns.toDouble(),
          cv: cv.toDouble(),
          instructions: (build['instructions'] as num?)?.toDouble(),
          samples: samples,
        ),
      _ => null,
    };
    return MicroBenchmark(
      group: json['group']! as String,
      name: json['name']! as String,
      unit: json['unit']! as String,
      family: json['fam']! as String,
      baseline: json['baseline'] as bool? ?? false,
      aot: figures(json['aot']),
      jit: figures(json['jit']),
    );
  }
}

/// The figures of a micro benchmark in one build.
final class MicroFigures {
  /// The mean time a unit of work, in nanoseconds.
  final double ns;

  /// The standard deviation of the samples over their mean.
  final double cv;

  /// The mean user-mode instructions a unit of work, when counted.
  final double? instructions;

  final int samples;

  const MicroFigures({
    required this.ns,
    required this.cv,
    required this.samples,
    this.instructions,
  });
}
