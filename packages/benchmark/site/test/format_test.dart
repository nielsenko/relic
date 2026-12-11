import 'package:benchmark_site/src/format.dart';
import 'package:test/test.dart';

void main() {
  test('Given numbers of four to seven digits, '
      'when they are grouped, '
      'then a comma stands between every three digits of the whole part.', () {
    expect(grouped(999), '999');
    expect(grouped(1000), '1,000');
    expect(grouped(1234567), '1,234,567');
    expect(grouped(-1234.56, 1), '-1,234.6');
    expect(grouped(115839.04, 1), '115,839.0');
  });

  test('Given latencies under ten, under a hundred and above, '
      'when they are formatted, '
      'then they have three, two and one decimals.', () {
    expect(latency(0.0952), '0.095');
    expect(latency(9.9994), '9.999');
    expect(latency(10), '10.00');
    expect(latency(158.44), '158.4');
  });

  test('Given a share and a rate, '
      'when they are formatted, '
      'then the share is a whole percentage and the rate has one decimal.', () {
    expect(percent(0.75), '75%');
    expect(percent(0.0749), '7%');
    expect(thousands(143.449), '143.4k');
  });

  test('Given coordinates with and without a fraction, '
      'when they are formatted, '
      'then they have one decimal at most.', () {
    expect(coordinate(200), '200');
    expect(coordinate(12.34), '12.3');
    expect(coordinate(0.96), '1');
  });
}
