import 'package:jaspr/dom.dart' hide Target;
import 'package:jaspr/jaspr.dart';

import '../charts/bars.dart';
import '../charts/ranges.dart';
import '../format.dart';
import '../model.dart';
import 'parts.dart';
import 'tables.dart';

/// The charts of the WebSocket runs of [machine], with a switch between
/// the kinds of message, over the tables of every run.
class WebSockets extends StatefulComponent {
  const WebSockets({
    required this.sweep,
    required this.machine,
    required this.shows,
    super.key,
  });

  final Sweep sweep;
  final Machine machine;

  /// Whether the charts draw the runs of [target], by the switches of the
  /// page, given null for a target the data file does not describe.
  final bool Function(Target? target) shows;

  @override
  State<WebSockets> createState() => _WebSocketsState();
}

class _WebSocketsState extends State<WebSockets> {
  String? _kind;

  @override
  Component build(BuildContext context) {
    final WebSockets(:sweep, :machine) = component;
    if (machine.webSockets.isEmpty) {
      return note('This machine has no WebSocket runs.');
    }
    final kinds = {
      for (final runs in machine.webSockets) ...runs.echo.map(messageKind),
    }.toList();
    final kind = kinds.contains(_kind) ? _kind! : kinds.first;
    final shown = [
      for (final runs in machine.webSockets)
        if (component.shows(machine.target(runs.target))) runs,
    ];
    String colourOf(WebSocketRuns runs) =>
        sweep.family(machine.target(runs.target)?.family ?? '')?.colour ??
        'var(--other)';
    final ran = [
      for (final runs in shown)
        if (runs.echo.where((echo) => messageKind(echo) == kind).firstOrNull
            case final echo?)
          (runs, _Echo(echo)),
    ];
    String details(WebSocketRuns runs, _Echo echo) {
      final ways = machine.target(runs.target)?.ways;
      return [
        '${runs.target}  $kind',
        '${grouped(echo.rate)} messages a second',
        'round trip p50 ${grouped(echo.p50)}   p90 ${grouped(echo.p90)}   '
            'p99 ${grouped(echo.p99)}   slowest ${grouped(echo.slowest)} us',
        [
          '${echo.cores.toStringAsFixed(2)} cores busy',
          if (ways != null)
            '$ways ${ways == 1 ? 'isolate or thread' : 'isolates or threads'}',
        ].join(', '),
        if (echo.errors > 0) '${grouped(echo.errors)} errors',
      ].join('\n');
    }

    final idle = [
      for (final runs in shown)
        if (runs.idle case {'bytes_per_connection': final num bytes})
          (runs, bytes.toDouble()),
    ]..sort((one, other) => one.$2.compareTo(other.$2));
    final idleCount = machine.webSockets
        .map((runs) => runs.idle?['connections'])
        .whereType<int>()
        .firstOrNull;
    final none = note('No target that matches the switches has these figures.');

    return .fragment([
      tabs(
        name: 'Message',
        options: [for (final kind in kinds) (kind, kind)],
        selected: kind,
        onSelect: (kind) => setState(() => _kind = kind),
      ),
      const h3([.text('Messages a second')]),
      bars(
            [
              for (final (runs, echo) in [
                ...ran,
              ]..sort((one, other) => other.$2.rate.compareTo(one.$2.rate)))
                (
                  name: runs.target,
                  bars: [
                    Bar(
                      echo.rate / 1000,
                      fill: colourOf(runs),
                      label: thousands(echo.rate / 1000),
                      hint: details(runs, echo),
                      notes: [
                        if (machine.target(runs.target)?.ways case final ways?
                            when echo.cores < 0.9 * ways)
                          '${echo.cores.toStringAsFixed(2)} of $ways cores',
                      ],
                    ),
                  ],
                ),
            ],
            label: 'Echoed $kind messages a second by target',
            tick: (tick, _) => '${coordinate(tick)}k',
          ) ??
          none,
      const h3([.text('Round trip')]),
      note(
        'The 99th percentile as the dot, the median and the slowest round '
        'trip as the ticks either side, log scale. Sorted by the dot.',
      ),
      ranges([
            for (final (runs, echo) in [
              ...ran,
            ]..sort((one, other) => one.$2.p99.compareTo(other.$2.p99)))
              Range(
                runs.target,
                colour: colourOf(runs),
                low: echo.p50 / 1000,
                middle: echo.p99 / 1000,
                high: echo.slowest / 1000,
                label: '${(echo.p99 / 1000).toStringAsFixed(2)} ms',
                hint: details(runs, echo),
              ),
          ], label: 'Round trip of $kind messages by target') ??
          none,
      const h3([.text('Memory an idle connection')]),
      note(
        'Resident bytes of the server a connection'
        '${idleCount == null ? '' : ', with ${grouped(idleCount)} open'}. '
        'Less is better.',
      ),
      bars(
            [
              for (final (runs, bytes) in idle)
                (
                  name: runs.target,
                  bars: [
                    Bar(
                      bytes / 1024,
                      fill: colourOf(runs),
                      label: '${(bytes / 1024).toStringAsFixed(1)} KiB',
                      hint: [
                        runs.target,
                        '${grouped(bytes)} resident bytes a connection',
                        '${_whole(runs.idle!['alive'])} of '
                            '${_whole(runs.idle!['connections'])} idle '
                            'connections alive',
                      ].join('\n'),
                    ),
                  ],
                ),
            ],
            label: 'Resident memory an idle WebSocket connection by target',
            tick: (tick, _) => '${coordinate(tick)} KiB',
          ) ??
          none,
      webSocketTables(sweep, machine),
    ]);
  }
}

String _whole(Object? value) => value is num ? grouped(value) : '-';

/// The figures of one echo run that the charts draw.
extension type _Echo(Map<String, Object?> run) {
  double _number(String key) => (run[key] as num? ?? 0).toDouble();

  double get rate => _number('rate');
  double get p50 => _number('p50_us');
  double get p90 => _number('p90_us');
  double get p99 => _number('p99_us');
  double get slowest => _number('max_us');
  double get cores => _number('server_cores');
  int get errors => (run['errors'] as num? ?? 0).toInt();
}
