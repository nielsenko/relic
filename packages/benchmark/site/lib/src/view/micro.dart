import 'package:jaspr/dom.dart' hide Target;
import 'package:jaspr/jaspr.dart';

import '../charts/bars.dart';
import '../format.dart';
import '../model.dart';
import 'parts.dart';

/// The groups of micro benchmarks in the order the page shows them. A
/// group not named here comes after them.
const _groupOrder = [
  'dispatch',
  'lookup_static',
  'lookup_dynamic',
  'add_static',
  'add_dynamic',
  'headers_read3',
  'headers_read_all',
];

/// The figures of a micro benchmark in one build: the AOT one, or the
/// VM when not [aot].
typedef _Build = ({MicroBenchmark bench, bool aot, MicroFigures figures});

/// The micro benchmarks of [machine]: a small chart a group with a pair
/// of bars an implementation, AOT over the VM, and every figure folded
/// under them.
Component microBenchmarks(Sweep sweep, Machine machine) {
  if (machine.micro.isEmpty) {
    return note('This machine has no micro benchmarks.');
  }
  int rank(String group) => switch (_groupOrder.indexOf(group)) {
    -1 => _groupOrder.length,
    final index => index,
  };
  final groups = {for (final bench in machine.micro) bench.group}.toList()
    ..sort(
      (one, other) => switch (rank(one).compareTo(rank(other))) {
        0 => one.compareTo(other),
        final order => order,
      },
    );
  // The implementations of each group, the baseline first.
  final byGroup = {
    for (final group in groups)
      group:
          [
            for (final bench in machine.micro)
              if (bench.group == group) bench,
          ]..sort(
            (one, other) => one.baseline != other.baseline
                ? (one.baseline ? -1 : 1)
                : one.name.compareTo(other.name),
          ),
  };
  // The time of the baseline of [group] in a build, the AOT one or the VM.
  double? baselineOf(String group, bool aot) {
    for (final bench in byGroup[group]!) {
      if (bench.baseline) return (aot ? bench.aot : bench.jit)?.ns;
    }
    return null;
  }

  // How many times the baseline's speed [build] runs at.
  double? speedOf(_Build build) =>
      switch (baselineOf(build.bench.group, build.aot)) {
        final base? when build.figures.ns > 0 => base / build.figures.ns,
        _ => null,
      };
  String fillOf(_Build build) {
    final family = sweep.family(build.bench.family);
    return build.aot
        ? 'url(#${family?.hatch ?? 'hatch-other'})'
        : family?.colour ?? 'var(--other)';
  }

  String number(double value) => grouped(value, value < 100 ? 1 : 0);
  String hintOf(_Build build) {
    final _Build(:bench, :aot, :figures) = build;
    return [
      '${bench.group}  ${bench.name}, ${aot ? 'AOT' : 'on the VM'}',
      [
        '${grouped(figures.ns, 1)} ns a ${bench.unit}',
        if (bench.baseline)
          'the baseline'
        else if (speedOf(build) case final speed?)
          "${grouped(speed, 2)}x the baseline's speed",
      ].join(', '),
      if (figures.instructions case final instructions?)
        '${grouped(instructions)} instructions a ${bench.unit}',
      'spread ${grouped(figures.cv * 100, 1)}% of the mean',
    ].join('\n');
  }

  List<_Build> buildsOf(MicroBenchmark bench) => [
    if (bench.aot case final figures?)
      (bench: bench, aot: true, figures: figures),
    if (bench.jit case final figures?)
      (bench: bench, aot: false, figures: figures),
  ];
  final families = <String, List<String>>{};
  for (final bench in machine.micro) {
    (families[bench.family] ??= []).add(bench.name);
  }
  List<String> cells(_Build? build) => switch (build) {
    null => const ['-', '-', '-', '-'],
    _Build(:final bench, :final figures) => [
      grouped(figures.ns, 1),
      bench.baseline
          ? 'baseline'
          : switch (speedOf(build)) {
              final speed? => '${grouped(speed, 2)}x',
              null => '-',
            },
      switch (figures.instructions) {
        final instructions? => grouped(instructions),
        null => '-',
      },
      '${grouped(figures.cv * 100, 1)}%',
    ],
  };
  final samples = {
    for (final bench in machine.micro)
      for (final build in buildsOf(bench)) build.figures.samples,
  }.toList()..sort();

  return .fragment([
    div(classes: 'legend', [
      for (final MapEntry(key: id, value: names) in families.entries)
        span([
          i(
            attributes: {
              'style':
                  'background:${sweep.family(id)?.colour ?? 'var(--other)'}',
            },
            const [],
          ),
          .text((names.toSet().toList()..sort()).join(', ')),
        ]),
      const span([
        i(classes: 'aot', []),
        .text('AOT build (hatched), with the VM build under it'),
      ]),
    ]),
    div(classes: 'micro', [
      for (final MapEntry(key: group, value: benches) in byGroup.entries)
        figure([
          figcaption([
            b([.text(group)]),
            .text(' ns a ${benches.first.unit}'),
          ]),
          ?bars(
            [
              for (final bench in benches)
                (
                  name: bench.name,
                  bars: [
                    for (final build in buildsOf(bench))
                      Bar(
                        build.figures.ns,
                        fill: fillOf(build),
                        label: number(build.figures.ns),
                        hint: hintOf(build),
                      ),
                  ],
                ),
            ],
            label:
                '$group: nanoseconds a ${benches.first.unit} by '
                'implementation',
            tick: (tick, _) =>
                grouped(tick, tick == tick.roundToDouble() ? 0 : 1),
            layout: BarLayout.narrow,
          ),
        ]),
    ]),
    details([
      const summary([.text('The figures as a table')]),
      dataTable(
        const [
          ('group', false),
          ('implementation', false),
          ('per', false),
          ('AOT ns', true),
          ('AOT speed', true),
          ('AOT instr', true),
          ('AOT spread', true),
          ('JIT ns', true),
          ('JIT speed', true),
          ('JIT instr', true),
          ('JIT spread', true),
        ],
        [
          for (final MapEntry(key: group, value: benches) in byGroup.entries)
            for (final bench in benches)
              [
                group,
                bench.name,
                bench.unit,
                ...cells(
                  buildsOf(bench).where((build) => build.aot).firstOrNull,
                ),
                ...cells(
                  buildsOf(bench).where((build) => !build.aot).firstOrNull,
                ),
              ],
        ],
      ),
      note('${samples.join(' or ')} samples a benchmark.'),
    ]),
  ]);
}
