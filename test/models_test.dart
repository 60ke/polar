import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:polar/models.dart';

void main() {
  test('Derive model catalog without losing gateway path or query', () {
    for (final path in [
      '',
      '/',
      '/v1',
      '/v1/',
      '/v1/responses',
      '/v1/chat/completions/',
      '/v1/messages',
    ]) {
      expect(
        modelListUri('https://example.test$path', 'Responses').path,
        '/v1/models',
      );
    }
    expect(
      modelListUri(
        'https://example.test/prefix/v1/messages?version=2#x',
        'Claude',
      ).toString(),
      'https://example.test/prefix/v1/models?version=2',
    );
    expect(
      modelListUri('http://localhost:11434/v1/chat/completions', 'Ollama').path,
      '/api/tags',
    );
    for (final bad in ['file:///local', 'https://user:pass@example.test', '']) {
      expect(() => modelListUri(bad, 'Claude'), throwsFormatException);
    }
  });
  test('HTTP list endpoints, credentials, pagination and failures', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    final host = 'http://127.0.0.1:${server.port}';
    int count = 0;
    server.listen((r) async {
      count++;
      expect(r.method, 'GET');
      final res = r.response;
      res.headers.contentType = ContentType.json;
      final auth = r.headers.value('authorization');
      final path = r.uri.path;
      if (path == '/api/tags') {
        expect(auth, isNull);
        res.write('{"models":[{"name":"llama:8b"},{"model":"vision"}]}');
      } else if (path == '/claude/v1/models') {
        expect(auth, isNull);
        expect(r.headers.value('x-api-key'), 'test');
        expect(r.headers.value('anthropic-version'), '2023-06-01');
        res.write(
          r.uri.queryParameters['after_id'] == 'page1'
              ? '{"data":[{"id":"two"}]}'
              : '{"data":[{"id":"one"}],"has_more":true,"last_id":"page1"}',
        );
      } else if (path == '/v1/models') {
        expect(auth, 'Bearer test');
        res.write('{"data":[{"id":"z"},{"id":"a"},{"id":"z"},{"id":""}]}');
      } else if (path == '/bad/models') {
        res.statusCode = 401;
        res.write('private-content');
      } else if (path == '/redirect/models') {
        res.statusCode = 302;
        res.headers.set('location', '$host/v1/models');
      } else if (path == '/empty/models') {
        res.write('{"data":[]}');
      } else {
        res.write('<html>');
      }
      await res.close();
    });
    Future<List<String>> list(String p, String suffix) => fetchModels({
      'provider': p,
      'endpoint': host + suffix,
    }, p == 'Ollama' ? '' : 'test');
    expect(await list('Responses', ''), ['a', 'z']);
    expect(await list('OpenAI 兼容', '/v1/chat/completions'), ['a', 'z']);
    expect(await list('Claude', '/claude/v1/messages'), ['one', 'two']);
    expect(await list('Ollama', '/v1/chat/completions'), [
      'llama:8b',
      'vision',
    ]);
    for (final name in ['bad', 'redirect', 'empty', 'invalid']) {
      await expectLater(
        list('Responses', '/$name'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            isNot(contains('private-content')),
          ),
        ),
      );
    }
    expect(count, 9);
  });
}
