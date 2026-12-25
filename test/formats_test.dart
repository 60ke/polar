import 'package:flutter_test/flutter_test.dart';
import 'package:polar/core.dart';

void main() {
  test('OpenAPI YAML path variables, example JSON and query defaults', () {
    final r = importRequests('''
openapi: 3.0.3
servers: []
paths:
  /users/{id}:
    parameters:
      - {in: path, name: id, required: true}
    post:
      parameters:
        - {in: query, name: size, schema: {default: 12}}
      requestBody:
        content:
          application/json:
            example: {name: Polar}
''').single;
    expect(r['url'], '{{baseUrl}}/users/{{id}}?size=12');
    expect(r['body'], '{"name":"Polar"}');
  });

  test('repeated query values and encoding survive partial edits', () {
    expect(
      patchQuery('{{base}}/x?tag=1&tag=2&z=a%20b&page=1#f', {'page': '2'}),
      '{{base}}/x?tag=1&tag=2&z=a%20b&page=2#f',
    );
    expect(activeProxy({'proxyEnabled': false, 'proxy': 'localhost:9988'}), '');
  });

  test('OpenAPI and Postman JSON', () {
    expect(
      importRequests(
        '{"paths":{"/users":{"get":{"summary":"用户"}}}}',
      ).single['method'],
      'GET',
    );
    expect(
      importRequests(
        '{"item":[{"name":"orders","request":{"method":"POST","url":{"raw":"https://shop.test/orders"},"body":{"raw":"{}"}}}]}',
      ).single['body'],
      '{}',
    );
  });
  test('HAR excludes request data and supports reimport', () {
    final dump = har([
      req(
        'https://shop.test/api?token=hidden',
        headers: {'Cookie': 'hidden'},
        body: 'hidden',
      )..addAll({'status': 200, 'response': 'hidden'}),
    ]);
    expect(dump.contains('hidden'), false);
    expect(importRequests(dump).single['url'], 'https://shop.test/api');
  });
  test('unsupported shell switches are rejected', () {
    expect(
      () => curl('curl --output local.txt https://example.org'),
      throwsFormatException,
    );
  });
}
