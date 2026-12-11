import 'package:benchmark_site/src/view/web_sockets.dart';
import 'package:jaspr/dom.dart' show button;
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';

import 'fixture.dart';

/// The texts of the charts of the CSS class [classes], in the order they
/// are drawn.
List<String> _texts(String classes) => [
  for (final element
      in find
          .byComponentPredicate(
            (component) =>
                component is DomComponent &&
                component.tag == 'text' &&
                component.attributes?['class'] == classes,
          )
          .evaluate())
    if ((element.component as DomComponent).children case [
      Text(:final text),
      ...,
    ])
      text,
];

/// An echo run of [size]-byte messages at [rate] a second with a 99th
/// percentile of [p99] microseconds.
Map<String, Object?> _echo(
  int size,
  double rate, {
  bool binary = false,
  int p99 = 200,
  double cores = 1.98,
}) => {
  'mode': 'echo',
  'size': size,
  'binary': binary,
  'rate': rate,
  'p50_us': p99 ~/ 2,
  'p90_us': p99 * 3 ~/ 4,
  'p99_us': p99,
  'max_us': p99 * 4,
  'server_cores': cores,
  'errors': 0,
};

void main() {
  group('Given alpha-ws on two isolates echoing 500,000 64-byte text messages a second, beta-ws on one isolate echoing 100,000 with half a core busy, and beta-ws-tls.', () {
    late WebSockets view;

    setUp(() {
      final example = sweep([
        machine(
          'east',
          targets: [
            target('alpha-ws', ways: 2),
            target('beta-ws', family: 'other'),
            target('beta-ws-tls', family: 'other', tls: true),
          ],
          rows: [],
          webSockets: [
            {
              'target': 'alpha-ws',
              'echo': [
                _echo(64, 500000),
                _echo(1024, 450000, binary: true, p99: 300),
              ],
              'idle': {
                'mode': 'idle',
                'connections': 10000,
                'alive': 10000,
                'bytes_per_connection': 4608,
              },
            },
            {
              'target': 'beta-ws',
              'echo': [_echo(64, 100000, p99: 100, cores: 0.5)],
              'idle': {
                'mode': 'idle',
                'connections': 10000,
                'alive': 10000,
                'bytes_per_connection': 2048,
              },
            },
            {
              'target': 'beta-ws-tls',
              'echo': [_echo(64, 80000)],
              'idle': null,
            },
          ],
        ),
      ]);
      view = WebSockets(
        sweep: example,
        machine: example.machine('east'),
        shows: (target) => target != null && !target.tls,
      );
    });

    testComponents('when the charts are built, '
        'then the rates come fastest first with the idle cores of beta '
        'noted, the round trips by their 99th percentile and the memory '
        'of an idle connection least first, without the HTTPS run', (
      tester,
    ) async {
      tester.pumpComponent(view);

      expect(_texts('name'), [
        'alpha-ws',
        'beta-ws',
        'beta-ws',
        'alpha-ws',
        'beta-ws',
        'alpha-ws',
      ]);
      expect(_texts('val'), [
        '500.0k',
        '100.0k',
        '0.10 ms',
        '0.20 ms',
        '2.0 KiB',
        '4.5 KiB',
      ]);
      expect(find.text(' 0.50 of 1 cores'), findsOneComponent);
      expect(find.textContaining('with 10,000 open'), findsOneComponent);
    });

    testComponents('when the binary messages are picked, '
        'then the rate and the round trip charts show the one target that '
        'sent them', (tester) async {
      tester.pumpComponent(view);

      await tester.click(find.componentWithText(button, '1024 B binary'));

      expect(_texts('val').take(2), ['450.0k', '0.30 ms']);
    });
  });
}
