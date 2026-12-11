import 'package:jaspr/dom.dart';
import 'package:jaspr/jaspr.dart';

import '../clipboard.dart';
import '../format.dart';
import '../model.dart';
import 'parts.dart';

/// A column of the table: the column of the data file it shows, its
/// title and how it prints a value.
typedef _Column = (String key, String title, String Function(Object value));

String _text(Object value) => '$value';
String _whole(Object value) => grouped(value as num);
String _hundredths(Object value) => (value as num).toStringAsFixed(2);
String _thousands(Object value) => ((value as num) / 1000).toStringAsFixed(1);
String _latency(Object value) => latency((value as num).toDouble());
String Function(Object) _each(String Function(Object) format) =>
    (value) => (value as List).cast<Object>().map(format).join(' ');

final List<_Column> _columns = [
  ('target', 'target', _text),
  ('route', 'route', _text),
  ('load', 'load', (value) => percent((value as num).toDouble())),
  ('pass', 'pass', _text),
  ('round', 'round', (value) => value == 0 ? 'combined' : '$value'),
  ('offeredRps', 'offered rps', _whole),
  ('rps', 'rps', _whole),
  ('meanMs', 'mean ms', _latency),
  ('p50Ms', 'p50', _latency),
  ('p75Ms', 'p75', _latency),
  ('p90Ms', 'p90', _latency),
  ('p99Ms', 'p99', _latency),
  ('p999Ms', 'p99.9', _latency),
  ('p9999Ms', 'p99.99', _latency),
  ('maxMs', 'slowest', _latency),
  ('cores', 'cores', _hundredths),
  ('napiCores', 'napi cores', _hundredths),
  ('instr', 'k instr', _thousands),
  ('cycles', 'k cycles', _thousands),
  ('kernelInstr', 'kernel k instr', _thousands),
  ('kernelCycles', 'kernel k cycles', _thousands),
  ('errors', 'errors', _whole),
  ('nonOk', 'not 200', _whole),
  ('errorKinds', 'error kinds', _text),
  ('scheduleLagMs', 'schedule lag ms', _latency),
  (
    'rateRatio',
    'got of offered',
    (value) => '${((value as num) * 100).toStringAsFixed(1)}%',
  ),
  ('connections', 'connections', _whole),
  ('ways', 'isolates', _whole),
  ('filled', 'filled', (value) => value == true ? 'yes' : 'no'),
  (
    'cv',
    'spread of runs',
    (value) => '${((value as num) * 100).toStringAsFixed(2)}%',
  ),
  ('runs', 'closed-loop runs, rps', _each(_whole)),
  ('runCores', 'cores of those runs', _each(_hundredths)),
  ('runInstr', 'k instr of those runs', _each(_thousands)),
  ('roundRates', 'rate by round', _each(_whole)),
  ('samples', 'requests timed', _whole),
];

/// The cell of [run] in [column], with a star on an offered rate that is
/// a share of a saturation rate which left the server unfilled.
String _cell(Measurement run, _Column column) {
  final (key, _, format) = column;
  final value = run[key];
  if (value == null) return '';
  return key == 'offeredRps' && run.filled == false
      ? '${format(value)}*'
      : format(value);
}

/// The runs of [machine] of [pass] and [round] on [route] at [load], each
/// filter null for every one, whose target holds [contains] in any case,
/// in the order of the data file.
List<Measurement> measurementsOf(
  Machine machine, {
  String? pass,
  int? round,
  String? route,
  double? load,
  String contains = '',
}) {
  final lower = contains.trim().toLowerCase();
  return [
    for (final run in machine.measurements)
      if ((pass == null || run.pass == pass) &&
          (round == null || run.round == round) &&
          (route == null || run.route == route) &&
          (load == null || run.load == load) &&
          (lower.isEmpty || run.target.toLowerCase().contains(lower)))
        run,
  ];
}

/// Every measurement of [machine] as a table with filters, a sort by any
/// column and a button that copies the rows shown.
class MeasurementTable extends StatefulComponent {
  const MeasurementTable(this.machine, {this.limit, super.key});

  final Machine machine;

  /// How many rows the table renders at most, or null for every row.
  final int? limit;

  @override
  State<MeasurementTable> createState() => _MeasurementTableState();
}

class _MeasurementTableState extends State<MeasurementTable> {
  /// The pass, the round, the route and the load to show, or null for
  /// every one.
  String? _pass = 'http';
  int? _round = 0;
  String? _route;
  double? _load;
  var _contains = '';

  /// The index of the column the rows are sorted by, or null for the
  /// order of the data file.
  int? _sort;
  var _descending = false;
  var _copied = false;

  /// The runs the filters leave, in the chosen order.
  List<Measurement> _rows(
    String? pass,
    int? round,
    String? route,
    double? load,
  ) {
    final rows = measurementsOf(
      component.machine,
      pass: pass,
      round: round,
      route: route,
      load: load,
      contains: _contains,
    );
    final sort = _sort;
    if (sort == null) return rows;
    final key = _columns[sort].$1;
    Object? sortKey(Measurement run) => switch (run[key]) {
      [final first, ...] => first,
      [] => null,
      final value => value,
    };
    final sign = _descending ? -1 : 1;
    return rows..sort((one, other) {
      final (a, b) = (sortKey(one), sortKey(other));
      if (a == null || b == null) {
        return (a == null ? 1 : 0) - (b == null ? 1 : 0);
      }
      return sign *
          switch ((a, b)) {
            (final num a, final num b) => a.compareTo(b),
            (final bool a, final bool b) => (a ? 1 : 0) - (b ? 1 : 0),
            _ => '$a'.compareTo('$b'),
          };
    });
  }

  void _sortBy(int index) => setState(() {
    _descending = _sort == index && !_descending;
    _sort = index;
  });

  Future<void> _copy(List<Measurement> rows) async {
    await copyText(
      [
        [for (final (_, title, _) in _columns) title].join('\t'),
        for (final run in rows)
          [for (final column in _columns) _cell(run, column)].join('\t'),
      ].join('\n'),
    );
    setState(() => _copied = true);
  }

  @override
  Component build(BuildContext context) {
    final all = component.machine.measurements;
    // A filter set on another machine may name what this one lacks.
    final passes = {for (final run in all) run.pass}.toList();
    final pass = _pass == null || passes.contains(_pass) ? _pass : null;
    final ofPass = all.where((run) => pass == null || run.pass == pass);
    final rounds = {for (final run in ofPass) run.round}.toList()..sort();
    final round = _round == null || rounds.contains(_round) ? _round : null;
    final routes = {for (final run in ofPass) run.route}.toList();
    final route = routes.contains(_route) ? _route : null;
    final loads = {for (final run in ofPass) run.load}.toList()..sort();
    final load = loads.contains(_load) ? _load : null;

    final rows = _rows(pass, round, route, load);
    final shown = switch (component.limit) {
      final limit? when rows.length > limit => rows.sublist(0, limit),
      _ => rows,
    };
    return .fragment([
      div(classes: 'allctl', [
        _choice(
          'Routes',
          [
            ('', 'the GET routes and those that wait'),
            for (final pass in passes)
              (
                pass,
                pass == 'http'
                    ? 'the three GET routes'
                    : 'routes that wait or read a body',
              ),
          ],
          pass ?? '',
          (pass) => _pass = pass.isEmpty ? null : pass,
        ),
        _choice(
          'Round',
          [
            ('', 'every round'),
            for (final round in rounds)
              ('$round', round == 0 ? 'rounds combined' : 'round $round'),
          ],
          round == null ? '' : '$round',
          (round) => _round = round.isEmpty ? null : int.parse(round),
        ),
        _choice(
          'Route',
          [('', 'every route'), for (final route in routes) (route, route)],
          route ?? '',
          (route) => _route = route.isEmpty ? null : route,
        ),
        _choice(
          'Offered rate',
          [
            ('', 'every load'),
            for (final load in loads)
              ('$load', '${percent(load)} of saturation'),
          ],
          load == null ? '' : '$load',
          (load) => _load = load.isEmpty ? null : double.parse(load),
        ),
        input<String>(
          type: InputType.search,
          value: _contains,
          attributes: const {
            'placeholder': 'target contains',
            'aria-label': 'Target contains',
          },
          onInput: (text) => setState(() {
            _contains = text;
            _copied = false;
          }),
        ),
        button(onClick: () => _copy(rows), const [.text('Copy the rows')]),
        if (_copied) span([.text('${grouped(rows.length)} rows copied')]),
      ]),
      div(classes: 'tablewrap allwrap', [
        table(classes: 'all', [
          thead([
            tr([
              for (final (index, (_, title, _)) in _columns.indexed)
                th(
                  classes: index > 1 ? 'n' : null,
                  attributes: {
                    if (index == _sort)
                      'aria-sort': _descending ? 'descending' : 'ascending',
                  },
                  events: {'click': (_) => _sortBy(index)},
                  [.text(title)],
                ),
            ]),
          ]),
          tbody([
            for (final run in shown)
              tr([
                for (final (index, column) in _columns.indexed)
                  td(classes: index > 1 ? 'n' : null, [
                    .text(_cell(run, column)),
                  ]),
              ]),
          ]),
        ]),
      ]),
      note(
        '${shown.length < rows.length ? 'The first ${grouped(shown.length)} of ' : ''}'
        '${grouped(rows.length)} measurements shown, of '
        '${grouped(all.length)} on this machine.'
        '${shown.length < rows.length ? ' The rest come with the script of the page.' : ''}',
      ),
    ]);
  }

  /// A drop-down of [options], each a value and its text, that hands the
  /// chosen value to [choose].
  Component _choice(
    String name,
    List<(String, String)> options,
    String selected,
    void Function(String value) choose,
  ) => select(
    value: selected,
    attributes: {'aria-label': name},
    onChange: (values) => setState(() {
      choose(values.single);
      _copied = false;
    }),
    [
      for (final (value, text) in options)
        option(value: value, selected: value == selected, [.text(text)]),
    ],
  );
}
