import 'package:benchmark/src/cpu.dart';
import 'package:test/test.dart';

void main() {
  test('Given closed-loop runs that kept 3.88 of four isolates busy, '
      'when the server is checked for being filled, '
      'then it is, at 97 percent of its isolates.', () {
    expect(isFilled([3.9, 3.86], 4), isTrue);
  });

  test('Given closed-loop runs that kept 3.6 of four isolates busy, '
      'when the server is checked for being filled, '
      'then it is not.', () {
    expect(isFilled([3.6, 3.6], 4), isFalse);
  });

  test('Given a server whose number of isolates is not known, '
      'when it is checked for being filled, '
      'then there is no answer.', () {
    expect(isFilled([3.9], null), isNull);
  });

  test('Given a server whose CPU time could not be read in any run, '
      'when it is checked for being filled, '
      'then there is no answer.', () {
    expect(isFilled([], 4), isNull);
  });
}
