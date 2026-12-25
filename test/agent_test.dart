import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:polar/agent.dart';
import 'package:polar/core.dart';

J reply(String provider, String id, String name, J args) {
  final done = name.isEmpty;
  if (provider == 'Responses')
    return done
        ? {'output_text': 'finished'}
        : {
            'output': [
              {
                'type': 'function_call',
                'name': name,
                'arguments': jsonEncode(args),
                'call_id': id,
              },
            ],
          };
  if (provider == 'Claude')
    return {
      'content': [
        if (done)
          {'type': 'text', 'text': 'finished'}
        else
          {'type': 'tool_use', 'id': id, 'name': name, 'input': args},
      ],
    };
  return {
    'choices': [
      {
        'message': {
          if (done)
            'content': 'finished'
          else
            'tool_calls': [
              {
                'id': id,
                'type': 'function',
                'function': {'name': name, 'arguments': jsonEncode(args)},
              },
            ],
        },
      },
    ],
  };
}

Future<J> serve(String provider, J Function(int, J) respond) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  addTearDown(() => server.close(force: true));
  var n = 0;
  server.listen((r) async {
    final J body = jsonDecode(await utf8.decoder.bind(r).join());
    r.response.write(jsonEncode(respond(n++, body)));
    await r.response.close();
  });
  return {
    'provider': provider,
    'model': 'fixture',
    'endpoint': 'http://127.0.0.1:${server.port}/v1',
  };
}

void main() {
  test('tool-looking JSON in plain model text never executes', () async {
    final text = jsonEncode([
      {'op': 'send'},
    ]);
    final config = await serve('Responses', (n, b) => {'output_text': text});
    expect(
      await runAgent(
        'explain',
        config,
        '',
        {},
        (_) => throw StateError('executed'),
        (_) => throw StateError('read'),
      ),
      text,
    );
  });

  final edit = {
    'actions': [
      {
        'op': 'setQuery',
        'values': {'p': '39'},
      },
    ],
  };
  for (final provider in ['Responses', 'Claude', 'OpenAI 兼容', 'Ollama']) {
    test(
      '$provider sends native tools, reads data, executes and reports actual outcome',
      () async {
        final requests = <J>[];
        final config = await serve(provider, (n, b) {
          requests.add(b);
          return switch (n) {
            0 => reply(provider, 'r', 'inspect', {'scope': 'query'}),
            1 => reply(provider, 'e', 'execute', edit),
            _ => reply(provider, '', '', {}),
          };
        });
        final events = <String>[];
        final answer = await runAgent(
          'increment',
          config,
          '',
          {},
          (actions) async {
            events.add(actions.single['values']['p']);
            return {'ok': true, 'result': 'saved-value'};
          },
          (scope) async {
            events.add(scope);
            return {'current': 'value-38'};
          },
        );
        expect(answer, 'finished');
        expect(events, ['query', '39']);
        expect(requests, hasLength(3));
        expect(requests.first['tools'], hasLength(2));
        for (var i = 1; i < 3; i++) {
          final message =
              (requests[i]['input'] ?? requests[i]['messages']).last;
          expect(
            jsonEncode(message),
            contains(i == 1 ? 'value-38' : 'saved-value'),
          );
          expect(
            message['call_id'] ??
                message['tool_call_id'] ??
                message['content'].single['tool_use_id'],
            i == 1 ? 'r' : 'e',
          );
        }
      },
    );
  }
  for (final mode in ['cancel', 'failure', 'duplicate']) {
    test('stop on $mode without applying twice', () async {
      var sent = 0, calls = 0;
      final config = await serve('Responses', (n, b) {
        sent++;
        return reply('Responses', 'id$n', 'execute', edit);
      });
      final future = runAgent('edit', config, '', {}, (actions) async {
        calls++;
        return mode == 'cancel' ? null : {'ok': mode != 'failure'};
      }, (_) async => null);
      if (mode == 'cancel') {
        expect(await future, isNull);
      } else {
        await expectLater(future, throwsA(isA<Exception>()));
      }
      expect(calls, 1);
      expect(sent, mode == 'cancel' ? 1 : 2);
    });
  }
  test('incomplete streams and unknown tools cannot run', () {
    for (final text in [
      'data: {"type":"response.output_text.delta","delta":"hello"}\n\n',
      jsonEncode(reply('Responses', 'test', 'unknown', {})),
      jsonEncode({
        ...reply('Responses', 'test', 'execute', edit),
        'status': 'incomplete',
      }),
    ]) {
      expect(() => parseTurn('Responses', text), throwsFormatException);
    }
  });
}
