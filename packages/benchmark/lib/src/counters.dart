import 'dart:io';

import 'package:bench_press/bench_press.dart';

/// The instructions and cycles a server spent per request over a run.
final class CounterUse {
  /// Instructions retired per request, in the modes [modes] names.
  final double instructions;

  /// CPU cycles per request, in the modes [modes] names.
  final double cycles;

  /// The instructions of [instructions] retired in kernel mode, or null where
  /// the platform does not count kernel mode apart.
  final double? kernelInstructions;

  /// The cycles of [cycles] spent in kernel mode, as [kernelInstructions].
  final double? kernelCycles;

  /// `user+kernel`, or `user` where the process may not count kernel mode.
  final String modes;

  /// What was counted: `threads`, the threads of the server process, or
  /// `cpus`, the CPUs the server is pinned to with all that ran there.
  final String scope;

  CounterUse({
    required this.instructions,
    required this.cycles,
    required this.kernelInstructions,
    required this.kernelCycles,
    required this.modes,
    required this.scope,
  });

  Map<String, Object> toJson() => {
    'instructionsPerRequest': instructions,
    'cyclesPerRequest': cycles,
    'kernelInstructionsPerRequest': ?kernelInstructions,
    'kernelCyclesPerRequest': ?kernelCycles,
    'counterModes': modes,
    'counterScope': scope,
  };
}

/// The CPUs of [list], which names them as `taskset -c` does: numbers and
/// ranges with a dash, separated by commas.
List<int> parseCpuList(String list) {
  final cpus = <int>{};
  for (final part in list.split(',')) {
    final ends = part.split('-');
    final first = int.tryParse(ends.first);
    final last = int.tryParse(ends.last);
    if (ends.length > 2 || first == null || last == null || last < first) {
      throw FormatException('Not a list of CPUs: $list');
    }
    for (var cpu = first; cpu <= last; cpu++) {
      cpus.add(cpu);
    }
  }
  return cpus.toList();
}

/// The hardware counters of a server over a run: instructions retired and
/// CPU cycles, through bench_press's [PerfCounters].
///
/// [open] counts every thread of a set of processes. macOS counts user and
/// kernel mode together. Linux counts them apart, kernel mode only with
/// `kernel.perf_event_paranoid` at 1 or below. On Linux the kernel saves and
/// restores the counters of a thread at each of its sleeps and wakes, and
/// charges the thread for it. A server that sleeps often serves fewer
/// requests while it is counted, a fifth fewer for relic_native with four
/// isolates on an Arm guest.
///
/// [openCpus] counts a set of CPUs with all that runs there, which costs the
/// server nothing. The counts are the server's when it is pinned to those
/// CPUs and nothing else is. It is Linux only and takes
/// `kernel.perf_event_paranoid` at 0 or below.
final class CounterMeter {
  final PerfCounters _counters;
  final String _scope;
  CounterReading? _start;

  CounterMeter._(this._counters, this._scope);

  /// A meter on [pids], or null where the machine gives no counters, after
  /// writing the reason to stderr.
  static CounterMeter? open(List<int> pids) {
    final counters = PerfCounters.open(
      pids: pids,
      kernel: true,
      onUnavailable: (reason) =>
          stderr.writeln('  no hardware counters: $reason'),
    );
    return counters == null ? null : CounterMeter._(counters, 'threads');
  }

  /// A meter on [cpus] as a whole, or null where the machine gives no such
  /// counters, after writing the reason to stderr.
  static CounterMeter? openCpus(List<int> cpus) {
    final counters = PerfCounters.openCpus(
      cpus,
      kernel: true,
      onUnavailable: (reason) =>
          stderr.writeln('  no hardware counters of CPUs $cpus: $reason'),
    );
    return counters == null ? null : CounterMeter._(counters, 'cpus');
  }

  void begin() => _start = _counters.read();

  /// What the counted threads or CPUs spent per request since [begin], or
  /// null when [requests] is zero.
  CounterUse? end(int requests) {
    final start = _start;
    if (start == null || requests <= 0) return null;
    final stop = _counters.read();
    final kernelInstructions = _delta(
      start.kernelInstructions,
      stop.kernelInstructions,
    );
    final kernelCycles = _delta(start.kernelCycles, stop.kernelCycles);
    return CounterUse(
      instructions:
          (stop.instructions - start.instructions + (kernelInstructions ?? 0)) /
          requests,
      cycles: (stop.cycles - start.cycles + (kernelCycles ?? 0)) / requests,
      kernelInstructions: kernelInstructions == null
          ? null
          : kernelInstructions / requests,
      kernelCycles: kernelCycles == null ? null : kernelCycles / requests,
      modes: kernelInstructions == null ? _counters.modes : 'user+kernel',
      scope: _scope,
    );
  }

  static int? _delta(int? start, int? stop) =>
      start == null || stop == null ? null : stop - start;

  void close() => _counters.close();
}

/// The mean of [samples] and their coefficient of variation, the standard
/// deviation over the mean, by bench_press's [BenchmarkMetrics].
({double mean, double cv}) spread(List<double> samples) {
  final metrics = BenchmarkMetrics.fromSamples(samples);
  return (mean: metrics.meanNs, cv: metrics.cv);
}
