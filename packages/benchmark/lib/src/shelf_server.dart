import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:shelf_router/shelf_router.dart';
import 'package:shelf_web_socket/shelf_web_socket.dart';

import 'bench_address.dart';
import 'db.dart';

/// Builds the handler one isolate serves.
///
/// A top-level function, so the server can send it to the isolates that
/// run it.
typedef ShelfHandlerBuilder = Handler Function();

/// The certificate chain and key files an HTTPS shelf server presents.
typedef ShelfTls = ({String chain, String key});

/// A shelf server on dart:io for the benchmarks to compare Relic against,
/// with the same routes as the Relic server of each tool.
///
/// Several isolates share the port the way Relic's dart:io adapter does,
/// with `shared: true` on every bind. With [ShelfTls] it serves HTTPS,
/// each isolate from its own SecurityContext, since one cannot cross
/// isolates.
final class ShelfServer {
  final int port;
  final HttpServer _first;

  /// Where each spawned isolate takes its close request.
  final List<SendPort> _isolates;

  ShelfServer._(this.port, this._first, this._isolates);

  static Future<ShelfServer> start(
    ShelfHandlerBuilder builder, {
    required int port,
    int isolates = 1,
    ShelfTls? tls,
  }) async {
    final first = await _bind(builder, port, shared: isolates > 1, tls: tls);
    final spawned = <SendPort>[];
    for (var i = 1; i < isolates; i++) {
      final ready = ReceivePort();
      await Isolate.spawn(_serveInIsolate, (
        builder,
        first.port,
        ready.sendPort,
        tls,
      ));
      spawned.add(await ready.first as SendPort);
    }
    return ShelfServer._(first.port, first, spawned);
  }

  /// Closes every isolate's server, so the shared port is free when this
  /// returns, then the first.
  Future<void> close({bool force = false}) async {
    for (final isolate in _isolates) {
      final done = ReceivePort();
      isolate.send((force, done.sendPort));
      await done.first;
    }
    await _first.close(force: force);
  }
}

Future<HttpServer> _bind(
  ShelfHandlerBuilder builder,
  int port, {
  required bool shared,
  required ShelfTls? tls,
}) => shelf_io.serve(
  builder(),
  benchAddress,
  port,
  shared: shared,
  securityContext: tls == null
      ? null
      : (SecurityContext()
          ..useCertificateChain(tls.chain)
          ..usePrivateKey(tls.key)),
);

/// Serves until a `(force, done)` message, then closes and answers on
/// `done`.
Future<void> _serveInIsolate(
  (ShelfHandlerBuilder, int, SendPort, ShelfTls?) message,
) async {
  final (builder, port, ready, tls) = message;
  final server = await _bind(builder, port, shared: true, tls: tls);
  final control = ReceivePort();
  ready.send(control.sendPort);
  final (force, done) = await control.first as (bool, SendPort);
  await server.close(force: force);
  control.close();
  done.send(null);
}

/// The workloads of bin/http_load.dart.
Handler shelfLoad() {
  final random = Random(1);
  return (Router()
        ..get('/plaintext', (Request req) => Response.ok('Hello, World!'))
        ..get(
          '/json',
          (Request req) => Response.ok(
            jsonEncode({'message': 'Hello, World!'}),
            headers: {'content-type': 'application/json'},
          ),
        )
        ..get('/headers', (Request req) {
          // What a page handler reads: the agent, the languages and a
          // cookie. shelf hands out strings, so this splits both.
          final agent = req.headers['user-agent'] ?? '';
          final languages =
              req.headers['accept-language']?.split(',').length ?? 0;
          final session = _cookie(req.headers['cookie'], 'session');
          return Response.ok(
            '${agent.length} $languages ${session?.length ?? 0}',
          );
        })
        ..get('/browser', (Request req) {
          // A page handler on a real browser head: the host, a cookie and
          // the validator, answered with etag, cache-control and 1 KB of
          // JSON, or 304 when the validator matches.
          final host = req.headers['host'];
          final session = _cookie(req.headers['cookie'], 'session');
          if (req.headers['if-none-match'] == _etag) {
            return Response.notModified(headers: {'etag': _etag});
          }
          return Response.ok(
            '{"host":${jsonEncode(host)},"session":${jsonEncode(session)},'
            '"items":$_items}',
            headers: {
              'content-type': 'application/json; charset=utf-8',
              'etag': _etag,
              'cache-control': 'private, max-age=60',
            },
          );
        })
        ..post('/read-string', (Request req) async {
          final doc =
              jsonDecode(await req.readAsString()) as Map<String, dynamic>;
          return Response.ok('${(doc['items'] as List<dynamic>).length}');
        })
        ..post('/upload', (Request req) async {
          var bytes = 0;
          await for (final chunk in req.read()) {
            bytes += chunk.length;
          }
          return Response.ok('$bytes');
        })
        ..get('/alloc', (Request req) {
          // Garbage per request: a few thousand short-lived objects and a
          // 64 KiB string built from them.
          final parts = List.generate(4000, (i) => 'item-$i-${i * 7}');
          final text = parts.join(',');
          return Response.ok(text.substring(0, 1024));
        })
        ..get('/mixed', (Request req) async {
          // One request in a hundred waits on something slow.
          if (random.nextInt(100) == 0) {
            await Future<void>.delayed(const Duration(milliseconds: 50));
          }
          return Response.ok('Hello, World!');
        })
        ..get('/async', (Request req) async => Response.ok('Hello, World!'))
        ..get('/timer', (Request req) async {
          await Future<void>.delayed(const Duration(milliseconds: 1));
          return Response.ok('Hello, World!');
        })
        ..get('/db', (Request req) async {
          await selectOne();
          return Response.ok('Hello, World!');
        }))
      .call;
}

const _etag = '"relic-browser-1"';

final _items = jsonEncode([
  for (var i = 0; i < 20; i++)
    {
      'id': i,
      'name': 'item $i',
      'tags': ['new', 'sale'],
      'price': 100 + i,
    },
]);

String? _cookie(String? header, String name) {
  if (header == null) return null;
  for (final pair in header.split(';')) {
    final at = pair.indexOf('=');
    if (at > 0 && pair.substring(0, at).trim() == name) {
      return pair.substring(at + 1).trim();
    }
  }
  return null;
}

/// Echoes every WebSocket message, as bin/ws_echo.dart does.
Handler shelfWebSocketEcho() => webSocketHandler((channel, _) {
  channel.stream.listen(channel.sink.add);
});
