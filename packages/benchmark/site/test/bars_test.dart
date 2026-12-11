import 'package:benchmark_site/src/charts/bars.dart';
import 'package:jaspr/jaspr.dart';
import 'package:jaspr_test/jaspr_test.dart';

/// The elements of the chart with [tag], in the order they are drawn.
List<DomComponent> _elements(String tag) => [
  for (final element
      in find
          .byComponentPredicate(
            (component) => component is DomComponent && component.tag == tag,
          )
          .evaluate())
    element.component as DomComponent,
];

Bar _bar(double value) =>
    Bar(value, fill: 'red', label: '$value', hint: 'bar of $value');

void main() {
  testComponents('Given a row of two bars and a row of one, '
      'when they are charted, '
      'then each bar has a group of its own, the name of the first row '
      'stands between its two bars, and the second row starts below them', (
    tester,
  ) async {
    tester.pumpComponent(
      bars(
        [
          (name: 'pair', bars: [_bar(2), _bar(4)]),
          (name: 'single', bars: [_bar(1)]),
        ],
        label: 'Example',
        tick: (tick, _) => '$tick',
      )!,
    );

    final groups = _elements('g');
    expect(groups, hasLength(3));
    final paths = _elements('path');
    final names = [
      for (final text in _elements('text'))
        if (text.attributes?['class'] == 'name') text,
    ];
    double attribute(DomComponent element, String name) =>
        double.parse(element.attributes![name]!);
    // The bars are 16 high with 2 between the bars of a row and 8
    // between rows, from 4 below the top margin of 8.
    expect(
      [for (final path in paths) path.attributes?['d']?.split(' ').first],
      ['M200,12', 'M200,30', 'M200,54'],
    );
    expect([for (final name in names) attribute(name, 'y')], [33, 66]);
    expect(find.text('pair'), findsOneComponent);
  });

  testComponents('Given a bar stacked from parts of 1, 3 and 4 on an axis '
      'that ends at 8, '
      'when it is charted, '
      'then the parts run on from each other with a gap of two between '
      'them, the last one rounded, each with its own hint', (tester) async {
    tester.pumpComponent(
      bars(
        [
          (
            name: 'stack',
            bars: [
              Bar.stacked(
                [
                  (value: 1, fill: 'red', hint: 'one'),
                  (value: 3, fill: 'green', hint: 'three'),
                  (value: 4, fill: 'blue', hint: 'four'),
                ],
                label: '8',
                hint: 'all',
              ),
            ],
          ),
        ],
        label: 'Example',
        tick: (tick, _) => '$tick',
      )!,
    );

    // The plot is 530 wide from 200, so a unit of the axis is 66.25.
    expect(
      [
        for (final rect in _elements('rect'))
          if (rect.attributes?['class'] == 'bar')
            (rect.attributes!['x'], rect.attributes!['width']),
      ],
      [('200', '65.3'), ('267.3', '196.8')],
    );
    expect(
      _elements('path').single.attributes?['d']?.split(' ').first,
      'M466,12',
    );
    expect(_elements('title'), hasLength(4));
    expect(find.text('three'), findsOneComponent);
  });
}
