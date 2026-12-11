import 'package:benchmark_site/src/model.dart';
import 'package:benchmark_site/src/view/measurement_table.dart';
import 'package:jaspr/dom.dart' show tbody, th, tr;
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';

import 'fixture.dart';

/// The first cell of every row of the table body, top to bottom.
List<String> _targets() {
  String firstText(Element row) {
    String? found;
    void visit(Element child) {
      if (found != null) return;
      if (child.component case Text(:final text)) {
        found = text;
      } else {
        child.visitChildren(visit);
      }
    }

    row.visitChildren(visit);
    return found!;
  }

  return [
    for (final row
        in find
            .descendant(of: find.byType(tbody), matching: find.byType(tr))
            .evaluate())
      firstText(row),
  ];
}

void main() {
  group('Given the runs of alpha at 100,000, beta at 300,000 and gamma at 200,000 requests a second, with a run of a single round and a run of the async pass beside them,', () {
    late Machine east;
    late MeasurementTable Function({int? limit}) table;

    setUp(() {
      east = sweep([
        machine(
          'east',
          targets: [target('alpha'), target('beta'), target('gamma')],
          rows: [
            run('alpha', rate: 100000),
            run('beta', rate: 300000),
            run('gamma', rate: 200000, more: {'filled': false}),
            run('alpha', rate: 100000, round: 1),
            run('alpha', rate: 100000, pass: 'async', route: 'db'),
          ],
        ),
      ]).machine('east');
      table = ({limit}) => MeasurementTable(east, limit: limit);
    });

    testComponents('when the table is built, '
        'then it shows the combined rows of the GET routes in the order of '
        'the data file, with a star on the rate of the unfilled server', (
      tester,
    ) async {
      tester.pumpComponent(table());

      expect(_targets(), ['alpha', 'beta', 'gamma']);
      expect(find.text('300,000'), findsOneComponent);
      expect(find.text('200,000*'), findsOneComponent);
      expect(
        find.text('3 measurements shown, of 5 on this machine.'),
        findsOneComponent,
      );
    });

    test('when the runs of every pass and round are asked for, '
        'then all five come in the order of the data file.', () {
      final runs = measurementsOf(east);

      expect(
        [for (final run in runs) (run.target, run.pass, run.round)],
        [
          ('alpha', 'http', 0),
          ('beta', 'http', 0),
          ('gamma', 'http', 0),
          ('alpha', 'http', 1),
          ('alpha', 'async', 0),
        ],
      );
    });

    test('when the runs of round 0 whose target holds AL are asked for, '
        'then alpha comes from both passes.', () {
      final runs = measurementsOf(east, round: 0, contains: ' AL ');

      expect(
        [for (final run in runs) (run.target, run.pass)],
        [('alpha', 'http'), ('alpha', 'async')],
      );
    });

    testComponents('when the offered rate column is clicked once and then '
        'again, '
        'then the rows are sorted by it, the lowest and then the highest '
        'first', (tester) async {
      tester.pumpComponent(table());

      await tester.click(find.componentWithText(th, 'offered rps'));
      expect(_targets(), ['alpha', 'gamma', 'beta']);

      await tester.click(find.componentWithText(th, 'offered rps'));
      expect(_targets(), ['beta', 'gamma', 'alpha']);
    });

    testComponents('when the table is built with a limit of two rows, '
        'then it shows the first two and says how many it left out', (
      tester,
    ) async {
      tester.pumpComponent(table(limit: 2));

      expect(_targets(), ['alpha', 'beta']);
      expect(
        find.text(
          'The first 2 of 3 measurements shown, of 5 on this machine. The '
          'rest come with the script of the page.',
        ),
        findsOneComponent,
      );
    });
  });
}
