import 'dart:async';

import 'package:cli_tools/cli_tools.dart';
import 'package:config/command.dart';
import 'package:config/config.dart';
import 'package:git/git.dart';
import 'package:path/path.dart' as p;

/// The notes ref the benchmark results live under.
const _notesRef = 'benchmarks';

/// `notes store` and `notes extract`: benchmark results as git notes on
/// the tree they measured.
Command<OptionDefinition<dynamic>, void> notesCommand(StdOutLogger logger) =>
    CommandImpl.branch(
      name: 'notes',
      description: 'Keep benchmark results as git notes',
      subcommands: [_StoreCommand(logger), _ExtractCommand(logger)],
    );

enum _StoreOption<V> implements OptionDefinition<V> {
  file(
    FileOption(
      argPos: 0,
      helpText: 'The results to store, as bench_press run --save writes them',
      mode: PathExistMode.mustExist,
      mandatory: true,
    ),
  );

  const _StoreOption(this.option);

  @override
  final ConfigOptionBase<V> option;
}

final class _StoreCommand extends BetterCommand<_StoreOption<dynamic>, void> {
  final StdOutLogger _logger;

  _StoreCommand(this._logger) : super(options: _StoreOption.values);

  @override
  final name = 'store';

  @override
  final description =
      'Append a results file to the note on the tree of HEAD. The working '
      'tree must be clean, so the note names what was measured.';

  @override
  Future<void> run(CommandContext<_StoreOption<dynamic>, void> context) async {
    final file = context.config.value(_StoreOption.file);
    final git = await GitDir.fromExisting(p.current, allowSubdirectory: true);
    if (!await git.isWorkingTreeClean()) {
      throw StateError('Working copy not clean!');
    }
    final head = await git.commitFromRevision('HEAD');
    _logger.info('Appending benchmark results to: ${head.treeSha} (tree)');
    await git.runCommand([
      'notes',
      '--ref=$_notesRef',
      'append',
      '-F',
      file.path,
      head.treeSha,
    ], echoOutput: _logger.shouldLog(LogLevel.debug));
  }
}

enum _ExtractOption<V> implements OptionDefinition<V> {
  from(StringOption(argName: 'from', argAbbrev: 'f', defaultsTo: 'HEAD^')),
  to(StringOption(argName: 'to', argAbbrev: 't', defaultsTo: 'HEAD'));

  const _ExtractOption(this.option);

  @override
  final ConfigOptionBase<V> option;
}

final class _ExtractCommand
    extends BetterCommand<_ExtractOption<dynamic>, void> {
  final StdOutLogger _logger;

  _ExtractCommand(this._logger) : super(options: _ExtractOption.values);

  @override
  final name = 'extract';

  @override
  final description =
      'Print the stored results of the commits after --from up to --to';

  @override
  Future<void> run(
    CommandContext<_ExtractOption<dynamic>, void> context,
  ) async {
    final from = context.config.value(_ExtractOption.from);
    final to = context.config.value(_ExtractOption.to);

    final git = await GitDir.fromExisting(p.current, allowSubdirectory: true);
    final result = await git.runCommand([
      'log',
      '--format=%aI %H %T',
      '$from..$to',
    ]);

    final notes = StringBuffer();
    for (final line in (result.stdout as String).split('\n')) {
      final fields = line.split(' ');
      if (fields.length < 3) continue;
      final treeSha = fields[2];
      _logger.debug('${fields[1]} $treeSha ${fields[0]}');

      final note = await git.runCommand([
        'notes',
        '--ref=$_notesRef',
        'show',
        treeSha,
      ], throwOnError: false);
      if (note.exitCode == 0) notes.writeln(note.stdout);
    }
    _logger.info(notes.toString());
  }
}
