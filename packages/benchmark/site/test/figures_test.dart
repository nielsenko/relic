import 'package:benchmark_site/src/figures.dart';
import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  test(
    'Given a target with closed-loop runs of 198,000 and 202,000 requests a second and open-loop runs at 75 and 100 percent, '
    'when its figures are derived, '
    'then the rate, the deviation and the delivered rates are in thousands.',
    () {
      final east = sweep([
        machine(
          'east',
          targets: [target('alpha')],
          rows: [
            run('alpha', rate: 200000, load: 0.75),
            run('alpha', rate: 200000),
          ],
        ),
      ]).machine('east');

      final plaintext = figuresOf(east).single['plaintext']!;

      expect(plaintext.rate, 200);
      expect(plaintext.runs, 2);
      expect(plaintext.deviation, closeTo(2, 1e-9));
      expect(plaintext.delivered(1.0), closeTo(190, 1e-9));
      expect(plaintext.delivered(0.75), closeTo(142.5, 1e-9));
      expect(plaintext.delivered(0.5), isNull);
      expect(plaintext.cores, 0.99);
      expect(plaintext.instructions, closeTo(21, 1e-9));
      expect(plaintext.instructionsDeviation, closeTo(1, 1e-9));
    },
  );

  test('Given a target whose two rounds saturated at 190,000 and 210,000 requests a second, '
      'when its figures are derived, '
      'then the rounds are 10 percent of their mean apart.', () {
    final east = sweep([
      machine(
        'east',
        targets: [target('alpha')],
        rows: [
          run(
            'alpha',
            rate: 200000,
            more: {
              'roundRates': [190000, 210000],
            },
          ),
        ],
      ),
    ]).machine('east');

    final plaintext = figuresOf(east).single['plaintext']!;

    expect(plaintext.rounds, [190, 210]);
    expect(plaintext.roundSpread, closeTo(0.1, 1e-9));
  });

  test('Given a target with one round, '
      'when its figures are derived, '
      'then it has no rounds and no spread between them.', () {
    final east = sweep([
      machine(
        'east',
        targets: [target('alpha')],
        rows: [
          run(
            'alpha',
            more: {
              'roundRates': [100000],
            },
          ),
        ],
      ),
    ]).machine('east');

    final plaintext = figuresOf(east).single['plaintext']!;

    expect(plaintext.rounds, isEmpty);
    expect(plaintext.roundSpread, isNull);
  });

  test('Given the targets alpha at 100,000 and beta at 300,000 requests a second on /plaintext, with rows of a single round and of the async pass beside the combined ones, '
      'when the figures of the http pass are derived, '
      'then beta comes first and only the combined http rows count.', () {
    final east = sweep([
      machine(
        'east',
        targets: [
          target('alpha'),
          target('beta', family: 'other'),
        ],
        rows: [
          run('alpha', rate: 100000),
          run('alpha', rate: 999000, round: 1),
          run('alpha', rate: 888000, pass: 'async'),
          run('beta', rate: 300000),
          run('beta', rate: 150000, route: 'headers'),
        ],
      ),
    ]).machine('east');

    final figures = figuresOf(east);

    expect([for (final f in figures) f.name], ['beta', 'alpha']);
    expect(figures.last['plaintext']!.rate, 100);
    expect(figures.first['headers']!.rate, 150);
    expect(figures.last['headers'], isNull);
    expect(figuresOf(east, pass: 'async').single['plaintext']!.rate, 888);
  });

  test('Given a run of a target the machine does not describe, '
      'when the figures are derived, '
      'then the run is left out.', () {
    final east = sweep([
      machine('east', targets: [target('alpha')], rows: [run('gamma')]),
    ]).machine('east');

    expect(figuresOf(east), isEmpty);
  });
}
