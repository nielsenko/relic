import 'package:benchmark_site/src/view/tables.dart';
import 'package:jaspr/dom.dart' show td, th;
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';

import 'fixture.dart';

/// The texts of the cells of [type], `th` or `td`, in the order of the
/// page.
List<String> _cells(Type type) => [
  for (final cell in find.byType(type).evaluate())
    for (final text
        in find
            .descendant(
              of: find.byElementPredicate((element) => element == cell),
              matching: find.byType(Text),
            )
            .evaluate())
      (text.component as Text).text,
];

void main() {
  testComponents('Given a target that saturated /plaintext at 100,000 and '
      '/db at 40,000 requests a second, the last without filling the server, '
      'when the table of the routes that wait is built, '
      'then it has a column a route and a star on the unfilled rate', (
    tester,
  ) async {
    final example = sweep([
      machine(
        'east',
        targets: [target('alpha')],
        rows: [
          run('alpha', pass: 'async', rate: 100000),
          run(
            'alpha',
            pass: 'async',
            route: 'db',
            rate: 40000,
            more: {'filled': false},
          ),
        ],
      ),
    ]);

    tester.pumpComponent(waitRoutesTable(example, example.machine('east')));

    expect(_cells(th), ['target', '/plaintext', '/db', 'cores, /plaintext']);
    expect(_cells(td), ['alpha', '100,000', '40,000*', '0.99']);
    expect(find.textContaining('left the server unfilled'), findsOneComponent);
  });

  testComponents('Given a target with an echo run of 64-byte text messages '
      'and a run of 1,000 idle connections, '
      'when the WebSocket tables are built, '
      'then the first table has its rate, its 99th percentile, its cores '
      'and what an idle connection holds', (tester) async {
    final example = sweep([
      machine(
        'east',
        targets: [target('alpha')],
        rows: [],
        webSockets: [
          {
            'target': 'alpha',
            'echo': [
              {
                'mode': 'echo',
                'connections': 64,
                'opened': 64,
                'size': 64,
                'binary': false,
                'seconds': 3.001,
                'round_trips': 360123,
                'rate': 120001.4,
                'p50_us': 490,
                'p90_us': 517,
                'p99_us': 935,
                'max_us': 1176,
                'server_cores': 1.003,
                'server_rss_kib': 285624,
                'errors': 0,
              },
            ],
            'idle': {
              'mode': 'idle',
              'connections': 1000,
              'opened': 1000,
              'alive': 1000,
              'connect_seconds': 0.26,
              'rss_before_kib': 282452,
              'rss_after_kib': 285752,
              'bytes_per_connection': 3379.2,
            },
          },
        ],
      ),
    ]);

    tester.pumpComponent(webSocketTables(example, example.machine('east')));

    expect(_cells(th).take(6), [
      'target',
      '64 B text',
      'p99 us',
      'cores, 64 B text',
      'idle alive',
      'idle, bytes a connection',
    ]);
    expect(_cells(td).take(6), [
      'alpha',
      '120,001',
      '935',
      '1.00',
      '1,000',
      '3,379',
    ]);
    // The folded tables give every figure as the run recorded it.
    expect(find.text('3.001'), findsOneComponent);
    expect(find.text('120,001.4'), findsOneComponent);
    expect(find.text('3,379.2'), findsOneComponent);
  });

  testComponents('Given the kernel step of a server with a table of its '
      'times, one of its instructions and one of its system calls, '
      'when the kernel tables are built, '
      'then the first table joins the three by server and route', (
    tester,
  ) async {
    Map<String, Object?> table(String title, List<String> head, String cell) =>
        {
          'title': title,
          'notes': ['About $title.'],
          'head': ['server', 'workload', ...head],
          'right': [false, false, for (final _ in head) true],
          'rows': [
            ['alpha', 'plaintext', for (final _ in head) cell],
          ],
        };
    final example = sweep([
      machine(
        'east',
        targets: [target('alpha')],
        rows: [],
        kernel: [
          table('User and system time', [
            'requests/s',
            'user us',
            'system us',
            'NAPI us',
          ], '1.5'),
          table('Instructions and cycles', [
            'instructions user',
            'instructions kernel',
          ], '20.1'),
          table('System calls per request, perf', ['calls per request'], '2.0'),
        ],
      ),
    ]);

    tester.pumpComponent(kernelTables(example.machine('east')));

    expect(_cells(td).take(9), [
      'alpha',
      'plaintext',
      '1.5',
      '1.5',
      '1.5',
      '1.5',
      '20.1',
      '20.1',
      '2.0',
    ]);
    expect(find.text('About Instructions and cycles.'), findsOneComponent);
  });

  testComponents('Given a machine without async runs, WebSocket runs or a '
      'kernel step, '
      'when the three tables are built, '
      'then each says what the machine lacks', (tester) async {
    final example = sweep([machine('east', targets: [], rows: [])]);
    final east = example.machine('east');

    tester.pumpComponent(
      .fragment([
        waitRoutesTable(example, east),
        webSocketTables(example, east),
        kernelTables(east),
      ]),
    );

    expect(
      find.text('This machine has no runs on these routes.'),
      findsOneComponent,
    );
    expect(find.text('This machine has no WebSocket runs.'), findsOneComponent);
    expect(find.text('This machine has no kernel step.'), findsOneComponent);
  });
}
