import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:polar/core.dart';

const browser = r'''curl --url 'https://example.test/api/menu/getMenu' \
 -X 'POST' \
 -H 'accept: application/json, text/plain, */*' \
 -H 'content-length: 0' \
 -b 'x-token=demo.value==; lang=zh' \
 -H 'origin: https://example.test' \
 -H 'sec-ch-ua: "Chromium";v="158", "Browser";v="24"' \
 -H 'x-token: demo.value==' ''';

void main() {
  test(
    'Chrome cURL and copied rich-text variant retain method, cookies and metadata',
    () {
      final normal = curl(browser);
      expect(normal['url'], 'https://example.test/api/menu/getMenu');
      expect(normal['method'], 'POST');
      expect(normal['body'], '');
      expect(normal['headers']['Cookie'], 'x-token=demo.value==; lang=zh');
      expect(normal['headers']['x-token'], 'demo.value==');
      expect(
        normal['headers']['sec-ch-ua'],
        '"Chromium";v="158", "Browser";v="24"',
      );
      final rich = browser
          .replaceAll('https:', r'https\:')
          .replaceAll('*', r'\*')
          .replaceAll('\\\n', '\\\\\\\r\n&#x20;');
      expect(importRequests(rich).single, normal);
      expect(curl(asCurl(normal)), normal);
    },
  );
  test('Repeated cookies, inline syntax and cookie files', () {
    final r = curl(
      "curl https://example.test -ba=1 --cookie=b=2 -H 'cookie: c=3' --cookie 'd=4' -b ''",
    );
    expect(r['headers'], {'Cookie': 'a=1; b=2; c=3; d=4'});
    expect(
      () => curl('curl https://example.test -b cookies.txt'),
      throwsFormatException,
    );
    expect(() => curl('curl https://example.test -b'), throwsFormatException);
  });
  test('Loopback request carries both headers with no body', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final check = server.first.then((r) async {
      expect(r.method, 'POST');
      expect(r.headers.value('cookie'), 'x-token=demo.value==; lang=zh');
      expect(r.headers.value('x-token'), 'demo.value==');
      expect(await r.expand((b) => b).toList(), isEmpty);
      await r.response.close();
    });
    final result = await send(
      curl(
        browser.replaceFirst(
          'https://example.test',
          'http://127.0.0.1:${server.port}',
        ),
      ),
      {},
    );
    expect(result['status'], 200);
    await check;
  });
}
