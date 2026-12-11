import 'dart:convert';
import 'dart:io';

import 'package:jaspr/dom.dart';
import 'package:jaspr/server.dart';

import 'main.server.options.dart';
import 'report.dart';
import 'src/model.dart';
import 'src/view/report_view.dart';

/// The path the site is served under, which ends in a slash.
const _base = String.fromEnvironment('site.base', defaultValue: '/');

/// The data file of the sweep, which the build copies beside the page.
const _data = 'data.json';

/// How many rows of the table of every measurement the page holds before
/// its script has run.
const _prerenderedRows = 30;

void main() {
  Jaspr.initializeApp(options: defaultServerOptions);
  final file = File('web/$_data');
  if (!file.existsSync()) {
    throw StateError(
      'No data file at ${file.path}. Write one with the site-data command '
      'of the bench tool.',
    );
  }
  final sweep = Sweep.fromJson(
    jsonDecode(file.readAsStringSync()) as Map<String, Object?>,
  );
  runApp(
    Document(
      title: sweep.title,
      base: _base,
      head: const [
        link(rel: 'stylesheet', href: 'styles.css'),
        // An empty icon keeps the browser from asking the server for one.
        link(rel: 'icon', href: 'data:,'),
      ],
      body: Report(
        dataUrl: _data,
        prerendered: ReportView(sweep, rowLimit: _prerenderedRows),
      ),
    ),
  );
}
