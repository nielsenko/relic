import 'package:benchmark/src/sweep/sweep.dart';
import 'package:test/test.dart';

void main() {
  test('Given a progress log with a run that exited with 0, '
      'when the finished runs are read, '
      'then the run is one of them under the name of its line.', () {
    final finished = finishedRuns([
      'relic-native variant-stack round 2 async exit 0',
    ]);

    expect(finished, {'relic-native variant-stack round 2 async'});
  });

  test('Given a run whose line counts its packets after the exit code, '
      'when the finished runs are read, '
      'then the run is one of them.', () {
    final finished = finishedRuns([
      'hyper4 exit 0, 1532984 packets through NAPI',
    ]);

    expect(finished, {'hyper4'});
  });

  test('Given a run that exited with 1, '
      'when the finished runs are read, '
      'then the run is not one of them.', () {
    final finished = finishedRuns(['shelf round 1 exit 1']);

    expect(finished, isEmpty);
  });

  test('Given a run whose load tool a signal ended, '
      'when the finished runs are read, '
      'then the run is not one of them.', () {
    final finished = finishedRuns([
      'relic-io round 1 exit -15, 48211 packets through NAPI',
    ]);

    expect(finished, isEmpty);
  });

  test('Given a run that failed first and exited with 0 on its second try, '
      'when the finished runs are read, '
      'then the run is one of them.', () {
    final finished = finishedRuns(['dusty-ws exit -15', 'dusty-ws exit 0']);

    expect(finished, {'dusty-ws'});
  });

  test('Given a run that exited with 0 first and failed on its second try, '
      'when the finished runs are read, '
      'then the run is not one of them.', () {
    final finished = finishedRuns(['dusty-ws exit 0', 'dusty-ws exit 1']);

    expect(finished, isEmpty);
  });

  test('Given a target that exited with 0 in round 1 and with 1 in round 2, '
      'when the finished runs are read, '
      'then only its run of round 1 is one of them.', () {
    final finished = finishedRuns([
      'hyper round 1 exit 0',
      'hyper round 2 exit 1',
    ]);

    expect(finished, {'hyper round 1'});
  });

  test('Given a progress log whose lines record no exit, '
      'when the finished runs are read, '
      'then there are none.', () {
    final finished = finishedRuns([
      'start 2026-12-09 22:58:01.123456',
      'resuming after 0 finished runs',
      'postgres up at 10.77.0.2:5432',
      'combined 2 rounds of 93 results',
      'done 2026-12-10 13:41:07.654321',
    ]);

    expect(finished, isEmpty);
  });
}
