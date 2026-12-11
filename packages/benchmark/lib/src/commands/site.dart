import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cli_tools/cli_tools.dart';
import 'package:config/command.dart';
import 'package:config/config.dart';
import 'package:path/path.dart' as p;

import '../sweep/paths.dart';
import '../sweep/report.dart';
import 'site_data.dart';

/// The options of `site` beside those it shares with `site-data`.
enum SiteOption<V> implements OptionDefinition<V> {
  out(
    DirOption(
      argPos: 0,
      helpText: 'The directory the files of the site go to',
      mode: PathExistMode.mayExist,
      mandatory: true,
    ),
  ),
  anyPath(
    FlagOption(
      argName: 'any-path',
      helpText:
          'Leave out the base tag, so the page works under whatever path '
          'serves it',
      defaultsTo: false,
      negatable: false,
    ),
  ),
  meta(
    MultiStringOption.noSplit(
      argName: 'meta',
      helpText:
          'A meta tag as name=content, right after the title of the page. '
          'Once per tag',
    ),
  );

  const SiteOption(this.option);

  @override
  final ConfigOptionBase<V> option;
}

/// The files of a build of the site that a server needs.
const _siteFiles = [
  'index.html',
  'data.json',
  'main.client.dart.js',
  'main.client.mjs',
  'main.client.wasm',
  'styles.css',
];

/// The base tag of the page, on a line of its own.
final _baseLine = RegExp(r'^[ \t]*<base href="/"/>\n', multiLine: true);

/// `site <directory> --machine [<id>=<label>=]<sweep-dir> ...`.
final class SiteCommand extends BetterCommand<OptionDefinition<dynamic>, void> {
  SiteCommand()
    : super(
        options: [
          SiteOption.out,
          for (final option in SiteDataOption.values)
            if (option != SiteDataOption.out) option,
          SiteOption.anyPath,
          SiteOption.meta,
        ],
      );

  @override
  final name = 'site';

  @override
  final description =
      'Build the report site of a sweep into a directory: the data file as '
      'site-data writes it, and the page with its wasm client';

  @override
  Future<void> run(
    CommandContext<OptionDefinition<dynamic>, void> context,
  ) async {
    final config = context.config;
    final encoded = encodedSiteData(config, usageException);
    if (encoded == null) {
      exitCode = 1;
      return;
    }
    final metas = [
      for (final meta
          in config.optionalValue(SiteOption.meta) ?? const <String>[])
        switch (meta.indexOf('=')) {
          final at when at > 0 =>
            '<meta name="${_attribute(meta.substring(0, at))}" '
                'content="${_attribute(meta.substring(at + 1))}"/>',
          _ => usageException('Not name=content: $meta'),
        },
    ];

    final site = p.join(packageRoot().path, 'site');
    File(p.join(site, 'web', 'data.json')).writeAsStringSync(encoded);
    stdout.writeln('Building the site in $site');
    for (final arguments in const [
      ['pub', 'get'],
      ['run', 'jaspr_cli:jaspr', 'build', '--experimental-wasm'],
    ]) {
      final result = await Process.run(
        'dart',
        arguments,
        workingDirectory: site,
      );
      if (result.exitCode != 0) {
        stderr
          ..write(result.stdout)
          ..write(result.stderr)
          ..writeln('dart ${arguments.join(' ')} exited ${result.exitCode}');
        exitCode = 1;
        return;
      }
    }

    final build = p.join(site, 'build', 'jaspr');
    var page = File(p.join(build, 'index.html')).readAsStringSync();
    if (config.value(SiteOption.anyPath)) {
      if (_baseLine.allMatches(page).length != 1) {
        stderr.writeln('The page has no single base tag at /');
        exitCode = 1;
        return;
      }
      page = page.replaceFirst(_baseLine, '');
    }
    if (metas.isNotEmpty) {
      final title = page.indexOf('</title>');
      if (title < 0) {
        stderr.writeln('The page has no title');
        exitCode = 1;
        return;
      }
      final at = title + '</title>'.length;
      page = '${page.substring(0, at)}${metas.join()}${page.substring(at)}';
    }
    if (config.value(SiteDataOption.public)) {
      final leaked = privateNamesIn(page);
      if (leaked.isNotEmpty) {
        stderr.writeln('Private names in the page: ${leaked.join(' ')}');
        exitCode = 1;
        return;
      }
    }

    final out = config.value(SiteOption.out)..createSync(recursive: true);
    var bytes = 0;
    for (final name in _siteFiles) {
      final to = File(p.join(out.path, name));
      if (name == 'index.html') {
        to.writeAsStringSync(page);
      } else {
        File(p.join(build, name)).copySync(to.path);
      }
      bytes += to.lengthSync();
    }
    stdout.writeln(
      '${_siteFiles.length} files, ${(bytes / 1024).round()} KiB, in '
      '${out.path}',
    );
  }
}

/// [text] as the value of an HTML attribute in double quotes.
String _attribute(String text) =>
    const HtmlEscape(HtmlEscapeMode.attribute).convert(text);
