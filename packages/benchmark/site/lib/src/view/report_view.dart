import 'package:jaspr/dom.dart' hide Target;
import 'package:jaspr/jaspr.dart';

import '../charts/bar_chart.dart';
import '../charts/delta_chart.dart';
import '../charts/latency_chart.dart';
import '../charts/svg.dart';
import '../figures.dart';
import '../model.dart';
import 'distribution.dart';
import 'kernel_step.dart';
import 'measurement_table.dart';
import 'method.dart';
import 'micro.dart';
import 'parts.dart';
import 'tables.dart';
import 'web_sockets.dart';

/// The report of a sweep: every chart and table of one machine at a
/// time, under the switches of the page.
class ReportView extends StatefulComponent {
  const ReportView(this.sweep, {this.rowLimit, super.key});

  final Sweep sweep;

  /// How many rows the table of every measurement renders at most, or
  /// null for every row.
  final int? rowLimit;

  @override
  State<ReportView> createState() => _ReportViewState();
}

class _ReportViewState extends State<ReportView> {
  late var _machine = component.sweep.machines.first.id;
  var _tls = false;

  /// The count of isolates or threads to show, or null for every target.
  int? _ways;

  /// The route of the latency and the instruction charts.
  var _route = 'headers';
  var _percentiles = false;

  /// The route of the chart and the latency graph of the routes that wait
  /// or read a body.
  var _waitRoute = 'async';

  /// The table of every measurement of a machine by its id. A switch
  /// that leaves the machine alone then leaves the rows of the table
  /// alone too.
  final _tables = <String, Component>{};

  @override
  void didUpdateComponent(ReportView oldComponent) {
    super.didUpdateComponent(oldComponent);
    _tables.clear();
  }

  /// Each target named with [suffix] beside the target named without it.
  List<(TargetFigures, TargetFigures)> _pairs(
    List<TargetFigures> all,
    String suffix,
    bool Function(Target target) wanted,
  ) {
    final byName = {for (final f in all) f.name: f};
    return [
      for (final f in all)
        if (wanted(f.target) && f.name.endsWith(suffix))
          if (byName[f.name.substring(0, f.name.length - suffix.length)]
              case final plain?
              when _ways == null || plain.target.ways == _ways)
            (plain, f),
    ];
  }

  @override
  Component build(BuildContext context) {
    final sweep = component.sweep;
    final machine = sweep.machine(_machine);
    final connections = machine.setup.connections;
    final all = figuresOf(machine);
    final counts = {for (final f in all) f.target.ways}.toList()..sort();
    final hasTls = all.any((f) => f.target.tls);
    final tls = _tls && hasTls;
    final ways = counts.contains(_ways) ? _ways : null;
    bool shows(Target target) =>
        target.tls == tls && (ways == null || target.ways == ways);
    final shown = [
      for (final f in all)
        if (shows(f.target)) f,
    ];
    // The chart of a panel, or a line in its place when no target that
    // the switches leave has its figures.
    List<Component> chartOf(Component? chart) => [
      chart ?? note('No target that matches the switches has these figures.'),
    ];
    final waiting = [
      for (final f in figuresOf(machine, pass: 'async'))
        if (ways == null || f.target.ways == ways) f,
    ];
    final waitRoutes = {
      for (final f in figuresOf(machine, pass: 'async')) ...f.routes.keys,
    }.toList();
    final waitRoute = waitRoutes.isEmpty || waitRoutes.contains(_waitRoute)
        ? _waitRoute
        : waitRoutes.first;
    final families = [...sweep.families]
      ..sort(
        (one, other) => (one.palette ?? sweep.families.length).compareTo(
          other.palette ?? sweep.families.length,
        ),
      );

    return main_([
      chartDefinitions(sweep.families),
      header([
        h1([.text(sweep.title)]),
        p([.text(lede(machine))]),
        if (sweep.note case final note?) p([.text(note)]),
      ]),
      div(classes: 'legend', [
        for (final family in families)
          span([
            i(attributes: {'style': 'background:${family.colour}'}, const []),
            .text(family.label),
          ]),
        if (all.any((f) => f.target.aot))
          const span([i(classes: 'aot', []), .text('AOT build (hatched)')]),
        const span([
          i(classes: 'taper', []),
          .text(
            'tapered end: one standard deviation of the closed-loop runs '
            'either side of the mean',
          ),
        ]),
        const span([
          i(classes: 'notchkey', []),
          .text(
            'notch: what the open-loop run at the saturation rate '
            'delivered. It is never more, and a figure is printed when it '
            'fell over 10% short',
          ),
        ]),
      ]),
      if (sweep.machines.length > 1)
        tabs(
          name: 'Machine',
          options: [for (final m in sweep.machines) (m.id, m.label)],
          selected: machine.id,
          onSelect: (id) => setState(() => _machine = id),
        ),
      if (hasTls)
        tabs(
          name: 'Transport',
          options: const [(false, 'HTTP'), (true, 'HTTPS (TLS 1.3)')],
          selected: tls,
          onSelect: (tls) => setState(() => _tls = tls),
        ),
      tabs<int?>(
        name: 'Isolate count filter',
        options: [
          (null, 'All targets'),
          for (final count in counts)
            (
              count,
              switch (count) {
                1 => 'One isolate or thread',
                2 => 'Two',
                4 => 'Four',
                8 => 'Eight',
                _ => '$count',
              },
            ),
        ],
        selected: ways,
        onSelect: (ways) => setState(() => _ways = ways),
      ),
      panel(
        'Plaintext',
        id: 'plaintext',
        sub:
            'GET /plaintext, 13-byte body, no request headers to parse. '
            'Sorted by this route.',
        children: chartOf(barChart(sweep, shown, route: 'plaintext')),
      ),
      panel(
        'Headers',
        id: 'headers',
        sub:
            'GET /headers, parses and re-emits a set of typed request '
            'headers. Sorted by this route.',
        children: chartOf(barChart(sweep, shown, route: 'headers')),
      ),
      panel(
        'Browser',
        id: 'browser',
        sub:
            'GET /browser, a browser-like request with cookies, '
            'Accept-Language and Sec-Fetch headers. Sorted by this route.',
        children: chartOf(barChart(sweep, shown, route: 'browser')),
      ),
      tabs(
        name: 'Latency route',
        lead: 'Latency and instructions on',
        options: [for (final route in getRoutes) (route, route)],
        selected: _route,
        onSelect: (route) => setState(() => _route = route),
      ),
      tabs(
        name: 'Latency format',
        lead: 'Show latency as',
        options: const [
          (false, 'every request, as a distribution'),
          (true, 'chosen percentiles'),
        ],
        selected: _percentiles,
        onSelect: (percentiles) => setState(() => _percentiles = percentiles),
      ),
      if (!_percentiles)
        panel(
          'Latency distribution',
          id: 'distribution',
          sub:
              'Every request of a run, not chosen percentiles. Each line is '
              'one target at one offered rate, a share of its own saturation '
              'rate, sent in open loop. Up is slower, on a log scale. Left to '
              'right runs from the fastest request, past the median at 50%, '
              'to the slowest request at the end of the line. At 99.9% a '
              'line shows the latency that 999 requests in 1,000 stayed '
              'under. A flat line answers every request alike, and a line '
              'that climbs early queues. Dashed lines are AOT. The '
              'histograms of the rounds are merged. Rest the pointer on a '
              'name to light its line, and click a name or a line to keep it '
              'lit. The route follows the switch above.',
          children: [
            Distribution(
              key: ValueKey('${machine.id} http'),
              sweep: sweep,
              machine: machine,
              pass: 'http',
              route: _route,
              shows: (run) => switch (machine.target(run.target)) {
                final target? => shows(target),
                null => false,
              },
            ),
          ],
        )
      else ...[
        panel(
          'p99 latency under load',
          id: 'latency-under-load',
          sub:
              'Each row runs from p99 at 50 percent of the saturation rate '
              '(hollow) through 75 (filled) to 95 percent (ringed), offered '
              'in open loop, on a log scale. A flat row serves close to its '
              'peak without queueing, and a long one is queueing on the way '
              'there. Sorted by p99 at 75 percent.',
          children: chartOf(
            latencyChart(
              sweep,
              shown,
              route: _route,
              kind: LatencyKind.underLoad,
            ),
          ),
        ),
        panel(
          'Latency at 75 percent of saturation',
          id: 'latency-at-75',
          sub:
              'The sustainable point on every target, free of ceiling '
              'effects: p99 as the dot, p50 and p99.9 as the ticks either '
              'side, log scale. Sorted by p99.',
          children: chartOf(
            latencyChart(
              sweep,
              shown,
              route: _route,
              kind: LatencyKind.atThreeQuarters,
            ),
          ),
        ),
      ],
      if (all.any((f) => f['plaintext']?.cores != null))
        panel(
          'Cores busy at saturation',
          id: 'cores',
          sub:
              'CPU time of the server process over the plaintext run divided '
              'by its wall time. Sorted by cores.',
          children: chartOf(
            barChart(sweep, shown, route: 'plaintext', kind: BarKind.cores),
          ),
        ),
      if (all.any((f) => f['plaintext']?.instructions != null))
        panel(
          'Instructions per request',
          id: 'instructions',
          sub:
              'Instructions the server process retired per request on the '
              'route the latency switch picks, from the hardware counters, '
              'over the closed-loop runs. The taper is one standard '
              'deviation either side. Unlike rates and cores, the count '
              'barely depends on what else the machine does. Sorted by '
              'count, fewest first.',
          children: chartOf(
            barChart(sweep, shown, route: _route, kind: BarKind.instructions),
          ),
        ),
      if (tls)
        panel(
          'TLS cost',
          id: 'tls',
          sub:
              'Change in rps when the same server serves HTTPS instead of '
              'HTTP. The load tool holds the '
              '${connections == null ? '' : '$connections '}connections '
              'open, so this is per-request record cost, not handshakes.',
          children: chartOf(
            deltaChart(
              _pairs(all, '-tls', (target) => target.tls),
              title: 'HTTPS change versus HTTP per target and route',
              limit: 60,
            ),
          ),
        ),
      if (!tls && shown.any((f) => f.target.aot))
        panel(
          'AOT versus JIT',
          id: 'aot',
          sub:
              'Change in rps when the same server runs as an AOT build '
              'instead of under the JIT. Positive means AOT is faster.',
          children: chartOf(
            deltaChart(
              _pairs(all, '-aot', (target) => target.aot && !target.tls),
              title: 'AOT change versus JIT per target and route',
              limit: 30,
            ),
          ),
        ),
      panel(
        'Routes that wait or read a body',
        id: 'wait-routes',
        sub:
            'Requests a second at saturation, the mean of the rounds, on '
            'the routes whose handlers wait or read a body, with /plaintext '
            'on the same server beside them. /async gives the plaintext '
            'answer from an async handler. /timer waits on a timer of one '
            'millisecond, on 4,096 connections. /db runs SELECT 1 on a pool '
            'against a database on the load side of the network. '
            '/read-string reads a JSON document as a string and decodes it. '
            '/upload reads a body of 100 KiB chunk by chunk. All but /timer '
            'run on ${connections ?? 'the same'} connections. The bars, '
            'their tapered ends and their notches read as in the charts at '
            'the top. A bar marked unfilled left the server under 97 '
            "percent of its isolates, so its rate is the load's. The route "
            'switch also sets the latency graph below.',
        children: [
          if (waitRoutes.isEmpty)
            note('This machine has no runs on these routes.')
          else ...[
            tabs(
              name: 'Route',
              options: [
                for (final route in waitRoutes)
                  (route, '/${route.split('@').first}'),
              ],
              selected: waitRoute,
              onSelect: (route) => setState(() => _waitRoute = route),
            ),
            ...chartOf(
              barChart(sweep, waiting, route: waitRoute, unfilled: true),
            ),
            details([
              const summary([.text('The figures as a table')]),
              waitRoutesTable(sweep, machine),
            ]),
          ],
        ],
      ),
      panel(
        'Latency distribution, routes that wait or read a body',
        id: 'wait-distribution',
        sub:
            'The same graph for the routes of the table above. Each line is '
            'one target at one offered rate, a share of its own saturation '
            'rate, sent in open loop. Dashed lines are AOT. The histograms '
            'of the rounds are merged.',
        children: [
          Distribution(
            key: ValueKey('${machine.id} async'),
            sweep: sweep,
            machine: machine,
            pass: 'async',
            route: waitRoute,
            onRoute: (route) => setState(() => _waitRoute = route),
            shows: (run) =>
                ways == null ||
                (run.ways ?? machine.target(run.target)?.ways) == ways,
          ),
        ],
      ),
      panel(
        'WebSocket echo',
        id: 'web-sockets',
        sub:
            'Messages a second. Echo over open connections, each connection '
            'sending its next message when the echo arrives, then idle '
            'connections and the resident bytes of the server a connection. '
            "One run a target. Where the cores are well under a server's "
            'isolates, the connections do not fill it. The rate is then the '
            'connections over the round-trip time, so it shows latency, not '
            'capacity. A bar names the cores when they are under 90 percent '
            'of the isolates. These runs open no counters. The transport '
            'switch at the top picks ws or wss.',
        children: [
          WebSockets(
            sweep: sweep,
            machine: machine,
            shows: (target) => target == null ? ways == null : shows(target),
          ),
        ],
      ),
      panel(
        'Kernel time a request',
        id: 'kernel',
        sub:
            'One server at a time, one isolate or thread, under a closed '
            "loop. The step splits a request's CPU time and counts its "
            'system calls. In the first two charts the full part of a bar '
            'is user mode and the pale part is kernel mode, and the figure '
            "is their sum. User and system time are the server's own, and "
            'their sum is what bounds the rate. The NAPI threads run the '
            'receive side of the veth pair on CPUs of their own, so their '
            'time is left out of the bars. The instructions do count them. '
            'The charts after those stack the same figures by thread, by '
            'library and by system call, the kinds in the legend over each '
            'chart, and a pointer on a part names what it holds. Other '
            'takes what a list leaves of its total. perf can count more '
            'calls than it names, as on the dart:io servers. strace names '
            'them all but slows the server it traces. Less is better in '
            'every chart.',
        children: [KernelStep(sweep: sweep, machine: machine)],
      ),
      panel(
        'Micro benchmarks',
        id: 'micro',
        sub:
            'The micro benchmarks of the repository, run by bench_press on '
            'one pinned CPU after the load runs, compiled ahead of time and '
            'on the VM. No socket is involved. dispatch pushes a thousand '
            'requests through RelicServer in process, to a handler that '
            'answers at once and to one that answers through a Future. The '
            'lookup and add groups run a thousand routes, static or with two '
            "parameters, through Relic's router, routingkit and spanner. "
            "The headers groups read three headers or all of a browser's "
            'request head from a map store, which relic_io fills, and from a '
            'byte store, which relic_native produces. A bar is the mean time '
            'of one request, lookup or route in nanoseconds, so less is '
            'better, and each group has a scale of its own. In the table, '
            "speed is the baseline's time over the row's, so a figure above "
            '1 is faster than the baseline, instr is the mean of the '
            'user-mode instructions and spread is the standard deviation '
            'over the mean.',
        children: [microBenchmarks(sweep, machine)],
      ),
      panel(
        'Every measurement',
        id: 'measurements',
        sub:
            'Each row is one run: a target on a route at one offered rate, '
            'with every figure the load tool and the counters gave. '
            'Latencies are in ms. k instr and k cycles are thousands a '
            "request on the servers' CPUs, and the kernel columns are the "
            'part spent in kernel mode. A * marks an offered rate that is a '
            'share of a saturation rate which left the server unfilled. The '
            'closed-loop runs and their spread stand on the 100% rows. '
            'Click a column to sort by it.',
        children: [
          _tables[machine.id] ??= MeasurementTable(
            machine,
            limit: component.rowLimit,
            key: ValueKey('${machine.id} measurements'),
          ),
        ],
      ),
      method(sweep, machine),
      details([
        const summary([.text('All numbers as a table')]),
        summaryTable(all),
      ]),
    ]);
  }
}
