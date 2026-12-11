import 'package:benchmark/src/counters.dart';
import 'package:test/test.dart';

void main() {
  test('Given a list of numbers and ranges as taskset -c writes one, '
      'when it is parsed, '
      'then every CPU of it is there once, in order.', () {
    expect(parseCpuList('0-2,5,7-8,5'), [0, 1, 2, 5, 7, 8]);
  });

  test('Given a list with a range that runs backwards, '
      'when it is parsed, '
      'then it throws a FormatException that names the list.', () {
    expect(
      () => parseCpuList('0-2,5-3'),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          'message',
          'Not a list of CPUs: 0-2,5-3',
        ),
      ),
    );
  });

  test('Given a list with a stride, which taskset takes and this does not, '
      'when it is parsed, '
      'then it throws a FormatException.', () {
    expect(() => parseCpuList('0-6:2'), throwsFormatException);
  });
}
