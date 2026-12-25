import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:polar/forward.dart';
import 'package:polar/core.dart';

void main() {
  test(
    'loopback HTTP proxy forwards, filters, pauses, tunnels, and stops',
    () async {
      final srv = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      srv.listen((r) async {
        r.response.headers.contentType = ContentType.text;
        r.response.write('echo ${await utf8.decoder.bind(r).join()}');
        await r.response.close();
      });
      final proxy = ForwardSession();
      final rows = <J>{};
      await proxy.start(0, {'127.0.0.1', 'localhost'}, rows.add);
      final client = HttpClient()
        ..findProxy = (_) => 'PROXY 127.0.0.1:${proxy.port}';
      try {
        Future<String> post(String host) async {
          final r = await client.postUrl(
            Uri.parse('http://$host:${srv.port}/echo?token=abc'),
          );
          r.headers.set('Authorization', 'Bearer shouldNotLog');
          r.write('payload');
          final res = await r.close();
          return '${res.statusCode} ${await utf8.decoder.bind(res).join()}';
        }

        expect(await post('127.0.0.1'), '200 echo payload');
        expect(rows.single['url'], isNot(contains('token')));
        expect(
          rows.single['headers'].toString(),
          isNot(contains('shouldNotLog')),
        );
        expect(await post('denied.test'), '403 ');
        expect(rows.single['response'], 'echo payload');
        expect(rows.single['size'], greaterThan(0));
        final denied = await Socket.connect('127.0.0.1', proxy.port);
        denied.write(
          'CONNECT denied.test:443 HTTP/1.1\r\nHost: denied.test\r\n\r\n',
        );
        expect(utf8.decode(await denied.first), contains('403'));
        denied.destroy();
        expect(proxy.ignored, contains('denied.test'));
        proxy.paused = true;
        expect(await post('127.0.0.1'), '200 echo payload');
        expect(rows.length, 1);
        proxy.paused = false;
        for (final host in ['127.0.0.1', 'localhost']) {
          final socket = await Socket.connect('127.0.0.1', proxy.port);
          socket.write(
            'CONNECT $host:${srv.port} HTTP/1.1\r\nHost: $host:${srv.port}\r\n\r\n',
          );
          final stream = socket.asBroadcastStream();
          expect(
            utf8.decode(await stream.first),
            contains('200 Connection Established'),
          );
          final result = stream.first;
          socket.write(
            'GET / HTTP/1.1\r\nHost: localhost\r\nConnection: close\r\n\r\n',
          );
          if (host == '127.0.0.1') await socket.close();
          expect(utf8.decode(await result), contains('200 OK'));
          expect(rows.last['method'], 'CONNECT');
          socket.destroy();
        }
      } finally {
        client.close(force: true);
        await Future.wait([proxy.stop(), proxy.stop()]);
        await srv.close(force: true);
      }
    },
  );
}
