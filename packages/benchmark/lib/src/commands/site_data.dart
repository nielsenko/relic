import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cli_tools/cli_tools.dart';
import 'package:config/command.dart';
import 'package:config/config.dart';

import '../sweep/report.dart';
import '../sweep/site_data.dart';

enum SiteDataOption<V> implements OptionDefinition<V> {
  out(
    FileOption(
      argPos: 0,
      helpText: 'The data file to write',
      mode: PathExistMode.mayExist,
      mandatory: true,
    ),
  ),
  machine(
    MultiStringOption.noSplit(
      argName: 'machine',
      helpText:
          'A machine of the sweep: the output directory of its run, or '
          'id=label=directory. Without id and label, they come from the '
          'maker of the CPU and the instance type in machine.txt. Once per '
          'machine, the first one shows first',
      mandatory: true,
    ),
  ),
  title(
    StringOption(
      argName: 'title',
      helpText: 'The title of the page',
      defaultsTo: 'Relic Load Sweep',
    ),
  ),
  when(
    StringOption(
      argName: 'when',
      helpText:
          'When the sweep ran. By default the days from the first boot to '
          'the last end of the runs',
    ),
  ),
  note(
    StringOption(
      argName: 'note',
      helpText: 'A paragraph for the top of the page',
    ),
  ),
  exclude(
    StringOption(
      argName: 'exclude',
      helpText:
          'A regular expression. Targets and software whose name it matches '
          'stay out of the file',
    ),
  ),
  only(
    StringOption(
      argName: 'only',
      helpText:
          'A regular expression. Only the targets whose name it matches go '
          'in the file, with their WebSocket runs and kernel rows',
    ),
  ),
  public(
    FlagOption(
      argName: 'public',
      helpText:
          'Leave out the servers whose results are private, and fail when '
          'the name of one is still in the file',
      defaultsTo: false,
      negatable: false,
    ),
  );

  const SiteDataOption(this.option);

  @override
  final ConfigOptionBase<V> option;
}

/// `site-data <file> --machine [<id>=<label>=]<sweep-dir> ...`.
final class SiteDataCommand
    extends BetterCommand<SiteDataOption<dynamic>, void> {
  SiteDataCommand() : super(options: SiteDataOption.values);

  @override
  final name = 'site-data';

  @override
  final description =
      'Write the data file of the report site from the output directories '
      'of a sweep, one per machine: every measurement with its latency '
      'curve, the WebSocket runs, the kernel tables, the micro benchmarks '
      'and the setup';

  @override
  Future<void> run(
    CommandContext<SiteDataOption<dynamic>, void> context,
  ) async {
    final encoded = encodedSiteData(context.config, usageException);
    if (encoded == null) {
      exitCode = 1;
      return;
    }
    context.config.value(SiteDataOption.out).writeAsStringSync(encoded);
  }
}

/// The data file that the [SiteDataOption]s in [config] describe, as JSON,
/// after a line on what each machine has in it. Null when the file is for
/// the public and the name of a private server is still in it, which it
/// reports.
///
/// [usageException] reports a machine it cannot read.
String? encodedSiteData(
  Configuration<OptionDefinition<dynamic>> config,
  Never Function(String message) usageException,
) {
  final machines = [
    for (final machine in config.value(SiteDataOption.machine))
      switch (machine.split('=')) {
        [final directory] => MachineRun.of(Directory(directory)),
        [final id, final label, final directory] => MachineRun(
          id,
          label,
          Directory(directory),
        ),
        _ => usageException('Not a directory or id=label=directory: $machine'),
      },
  ];
  for (final (i, machine) in machines.indexed) {
    if (machines.skip(i + 1).any((other) => other.id == machine.id)) {
      usageException(
        'Two machines have the id ${machine.id}. Name them with '
        'id=label=directory.',
      );
    }
  }
  final exclude = config.optionalValue(SiteDataOption.exclude);
  final only = config.optionalValue(SiteDataOption.only);
  final public = config.value(SiteDataOption.public);
  final (:data, :undescribed) = siteData(
    machines,
    title: config.value(SiteDataOption.title),
    when: config.optionalValue(SiteDataOption.when),
    note: config.optionalValue(SiteDataOption.note),
    exclude: exclude == null ? null : RegExp(exclude),
    only: only == null ? null : RegExp(only),
    public: public,
  );
  for (final machine in data['machines']! as List<Map<String, Object?>>) {
    stdout.writeln(
      '${machine['id']}: ${(machine['targets']! as List).length} targets, '
      '${(machine['rows']! as List).length} measurements',
    );
  }
  if (undescribed.isNotEmpty) {
    stdout.writeln(
      'not described, HTTP runs left out: ${undescribed.join(' ')}',
    );
  }
  final encoded = jsonEncode(data);
  if (public) {
    final leaked = privateNamesIn(encoded);
    if (leaked.isNotEmpty) {
      stderr.writeln('Private names in the data: ${leaked.join(' ')}');
      return null;
    }
  }
  return encoded;
}
