import 'package:benchmark_site/src/charts/latency_chart.dart';
import 'package:benchmark_site/src/figures.dart';
import 'package:benchmark_site/src/model.dart';
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';

import 'fixture.dart';

/// The texts of the chart of the CSS class [classes], top to bottom.
List<String> _texts(String classes) => [
  for (final element
      in find
          .byComponentPredicate((component) => component is DomComponent)
          .evaluate())
    if (element.component
        case DomComponent(
          tag: 'text',
          :final attributes?,
          children: [Text(:final text), ...],
        )
        when attributes['class'] == classes)
      text,
];

void main() {
  group('Given alpha with a 99th percentile of 1, 2 and 4 ms at 50, 75 and 100 percent of saturation, and beta with 0.5 ms at 75 percent alone,', () {
    late Sweep example;
    late List<TargetFigures> figures;

    setUp(() {
      example = sweep([
        machine(
          'east',
          targets: [target('alpha'), target('beta')],
          rows: [
            run('alpha', load: 0.5, p99: 1),
            run('alpha', load: 0.75, p99: 2),
            run('alpha', p99: 4),
            run('beta', load: 0.75, p99: 0.5),
          ],
        ),
      ]);
      figures = figuresOf(example.machine('east'));
    });

    testComponents('when the 99th percentile under load is charted, '
        'then the lowest at 75 percent comes first and each row is '
        'labelled with its highest offered rate', (tester) async {
      tester.pumpComponent(
        latencyChart(
          example,
          figures,
          route: 'plaintext',
          kind: LatencyKind.underLoad,
        )!,
      );

      expect(_texts('name'), ['beta', 'alpha']);
      expect(_texts('val'), ['0.50 ms', '4.00 ms']);
      expect(_texts('tick'), [
        '0.1 ms',
        '0.2 ms',
        '0.5 ms',
        '1 ms',
        '2 ms',
        '5 ms',
        '10 ms',
      ]);
    });

    testComponents('when the latency at 75 percent is charted, '
        'then each row is labelled with its 99th percentile there', (
      tester,
    ) async {
      tester.pumpComponent(
        latencyChart(
          example,
          figures,
          route: 'plaintext',
          kind: LatencyKind.atThreeQuarters,
        )!,
      );

      expect(_texts('val'), ['0.50 ms', '2.00 ms']);
    });

    test('when a route no target ran is charted, '
        'then there is no chart.', () {
      expect(
        latencyChart(
          example,
          figures,
          route: 'headers',
          kind: LatencyKind.underLoad,
        ),
        isNull,
      );
    });
  });

  testComponents('Given beta with a 99th percentile of 0.5 ms and gamma with '
      'one of 50 ms at 75 percent of saturation, '
      'when the latency at 75 percent is charted, '
      'then the scale spans five decades and labels only the ticks that '
      'start one', (tester) async {
    final wide = sweep([
      machine(
        'east',
        targets: [target('beta'), target('gamma')],
        rows: [
          run('beta', load: 0.75, p99: 0.5),
          run('gamma', load: 0.75, p99: 50),
        ],
      ),
    ]);

    tester.pumpComponent(
      latencyChart(
        wide,
        figuresOf(wide.machine('east')),
        route: 'plaintext',
        kind: LatencyKind.atThreeQuarters,
      )!,
    );

    // From the median of beta, 0.05 ms, to the 99.9th percentile of
    // gamma, 200 ms.
    expect(_texts('tick'), [
      '0.01 ms',
      '0.1 ms',
      '1 ms',
      '10 ms',
      '100 ms',
      '1000 ms',
    ]);
  });
}
