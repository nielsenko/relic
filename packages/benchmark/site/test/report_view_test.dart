import 'package:benchmark_site/src/view/report_view.dart';
import 'package:jaspr/dom.dart' show button, h2, section;
import 'package:jaspr_test/jaspr_test.dart';

import 'fixture.dart';

/// The button of a switch with [text] on it.
Finder _button(String text) => find.componentWithText(button, text);

/// The name [target] beside a bar of the chart on /plaintext.
Finder _bar(String target) => find.descendant(
  of: find.byComponentPredicate(
    (component) => component is section && component.id == 'plaintext',
  ),
  matching: find.text(target),
);

/// The heading of the panel titled [title].
Finder _panel(String title) => find.componentWithText(h2, title);

/// What matches [matching] in the panel with the id [id].
Finder _inPanel(String id, Finder matching) => find.descendant(
  of: find.byComponentPredicate(
    (component) => component is section && component.id == id,
  ),
  matching: matching,
);

void main() {
  group('Given the report of a sweep with alpha, its AOT and its HTTPS builds on the machine east and beta on the machine west.', () {
    late ReportView report;

    setUp(() {
      report = ReportView(
        sweep([
          machine(
            'east',
            targets: [
              target('alpha'),
              target('alpha-aot', mode: 'AOT'),
              target('alpha-tls', tls: true),
              target('alpha2', ways: 2),
            ],
            rows: [
              for (final load in [0.5, 0.75, 1.0])
                for (final route in ['plaintext', 'headers', 'browser']) ...[
                  run('alpha', route: route, load: load, rate: 100000),
                  run('alpha-aot', route: route, load: load, rate: 120000),
                  run('alpha-tls', route: route, load: load, rate: 80000),
                  run('alpha2', route: route, load: load, rate: 190000),
                ],
            ],
          ),
          machine(
            'west',
            targets: [target('beta', family: 'other')],
            rows: [run('beta', rate: 50000)],
          ),
        ]),
      );
    });

    testComponents('when it is built, '
        'then the charts show the plain HTTP targets of the first machine '
        'and the distribution of the latencies', (tester) async {
      tester.pumpComponent(report);

      expect(_bar('alpha'), findsOneComponent);
      expect(_bar('alpha-aot'), findsOneComponent);
      expect(_bar('alpha2'), findsOneComponent);
      expect(_bar('alpha-tls'), findsNothing);
      expect(_bar('beta'), findsNothing);
      expect(_panel('Latency distribution'), findsOneComponent);
      expect(_panel('p99 latency under load'), findsNothing);
      expect(_panel('AOT versus JIT'), findsOneComponent);
      expect(_panel('TLS cost'), findsNothing);
    });

    testComponents('when the other machine is picked, '
        'then the charts show its target and the lede names its machine '
        'type', (tester) async {
      tester.pumpComponent(report);

      await tester.click(_button('The west machine'));

      expect(_bar('beta'), findsOneComponent);
      expect(_bar('alpha'), findsNothing);
      expect(find.textContaining('on west-standard-8'), findsOneComponent);
    });

    testComponents('when HTTPS is picked, '
        'then the charts show the HTTPS build alone and the cost of TLS '
        'takes the place of AOT versus JIT', (tester) async {
      tester.pumpComponent(report);

      await tester.click(_button('HTTPS (TLS 1.3)'));

      expect(_bar('alpha-tls'), findsOneComponent);
      expect(_bar('alpha-aot'), findsNothing);
      expect(_panel('TLS cost'), findsOneComponent);
      expect(_panel('AOT versus JIT'), findsNothing);
      expect(find.textContaining('plaintext -20%'), findsOneComponent);
    });

    testComponents('when two isolates are picked, '
        'then the charts show the target with two alone', (tester) async {
      tester.pumpComponent(report);

      await tester.click(_button('Two'));

      expect(_bar('alpha2'), findsOneComponent);
      expect(_bar('alpha-aot'), findsNothing);
      expect(_panel('AOT versus JIT'), findsNothing);
    });

    testComponents('when the chosen percentiles are picked, '
        'then the two percentile charts take the place of the '
        'distribution', (tester) async {
      tester.pumpComponent(report);

      await tester.click(_button('chosen percentiles'));

      expect(_panel('p99 latency under load'), findsOneComponent);
      expect(_panel('Latency at 75 percent of saturation'), findsOneComponent);
      expect(_panel('Latency distribution'), findsNothing);
    });

    testComponents('when HTTPS and two isolates are picked, '
        'then each chart says that no target matches', (tester) async {
      tester.pumpComponent(report);

      await tester.click(_button('HTTPS (TLS 1.3)'));
      await tester.click(_button('Two'));

      expect(
        find.text('No target that matches the switches has these figures.'),
        findsComponents,
      );
      expect(_bar('alpha-tls'), findsNothing);
    });
  });

  testComponents('Given a target that saturated /async at 90,000 and /db at '
      '40,000 requests a second, '
      'when /db is picked over the chart of the routes that wait, '
      'then the chart shows its rate on /db and the latency graph below '
      'follows to /db', (tester) async {
    tester.pumpComponent(
      ReportView(
        sweep([
          machine(
            'east',
            targets: [target('alpha')],
            rows: [
              run('alpha', rate: 100000),
              for (final load in [0.75, 1.0]) ...[
                run(
                  'alpha',
                  pass: 'async',
                  route: 'async',
                  load: load,
                  rate: 90000,
                ),
                run(
                  'alpha',
                  pass: 'async',
                  route: 'db',
                  load: load,
                  rate: 40000,
                ),
              ],
            ],
          ),
        ]),
      ),
    );
    expect(_inPanel('wait-routes', find.text('90.0k')), findsOneComponent);

    await tester.click(
      _inPanel('wait-routes', find.componentWithText(button, '/db')),
    );

    expect(_inPanel('wait-routes', find.text('40.0k')), findsOneComponent);
    expect(
      _inPanel(
        'wait-distribution',
        find.componentWithText(button, '/db'),
      ).evaluate().single.component,
      isA<button>().having(
        (pressed) => pressed.attributes?['aria-pressed'],
        'aria-pressed',
        'true',
      ),
    );
  });
}
