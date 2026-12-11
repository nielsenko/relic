import 'package:test/test.dart';

import 'fixture.dart';

void main() {
  test('Given a data file with a machine, a target and a run at full load, '
      'when it is decoded, '
      'then the sweep has the machine with its setup, target and run.', () {
    final decoded = sweep([
      machine(
        'east',
        targets: [target('alpha4-aot-tls', mode: 'AOT', ways: 4, tls: true)],
        rows: [run('alpha4-aot-tls', route: 'headers', rate: 250000)],
      ),
    ]);

    expect(decoded.title, 'Example Sweep');
    expect(decoded.curveStep, 0.125);
    final east = decoded.machine('east');
    expect(east.label, 'The east machine');
    expect(east.setup.instance, 'east-standard-8');
    expect(east.setup.veth?.napi, ['6', '7']);
    expect(east.setup.loads, [0.5, 0.75, 1.0]);
    expect(east.setup.software, [('dart', '3.14.0')]);
    final alpha = east.target('alpha4-aot-tls')!;
    expect((alpha.aot, alpha.ways, alpha.tls), (true, 4, true));
    final measurement = east.measurements.single;
    expect(measurement.route, 'headers');
    expect(measurement.offeredRps, 250000);
    expect(measurement.runs, [247500, 252500]);
    expect(measurement.curve, [20, 100, 500, 1000]);
    expect(measurement['p75Ms'], isNull);
  });

  test('Given a data file with a family in a palette slot and a neutral one, '
      'when it is decoded, '
      'then each family has the colour and the hatch of its slot.', () {
    final decoded = sweep([machine('east', targets: [], rows: [])]);

    final ours = decoded.family('ours')!;
    expect((ours.colour, ours.hatch), ('var(--c0)', 'hatch-0'));
    final other = decoded.family('other')!;
    expect((other.colour, other.hatch), ('var(--other)', 'hatch-other'));
    expect(decoded.family('unknown'), isNull);
  });

  test('Given a sweep with the machines east and west, '
      'when a machine is asked for by an id the sweep lacks, '
      'then the first machine is returned.', () {
    final decoded = sweep([
      machine('east', targets: [], rows: []),
      machine('west', targets: [], rows: []),
    ]);

    expect(decoded.machine('west').id, 'west');
    expect(decoded.machine('north').id, 'east');
  });

  test('Given a data file with a micro benchmark that ran on the VM alone, '
      'when it is decoded, '
      'then the machine has the benchmark with its figures on the VM and none for AOT.', () {
    final decoded = sweep([
      machine(
        'east',
        targets: [],
        rows: [],
        micro: [
          {
            'group': 'lookup_static',
            'name': 'relic',
            'unit': 'lookup',
            'fam': 'ours',
            'baseline': true,
            'jit': {
              'ns': 140.5,
              'cv': 0.0123,
              'instructions': null,
              'samples': 16,
            },
          },
        ],
      ),
    ]);

    final bench = decoded.machine('east').micro.single;
    expect(
      (bench.group, bench.name, bench.unit),
      ('lookup_static', 'relic', 'lookup'),
    );
    expect((bench.family, bench.baseline), ('ours', true));
    expect(bench.aot, isNull);
    expect(
      (
        bench.jit?.ns,
        bench.jit?.cv,
        bench.jit?.instructions,
        bench.jit?.samples,
      ),
      (140.5, 0.0123, null, 16),
    );
  });
}
