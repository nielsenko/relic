import 'dart:convert';
import 'dart:io';

import 'package:benchmark/src/hdr.dart';
import 'package:benchmark/src/sweep/report.dart';
import 'package:benchmark/src/sweep/site_data.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

// The histogram zrk 3.0.5 reported for an open loop of 1,200 requests,
// with a 90th percentile of 760, a 99th of 908 and a 99.9th of 10,260
// microseconds.
const _openLoop =
    'HISTFAAAATZ4nDVRQU4DMQx0Z2dd14RotUUVEtx4CC/hIdyREKo49SkceAFv4BFcOHFmnMKuEtvjsZ1Mbp9Oe7PNj52/6c9uRnB6tvvvM/A2w4AdDXtMcg1b/ZfDghVDDKdcGjFRCEE3WhDhGIBbwB2eiknAxKcPFsrFf5mahJuYos3BZM0UCalEDRskq7byxzYmiVL9lYjKKh/NTfPJLF5HqE6LgiLZIrw5F5n06JGZgvp1Rjv03nNtvbMdfImlHda4Wnr3ntnXRcQ1us4eKlK5ZqtfknU5wVA/HQKR3nSBRvfUWJ1bYWuCdbTiL8p7LbAXoi5MG7Yu4y7Xla0reikkSUqxAkrGuSRUWNJiyIgil0gXeqppqCV80kvttGZsuRN8gzvtezzgCHwQrwu+Eu9bvAQe8YmCfwHjEBYG';

/// A measurement as http_load writes it, with the fields the data file
/// reads.
Map<String, dynamic> _measurement(
  String target, {
  String workload = 'plaintext',
  double load = 1.0,
}) => {
  'target': target,
  'workload': workload,
  'connections': 64,
  'load': load,
  'offeredRps': 250000.4,
  'rps': 249000.6,
  'p50Ms': 0.0461,
  'p99Ms': 0.0952,
  'p999Ms': 6.5581,
  'cores': 0.9871,
  'errors': 0,
  'nonOk': 0,
  'errorsByKind': {'timeout': 0, 'reset': 2},
  'ways': 1,
  'saturationFilled': true,
  'saturationCv': 0.01234,
  'saturationRuns': [249000.2, 251000.7],
  'saturationCores': [0.98, 0.99],
  'saturationInstructionsPerRequest': [19100.4, 19140.2],
  'histogram': _openLoop,
};

/// The row of [m] by column name.
Map<String, Object?> _row(
  Map<String, dynamic> m, {
  int round = 0,
  bool withCurve = true,
}) => Map.fromIterables(
  measurementColumns,
  measurementRow(
    m,
    pass: 'http',
    round: round,
    name: m['target'] as String,
    withCurve: withCurve,
  ),
);

/// A run directory that holds [files], by their paths in it. The test
/// removes it at its end.
Directory _run(Map<String, String> files) {
  final run = Directory.systemTemp.createTempSync('site_data_test');
  addTearDown(() => run.deleteSync(recursive: true));
  for (final MapEntry(key: path, value: content) in files.entries) {
    File(p.join(run.path, path))
      ..createSync(recursive: true)
      ..writeAsStringSync(content);
  }
  return run;
}

const _kernelReport = '''
# Kernel time per request

```
machine: Linux
```

## User and system time

Microseconds of server CPU per request.

| server | workload | user us |
|---|---|---:|
| relic-native | plaintext | 1.04 |
| shelf | plaintext | 4.20 |
''';

void main() {
  test("Given zrk's histogram of 1,200 requests, "
      'when its latency curve is read, '
      'then the curve holds the fastest request, a value at each eighth of '
      'a nine up to 99.9 percent and the slowest request.', () {
    final curve = latencyCurve(Histogram.decode(_openLoop));

    expect(curve, hasLength(26));
    expect(
      [curve.first, curve[8], curve[16], curve[24], curve.last],
      [346, 760, 908, 10260, 11340],
    );
  });

  test('Given a measurement at full load with two closed-loop runs, '
      'when its row is built with a curve, '
      'then the row holds the rounded figures, the runs, the kinds of error that occurred and the curve of its 1,200 requests.', () {
    final row = _row(_measurement('relic-native'));

    expect(
      {
        for (final column in const [
          'pass',
          'round',
          'target',
          'route',
          'offeredRps',
          'rps',
          'p50Ms',
          'cores',
          'errorKinds',
          'filled',
          'cv',
          'runs',
          'runCores',
          'runInstr',
          'samples',
        ])
          column: row[column],
      },
      {
        'pass': 'http',
        'round': 0,
        'target': 'relic-native',
        'route': 'plaintext',
        'offeredRps': 250000,
        'rps': 249001,
        'p50Ms': 0.046,
        'cores': 0.987,
        'errorKinds': 'reset 2',
        'filled': true,
        'cv': 0.0123,
        'runs': [249000, 251001],
        'runCores': [0.98, 0.99],
        'runInstr': [19100, 19140],
        'samples': 1200,
      },
    );
    expect(row['curve'], hasLength(26));
  });

  test(
    'Given a measurement at 75 percent of the saturation rate, '
    'when its row is built without a curve, '
    'then the row has no closed-loop runs, no sample count and no curve.',
    () {
      final row = _row(
        _measurement('relic-native', load: 0.75),
        round: 1,
        withCurve: false,
      );

      expect([
        row['runs'],
        row['runCores'],
        row['cv'],
        row['samples'],
        row['curve'],
      ], everyElement(isNull));
    },
  );

  test('Given a kernel report with a note and a table of two servers, '
      'when its tables are read without the servers whose name starts with shelf, '
      'then the table holds its title, its note, its head, which columns align right and the row of the other server.', () {
    bool otherThanShelf(String server) => !server.startsWith('shelf');
    expect(kernelTables(_kernelReport, keep: otherThanShelf), [
      {
        'title': 'User and system time',
        'notes': ['Microseconds of server CPU per request.'],
        'head': ['server', 'workload', 'user us'],
        'right': [false, false, true],
        'rows': [
          ['relic-native', 'plaintext', '1.04'],
        ],
      },
    ]);
  });

  test('Given a text that names a private server in capitals, '
      'when the private names in it are read, '
      'then that server is found and the other private one is not.', () {
    expect(privateNamesIn('Rows of SHELF4', private: {'shelf', 'hyper'}), [
      'shelf',
    ]);
  });

  test(
    'Given a run whose machine.txt names an Intel CPU and the instance type c4-standard-48, '
    'when its machine is read, '
    'then the id is intel and the label names the maker and the instance type.',
    () {
      final machine = MachineRun.of(
        _run({
          'machine.txt':
              'machine: Linux bench 7.0.0 x86_64\n'
              'model name\t: INTEL(R) XEON(R) PLATINUM 8581C CPU @ 2.30GHz\n'
              'instance: relic-bench-sweep-intel c4-standard-48\n',
        }),
      );

      expect((machine.id, machine.label), ('intel', 'Intel, c4-standard-48'));
    },
  );

  test('Given a run on aarch64 whose machine.txt names no CPU model and no instance, '
      'when its machine is read, '
      'then the id is arm and the label is Arm.', () {
    final machine = MachineRun.of(
      _run({'machine.txt': 'machine: Linux bench 7.0.0 aarch64 GNU/Linux\n'}),
    );

    expect((machine.id, machine.label), ('arm', 'Arm'));
  });

  test(
    'Given two runs that booted on 9 Dec 2026, one of which ended on 10 Dec, '
    'when the data file is built without a date, '
    'then the file says the sweep ran on 9 and 10 Dec 2026.',
    () {
      final (:data, undescribed: _) = siteData([
        MachineRun(
          'intel',
          'Intel',
          _run({
            'boots.txt': '2026-12-09T17:51:05Z Example CPU\n',
            'complete.txt': '2026-12-10T07:48:20Z\n',
          }),
        ),
        MachineRun(
          'arm',
          'Arm',
          _run({'boots.txt': '2026-12-09T18:14:52Z Neoverse-V2\n'}),
        ),
      ], title: 'Sweep');

      expect(data['when'], '9 and 10 Dec 2026');
    },
  );

  test('Given a run that booted on 30 Nov 2026 and ended on 2 Dec 2026, '
      'when the data file is built without a date, '
      'then the file says the sweep ran from 30 Nov to 2 Dec 2026.', () {
    final (:data, undescribed: _) = siteData([
      MachineRun(
        'intel',
        'Intel',
        _run({
          'boots.txt': '2026-11-30T22:00:00Z Example CPU\n',
          'complete.txt': '2026-12-02T01:00:00Z\n',
        }),
      ),
    ], title: 'Sweep');

    expect(data['when'], '30 Nov to 2 Dec 2026');
  });

  group('Given the run of a machine with relic-native and shelf, a first round, an async pass, a WebSocket run, a micro step and a target the report does not describe,', () {
    late Directory run;

    void write(String path, Object? content) {
      final file = File(p.join(run.path, path))..createSync(recursive: true);
      file.writeAsStringSync(content is String ? content : jsonEncode(content));
    }

    setUp(() {
      run = Directory.systemTemp.createTempSync('site_data_test');
      write(
        'machine.txt',
        'machine: Linux bench 7.0.0 x86_64\n'
            'model name\t: Example CPU @ 2.30GHz\n'
            'cores: 24\n'
            'dart: Dart SDK version: 3.14.3 (stable) on "linux_x64"\n'
            'zrk: zrk 3.0.5\n'
            'shelf: 1.4.2\n'
            'deno: deno 2.9.9 (stable, release, x86_64-unknown-linux-gnu)\n'
            'load: --workloads=plaintext --connections=64 --seconds=5 '
            '--loads=0.75,1.0 --saturation-runs=5 --load-threads=8\n'
            'pmu: yes, CPUs 0-8 as a whole\n'
            'net: veth\n'
            'instance: bench-sweep c4-standard-48\n'
            'relic: main 86e580d\n'
            'image: Ubuntu 24.04.5 LTS\n'
            'kernel: 7.0.0-1021-gcp\n'
            'smt: notsupported\n',
      );
      write(
        'net.txt',
        'veth, 3 queues an end, servers on CPUs 0-8, load tools on 9-17, '
            'NAPI on 18-20 for vsrv and 21-23 for vcli\n',
      );
      final native = [
        _measurement('relic-native', load: 0.75),
        _measurement('relic-native'),
      ];
      write('relic-native.json', native);
      write('shelf.json', [_measurement('shelf')]);
      write('mystery.json', [_measurement('mystery')]);
      write('all.json', [...native, _measurement('shelf')]);
      write('round-1/relic-native.json', native);
      write('async/relic-native.json', [
        _measurement('relic-native'),
        _measurement('relic-native', workload: 'async'),
      ]);
      write(
        'relic-native-ws.ws.jsonl',
        '{"mode":"echo","size":64,"binary":false,"rate":228383}\n'
            '{"mode":"idle","connections":1000,"alive":1000}\n',
      );
      Map<String, Object?> bench(String name, double meanNs, {bool? base}) => {
        'name': name,
        'samples': 16,
        'is_baseline': ?base,
        'coordinates': {'group': 'lookup_static'},
        'throughput': {'type': 'elements', 'amount': 1000, 'unit': 'lookups'},
        'metrics': {'mean_ns': meanNs, 'cv': 0.012345},
        'counters': {
          'instructions_per_op': [400000, 410000],
        },
      };
      write('micro/aot.json', {
        'version': 1,
        'benchmarks': [
          bench('relic', 150000, base: true),
          bench('spanner', 82000),
        ],
      });
      write('micro/jit.json', {
        'version': 1,
        'benchmarks': [bench('relic', 140000, base: true)],
      });
    });

    tearDown(() => run.deleteSync(recursive: true));

    Map<String, Object?> machineOf(Map<String, Object?> data) =>
        (data['machines']! as List).single as Map<String, Object?>;

    test('when the data file is built, '
        'then the machine holds the combined rows with curves, the rows of the round and of the async pass, and the mystery target is reported as left out.', () {
      final (:data, :undescribed) = siteData([
        MachineRun('intel', 'Intel', run),
      ], title: 'Sweep');

      final at = {
        for (final (i, column) in measurementColumns.indexed) column: i,
      };
      final rows = machineOf(data)['rows']! as List<List<Object?>>;
      expect(
        [
          for (final row in rows)
            (
              row[at['pass']!],
              row[at['round']!],
              row[at['target']!],
              row[at['route']!],
              row[at['load']!],
              row[at['curve']!] != null,
            ),
        ],
        [
          ('http', 0, 'relic-native', 'plaintext', 0.75, true),
          ('http', 0, 'relic-native', 'plaintext', 1.0, true),
          ('http', 0, 'shelf', 'plaintext', 1.0, true),
          ('http', 1, 'relic-native', 'plaintext', 0.75, false),
          ('http', 1, 'relic-native', 'plaintext', 1.0, false),
          ('async', 0, 'relic-native', 'plaintext', 1.0, true),
          ('async', 0, 'relic-native', 'async', 1.0, true),
        ],
      );
      expect(undescribed, ['mystery']);
    });

    test('when the data file is built, '
        'then the setup holds the machine, the veth layout, the load settings and the software versions.', () {
      final (:data, undescribed: _) = siteData([
        MachineRun('intel', 'Intel', run),
      ], title: 'Sweep');

      expect(machineOf(data)['setup'], {
        'instance': 'c4-standard-48',
        'cpu': 'Example CPU @ 2.30GHz',
        'cpus': 24,
        'oneThreadPerCore': true,
        'image': 'Ubuntu 24.04.5 LTS',
        'kernel': '7.0.0-1021-gcp',
        'network': 'veth',
        'veth': {
          'servers': '0-8',
          'load': '9-17',
          'napi': ['18-20', '21-23'],
        },
        'loadTool': 'zrk 3.0.5',
        'connections': 64,
        'seconds': 5,
        'saturationRuns': 5,
        'loadThreads': 8,
        'loads': [0.75, 1.0],
        'counters': true,
        'software': [
          ['dart', '3.14.3'],
          ['shelf', '1.4.2'],
          ['relic', 'main 86e580d'],
        ],
      });
    });

    test('when the data file is built, '
        'then relic-native is in the family with the first palette slot, shelf in the neutral family named after it, and the WebSocket target has its echo and idle runs.', () {
      final (:data, undescribed: _) = siteData([
        MachineRun('intel', 'Intel', run),
      ], title: 'Sweep');

      expect(data['families'], [
        {'id': 'other', 'label': 'shelf', 'palette': null},
        {'id': 'zio', 'label': 'relic-native (Relic on zio)', 'palette': 0},
      ]);
      expect(machineOf(data)['webSockets'], [
        {
          'target': 'relic-native-ws',
          'echo': [
            {'mode': 'echo', 'size': 64, 'binary': false, 'rate': 228383},
          ],
          'idle': {'mode': 'idle', 'connections': 1000, 'alive': 1000},
        },
      ]);
    });

    test('when the data file is built, '
        'then the WebSocket target is among the targets, described as the server it runs.', () {
      final (:data, undescribed: _) = siteData([
        MachineRun('intel', 'Intel', run),
      ], title: 'Sweep');

      expect(
        (machineOf(data)['targets']! as List).where(
          (target) => (target as Map)['name'] == 'relic-native-ws',
        ),
        [
          {
            'name': 'relic-native-ws',
            'what': 'Relic on zio, 1 isolate',
            'mode': 'JIT',
            'fam': 'zio',
            'iso': 1,
            'tls': false,
          },
        ],
      );
    });

    test('when the data file is built, '
        'then the micro benchmarks hold a row an implementation with the figures of a lookup of each build that ran it.', () {
      final (:data, undescribed: _) = siteData([
        MachineRun('intel', 'Intel', run),
      ], title: 'Sweep');

      expect(machineOf(data)['micro'], [
        {
          'group': 'lookup_static',
          'name': 'relic',
          'unit': 'lookup',
          'fam': 'zio',
          'baseline': true,
          'aot': {'ns': 150, 'cv': 0.0123, 'instructions': 405, 'samples': 16},
          'jit': {'ns': 140, 'cv': 0.0123, 'instructions': 405, 'samples': 16},
        },
        {
          'group': 'lookup_static',
          'name': 'spanner',
          'unit': 'lookup',
          'fam': 'other',
          'baseline': false,
          'aot': {'ns': 82, 'cv': 0.0123, 'instructions': 405, 'samples': 16},
        },
      ]);
    });

    test('when the data file is built, '
        'then the version of deno, which no target of the run uses, is not in the software.', () {
      final (:data, undescribed: _) = siteData([
        MachineRun('intel', 'Intel', run),
      ], title: 'Sweep');

      final software = (machineOf(data)['setup']! as Map)['software'] as List;
      expect(
        [for (final entry in software) (entry as List).first],
        ['dart', 'shelf', 'relic'],
      );
    });

    test('when a run of deno is added and the data file is built, '
        'then the version of deno is in the software.', () {
      write('deno.json', [_measurement('deno')]);

      final (:data, undescribed: _) = siteData([
        MachineRun('intel', 'Intel', run),
      ], title: 'Sweep');

      expect(
        (machineOf(data)['setup']! as Map)['software'],
        contains(equals(['deno', '2.9.9'])),
      );
    });

    test('when the data file is built for the public with shelf private, '
        'then shelf has no target and no row in it, and it has no note.', () {
      final (:data, undescribed: _) = siteData(
        [MachineRun('intel', 'Intel', run)],
        title: 'Sweep',
        public: true,
        private: {'shelf'},
      );

      final machine = machineOf(data);
      final target = measurementColumns.indexOf('target');
      expect([
        for (final t in machine['targets']! as List) (t as Map)['name'],
      ], isNot(contains('shelf')));
      expect([
        for (final row in machine['rows']! as List<List<Object?>>) row[target],
      ], isNot(contains('shelf')));
      expect(data['note'], isNull);
    });

    test('when the data file is built with a note and shelf private, '
        'then shelf is in it and the note begins by saying the page holds its private results.', () {
      final (:data, undescribed: _) = siteData(
        [MachineRun('intel', 'Intel', run)],
        title: 'Sweep',
        note: 'Built early.',
        private: {'shelf'},
      );

      expect([
        for (final t in machineOf(data)['targets']! as List) (t as Map)['name'],
      ], contains('shelf'));
      expect(
        data['note'],
        'Not for sharing: the page holds the private results of shelf. '
        'Built early.',
      );
    });

    test('when the data file is built without the names that start with shelf, '
        'then no target, row or software of that name is in the file.', () {
      final (:data, undescribed: _) = siteData(
        [MachineRun('intel', 'Intel', run)],
        title: 'Sweep',
        exclude: RegExp('^shelf'),
      );

      expect(jsonEncode(data), isNot(contains('shelf')));
    });

    test(
      'when the data file is built with only the names that start with relic, '
      'then the targets and rows are those of relic-native, and the software and the micro benchmarks are all there.',
      () {
        final (:data, undescribed: _) = siteData(
          [MachineRun('intel', 'Intel', run)],
          title: 'Sweep',
          only: RegExp('^relic'),
        );

        final machine = machineOf(data);
        final target = measurementColumns.indexOf('target');
        expect([
          for (final t in machine['targets']! as List) (t as Map)['name'],
        ], unorderedEquals(['relic-native', 'relic-native-ws']));
        expect(
          {
            for (final row in machine['rows']! as List<List<Object?>>)
              row[target],
          },
          {'relic-native'},
        );
        expect((machine['setup']! as Map)['software'], [
          ['dart', '3.14.3'],
          ['shelf', '1.4.2'],
          ['relic', 'main 86e580d'],
        ]);
        expect(
          [
            for (final bench in machine['micro']! as List)
              (bench as Map)['name'],
          ],
          ['relic', 'spanner'],
        );
      },
    );
  });
}
