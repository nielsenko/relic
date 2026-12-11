import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'targets.dart';

/// Names older sweeps gave targets, and the names they have now.
const _renamed = <String, String>{
  'native': 'relic-native',
  'native-handler': 'relic-native-handler',
  'native2': 'relic-native2',
  'native2-handler': 'relic-native2-handler',
  'native4': 'relic-native4',
  'native4-handler': 'relic-native4-handler',
  'io': 'relic-io',
  'io2': 'relic-io2',
  'io4': 'relic-io4',
  'io-handler': 'relic-io-handler',
};

/// What each server is, by the name of its targets without the `-ws`,
/// `-aot` and `-tls` suffixes: a description, how the server runs, its family in the charts
/// and its threads, executors or isolates.
const _described = <String, (String, String, String, int)>{
  'hyper2': ('bare Rust, 2 threads', 'native', 'other', 2),
  'dusty2': ('bare Zig on zio, 2 executors', 'native', 'other', 2),
  'shelf2': ('shelf on dart:io, 2 isolates', 'JIT', 'other', 2),
  'relic-native2': ('Relic on zio, 2 isolates', 'JIT', 'zio', 2),
  'relic-native2-handler': (
    'Relic on zio, 2 isolates, no router',
    'JIT',
    'zio',
    2,
  ),
  'hyper': ('bare Rust, 1 thread', 'native', 'other', 1),
  'hyper4': ('bare Rust, 4 threads', 'native', 'other', 4),
  'deno': ('bare Deno.serve', 'native', 'other', 1),
  'bun': ('bare Bun.serve', 'native', 'other', 1),
  'dusty': ('bare Zig on zio, 1 executor', 'native', 'other', 1),
  'dusty4': ('bare Zig on zio, 4 executors', 'native', 'other', 4),
  'shelf': ('shelf on dart:io', 'JIT', 'other', 1),
  'shelf4': ('shelf on dart:io, 4 isolates', 'JIT', 'other', 4),
  'relic-io': ('Relic IOAdapter on dart:io', 'JIT', 'ioadapter', 1),
  'relic-io2': (
    'Relic IOAdapter on dart:io, 2 isolates',
    'JIT',
    'ioadapter',
    2,
  ),
  'relic-io4': (
    'Relic IOAdapter on dart:io, 4 isolates',
    'JIT',
    'ioadapter',
    4,
  ),
  'relic-io-handler': (
    'Relic IOAdapter on dart:io, no router',
    'JIT',
    'ioadapter',
    1,
  ),
  'relic-native': ('Relic on zio, 1 isolate', 'JIT', 'zio', 1),
  'relic-native-handler': (
    'Relic on zio, 1 isolate, no router',
    'JIT',
    'zio',
    1,
  ),
  'relic-native4': ('Relic on zio, 4 isolates', 'JIT', 'zio', 4),
  'relic-native4-handler': (
    'Relic on zio, 4 isolates, no router',
    'JIT',
    'zio',
    4,
  ),
  'hyper8': ('bare Rust, 8 threads', 'native', 'other', 8),
  'dusty8': ('bare Zig on zio, 8 executors', 'native', 'other', 8),
  'shelf8': ('shelf on dart:io, 8 isolates', 'JIT', 'other', 8),
  'relic-io8': (
    'Relic IOAdapter on dart:io, 8 isolates',
    'JIT',
    'ioadapter',
    8,
  ),
  'relic-native8': ('Relic on zio, 8 isolates', 'JIT', 'zio', 8),
  'relic-native8-handler': (
    'Relic on zio, 8 isolates, no router',
    'JIT',
    'zio',
    8,
  ),
  'relic12-io': ('Relic 1.2.0 on dart:io', 'JIT', 'other', 1),
  'relic12-io2': ('Relic 1.2.0 on dart:io, 2 isolates', 'JIT', 'other', 2),
  'relic12-io4': ('Relic 1.2.0 on dart:io, 4 isolates', 'JIT', 'other', 4),
  'relic12-io8': ('Relic 1.2.0 on dart:io, 8 isolates', 'JIT', 'other', 8),
  'tungstenite': (
    'bare Rust with tokio-tungstenite, 1 thread',
    'native',
    'other',
    1,
  ),
  'tungstenite2': (
    'bare Rust with tokio-tungstenite, 2 threads',
    'native',
    'other',
    2,
  ),
  'tungstenite4': (
    'bare Rust with tokio-tungstenite, 4 threads',
    'native',
    'other',
    4,
  ),
  'dartio': ('bare dart:io HttpServer', 'JIT', 'other', 1),
};

/// What the report knows of [target]: the name it gives the target, a
/// description, how the server runs, its family in the charts, its
/// threads, executors or isolates, and whether it serves HTTPS.
///
/// The name is the one the target has now, where an older sweep named it
/// otherwise. A WebSocket target, whose name ends in `-ws` before any
/// `-tls`, is described as the server it runs. Returns null when the
/// report has no description of the server.
Map<String, Object?>? describeTarget(String target) {
  var name = target;
  final tls = name.endsWith('-tls');
  if (tls) name = name.substring(0, name.length - 4);
  final webSocket = name.endsWith('-ws');
  if (webSocket) name = name.substring(0, name.length - 3);
  final aot = name.endsWith('-aot');
  var base = aot ? name.substring(0, name.length - 4) : name;
  base = _renamed[base] ?? base;
  final described = _described[base];
  if (described == null) return null;
  final (what, mode, family, ways) = described;
  return {
    'name':
        '$base${aot ? '-aot' : ''}${webSocket ? '-ws' : ''}${tls ? '-tls' : ''}',
    'what': what,
    'mode': aot ? 'AOT' : mode,
    'fam': family,
    'iso': ways,
    'tls': tls,
  };
}

final _stemEnd = RegExp(r'(-handler)?(-aot)?(-ws)?(-tls)?$');
final _stemCount = RegExp(r'\d+$');

/// The server [target] runs, under the name it has now: [target] without
/// what tells apart the builds of one server, the `-handler`, `-aot`,
/// `-ws` and `-tls` suffixes and the count before them.
String serverStem(String target) {
  final stem = target.replaceFirst(_stemEnd, '').replaceFirst(_stemCount, '');
  return _renamed[stem] ?? stem;
}

/// The stems of the servers whose results are private. A public report
/// leaves them out.
const privateServers = <String>{};

/// The stems in [private] that are in [text], whatever the case.
List<String> privateNamesIn(
  String text, {
  Set<String> private = privateServers,
}) {
  final lower = text.toLowerCase();
  return [
    for (final stem in private)
      if (lower.contains(stem)) stem,
  ];
}

/// The software in machine.txt that only some servers use, by the stems of
/// those servers. The rest is for every server, or for none in particular.
const _softwareOf = <String, List<String>>{
  'bun': ['bun'],
  'deno': ['deno'],
  'rustc': ['hyper', 'tungstenite'],
};

/// The stems of the servers that use the software [name] in machine.txt,
/// or null when it is not theirs alone.
List<String>? serversUsing(String name) => _softwareOf[name];

List<Map<String, dynamic>> _readMeasurements(File file) =>
    (jsonDecode(file.readAsStringSync()) as List<dynamic>)
        .cast<Map<String, dynamic>>();

/// Merges the per-target files of the sweep in [sweep] into load.md and
/// load.json in [package].
///
/// [how] is the paragraph under the HTTP table: machine, date and anything
/// a reader needs to judge the numbers. The table header comes from
/// http_load's own output. Returns the number of merged measurements and
/// the targets the sweep has no file for.
(int, List<String>) mergeSweep(
  Directory sweep,
  String how, {
  required Directory package,
}) {
  final rows = <Map<String, dynamic>>[];
  final tables = <String, List<String>>{};
  final missing = <String>[];
  for (final target in httpTargets) {
    final json = File(p.join(sweep.path, '${target.name}.json'));
    if (!json.existsSync()) {
      missing.add(target.name);
      continue;
    }
    rows.addAll(_readMeasurements(json));
    tables[target.name] = [
      for (final line in _linesWithEnds(
        File(p.join(sweep.path, '${target.name}.md')).readAsStringSync(),
      ))
        if (line.startsWith('| ') && !line.startsWith('| target')) line,
    ];
  }
  if (tables.isEmpty) {
    throw StateError('No target of the sweep has results in ${sweep.path}');
  }
  final merged = const JsonEncoder.withIndent('  ').convert(rows);
  File(p.join(package.path, 'load.json')).writeAsStringSync(merged);

  final first = httpTargets.firstWhere((t) => tables.containsKey(t.name));
  final head = File(p.join(sweep.path, '${first.name}.md'))
      .readAsLinesSync()
      .take(4)
      .toList();
  final tableHead = head.where((line) => line.startsWith('|')).join('\n');
  String tableOf({required bool tls}) => [
    for (final target in httpTargets)
      if (target.name.endsWith('-tls') == tls) ...?tables[target.name],
  ].join();

  final loadMd = File(p.join(package.path, 'load.md'));
  final old = loadMd.existsSync() ? loadMd.readAsStringSync() : '';
  final wasmAt = old.indexOf('\nThe wasm hosts');
  final text = StringBuffer()
    ..write('${head.first}\n\n$tableHead\n${tableOf(tls: false)}')
    ..write(
      '\n$how The closed-loop rates behind every saturation figure are in '
      'load.json as `saturationRuns`. The `-aot` rows are `dart build cli` '
      'bundles of the same servers, the rest run under `dart run`.\n',
    )
    ..write(
      '\nThe same routes over HTTPS, TLS 1.3 with the relic_native test '
      'certificate, from the same sweep. zrk keeps its 64 connections open, '
      'so the cost is per record, not per handshake.\n\n',
    )
    ..write('$tableHead\n${tableOf(tls: true)}')
    ..write(wasmAt < 0 ? '' : old.substring(wasmAt));
  loadMd.writeAsStringSync(text.toString());
  return (rows.length, missing);
}

/// The lines of [text], each with its line end.
Iterable<String> _linesWithEnds(String text) sync* {
  var start = 0;
  while (start < text.length) {
    final end = text.indexOf('\n', start);
    if (end < 0) {
      yield text.substring(start);
      return;
    }
    yield text.substring(start, end + 1);
    start = end + 1;
  }
}
