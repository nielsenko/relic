import 'dart:async';
import 'dart:io';

import 'package:cli_tools/cli_tools.dart';
import 'package:config/command.dart';
import 'package:config/config.dart';

import '../sweep/paths.dart';
import '../sweep/report.dart';

enum MergeOption<V> implements OptionDefinition<V> {
  sweep(
    DirOption(
      argPos: 0,
      helpText: 'The output directory of a sweep',
      mode: PathExistMode.mustExist,
      mandatory: true,
    ),
  ),
  how(
    StringOption(
      argPos: 1,
      helpText:
          'The paragraph under the HTTP table: machine, date and anything '
          'a reader needs to judge the numbers',
      mandatory: true,
    ),
  );

  const MergeOption(this.option);

  @override
  final ConfigOptionBase<V> option;
}

/// `merge <sweep-dir> "<how the sweep ran>"`.
final class MergeCommand extends BetterCommand<MergeOption<dynamic>, void> {
  MergeCommand() : super(options: MergeOption.values);

  @override
  final name = 'merge';

  @override
  final description =
      "Merge a sweep's per-target files into load.md and load.json of this "
      'package';

  @override
  Future<void> run(CommandContext<MergeOption<dynamic>, void> context) async {
    final (rows, missing) = mergeSweep(
      context.config.value(MergeOption.sweep),
      context.config.value(MergeOption.how),
      package: packageRoot(),
    );
    stdout.writeln('merged $rows rows, missing: ${missing.join(' ')}');
  }
}
