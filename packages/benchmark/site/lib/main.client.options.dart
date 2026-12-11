// dart format off
// ignore_for_file: type=lint

// GENERATED FILE, DO NOT MODIFY
// Generated with jaspr_builder

import 'package:jaspr/client.dart';

import 'package:benchmark_site/report.dart' deferred as _report;

/// Default [ClientOptions] for use with your Jaspr project.
///
/// Use this to initialize Jaspr **before** calling [runApp].
///
/// Example:
/// ```dart
/// import 'main.client.options.dart';
///
/// void main() {
///   Jaspr.initializeApp(
///     options: defaultClientOptions,
///   );
///
///   runApp(...);
/// }
/// ```
ClientOptions get defaultClientOptions => ClientOptions(
  clients: {
    'report': ClientLoader(
      (p) => _report.Report(
        dataUrl: p.get<String>('dataUrl'),
        prerendered: p.mount(p.get<String>('prerendered')),
      ),
      loader: _report.loadLibrary,
    ),
  },
);
