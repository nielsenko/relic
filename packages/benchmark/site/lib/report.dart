import 'dart:async';
import 'dart:convert';

import 'package:jaspr/jaspr.dart';
import 'package:universal_web/js_interop.dart';
import 'package:universal_web/web.dart' as web;

import 'src/model.dart';
import 'src/view/report_view.dart';

/// The report as the browser runs it.
///
/// Shows [prerendered], the report as the build rendered it, until the
/// data file at [dataUrl] has loaded, and the report with working
/// switches from then on.
@client
class Report extends StatefulComponent {
  const Report({required this.dataUrl, required this.prerendered, super.key});

  /// The address of the data file, relative to the base of the page.
  final String dataUrl;
  final Component prerendered;

  @override
  State<Report> createState() => _ReportState();
}

class _ReportState extends State<Report> {
  Sweep? _sweep;

  @override
  void initState() {
    super.initState();
    if (kIsWeb) unawaited(_load());
  }

  Future<void> _load() async {
    final response = await web.window.fetch(component.dataUrl.toJS).toDart;
    final text = (await response.text().toDart).toDart;
    final sweep = Sweep.fromJson(jsonDecode(text) as Map<String, Object?>);
    if (mounted) setState(() => _sweep = sweep);
  }

  @override
  Component build(BuildContext context) => switch (_sweep) {
    final sweep? => ReportView(sweep),
    null => component.prerendered,
  };
}
