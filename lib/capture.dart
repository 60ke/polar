import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'core.dart';

class BrowserSession implements CaptureSession {
  Future<void>? closing;
  Completer<void>? starting;
  void checkActive() {
    if (closing != null) throw StateError('已取消启动');
  }

  Process? process;
  WebSocket? socket;
  Directory? profile;
  bool paused = false;
  final ignored = <String>{};
  int generation = 0;
  void clear() {
    rows.clear();
    ignored.clear();
    generation++;
  }

  int id = 0;
  final pending = <int, Completer<J>>{};
  final rows = <String, J>{};
  Future<J> call(String method, [J? params]) {
    final c = Completer<J>();
    pending[++id] = c;
    socket!.add(jsonEncode({'id': id, 'method': method, 'params': ?params}));
    final key = id;
    return c.future
        .timeout(const Duration(seconds: 8))
        .whenComplete(() => pending.remove(key));
  }

  Future<void> start(
    String url,
    void Function(J) update,
    void Function() ended, {
    String binary = '',
    bool headless = false,
    String proxy = '',
    String bypass = defaultBypass,
    String extraHosts = '',
  }) async {
    checkedProxy(proxy);
    final exclusions = domains(bypass, wildcard: true).join(';');
    final uri = Uri.parse(url);
    final hosts = {uri.host, ...domains(extraHosts)};
    if (!['http', 'https'].contains(uri.scheme) || uri.host.isEmpty)
      throw FormatException('请输入 HTTP(S) 地址');
    checkActive();
    if (starting != null) throw StateError('请创建新会话');
    starting = Completer<void>();
    try {
      profile = await Directory.systemTemp.createTemp('polar-session-');
      final exe = binary.isNotEmpty
          ? binary
          : Platform.isMacOS
          ? '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome'
          : Platform.isWindows
          ? r'C:\Program Files\Google\Chrome\Application\chrome.exe'
          : 'google-chrome';
      checkActive();
      process = await Process.start(exe, [
        '--user-data-dir=${profile!.path}',
        '--remote-debugging-port=0',
        '--no-first-run',
        '--no-default-browser-check',
        '--disable-background-networking',
        if (Platform.isLinux) ...['--disable-gpu', '--incognito'],
        if (proxy != '') '--proxy-server=$proxy',
        if (proxy != '') '--proxy-bypass-list=$exclusions',
        if (headless) '--headless',
        'about:blank',
      ]);
      process!.stdout.drain<void>();
      process!.stderr.drain<void>();
      final portFile = File('${profile!.path}/DevToolsActivePort');
      for (int i = 0; i < 120 && !await portFile.exists(); i++) {
        checkActive();
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
      if (!await portFile.exists()) throw Exception('Chrome 无法启动，请检查浏览器路径');
      checkActive();
      final port = (await portFile.readAsLines()).first;
      final targets =
          jsonDecode(
                (await send(
                  req('http://127.0.0.1:$port/json/list'),
                  {},
                ))['response'],
              )
              as List;
      checkActive();
      socket = await WebSocket.connect(
        targets.firstWhere((t) => t['type'] == 'page')['webSocketDebuggerUrl'],
      );
      checkActive();
      socket!.listen(
        (msg) async {
          final j = jsonDecode(msg);
          if (j['id'] != null) {
            pending
                .remove(j['id'])
                ?.complete(j['result'] ?? <String, dynamic>{});
            return;
          }
          final p = j['params'];
          if (closing != null) return;
          final rid = p['requestId'];
          if (rid == null) return;
          if (j['method'] == 'Network.requestWillBeSent') {
            final previous = rows.remove(rid);
            final redirect = p['redirectResponse'];
            if (previous != null && redirect != null) {
              previous['status'] = redirect['status'];
              previous['ms'] = ((p['timestamp'] - previous['start']) * 1000)
                  .round();
              update(previous);
            }
            final r = p['request'];
            if (paused) return;
            final target = Uri.tryParse(r['url']);
            if (target == null || !['http', 'https'].contains(target.scheme))
              return;
            if (!hosts.contains(target.host)) {
              if (ignored.length < 100) ignored.add(target.host);
              return;
            }
            final headers = clean(r['headers']);
            headers.removeWhere(
              (k, v) =>
                  k.startsWith(':') ||
                  k.toLowerCase().startsWith('sec-') ||
                  [
                    'host',
                    'content-length',
                    'connection',
                    'accept-encoding',
                    'referer',
                  ].contains(k.toLowerCase()),
            );
            final row =
                req(
                  safeUrl(r['url']),
                  method: r['method'],
                  headers: headers,
                  body: r['postData'] ?? '',
                )..addAll({
                  'date': DateTime.now().toUtc().toIso8601String(),
                  'start': p['timestamp'],
                  'type': p['type'],
                  'status': 0,
                  'response': '',
                });
            rows[rid] = row;
            update(row);
            return;
          }
          final epoch = generation;
          final row = rows[rid];
          if (row == null) return;
          switch (j['method']) {
            case 'Network.responseReceived':
              final res = p['response'];
              row.addAll({
                'status': res['status'],
                'responseHeaders': clean(res['headers']),
                'mime': res['mimeType'],
              });
            case 'Network.loadingFailed':
              row['response'] = p['errorText'];
              rows.remove(rid);
            case 'Network.loadingFinished':
              rows.remove(rid);
              row['ms'] = ((p['timestamp'] - row['start']) * 1000).round();
              row['size'] = p['encodedDataLength'] ?? 0;
              if (row['size'] < 2000000 &&
                  RegExp(
                    'json|text|xml|javascript',
                  ).hasMatch(row['mime'] ?? '')) {
                try {
                  final body = await call('Network.getResponseBody', {
                    'requestId': rid,
                  });
                  if (body['base64Encoded'] != true)
                    row['response'] = body['body'] ?? '';
                } catch (_) {}
              }
            default:
              return;
          }
          if (closing == null && epoch == generation) update(row);
        },
        onDone: ended,
        onError: (_) => ended(),
      );
      await call('Network.enable');
      checkActive();
      await call('Page.navigate', {'url': url});
    } catch (_) {
      starting!.complete();
      if (closing != null) return;
      await stop();
      rethrow;
    } finally {
      if (!starting!.isCompleted) starting!.complete();
    }
  }

  Future<void> stop() => closing ??= Future.microtask(_shutdown);
  Future<void> _shutdown() async {
    rows.clear();
    for (final task in pending.values) {
      if (!task.isCompleted) task.completeError(StateError('浏览器已停止'));
    }
    pending.clear();
    await starting?.future;
    if (socket?.readyState == WebSocket.open) {
      try {
        await call('Browser.close').timeout(const Duration(seconds: 1));
      } catch (_) {}
    }
    try {
      await socket?.close().timeout(const Duration(milliseconds: 400));
    } catch (_) {}
    if (process != null) {
      if (socket == null) process!.kill();
      try {
        await process!.exitCode.timeout(const Duration(seconds: 1));
      } catch (_) {
        process!.kill(ProcessSignal.sigkill);
        await process!.exitCode;
      }
    }
    // The Chrome launcher can exit while its helpers still finish profile writes.
    final dir = profile;
    if (dir == null) return;
    for (int attempt = 0; attempt < 8; attempt++) {
      try {
        if (await dir.exists()) await dir.delete(recursive: true);
      } on FileSystemException {
        if (attempt == 7) rethrow;
      }
      await Future<void>.delayed(Duration(milliseconds: 60 + attempt * 20));
      if (!await dir.exists()) return;
    }
    throw FileSystemException('临时浏览器目录仍在使用', dir.path);
  }
}
