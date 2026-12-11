import 'package:benchmark_site/src/view/distribution.dart';
import 'package:jaspr/dom.dart' show button, li;
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';

import 'fixture.dart';

/// The names beside the chart, top to bottom.
List<String> _names() => [
  for (final item in find.byType(li).evaluate())
    for (final name
        in find
            .descendant(
              of: find.byElementPredicate((element) => element == item),
              matching: find.byType(Text),
            )
            .evaluate()
            .take(1))
      (name.component as Text).text,
];

/// The lines of the chart.
Iterable<DomComponent> _lines() => find
    .byComponentPredicate(
      (component) => component is DomComponent && component.tag == 'polyline',
    )
    .evaluate()
    .map((element) => element.component as DomComponent);

void main() {
  group('Given the distributions of alpha with a 99th percentile of 2 ms and beta with one of 1 ms at 75 percent of saturation, and of alpha alone at 100 percent.', () {
    late Distribution distribution;

    setUp(() {
      final example = sweep([
        machine(
          'east',
          targets: [
            target('alpha'),
            target('beta', mode: 'AOT'),
          ],
          rows: [
            run('alpha', load: 0.75, p99: 2),
            run('beta', load: 0.75, p99: 1),
            run('alpha', p99: 40),
            run('beta', load: 0.75, p99: 3, round: 1),
          ],
        ),
      ]);
      distribution = Distribution(
        sweep: example,
        machine: example.machine('east'),
        pass: 'http',
        route: 'plaintext',
        shows: (_) => true,
      );
    });

    testComponents('when the chart is built, '
        'then it draws the runs at 75 percent, the lowest 99th percentile '
        'first, on the nines axis up to the count of the requests', (
      tester,
    ) async {
      tester.pumpComponent(distribution);

      expect(_names(), ['beta', 'alpha']);
      final [beta, alpha] = _lines().toList();
      // The curve of beta is 20, 100, 500 and 1,000 microseconds at 0,
      // 0.125 and 0.25 nines and at the 3 nines of its 1,000 requests.
      // The plot is 598 wide from 52 and 386 high from 10, and its three
      // decades run from 10 microseconds up to the 10 ms above the slowest
      // request of alpha.
      expect(
        beta.attributes?['points'],
        '52.0,357.3 76.9,267.3 101.8,177.4 650.0,138.7',
      );
      expect(beta.attributes?['stroke-dasharray'], '5 3');
      expect(alpha.attributes?['stroke-dasharray'], isNull);
      expect(alpha.attributes?['style'], 'stroke:var(--c0)');
    });

    testComponents('when the chart is built, '
        'then the hint of the line of beta gives its percentiles, its '
        'slowest request and the rate it was sent at', (tester) async {
      tester.pumpComponent(distribution);

      expect(
        find.text(
          'beta\np50 0.100, p99 1.000, p99.9 4.000, slowest 8.000 ms\n'
          '1,000 requests timed at 71,250 a second',
        ),
        findsOneComponent,
      );
    });

    testComponents('when 100 percent is picked, '
        'then the chart draws the one run at that rate', (tester) async {
      tester.pumpComponent(distribution);

      await tester.click(find.componentWithText(button, '100%'));

      expect(_names(), ['alpha']);
      expect(find.text('40.00'), findsOneComponent);
    });

    testComponents('when a name is clicked and then clicked again, '
        'then its line is lit and then let go', (tester) async {
      tester.pumpComponent(distribution);

      await tester.click(find.componentWithText(li, 'alpha'));
      expect([for (final line in _lines()) line.classes], ['dl', 'dl hl']);

      await tester.click(find.componentWithText(li, 'alpha'));
      expect([for (final line in _lines()) line.classes], ['dl', 'dl']);
    });
  });

  testComponents('Given a machine without a run at any offered rate, '
      'when the chart is built, '
      'then it says that no target has run', (tester) async {
    final example = sweep([machine('east', targets: [], rows: [])]);

    tester.pumpComponent(
      Distribution(
        sweep: example,
        machine: example.machine('east'),
        pass: 'async',
        route: 'async',
        shows: (_) => true,
      ),
    );

    expect(
      find.text('No target of this view has run this route at this load.'),
      findsOneComponent,
    );
  });
}
