import 'package:benchmark_site/src/charts/delta_chart.dart';
import 'package:benchmark_site/src/figures.dart';
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';

import 'fixture.dart';

/// Where the label [text] stands on the x axis of the chart.
String? _x(String text) => [
  for (final element
      in find
          .byComponentPredicate((component) => component is DomComponent)
          .evaluate())
    if (element.component
        case DomComponent(
          tag: 'text',
          :final attributes,
          children: [Text(text: final own), ...],
        )
        when own == text)
      attributes?['x'],
].single;

void main() {
  testComponents('Given alpha at 100,000 requests a second on /plaintext and '
      '50,000 on /headers, and its HTTPS build at 80,000 and 100,000, '
      'when the change is charted on an axis of 60 percent either side, '
      'then the group is named after the first target and has a bar a route '
      'both ran, with the label of the bar that ends at the edge of the plot '
      'across the zero line', (tester) async {
    final figures = figuresOf(
      sweep([
        machine(
          'east',
          targets: [target('alpha'), target('alpha-tls', tls: true)],
          rows: [
            run('alpha', rate: 100000),
            run('alpha', route: 'headers', rate: 50000),
            run('alpha-tls', rate: 80000),
            run('alpha-tls', route: 'headers', rate: 100000),
          ],
        ),
      ]).machine('east'),
    );

    tester.pumpComponent(
      deltaChart(
        [
          (
            figures.firstWhere((f) => f.name == 'alpha'),
            figures.firstWhere((f) => f.name == 'alpha-tls'),
          ),
        ],
        title: 'Change',
        limit: 60,
      )!,
    );

    expect(find.text('alpha'), findsOneComponent);
    expect(find.text('plaintext -20%'), findsOneComponent);
    expect(find.text('headers +100%'), findsOneComponent);
    expect(find.textContaining('browser'), findsNothing);
    expect(find.text('-60%'), findsOneComponent);
    expect(find.text('+60%'), findsOneComponent);
    // The plot runs from 200 to 840 with its zero line at 520, and a
    // label stands 6 from its bar or from the zero line.
    expect(_x('plaintext -20%'), '407.3');
    expect(_x('headers +100%'), '514');
  });

  test('Given no pair of targets, '
      'when the change is charted, '
      'then there is no chart.', () {
    expect(deltaChart([], title: 'Change', limit: 60), isNull);
  });
}
