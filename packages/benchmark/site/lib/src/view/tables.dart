import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../figures.dart';
import '../format.dart';
import '../model.dart';
import 'parts.dart';

/// A figure of a WebSocket run: a count whole, a fraction with three
/// decimals under a hundred and one above.
String _figure(Object? value) => switch (value) {
  null => '-',
  final int count => grouped(count),
  final double fraction => grouped(fraction, fraction < 100 ? 3 : 1),
  _ => '$value',
};

/// Compares two target names of [machine] for the order of a table:
/// plain HTTP first, then by family, by isolates and by name.
int Function(String, String) _tableOrder(Sweep sweep, Machine machine) {
  List<int> rank(String name) {
    final target = machine.target(name);
    return [
      target?.tls ?? false ? 1 : 0,
      sweep.family(target?.family ?? '')?.palette ?? sweep.families.length,
      target?.ways ?? 0,
    ];
  }

  return (one, other) {
    final (ranks, otherRanks) = (rank(one), rank(other));
    for (final (index, value) in ranks.indexed) {
      if (value != otherRanks[index]) return value - otherRanks[index];
    }
    return one.compareTo(other);
  };
}

/// The saturation rate of every target of [machine] on the routes that
/// wait or read a body, with the cores it kept busy on /plaintext.
Component waitRoutesTable(Sweep sweep, Machine machine) {
  final order = _tableOrder(sweep, machine);
  final figures = figuresOf(machine, pass: 'async')
    ..sort((one, other) => order(one.name, other.name));
  if (figures.isEmpty) {
    return note('This machine has no runs on these routes.');
  }
  final routes = {for (final f in figures) ...f.routes.keys};
  Measurement? saturation(TargetFigures f, String route) =>
      f[route]?.byLoad[1.0];
  final starred = figures.any(
    (f) => routes.any((route) => saturation(f, route)?.filled == false),
  );
  return .fragment([
    dataTable(
      [
        ('target', false),
        for (final route in routes) ('/${route.split('@').first}', true),
        ('cores, /plaintext', true),
      ],
      [
        for (final f in figures)
          [
            f.name,
            for (final route in routes)
              switch (saturation(f, route)) {
                Measurement(:final offeredRps?, :final filled) =>
                  '${grouped(offeredRps)}${filled == false ? '*' : ''}',
                _ => '-',
              },
            f['plaintext']?.cores?.toStringAsFixed(2) ?? '-',
          ],
      ],
    ),
    if (starred)
      note(
        '* The closed loop left the server unfilled, so the rate is the '
        "load's.",
      ),
  ]);
}

/// The kind of the messages of an echo run, as in `64 B text`.
String messageKind(Map<String, Object?> echo) =>
    '${echo['size']} B ${echo['binary'] == true ? 'binary' : 'text'}';

/// The WebSocket runs of [machine]: a row a target with the rate and the
/// 99th percentile of each kind of message, and every figure of the runs,
/// each table folded.
Component webSocketTables(Sweep sweep, Machine machine) {
  final order = _tableOrder(sweep, machine);
  final runs = [...machine.webSockets]
    ..sort((one, other) => order(one.target, other.target));
  if (runs.isEmpty) return note('This machine has no WebSocket runs.');
  final kinds = {
    for (final target in runs)
      for (final echo in target.echo) messageKind(echo),
  };
  Map<String, Object?>? echoOf(WebSocketRuns target, String wanted) {
    for (final echo in target.echo) {
      if (messageKind(echo) == wanted) return echo;
    }
    return null;
  }

  const echoKeys = [
    'connections',
    'opened',
    'seconds',
    'round_trips',
    'rate',
    'p50_us',
    'p90_us',
    'p99_us',
    'max_us',
    'server_cores',
    'server_rss_kib',
    'errors',
  ];
  const idleKeys = [
    'connections',
    'opened',
    'alive',
    'connect_seconds',
    'rss_before_kib',
    'rss_after_kib',
    'bytes_per_connection',
  ];
  String title(String key) => key.replaceAll('_', ' ');
  String whole(Object? value) => value is num ? grouped(value) : '-';
  return .fragment([
    details([
      const summary([.text('The figures as a table')]),
      dataTable(
        [
          ('target', false),
          for (final kind in kinds) ...[(kind, true), ('p99 us', true)],
          ('cores, ${kinds.first}', true),
          ('idle alive', true),
          ('idle, bytes a connection', true),
        ],
        [
          for (final target in runs)
            [
              target.target,
              for (final kind in kinds) ...[
                whole(echoOf(target, kind)?['rate']),
                whole(echoOf(target, kind)?['p99_us']),
              ],
              switch (echoOf(target, kinds.first)?['server_cores']) {
                final num cores => cores.toStringAsFixed(2),
                _ => '-',
              },
              whole(target.idle?['alive']),
              whole(target.idle?['bytes_per_connection']),
            ],
        ],
      ),
    ]),
    details([
      const summary([.text('Every figure of these runs')]),
      const h3([.text('Echo')]),
      dataTable(
        [
          ('target', false),
          ('message', false),
          for (final key in echoKeys) (title(key), true),
        ],
        [
          for (final target in runs)
            for (final echo in target.echo)
              [
                target.target,
                messageKind(echo),
                for (final key in echoKeys) _figure(echo[key]),
              ],
        ],
      ),
      const h3([.text('Idle connections')]),
      dataTable(
        [('target', false), for (final key in idleKeys) (title(key), true)],
        [
          for (final target in runs)
            if (target.idle case final idle?)
              [target.target, for (final key in idleKeys) _figure(idle[key])],
        ],
      ),
    ]),
  ]);
}

/// The table of the kernel step of [machine] titled [title], as its
/// cells by server, route and column.
Map<(String, String), Map<String, String>> kernelCells(
  Machine machine,
  String title,
) => {
  for (final table in machine.kernel)
    if (table.title == title)
      for (final row in table.rows)
        if (row.length > 1)
          (row[0], row[1]): {
            for (final (index, cell) in row.indexed)
              if (index < table.head.length) table.head[index]: cell,
          },
};

/// The kernel step of [machine]: a row a server and route joined from
/// the tables of the step, and every table, each folded.
Component kernelTables(Machine machine) {
  if (machine.kernel.isEmpty) return note('This machine has no kernel step.');
  final time = kernelCells(machine, 'User and system time');
  final counts = kernelCells(machine, 'Instructions and cycles');
  final calls = kernelCells(machine, 'System calls per request, perf');
  final routes = {for (final (_, route) in time.keys) route};
  return .fragment([
    if (time.isNotEmpty)
      details([
        const summary([.text('The figures as a table')]),
        note(
          'A request by server and route, from the tables below. User and '
          "system time are the server's own, and their sum is what bounds the "
          'rate. The NAPI threads run the receive side of the veth pair on '
          'CPUs of their own.',
        ),
        dataTable(
          const [
            ('server', false),
            ('route', false),
            ('requests/s', true),
            ('user us', true),
            ('system us', true),
            ('NAPI us', true),
            ('user, k instructions', true),
            ('kernel, k instructions', true),
            ('system calls', true),
          ],
          [
            for (final route in routes)
              for (final MapEntry(:key, value: row) in time.entries)
                if (key.$2 == route)
                  [
                    key.$1,
                    route,
                    row['requests/s'] ?? '-',
                    row['user us'] ?? '-',
                    row['system us'] ?? '-',
                    row['NAPI us'] ?? '-',
                    counts[key]?['instructions user'] ?? '-',
                    counts[key]?['instructions kernel'] ?? '-',
                    calls[key]?['calls per request'] ?? '-',
                  ],
          ],
        ),
      ]),
    const h3([.text('Tables')]),
    for (final table in machine.kernel)
      details([
        summary([.text(table.title)]),
        for (final paragraph in table.notes) note(paragraph),
        dataTable([
          for (final (index, title) in table.head.indexed)
            (title, index < table.right.length && table.right[index]),
        ], table.rows),
      ]),
  ]);
}

/// The figures of the bar charts as a table, a row a target of
/// [figures].
Component summaryTable(List<TargetFigures> figures) {
  String k(double? value) => value == null ? '-' : value.toStringAsFixed(1);
  String each(TargetFigures f, String Function(RouteFigures?) cell) =>
      getRoutes.map((route) => cell(f[route])).join(' / ');
  return dataTable(
    const [
      ('target', false),
      ('what runs', false),
      ('mode', false),
      ('transport', false),
      ('plaintext', true),
      ('headers', true),
      ('browser', true),
      ('deviation', true),
      ('cores', true),
      ('k instr', true),
      ('rounds apart', true),
      ('open loop', true),
    ],
    [
      for (final f in figures)
        [
          f.name,
          f.target.what,
          f.target.mode,
          f.target.tls ? 'https' : 'http',
          for (final route in getRoutes) k(f[route]?.rate),
          each(f, (on) => k(on?.deviation)),
          each(f, (on) => on?.cores?.toStringAsFixed(2) ?? '-'),
          each(f, (on) => k(on?.instructions)),
          each(
            f,
            (on) => switch (on?.roundSpread) {
              final spread? => percent(spread),
              null => '-',
            },
          ),
          each(f, (on) => k(on?.delivered(1.0))),
        ],
    ],
  );
}
