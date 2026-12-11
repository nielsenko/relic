import 'package:jaspr/jaspr.dart';

import '../charts/distribution_chart.dart';
import '../format.dart';
import '../model.dart';
import 'parts.dart';

/// The latency distributions of one pass of [machine], with a switch
/// between the offered rates.
class Distribution extends StatefulComponent {
  const Distribution({
    required this.sweep,
    required this.machine,
    required this.pass,
    required this.route,
    required this.shows,
    this.onRoute,
    super.key,
  });

  final Sweep sweep;
  final Machine machine;

  /// The pass whose runs the chart draws.
  final String pass;

  /// The route the chart draws.
  final String route;

  /// What hears the route picked on a switch between the routes of the
  /// pass, or null for no switch.
  final void Function(String route)? onRoute;

  /// Whether the chart draws [run], by the switches of the page.
  final bool Function(Measurement run) shows;

  @override
  State<Distribution> createState() => _DistributionState();
}

class _DistributionState extends State<Distribution> {
  /// The rate the chart starts on, and the one it falls back to.
  static const _sustainable = 0.75;

  var _load = _sustainable;
  String? _pinned;
  String? _hovered;

  @override
  Component build(BuildContext context) {
    final curves = [
      for (final run in component.machine.measurements)
        if (run.pass == component.pass && run.round == 0 && run.hasCurve) run,
    ];
    final loads = {for (final run in curves) run.load}.toList()..sort();
    final load = loads.isEmpty || loads.contains(_load)
        ? _load
        : loads.reduce(
            (nearest, other) =>
                (other - _sustainable).abs() < (nearest - _sustainable).abs()
                ? other
                : nearest,
          );
    final routes = {for (final run in curves) run.route}.toList();
    final route = component.route;
    return .fragment([
      if (component.onRoute case final onRoute? when routes.isNotEmpty)
        tabs(
          name: 'Route',
          options: [for (final r in routes) (r, '/${r.split('@').first}')],
          selected: route,
          onSelect: onRoute,
        ),
      if (loads.isNotEmpty)
        tabs(
          name: 'Offered rate',
          lead: 'Offered',
          trail: 'of the saturation rate',
          options: [for (final l in loads) (l, percent(l))],
          selected: load,
          onSelect: (load) => setState(() => _load = load),
        ),
      distributionChart(
        component.sweep,
        component.machine,
        [
          for (final run in curves)
            if (run.route == route && run.load == load && component.shows(run))
              run,
        ],
        empty: note('No target of this view has run this route at this load.'),
        lit: _hovered ?? _pinned,
        onPick: (target) =>
            setState(() => _pinned = _pinned == target ? null : target),
        onHover: (target) => setState(() => _hovered = target),
      ),
    ]);
  }
}
