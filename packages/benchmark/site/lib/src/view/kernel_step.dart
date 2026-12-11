import 'package:jaspr/dom.dart' hide Target;
import 'package:jaspr/jaspr.dart';

import '../charts/bars.dart';
import '../format.dart';
import '../model.dart';
import 'parts.dart';
import 'tables.dart';

/// The number in a cell of a kernel table, or null for a dash.
double? _number(String? cell) =>
    double.tryParse(cell?.replaceAll(',', '').replaceAll('%', '') ?? '');

final _listedItem = RegExp(r'^(.+) (-?[0-9.]+)$');

/// The named figures of a cell that lists them, as in `write 2.13, read
/// 1.12`.
List<(String, double)> _listed(String? cell) => [
  for (final item in cell?.split(', ') ?? const <String>[])
    if (_listedItem.firstMatch(item) case final match?)
      (match[1]!, double.parse(match[2]!)),
];

/// The kinds a breakdown sorts the names of its figures into, in the
/// order of their colours, each with a test of the names it takes. A
/// name that no kind takes is other.
typedef _Kinds = List<(String kind, bool Function(String name) takes)>;

final _Kinds _libraries = [
  (
    'compiled code',
    (name) => name.startsWith('Dart ') || name.startsWith('relic_baseline_'),
  ),
  ('Dart VM', (name) => name == 'dartvm'),
  ('relic_native', (name) => name == 'librelic_native.so'),
  ('libc', (name) => name.startsWith('libc.')),
  ('kernel', (name) => name == '[kernel.kallsyms]'),
];

final _Kinds _threads = [
  ('Dart workers', (name) => name == 'DartWorker'),
  ('dart:io event handler', (name) => name == 'dart:io EventHa'),
  ('baseline threads', (name) => name.startsWith('relic_baseline')),
  ('NAPI threads', (name) => name.startsWith('napi/')),
];

final _Kinds _calls = [
  ('send', const {'write', 'writev', 'sendto', 'sendmsg', 'sendmmsg'}.contains),
  (
    'receive',
    const {'read', 'readv', 'recvfrom', 'recvmsg', 'recvmmsg'}.contains,
  ),
  (
    'wait for events',
    const {
      'epoll_wait',
      'epoll_pwait',
      'epoll_pwait2',
      'poll',
      'ppoll',
      'io_uring_enter',
    }.contains,
  ),
  ('ioctl', (name) => name == 'ioctl'),
  ('futex', (name) => name == 'futex'),
  ('rt_sigprocmask', (name) => name == 'rt_sigprocmask'),
];

/// The name of the kind at [index] of [kinds], other past their end.
String _kindName(_Kinds kinds, int index) =>
    index < kinds.length ? kinds[index].$1 : 'other';

/// The colour of the kind at [index] of [kinds], other past their end.
String _kindFill(_Kinds kinds, int index) =>
    index < kinds.length ? 'var(--part-${index + 1})' : 'var(--other)';

/// The figures of one kind in the breakdown of a server: the index of
/// the kind, its names with their figures and their sum.
typedef _Group = ({int kind, List<(String, double)> members, double sum});

/// [items] sorted into [kinds], a group a kind in their order and other
/// last. Other also takes what [items] leave of [total] when that is over
/// a hundredth of it. A figure of zero or less is left out, and without
/// a figure above zero there are no groups.
List<_Group> _groups(
  _Kinds kinds,
  List<(String, double)> items,
  double? total,
) {
  final members = [
    for (var at = 0; at <= kinds.length; at++) <(String, double)>[],
  ];
  var listed = 0.0;
  for (final (name, value) in items) {
    if (value <= 0) continue;
    final index = kinds.indexWhere((kind) => kind.$2(name));
    members[index < 0 ? kinds.length : index].add((name, value));
    listed += value;
  }
  if (listed == 0) return const [];
  if (total != null && total - listed > total / 100) {
    members.last.add(('unnamed', total - listed));
  }
  return [
    for (final (kind, of) in members.indexed)
      if (of.isNotEmpty)
        (
          kind: kind,
          members: of,
          sum: of.fold(0.0, (sum, item) => sum + item.$2),
        ),
  ];
}

/// The legend of the kinds of [kinds] at the indexes of [drawn], each
/// with the names it took when they are other than its own.
Component _legend(_Kinds kinds, Map<int, Set<String>> drawn) =>
    div(classes: 'legend', [
      for (final kind in drawn.keys.toList()..sort())
        span([
          i(
            attributes: {'style': 'background:${_kindFill(kinds, kind)}'},
            const [],
          ),
          .text(switch ((_kindName(kinds, kind), drawn[kind]!)) {
            (final name, final names)
                when names.length == 1 && names.single == name =>
              name,
            (final name, final names) =>
              '$name: ${(names.toList()..sort()).join(', ')}',
          }),
        ]),
    ]);

/// A bar of a breakdown chart: the note after its figure, the row of the
/// kernel table it comes from, the column that lists its figures and the
/// total they make up.
typedef _Source = (
  String? note,
  Map<String, String> cells,
  String column,
  double? total,
);

/// One server on one route of the kernel step, joined from its tables.
final class _Server {
  final String name;
  final Map<String, String> time;
  final Map<String, String> counts;
  final Map<String, String> calls;
  final Map<String, String> strace;
  final Map<String, String> userLibraries;
  final Map<String, String> cycleLibraries;

  _Server(
    this.name,
    this.time,
    this.counts,
    this.calls,
    this.strace,
    this.userLibraries,
    this.cycleLibraries,
  );

  double? get user => _number(time['user us']);
  double? get system => _number(time['system us']);
  double? get napi => _number(time['NAPI us']);
  double? get userInstructions => _number(counts['instructions user']);
  double? get kernelInstructions => _number(counts['instructions kernel']);
  double? get userCycles => _number(counts['cycles user']);
  double? get kernelCycles => _number(counts['cycles kernel']);
  double? get systemCalls => _number(calls['calls per request']);
}

/// The charts of the kernel step of [machine], with a switch between its
/// routes, over the tables of the step.
class KernelStep extends StatefulComponent {
  const KernelStep({required this.sweep, required this.machine, super.key});

  final Sweep sweep;
  final Machine machine;

  @override
  State<KernelStep> createState() => _KernelStepState();
}

class _KernelStepState extends State<KernelStep> {
  String? _route;

  @override
  Component build(BuildContext context) {
    final KernelStep(:sweep, :machine) = component;
    final time = kernelCells(machine, 'User and system time');
    if (time.isEmpty) return kernelTables(machine);
    final counts = kernelCells(machine, 'Instructions and cycles');
    final calls = kernelCells(machine, 'System calls per request, perf');
    final strace = kernelCells(machine, 'System calls per request, strace');
    final userLibraries = kernelCells(machine, 'User instructions by library');
    final cycleLibraries = kernelCells(
      machine,
      'Cycles by library, user and kernel',
    );
    final routes = {for (final (_, route) in time.keys) route}.toList();
    final route = routes.contains(_route) ? _route! : routes.first;
    final servers = [
      for (final MapEntry(:key, :value) in time.entries)
        if (key.$2 == route)
          _Server(
            key.$1,
            value,
            counts[key] ?? const {},
            calls[key] ?? const {},
            strace[key] ?? const {},
            userLibraries[key] ?? const {},
            cycleLibraries[key] ?? const {},
          ),
    ];
    String fillOf(_Server server) {
      final target = machine.target(server.name);
      final family = sweep.family(target?.family ?? '');
      return target?.aot ?? false
          ? 'url(#${family?.hatch ?? 'hatch-other'})'
          : family?.colour ?? 'var(--other)';
    }

    // The first lines of a hint: the server, the route and the rate in
    // the window of the table of [cells] when it has one.
    String head(_Server server, Map<String, String> cells) => [
      '${server.name}  /$route',
      if (cells['requests/s'] case final rate?)
        '$rate requests a second in the window',
    ].join('\n');
    // A row a server that [barsOf] gives bars, the least first bar
    // first.
    Component chart(
      String title,
      List<Bar> Function(_Server server) barsOf,
      String Function(double tick) tick,
    ) {
      final rows =
          [
            for (final server in servers)
              if (barsOf(server) case final drawn when drawn.isNotEmpty)
                (name: server.name, bars: drawn),
          ]..sort(
            (one, other) =>
                one.bars.first.value.compareTo(other.bars.first.value),
          );
      return bars(
            rows,
            label: '$title on /$route by server',
            tick: (value, _) => tick(value),
          ) ??
          note('No server has these figures on this route.');
    }

    // A chart of the figures [sourcesOf] lists for a server, sorted into
    // [kinds], a stacked bar a source, under a legend of the kinds drawn.
    Component breakdown(
      String title,
      _Kinds kinds,
      List<_Source> Function(_Server server) sourcesOf,
      String Function(double value) format,
      String Function(double tick) tick,
    ) {
      final drawn = <int, Set<String>>{};
      final rows = <BarRow>[];
      for (final server in servers) {
        final stacks = <Bar>[];
        for (final (note, cells, column, total) in sourcesOf(server)) {
          final groups = _groups(kinds, _listed(cells[column]), total);
          if (groups.isEmpty) continue;
          final sum = groups.fold(0.0, (sum, group) => sum + group.sum);
          final top = [
            head(server, cells),
            '${format(sum)}${note == null ? '' : ' by $note'}',
          ];
          for (final group in groups) {
            drawn
                .putIfAbsent(group.kind, () => {})
                .addAll(group.members.map((member) => member.$1));
          }
          stacks.add(
            Bar.stacked(
              [
                for (final group in groups)
                  (
                    value: group.sum,
                    fill: _kindFill(kinds, group.kind),
                    hint: [
                      ...top,
                      '${_kindName(kinds, group.kind)} ${format(group.sum)}, '
                          '${percent(group.sum / sum)}',
                      [
                        for (final (name, value) in group.members)
                          '$name ${format(value)}',
                      ].join(', '),
                    ].join('\n'),
                  ),
              ],
              label: format(sum),
              notes: [?note],
              hint: top.join('\n'),
            ),
          );
        }
        if (stacks.isNotEmpty) rows.add((name: server.name, bars: stacks));
      }
      rows.sort(
        (one, other) => one.bars.first.value.compareTo(other.bars.first.value),
      );
      final drawnChart = bars(
        rows,
        label: '$title on /$route by server',
        tick: (value, _) => tick(value),
      );
      if (drawnChart == null) {
        return note('No server has these figures on this route.');
      }
      return .fragment([_legend(kinds, drawn), drawnChart]);
    }

    String thousands(double value) => '${grouped(value, 1)}k';
    String thousandsTick(double tick) => '${coordinate(tick)}k';
    String callCount(double value) => grouped(value, 2);

    return .fragment([
      tabs(
        name: 'Route',
        options: [for (final route in routes) (route, '/$route')],
        selected: route,
        onSelect: (route) => setState(() => _route = route),
      ),
      const div(classes: 'legend', [
        span([i(classes: 'user', []), .text('user mode')]),
        span([i(classes: 'kernel', []), .text('kernel mode')]),
      ]),
      const h3([.text('CPU time a request, microseconds')]),
      chart(
        'Server CPU time a request',
        (server) => [
          if ((server.user, server.system) case (final user?, final system?))
            Bar(
              user + system,
              fill: fillOf(server),
              split: user,
              label: '${grouped(user + system, 1)} us',
              hint: [
                head(server, server.time),
                'user ${grouped(user, 2)} + system ${grouped(system, 2)} = '
                    '${grouped(user + system, 2)} us',
                if (server.napi case final napi?)
                  'NAPI threads ${grouped(napi, 2)} us, on CPUs of their own',
              ].join('\n'),
            ),
        ],
        (tick) => '${coordinate(tick)} us',
      ),
      const h3([.text('Instructions and cycles a request, thousands')]),
      chart(
        'Instructions and cycles a request',
        (server) => [
          for (final (kind, user, kernel) in [
            (
              'instructions',
              server.userInstructions,
              server.kernelInstructions,
            ),
            ('cycles', server.userCycles, server.kernelCycles),
          ])
            if ((user, kernel) case (final user?, final kernel?))
              Bar(
                user + kernel,
                fill: fillOf(server),
                split: user,
                label: '${grouped(user + kernel, 1)}k',
                notes: [kind],
                hint: [
                  head(server, server.counts),
                  'user ${grouped(user, 1)}k + kernel ${grouped(kernel, 1)}k '
                      '= ${grouped(user + kernel, 1)}k $kind',
                ].join('\n'),
              ),
        ],
        (tick) => '${coordinate(tick)}k',
      ),
      const h3([.text('Instructions a request by thread, thousands')]),
      breakdown(
        'Instructions a request by thread',
        _threads,
        (server) => [
          (
            null,
            server.counts,
            'threads, k instructions',
            switch ((server.userInstructions, server.kernelInstructions)) {
              (final user?, final kernel?) => user + kernel,
              _ => null,
            },
          ),
        ],
        thousands,
        thousandsTick,
      ),
      const h3([.text('User instructions a request by library, thousands')]),
      breakdown(
        'User instructions a request by library',
        _libraries,
        (server) => [
          (
            null,
            server.userLibraries,
            'by library',
            _number(server.userLibraries['instructions user']),
          ),
        ],
        thousands,
        thousandsTick,
      ),
      const h3([.text('Cycles a request by library, thousands')]),
      breakdown(
        'Cycles a request by library',
        _libraries,
        (server) => [
          (
            null,
            server.cycleLibraries,
            'by library',
            _number(server.cycleLibraries['cycles']),
          ),
        ],
        thousands,
        thousandsTick,
      ),
      const h3([.text('System calls a request by call')]),
      breakdown(
        'System calls a request by call',
        _calls,
        (server) => [
          ('perf', server.calls, 'largest, per request', server.systemCalls),
          (
            'strace',
            server.strace,
            'largest, per request',
            _number(server.strace['calls per request']),
          ),
        ],
        callCount,
        coordinate,
      ),
      const h3([.text('System calls a request by thread')]),
      breakdown(
        'System calls a request by thread',
        _threads,
        (server) => [
          (
            null,
            server.calls,
            'threads, calls per request',
            server.systemCalls,
          ),
        ],
        callCount,
        coordinate,
      ),
      kernelTables(machine),
    ]);
  }
}
