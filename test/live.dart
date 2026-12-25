import 'dart:io';
import 'dart:async';
import 'dart:convert';
import '../lib/capture.dart';
import '../lib/core.dart';

Future<void> main() async {
  final srv = await HttpServer.bind('127.0.0.1', 0);
  final base = 'http://127.0.0.1:${srv.port}';
  srv.listen((r) async {
    final res = r.response;
    if (r.uri.path == '/events') {
      res.headers.contentType = ContentType('text', 'event-stream');
      res.write('data: first\n\n');
      await res.flush();
      await Future<void>.delayed(const Duration(milliseconds: 80));
      res.write('data: last\n\n');
    } else if (r.uri.path == '/ws') {
      final socket = await WebSocketTransformer.upgrade(r);
      socket.listen((s) => socket.add(s));
      return;
    } else if (r.uri.path == '/') {
      res.headers.contentType = ContentType.html;
      res.write(
        """<script>fetch('/orders?limit=20&token=hidden',{headers:{Authorization:'Bearer demo'}})</script>""",
      );
    } else if (r.uri.path == '/ai') {
      if (r.contentLength < 1) throw 'expected Content-Length';
      await r.drain<void>();
      res.write(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode([
                  {'op': 'create', 'url': '$base/orders'},
                  {'op': 'renameEnv', 'from': 'dev', 'to': '本地开发'},
                ]),
              },
            },
          ],
        }),
      );
    } else {
      res.headers.contentType = ContentType.json;
      res.write(
        jsonEncode({
          'id': 1024,
          'limit': r.uri.queryParameters['limit'],
          'body': await utf8.decoder.bind(r).join(),
        }),
      );
    }
    await res.close();
  });
  final c = BrowserSession();
  try {
    final result = Completer<J>();
    await c.start(
      base,
      (j) {
        if (j['name'] == 'orders' && j['response'] != '' && !result.isCompleted)
          result.complete(j);
      },
      () {},
      headless: true,
    );
    final r = await result.future.timeout(const Duration(seconds: 12));
    print(r);
    if (r['url'].contains('token') ||
        r['headers'].toString().contains('Bearer') ||
        !r['response'].contains('1024'))
      throw 'capture failed';
    final replay = await send(curl(asCurl(r)), {});
    if (replay['response'] != r['response']) throw 'replay';
    final post = await send(
      curl(
        """curl -X POST '{{base}}/post' -H 'Content-Type: application/json' -d '{"a":1}'""",
      ),
      {'base': base},
    );
    if (jsonDecode(post['response'])['body'] != '{"a":1}') throw 'post';
    final planned = await plan(
      'test',
      {'endpoint': '$base/ai', 'model': 'fixture'},
      '',
      {},
    );
    if (planned.last['op'] != 'renameEnv') throw 'AI';
    final updates = <String>[];
    await send(req('$base/events'), {}, chunk: updates.add);
    if (!updates.last.contains('last') || !updates.first.contains('first'))
      throw 'SSE';
    final ws = await WebSocket.connect('ws://127.0.0.1:${srv.port}/ws');
    ws.add('test');
    if (await ws.first != 'test') throw 'WebSocket';
    await ws.close();
    print('PASS SSE + WebSocket');
    print('PASS Chrome capture + replay + POST + AI protocol');
  } finally {
    await c.stop();
    await srv.close(force: true);
  }
}
