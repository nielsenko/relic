import 'package:benchmark_site/src/charts/bar_chart.dart';
import 'package:benchmark_site/src/figures.dart';
import 'package:benchmark_site/src/model.dart';
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';

import 'fixture.dart';

/// The elements of the chart, in the order they are drawn.
Iterable<DomComponent> _drawn() => find
    .byComponentPredicate((component) => component is DomComponent)
    .evaluate()
    .map((element) => element.component as DomComponent);

/// The elements of the chart with [tag] and the CSS class [classes].
List<DomComponent> _elements(String tag, String classes) => [
  for (final element in _drawn())
    if (element.tag == tag && element.attributes?['class'] == classes) element,
];

/// The texts of the chart of the CSS class [classes], top to bottom.
List<String> _texts(String classes) => [
  for (final element in _elements('text', classes))
    if (element.children case [Text(:final text), ...]) text,
];

void main() {
  group('Given alpha at 200,000 requests a second with 190,000 delivered in open loop, and the AOT build beta at 100,000 with 80,000 delivered and rounds at 95,000 and 105,000.', () {
    late Sweep example;
    late Component Function(BarKind kind) chart;

    setUp(() {
      example = sweep([
        machine(
          'east',
          targets: [
            target('alpha'),
            target('beta', mode: 'AOT'),
          ],
          rows: [
            run(
              'beta',
              rate: 100000,
              more: {
                'rps': 80000,
                'filled': false,
                'roundRates': [95000, 105000],
                'runInstr': [10000, 10000],
              },
            ),
            run(
              'alpha',
              rate: 200000,
              more: {'instr': 20000, 'cycles': 30000, 'kernelInstr': 5000},
            ),
          ],
        ),
      ]);
      chart = (kind) => barChart(
        example,
        figuresOf(example.machine('east')),
        route: 'plaintext',
        kind: kind,
      )!;
    });

    testComponents('when the rates are charted, '
        'then the faster target comes first, the notch of alpha stands at '
        '95 percent of its bar, and beta is hatched with its shortfall and '
        'its rounds beside the bar', (tester) async {
      tester.pumpComponent(chart(BarKind.rate));

      expect(_texts('name'), ['alpha', 'beta']);
      expect(_texts('val'), ['200.0k', '100.0k']);
      expect(_texts('tick'), [
        '0k',
        '25k',
        '50k',
        '75k',
        '100k',
        '125k',
        '150k',
        '175k',
        '200k',
      ]);
      // The axis ends at 200k, 530 units right of the 200 where bars
      // start.
      expect(_elements('line', 'notch').first.attributes?['x1'], '703.5');
      expect(find.text(' open loop 80.0k'), findsOneComponent);
      expect(find.text(' rounds 10% apart'), findsOneComponent);
      expect(find.text(' open loop 190.0k'), findsNothing);
      expect(
        [for (final bar in _elements('rect', 'bar')) bar.attributes?['fill']],
        ['var(--c0)', 'var(--c0)', 'url(#hatch-0)', 'url(#hatch-0)'],
      );
    });

    testComponents('when the rates are charted with the unfilled runs '
        'marked, '
        'then beta, whose closed loop left the server unfilled, says so', (
      tester,
    ) async {
      tester.pumpComponent(
        barChart(
          example,
          figuresOf(example.machine('east')),
          route: 'plaintext',
          unfilled: true,
        )!,
      );

      expect(find.text(' unfilled'), findsOneComponent);
    });

    testComponents('when the rates are charted, '
        'then the hint of alpha gives the cycles of a request in the open '
        'loop and the share of its instructions in the kernel', (tester) async {
      tester.pumpComponent(chart(BarKind.rate));

      expect(
        find.textContaining(
          'in the open loop 30.0k cycles a request, 25% of the '
          'instructions in the kernel',
        ),
        findsOneComponent,
      );
    });

    testComponents('when the instructions a request are charted, '
        'then the target with the fewest comes first and no bar has a '
        'notch', (tester) async {
      tester.pumpComponent(chart(BarKind.instructions));

      expect(_texts('name'), ['beta', 'alpha']);
      expect(_texts('val'), ['10.0k', '21.0k']);
      expect(_elements('line', 'notch'), isEmpty);
    });

    testComponents('when the cores are charted, '
        'then each bar has the cores of the target with two decimals', (
      tester,
    ) async {
      tester.pumpComponent(chart(BarKind.cores));

      expect(_texts('val'), ['0.99', '0.99']);
    });
  });
}
