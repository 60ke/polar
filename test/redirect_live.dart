import 'dart:io';
import 'dart:async';
import '../lib/capture.dart';
import '../lib/core.dart';

Future<void> main() async {
  final server = await HttpServer.bind('127.0.0.1', 0);
  final origin = 'http://127.0.0.1:${server.port}';
  final foreign = Completer<void>();
  server.listen((r) async {
    final res = r.response;
    switch (r.uri.path) {
      case '/first':
      case '/second':
        res.statusCode = 302;
        res.headers.set(
          'location',
          r.uri.path == '/first'
              ? '/second'
              : 'http://localhost:${server.port}/outside',
        );
      case '/outside':
        res.write('foreign-body');
        if (!foreign.isCompleted) foreign.complete();
    }
    await res.close();
  });
  final session = BrowserSession();
  final rows = <J>{};
  try {
    await session.start('$origin/first', rows.add, () {}, headless: true);
    await foreign.future.timeout(const Duration(seconds: 8));
    await Future<void>.delayed(const Duration(milliseconds: 450));
    print(rows.map((e) => [e['url'], e['status']]));
    if (rows.length != 2 ||
        rows.any(
          (e) => e['status'] != 302 || e.toString().contains('foreign-body'),
        ))
      throw StateError('redirect');
    final cancel = BrowserSession();
    var count = 0;
    final start = cancel.start(origin, (_) => count++, () {}, headless: true);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final timer = Stopwatch()..start();
    await Future.wait([
      start,
      cancel.stop(),
      cancel.stop(),
    ]).timeout(const Duration(seconds: 3));
    if (cancel.profile?.existsSync() == true || count != 0)
      throw StateError('cancel');
    print(
      'PASS redirect + concurrent cancellation ${timer.elapsedMilliseconds} ms',
    );
  } finally {
    await session.stop();
    await server.close(force: true);
  }
}
