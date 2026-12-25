import 'authority.dart';
import 'dart:typed_data';
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'core.dart';

const _hop = {
  'connection',
  'keep-alive',
  'proxy-authenticate',
  'proxy-authorization',
  'te',
  'trailer',
  'transfer-encoding',
  'upgrade',
  'proxy-connection',
  'host',
  'content-length',
};

class ForwardSession implements CaptureSession {
  HttpServer? _listener;
  AuthorityServer? _incoming;
  final _client = HttpClient()
    ..autoUncompress = false
    ..findProxy = ((_) => 'DIRECT')
    ..connectionTimeout = const Duration(seconds: 10);
  final _sockets = <Socket>{};
  final ignored = <String>{};
  int _epoch = 0;
  bool paused = false, _closed = false;
  int get port => _listener?.port ?? 0;
  void clear() {
    _epoch++;
    ignored.clear();
  }

  Future<void> start(
    int port,
    Set<String> allowed,
    void Function(J) update,
  ) async {
    if (allowed.isEmpty || port < 0 || port > 65535)
      throw FormatException('请指定允许的主机及有效端口');
    if (_closed || _listener != null) throw StateError('会话已结束');
    final incoming = AuthorityServer(
      await ServerSocket.bind(InternetAddress.loopbackIPv4, port),
    );
    _incoming = incoming;
    final server = HttpServer.listenOn(incoming);
    if (_closed) {
      await incoming.close();
      await server.close(force: true);
      return;
    }
    _listener = server;
    server.listen((r) => _handle(r, allowed, update));
  }

  Future<void>? _stopping;
  Future<void> stop() => _stopping ??= _stop();
  Future<void> _stop() async {
    _closed = true;
    clear();
    for (final s in _sockets.toList()) {
      s.destroy();
    }
    _sockets.clear();
    _client.close(force: true);
    await _incoming?.close();
    await _listener?.close(force: true);
  }

  void _copyHeaders(HttpHeaders from, HttpHeaders to) {
    final skip = {
      ..._hop,
      ...?from['connection']?.expand(
        (s) => s.toLowerCase().split(',').map((p) => p.trim()),
      ),
    };
    from.forEach((key, values) {
      if (!skip.contains(key.toLowerCase())) to.set(key, values);
    });
  }

  Future<void> _handle(
    HttpRequest r,
    Set<String> allowed,
    void Function(J) update,
  ) async {
    final out = r.response;
    out.persistentConnection = false;
    final watch = Stopwatch()..start();
    final initial = _epoch;
    final recording = !paused;
    void emit(J row) {
      if (recording && !paused && !_closed && initial == _epoch) update(row);
    }

    try {
      final tunnel = r.method == 'CONNECT';

      final u = r.uri;
      if (!allowed.contains(u.host) ||
          u.userInfo.isNotEmpty ||
          (!tunnel && (u.scheme != 'http' || !verbs.contains(r.method))) ||
          u.port < 1 ||
          u.port > 65535 ||
          tunnel &&
              (u.scheme != 'https' ||
                  u.path.isNotEmpty ||
                  u.hasQuery ||
                  u.hasFragment) ||
          (u.port == port &&
              (u.host == 'localhost' ||
                  InternetAddress.tryParse(u.host)?.isLoopback == true))) {
        if (ignored.length < 100) ignored.add(u.host);
        out.statusCode = 403;
        await out.close();
        return;
      }
      final headers = <String, String>{};
      r.headers.forEach((k, v) {
        if (!_hop.contains(k) && !secret(k)) headers[k] = v.join(', ');
      });
      final row = req(safeUrl(u.toString()), method: r.method, headers: headers)
        ..addAll({
          'date': DateTime.now().toUtc().toIso8601String(),
          'status': 0,
          'response': '',
          'size': 0,
        });
      if (tunnel) {
        final remote = await Socket.connect(
          u.host,
          u.port,
          timeout: const Duration(seconds: 10),
        );
        if (_closed) {
          remote.destroy();
          return;
        }
        _sockets.add(remote);
        try {
          out.statusCode = 200;
          out.reasonPhrase = 'Connection Established';
          final local = await out.detachSocket(writeHeaders: false);
          _sockets.add(local);
          try {
            local.write('HTTP/1.1 200 Connection Established\r\n\r\n');
            await local.flush();
            row.addAll({
              'status': 200,
              'ms': watch.elapsedMilliseconds,
              'response': 'HTTPS 加密隧道 · 仅显示连接信息',
            });
            emit(row);
            Future<void> pump(Socket from, Socket to) async {
              await to.addStream(from.timeout(const Duration(minutes: 5)));
              await to.close();
            }

            await Future.wait([
              pump(local, remote),
              pump(remote, local),
            ], eagerError: true);
          } finally {
            _sockets.remove(local);
            local.destroy();
          }
        } finally {
          _sockets.remove(remote);
          remote.destroy();
        }
        return;
      }
      final next = await _client.openUrl(r.method, u);
      next.followRedirects = false;
      _copyHeaders(r.headers, next.headers);
      if (r.contentLength >= 0) next.contentLength = r.contentLength;
      final body = BytesBuilder(copy: false);
      await next.addStream(
        r.map((chunk) {
          if (recording && body.length < 262144)
            body.add(chunk.take(262144 - body.length).toList());
          return chunk;
        }),
      );
      row['body'] = utf8.decode(body.takeBytes(), allowMalformed: true);
      final res = await next.close().timeout(const Duration(seconds: 45));
      out.statusCode = res.statusCode;
      _copyHeaders(res.headers, out.headers);
      if (res.contentLength >= 0) out.contentLength = res.contentLength;
      final responseHeaders = <String, String>{};
      res.headers.forEach((k, v) {
        if (!secret(k)) responseHeaders[k] = v.join(', ');
      });
      row.addAll({
        'status': res.statusCode,
        'responseHeaders': responseHeaders,
        'ms': watch.elapsedMilliseconds,
      });
      emit(row);
      final text =
          RegExp(
            'text|json|xml|javascript',
          ).hasMatch(res.headers.contentType?.mimeType ?? '') &&
          res.headers['content-encoding'] == null;
      final b = BytesBuilder(copy: false);
      await out.addStream(
        res.map((chunk) {
          row['size'] += chunk.length;
          if (recording && text && b.length < 524288)
            b.add(chunk.take(524288 - b.length).toList());
          return chunk;
        }),
      );
      await out.close();
      row['response'] = text
          ? utf8.decode(b.takeBytes(), allowMalformed: true)
          : '二进制或压缩响应';
      row['ms'] = watch.elapsedMilliseconds;
      emit(row);
    } catch (_) {
      try {
        out.statusCode = 502;
      } catch (_) {}
      try {
        await out.close();
      } catch (_) {}
    }
  }
}
