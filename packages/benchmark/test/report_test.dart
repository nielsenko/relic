import 'package:benchmark/src/sweep/report.dart';
import 'package:test/test.dart';

void main() {
  test('Given the WebSocket target of two Relic isolates on zio over TLS, '
      'when it is described, '
      'then it keeps its name and is the server it runs, over TLS.', () {
    expect(describeTarget('relic-native2-ws-tls'), {
      'name': 'relic-native2-ws-tls',
      'what': 'Relic on zio, 2 isolates',
      'mode': 'JIT',
      'fam': 'zio',
      'iso': 2,
      'tls': true,
    });
  });

  test('Given the AOT build of a target an older sweep named native2, '
      'when it is described, '
      'then it has the name of now and runs as AOT.', () {
    expect(describeTarget('native2-aot'), {
      'name': 'relic-native2-aot',
      'what': 'Relic on zio, 2 isolates',
      'mode': 'AOT',
      'fam': 'zio',
      'iso': 2,
      'tls': false,
    });
  });

  test('Given a server the report does not know, '
      'when it is described, '
      'then there is no description.', () {
    expect(describeTarget('mystery-ws'), isNull);
  });
}
