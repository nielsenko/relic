import 'package:benchmark_site/src/view/micro.dart';
import 'package:jaspr/dom.dart' show figcaption, td;
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';

import 'fixture.dart';

/// The texts of [type] and what it holds, in the order of the page.
List<String> _texts(Type type) => [
  for (final element in find.byType(type).evaluate())
    find
        .descendant(
          of: find.byElementPredicate((found) => found == element),
          matching: find.byType(Text),
        )
        .evaluate()
        .map((text) => (text.component as Text).text)
        .join(),
];

/// The texts of the charts of the CSS class [classes], in the order they
/// are drawn.
List<String> _svgTexts(String classes) => [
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

/// A micro benchmark of [group] that took [aot] nanoseconds a lookup
/// ahead of time and [jit] on the VM.
Map<String, Object?> _bench(
  String group,
  String name, {
  required double aot,
  double? jit,
  bool baseline = false,
}) => {
  'group': group,
  'name': name,
  'unit': 'lookup',
  'fam': name == 'relic' ? 'ours' : 'other',
  'baseline': baseline,
  'aot': {'ns': aot, 'cv': 0.02, 'instructions': 400.0, 'samples': 16},
  if (jit != null)
    'jit': {'ns': jit, 'cv': 0.03, 'instructions': null, 'samples': 16},
};

void main() {
  testComponents('Given the baseline relic at 150 ns a lookup ahead of time '
      'and 140 on the VM, and spanner at 75 ahead of time alone, in '
      'lookup_static, and relic in a group of its own, '
      'when the micro benchmarks are shown, '
      'then the known group comes first, relic heads it with a pair of '
      'bars, and the table gives spanner twice the speed of the '
      'baseline', (tester) async {
    final example = sweep([
      machine(
        'east',
        targets: [],
        rows: [],
        micro: [
          _bench('zeta', 'relic', aot: 10, baseline: true),
          _bench('lookup_static', 'spanner', aot: 75),
          _bench('lookup_static', 'relic', aot: 150, jit: 140, baseline: true),
        ],
      ),
    ]);

    tester.pumpComponent(microBenchmarks(example, example.machine('east')));

    expect(_texts(figcaption), [
      'lookup_static ns a lookup',
      'zeta ns a lookup',
    ]);
    expect(_svgTexts('name'), ['relic', 'spanner', 'relic']);
    expect(_svgTexts('val'), ['150', '140', '75.0', '10.0']);
    final cells = _texts(td);
    expect(
      [
        for (var at = 0; at < cells.length; at += 11)
          cells.sublist(at, at + 11),
      ],
      [
        [
          'lookup_static',
          'relic',
          'lookup',
          '150.0',
          'baseline',
          '400',
          '2.0%',
          '140.0',
          'baseline',
          '-',
          '3.0%',
        ],
        [
          'lookup_static',
          'spanner',
          'lookup',
          '75.0',
          '2.00x',
          '400',
          '2.0%',
          '-',
          '-',
          '-',
          '-',
        ],
        [
          'zeta',
          'relic',
          'lookup',
          '10.0',
          'baseline',
          '400',
          '2.0%',
          '-',
          '-',
          '-',
          '-',
        ],
      ],
    );
    expect(find.text('16 samples a benchmark.'), findsOneComponent);
  });

  testComponents('Given a machine without micro benchmarks, '
      'when they are shown, '
      'then a line says so', (tester) async {
    final example = sweep([machine('east', targets: [], rows: [])]);

    tester.pumpComponent(microBenchmarks(example, example.machine('east')));

    expect(
      find.text('This machine has no micro benchmarks.'),
      findsOneComponent,
    );
  });
}
