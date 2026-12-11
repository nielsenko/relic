import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'targets.dart';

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
