import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:polar/core.dart';

void main() {
  test('curl coding, auth, repeated headers and real delivery', () async {
    final s = await HttpServer.bind('127.0.0.1', 0);
    addTearDown(() => s.close(force: true));
    final r = curl(
      "curl -G -u demo:password -H 'X-Meta: one' -H 'X-Meta: two' --data-urlencode 'search=a b&c' http://127.0.0.1:${s.port}/?k=1",
    );
    expect(curl(asCurl(r)), r);
    final check = s.first.then((v) async {
      expect(v.method, 'GET');
      expect(v.uri.queryParameters, {'k': '1', 'search': 'a b&c'});
      expect(v.headers['x-meta']!.join(',').replaceAll(' ', ''), 'one,two');
      expect(
        v.headers.value('authorization'),
        'Basic ${base64Encode(utf8.encode("demo:password"))}',
      );
      await v.response.close();
    });
    await send(r, {});
    await check;
    expect(curl('curl -I https://example.test')['method'], 'HEAD');
  });
}
