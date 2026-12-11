// dart format off
// ignore_for_file: type=lint

// GENERATED FILE, DO NOT MODIFY
// Generated with jaspr_builder

import 'package:jaspr/server.dart';
import 'package:benchmark_site/report.dart' as _report;

/// Default [ServerOptions] for use with your Jaspr project.
///
/// Use this to initialize Jaspr **before** calling [runApp].
///
/// Example:
/// ```dart
/// import 'main.server.options.dart';
///
/// void main() {
///   Jaspr.initializeApp(
///     options: defaultServerOptions,
///   );
///
///   runApp(...);
/// }
/// ```
ServerOptions get defaultServerOptions => ServerOptions(
  clientId: 'main.client.dart.js',
  clients: {
    _report.Report: ClientTarget<_report.Report>(
      'report',
      params: __reportReport,
    ),
  },
);

Map<String, Object?> __reportReport(_report.Report c) => {
  'dataUrl': c.dataUrl,
  'prerendered': c.prerendered,
};
