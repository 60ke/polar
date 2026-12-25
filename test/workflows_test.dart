import 'dart:convert';
import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:polar/core.dart';
import 'package:polar/archive.dart';
import 'package:polar/actions.dart';

class Loopback implements HttpClient {
  final int port;
  final client = HttpClient()..findProxy = ((_) => 'DIRECT');
  Loopback(this.port);
  @override
  Future<HttpClientRequest> openUrl(String method, Uri url) {
    expect(url.host, 'api.github.com');
    expect(url.scheme, 'https');
    return client.openUrl(method, Uri.http('127.0.0.1:$port', url.path));
  }

  @override
  set connectionTimeout(Duration? d) {
    client.connectionTimeout = d;
  }

  @override
  void close({bool force = false}) => client.close(force: force);
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void main() {
  test('WebSocket plans reject empty hosts', () {
    expect(
      () => Proposed(
        {'tabs': [], 'saved': [], 'envs': {}},
        [
          {'op': 'prepareSocket', 'url': 'ws://'},
        ],
        [],
        {},
      ),
      throwsFormatException,
    );
  });
  test(
    'private repository creation, update, recovery, conflict and refusal',
    () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      var private = true, conflict = false, uploads = 0;
      String? value;
      server.listen((r) async {
        expect(r.headers.value('authorization'), 'Bearer fixture');
        final res = r.response;
        if (r.uri.path == '/repos/demo/test') {
          res.write(jsonEncode({'private': private}));
        } else {
          expect(r.uri.path, '/repos/demo/test/contents/polar-backup.json');
          if (r.method == 'PUT') {
            final incoming = jsonDecode(await utf8.decoder.bind(r).join());
            expect(incoming['sha'], value == null ? null : 'rev');
            if (conflict) {
              res.statusCode = 409;
            } else {
              uploads++;
              value = incoming['content'];
              res.write('{}');
            }
          } else if (value == null) {
            res.statusCode = 404;
          } else {
            res.write(
              jsonEncode({
                'sha': 'rev',
                'encoding': 'base64',
                'content': value,
              }),
            );
          }
        }
        await res.close();
      });
      Future<String> sync([String? s]) => RepositoryBackup(
        'demo/test',
        ' fixture ',
        http: Loopback(server.port),
      ).sync(upload: s);
      try {
        await sync('cipher-1');
        await sync('cipher-2');
        expect(await sync(), 'cipher-2');
        conflict = true;
        await expectLater(sync('changed'), throwsException);
        private = false;
        await expectLater(sync('public'), throwsException);
        expect(uploads, 2);
      } finally {
        await server.close(force: true);
      }
    },
  );
  test('AI dependency selection, cloned env and immutable history', () {
    final old = req('https://example.test/a?limit=1', headers: {'X-Test': '1'});
    final src = <String, dynamic>{
      'tabs': [old, req('https://example.test/b')],
      'saved': [],
      'index': 1,
      'envs': {
        'dev': {'x': '1'},
      },
      'env': 'dev',
    };
    final result = Proposed(
      src,
      [
        {'op': 'cloneEnv', 'from': 'dev', 'to': 'qa'},
        {'op': 'switchEnv', 'name': 'qa'},
        {'op': 'removeVar', 'name': 'qa', 'key': 'x'},
        {'op': 'switchTab', 'index': 0},
        {'op': 'removeQuery', 'key': 'limit'},
        {'op': 'removeHeader', 'key': 'x-test'},
        {
          'op': 'setHeaders',
          'values': {'Accept': 'text/plain'},
        },
        {'op': 'save'},
        {'op': 'closeTab', 'index': 0},
        {'op': 'openHistory', 'index': 0},
      ],
      [],
      {'删除环境与变量': true},
      history: [
        {...old, 'response': 'old', 'status': 200},
      ],
    ).state;
    expect(result['envs']['qa'], {});
    expect(result['envs']['dev']['x'], '1');
    expect(result['saved'][0]['headers'], {'Accept': 'text/plain'});
    expect(result['saved'][0]['url'], 'https://example.test/a');
    expect(result['tabs'][1]['response'], isNull);
    expect(old['headers']['X-Test'], '1');
    expect(
      () => choose(
        [
          {'op': 'closeTab'},
          {'op': 'closeTab'},
        ],
        {1},
      ),
      throwsFormatException,
    );
    expect(
      () => Proposed(
        src,
        [
          {'op': 'deleteEnv', 'name': 'dev'},
        ],
        [],
        {'删除环境与变量': true},
      ),
      throwsFormatException,
    );
    expect(
      () => Proposed(
        src,
        [
          {'op': 'exportCollection'},
        ],
        [],
        {},
      ),
      throwsFormatException,
    );
  });
}
