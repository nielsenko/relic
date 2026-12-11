import 'package:benchmark_site/src/view/kernel_step.dart';
import 'package:jaspr/dom.dart' show button;
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';

import 'fixture.dart';

/// The elements with [tag] and the CSS class [classes], in the order they
/// are drawn.
List<DomComponent> _elements(String tag, String classes) => [
  for (final element
      in find
          .byComponentPredicate(
            (component) =>
                component is DomComponent &&
                component.tag == tag &&
                component.attributes?['class'] == classes,
          )
          .evaluate())
    element.component as DomComponent,
];

/// The texts of the charts of the CSS class [classes], in the order they
/// are drawn.
List<String> _texts(String classes) => [
  for (final text in _elements('text', classes))
    if (text.children case [Text(:final text), ...]) text,
];

/// A table of the kernel step with [head] and [rows].
Map<String, Object?> _table(
  String title,
  List<String> head,
  List<List<String>> rows,
) => {
  'title': title,
  'notes': <String>[],
  'head': head,
  'right': [for (final (index, _) in head.indexed) index > 1],
  'rows': rows,
};

void main() {
  group('Given the kernel step of alpha and the AOT build beta on /plaintext and /headers.', () {
    late KernelStep step;

    setUp(() {
      final example = sweep([
        machine(
          'east',
          targets: [
            target('alpha'),
            target('beta-aot', mode: 'AOT'),
          ],
          rows: [],
          kernel: [
            _table(
              'User and system time',
              [
                'server',
                'workload',
                'requests/s',
                'user us',
                'system us',
                'NAPI us',
              ],
              [
                ['alpha', 'plaintext', '100,000', '4.00', '2.00', '1.00'],
                ['beta-aot', 'plaintext', '200,000', '1.50', '1.00', '0.50'],
                ['alpha', 'headers', '80,000', '6.00', '2.00', '1.00'],
                ['beta-aot', 'headers', '150,000', '9.00', '1.00', '0.50'],
              ],
            ),
            _table(
              'Instructions and cycles',
              [
                'server',
                'workload',
                'requests/s',
                'instructions user',
                'instructions kernel',
                'cycles user',
                'cycles kernel',
              ],
              [
                ['alpha', 'plaintext', '100,000', '30.0', '10.0', '9.0', '8.0'],
                [
                  'beta-aot',
                  'plaintext',
                  '200,000',
                  '20.0',
                  '5.0',
                  '7.0',
                  '6.0',
                ],
              ],
            ),
            _table(
              'System calls per request, perf',
              [
                'server',
                'workload',
                'requests/s',
                'calls per request',
                'largest, per request',
              ],
              [
                ['alpha', 'plaintext', '100,000', '4.00', 'write 2.00'],
                ['beta-aot', 'plaintext', '200,000', '-', ''],
              ],
            ),
          ],
        ),
      ]);
      step = KernelStep(sweep: example, machine: example.machine('east'));
    });

    testComponents('when the charts are built, '
        'then the time, the instructions and the cycles of each server '
        'split into a full user part and a pale kernel part, the least '
        'first, and the server without a count of its system calls has no '
        'bar there', (tester) async {
      tester.pumpComponent(step);

      expect(_texts('val'), [
        '2.5 us',
        '6.0 us',
        '25.0k',
        '13.0k',
        '40.0k',
        '17.0k',
        '4.00',
      ]);
      expect(_texts('name'), [
        'beta-aot',
        'alpha',
        'beta-aot',
        'alpha',
        'alpha',
      ]);
      expect(find.text(' cycles'), findsNComponents(2));
      expect(_elements('path', 'bar pale'), hasLength(6));
      expect(
        _elements('rect', 'bar').first.attributes?['fill'],
        'url(#hatch-0)',
      );
    });

    testComponents('when /headers is picked, '
        'then the time chart shows that route and the other six say that '
        'no server has their figures', (tester) async {
      tester.pumpComponent(step);

      await tester.click(find.componentWithText(button, '/headers'));

      expect(_texts('val'), ['8.0 us', '10.0 us']);
      expect(
        find.text('No server has these figures on this route.'),
        findsNComponents(6),
      );
    });
  });

  group('Given the breakdowns of alpha on /plaintext by thread, library and call.', () {
    late KernelStep step;

    setUp(() {
      final example = sweep([
        machine(
          'east',
          targets: [target('alpha')],
          rows: [],
          kernel: [
            _table(
              'User and system time',
              ['server', 'workload', 'requests/s', 'user us', 'system us'],
              [
                ['alpha', 'plaintext', '100,000', '4.00', '2.00'],
              ],
            ),
            _table(
              'Instructions and cycles',
              [
                'server',
                'workload',
                'requests/s',
                'instructions user',
                'instructions kernel',
                'threads, k instructions',
              ],
              [
                [
                  'alpha',
                  'plaintext',
                  '100,000',
                  '30.0',
                  '10.0',
                  'DartWorker 30.0, napi/vsrv-1 6.0, dart:io EventHa 2.0',
                ],
              ],
            ),
            _table(
              'User instructions by library',
              ['server', 'workload', 'instructions user', 'by library'],
              [
                [
                  'alpha',
                  'plaintext',
                  '30.0',
                  'Dart JIT code 20.0, dartvm 8.0, libc.so.6 1.9, [vdso] 0.1',
                ],
              ],
            ),
            _table(
              'System calls per request, perf',
              [
                'server',
                'workload',
                'requests/s',
                'calls per request',
                'largest, per request',
                'threads, calls per request',
              ],
              [
                [
                  'alpha',
                  'plaintext',
                  '100,000',
                  '4.00',
                  'write 1.00, read 1.00, epoll_wait 1.00, epoll_ctl 0.00',
                  'DartWorker 3.00, dart:io EventHa 1.00',
                ],
              ],
            ),
            _table(
              'System calls per request, strace',
              [
                'server',
                'workload',
                'requests/s',
                'calls per request',
                'largest, per request',
              ],
              [
                [
                  'alpha',
                  'plaintext',
                  '10,000',
                  '4.00',
                  'rt_sigprocmask 1.00, write 1.00, read 1.00, epoll_wait 1.00',
                ],
              ],
            ),
          ],
        ),
      ]);
      step = KernelStep(sweep: example, machine: example.machine('east'));
    });

    testComponents('when the charts are built, '
        'then each listing stacks into a bar a source, its kinds in their '
        'order with what the list leaves of the total as other', (
      tester,
    ) async {
      tester.pumpComponent(step);

      expect(_texts('val'), [
        '6.0 us',
        '40.0k',
        '40.0k',
        '30.0k',
        '4.00',
        '4.00',
        '4.00',
      ]);
      // The full bars of the time and the instructions charts come
      // first, then the parts of a stacked bar a source.
      final fills = [
        for (final element
            in find
                .byComponentPredicate(
                  (component) =>
                      component is DomComponent &&
                      (component.tag == 'rect' || component.tag == 'path') &&
                      component.attributes?['class'] == 'bar',
                )
                .evaluate())
          (element.component as DomComponent).attributes!['fill']!,
      ];
      expect(fills.skip(2), [
        // Threads.
        'var(--part-1)',
        'var(--part-2)',
        'var(--part-4)',
        'var(--other)',
        // Libraries.
        'var(--part-1)',
        'var(--part-2)',
        'var(--part-4)',
        'var(--other)',
        // Calls, perf.
        'var(--part-1)',
        'var(--part-2)',
        'var(--part-3)',
        'var(--other)',
        // Calls, strace.
        'var(--part-1)',
        'var(--part-2)',
        'var(--part-3)',
        'var(--part-6)',
        // Calls by thread.
        'var(--part-1)',
        'var(--part-2)',
      ]);
      expect(
        find.text(
          'alpha  /plaintext\n100,000 requests a second in the window\n'
          '4.00 by perf\nother 1.00, 25%\nunnamed 1.00',
        ),
        findsOneComponent,
      );
    });

    testComponents('when the charts are built, '
        'then a legend over each names the kinds it draws, with the names '
        'each took when they differ from its own', (tester) async {
      tester.pumpComponent(step);

      expect(find.text('NAPI threads: napi/vsrv-1'), findsOneComponent);
      expect(find.text('other: unnamed'), findsNComponents(2));
      expect(find.text('other: [vdso]'), findsOneComponent);
      expect(find.text('send: write'), findsOneComponent);
      expect(find.text('rt_sigprocmask'), findsOneComponent);
    });
  });
}
