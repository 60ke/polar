import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:polar/core.dart';

void main() {
  test(
    'Natural language always uses configured model output, even for familiar prompts',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      final prompts = <String>[];
      server.listen((request) async {
        final payload = jsonDecode(await utf8.decoder.bind(request).join());
        prompts.add(payload['input'][0]['content'][0]['text']);
        final url = 'https://model.example.test/${prompts.length}';
        final reply = prompts.length == 1
            ? '示例如下\n```bash\ncurl "$url"\n```'
            : jsonEncode([
                {'op': 'create', 'url': url, 'method': 'POST'},
              ]);
        request.response.write(
          jsonEncode({
            'output': [
              {
                'type': 'message',
                'content': [
                  {'type': 'output_text', 'text': reply},
                ],
              },
            ],
          }),
        );
        await request.response.close();
      });
      final cfg = <String, dynamic>{
        'provider': 'Responses',
        'endpoint': 'http://127.0.0.1:${server.port}',
        'model': 'test',
      };
      for (final prompt in ['做一个获取当前公网ip的curl请求', '生成一个创建订单的请求']) {
        final a = (await plan(prompt, cfg, '', {})).single;
        expect(prompts.last, contains(prompt));
        expect(a['op'], 'create');
        expect(a['url'], 'https://model.example.test/${prompts.length}');
        expect(a['method'], prompts.length == 1 ? 'GET' : 'POST');
      }
      expect(prompts, hasLength(2));
    },
  );
}
