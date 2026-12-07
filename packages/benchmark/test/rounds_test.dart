import 'package:benchmark/src/sweep/rounds.dart';
import 'package:test/test.dart';

/// A measurement of one round, as http_load writes it, with the fields
/// the combining reads.
Map<String, dynamic> _measurement({
  required List<double> saturationCores,
  required bool saturationFilled,
}) => {
  'target': 'relic-native4',
  'workload': 'plaintext',
  'load': 1.0,
  'offeredRps': 900000,
  'errors': 0,
  'nonOk': 0,
  'saturationRuns': [900000, 900000],
  'saturationCores': saturationCores,
  'ways': 4,
  'saturationFilled': saturationFilled,
};

void main() {
  test(
    'Given a first round that filled a four-isolate server and a second that did not, with 3.7 cores over all their closed-loop runs, '
    'when the rounds are combined, '
    'then the measurement holds the cores of every run and is unfilled.',
    () {
      final combined = combineMeasurements([
        [
          _measurement(saturationCores: [3.9, 3.9], saturationFilled: true),
        ],
        [
          _measurement(saturationCores: [3.5, 3.5], saturationFilled: false),
        ],
      ]).single;

      expect(combined['saturationCores'], [3.9, 3.9, 3.5, 3.5]);
      expect(combined['saturationFilled'], isFalse);
    },
  );
}
