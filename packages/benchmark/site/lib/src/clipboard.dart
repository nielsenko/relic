import 'package:universal_web/js_interop.dart';
import 'package:universal_web/web.dart' as web;

/// Puts [text] on the clipboard of the browser.
Future<void> copyText(String text) =>
    web.window.navigator.clipboard.writeText(text).toDart;
