import 'dart:io';
import 'dart:async';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:polar/main.dart' as app;
import 'package:polar/core.dart';
import 'package:polar/actions.dart';
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';

final dir = Platform.environment['POLAR_TEST_ROOT']!;
bool cancelFile = false;

class Picker extends FileSelectorPlatform {
  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) async => cancelFile ? null : XFile('$dir/polar-backup.json');
  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async =>
      cancelFile ? null : FileSaveLocation('$dir/${options.suggestedName}');
}

Future<void> wait(int ms) => Future.delayed(Duration(milliseconds: ms));
List<Element> elements() {
  final all = <Element>[];
  void visit(Element e) {
    all.add(e);
    e.visitChildren(visit);
  }

  visit(WidgetsBinding.instance.rootElement!);
  return all;
}

Future<void> main() async {
  if (!dir.startsWith('/tmp/polar-test.') ||
      Platform.environment['HOME'] != '$dir/home')
    throw StateError('Run via tool/linux/isolated.sh');
  WidgetsFlutterBinding.ensureInitialized();
  FileSelectorPlatform.instance = Picker();
  runApp(const app.Polar());
  await wait(800);
  final d =
      (elements().firstWhere((e) => e.widget is app.Polar) as StatefulElement)
              .state
          as app.Desk;
  final cases = jsonDecode(
    File('test/fixtures/operations.json').readAsStringSync(),
  );
  final replies = <String, dynamic>{};
  cases.addAll({
    'privateVar': [
      '保密',
      {'name': 'dev', 'key': 'limit', 'private': true},
    ],
    'setFont': [
      '字号',
      {'size': 16},
    ],
    'setProxy': [
      '上游代理',
      {'address': '127.0.0.1:18766', 'enabled': true},
    ],
    'generateCode': [
      '代码',
      {'target': 'Python · Requests'},
    ],
    'postman': ['导出 Postman', {}],
    'failNet': ['发送', {}],
  });
  replies['postman'] = [
    {'op': 'exportCollection', 'format': 'postman'},
  ];
  replies['failNet'] = [
    {'op': 'send'},
  ];
  replies['favorite'] = [
    {'op': 'favorite', 'index': 0},
  ];
  final server = await HttpServer.bind('127.0.0.1', 18765);
  const base = 'http://127.0.0.1:18765';
  var calls = <String>[], received = '', op = '';
  final orders = req(
    '$base/orders?page=1&sort=id',
    name: 'Orders',
    group: 'Demo',
    headers: {'X-Old': '1'},
  );
  final books = req('$base/books', name: 'Books', group: 'Demo');
  final log = File('$dir/report');
  void record(String s) {
    log.writeAsStringSync('$s\n', mode: FileMode.append, flush: true);
    print(s);
  }

  server.listen((r) async {
    if (r.uri.path == '/ai/responses') {
      final args = jsonDecode(await utf8.decoder.bind(r).join());
      final actions = replies[op] is List
          ? replies[op]
          : [
              {'op': op, ...cases[op][1]},
            ];
      if (args['input'].length == 1) {
        r.response.write(
          jsonEncode({
            'output': [
              {
                'type': 'function_call',
                'call_id': 'ops',
                'name': 'execute',
                'arguments': jsonEncode({'actions': actions}),
              },
            ],
          }),
        );
      } else {
        if (args['input'].last['type'] != 'function_call_output')
          throw 'invalid feedback';
        r.response.write(jsonEncode({'output_text': 'done'}));
      }
    } else if (r.uri.path == '/ws') {
      final ws = await WebSocketTransformer.upgrade(r);
      ws.listen((v) {
        received = v;
        ws.add(v);
      });
      return;
    } else {
      calls.add(r.uri.path);
      r.response.headers.contentType = ContentType.html;
      r.response.write(r.uri.path == '/' ? '<html>Audit</html>' : 'ok');
    }
    await r.response.close();
  });
  final done = <Widget>{};
  Timer.periodic(const Duration(milliseconds: 100), (_) {
    for (final e in elements().where((e) => e.widget is AlertDialog)) {
      final w = e.widget as AlertDialog;
      if (done.contains(w) || ModalRoute.of(e)?.isCurrent != true) continue;
      if (w.content is SizedBox) {
        final field = (w.content as SizedBox).child;
        if (field is TextField)
          field.controller!.text = 'local-only-demo-password';
      }
      final b = w.actions!.last as FilledButton;
      if (b.onPressed == null) {
        record(
          'BLOCKED $op ${elements().map((e) => e.widget).whereType<Text>().map((t) => t.data).where((s) => s?.contains('Exception') == true).toList()}',
        );
        Navigator.pop(e);
      } else {
        done.add(w);
        b.onPressed!();
      }
      break;
    }
  });
  Future<void> test(
    String key,
    FutureOr<bool> Function() check, {
    bool reset = true,
  }) async {
    op = key;
    if (reset) {
      d.data['envs'] = <String, dynamic>{
        'dev': {'limit': '5'},
        'qa': <String, dynamic>{},
      };
      d.data['env'] = 'dev';
      d.data['variableFlags'] = <String, dynamic>{};
      d.data['saved'] = [snapshotCopy(orders), snapshotCopy(books)];
      d.data['history'] = [
        for (final v in [orders, books])
          {
            ...snapshotCopy(v),
            'response': v['name'],
            'status': 200,
            'size': 5,
            'ms': 4,
            'time': '12:00',
            'responseHeaders': {},
          },
      ];
      d.traffic
        ..clear()
        ..add(req('$base/captured'));
      d.tabs.clear();
      d.open(books);
      d.open(orders);
      d.cfg.addAll({
        'proxy': '',
        'proxyEnabled': false,
        'provider': 'Responses',
        'model': 'audit',
        'endpoint': '$base/ai',
        'dark': false,
        'systemTheme': false,
        for (final p in sensitive) p: true,
      });
      if (op == 'selectStream') {
        d.current['stream'] = true;
        d.current['response'] = 'data: ok\n\n';
      }
      if (op == 'save') d.current['method'] = 'PUT';
      if (op == 'restoreBackup') d.saved.clear();
    }
    await WidgetsBinding.instance.endOfFrame;
    await wait(260);
    calls.clear();
    d.messages.clear();
    d.messenger.currentState?.clearSnackBars();
    d.chat.text = cases[key][0];
    try {
      await d.generate(d.chat).timeout(const Duration(seconds: 18));
      await wait(370);
      final pass = await check();
      if (!pass)
        print(
          elements()
              .map((e) => e.widget)
              .whereType<SnackBar>()
              .map((w) => w.content)
              .toList(),
        );
      record('${pass ? 'PASS' : 'FAIL'} $key messages=${d.messages.length}');
    } catch (e) {
      record('ERROR $key $e');
    }
  }

  J cur() => d.current;
  await test(
    'create',
    () =>
        cur()['url'] == 'https://example.test/tasks' &&
        cur()['method'] == 'POST' &&
        jsonDecode(cur()['body'])['title'] == 'demo' &&
        calls.isEmpty,
  );
  await test(
    'update',
    () =>
        cur()['method'] == 'PATCH' &&
        cur()['url'] == orders['url'] &&
        cur()['headers']['X-Old'] == '1',
  );
  await test(
    'setQuery',
    () => cur()['url'].contains('page=7') && cur()['url'].contains('sort=id'),
  );
  await test('removeQuery', () => cur()['url'] == '$base/orders?sort=id');
  await test(
    'setHeaders',
    () =>
        cur()['headers']['X-Mode'] == 'audit' &&
        cur()['headers']['X-Old'] == '1',
  );
  await test('removeHeader', () => cur()['headers'].isEmpty);
  await test(
    'importCurl',
    () =>
        cur()['url'] == 'https://example.test/item' && cur()['method'] == 'PUT',
  );
  await test(
    'save',
    () => d.saved.singleWhere((r) => r['name'] == 'Orders')['method'] == 'PUT',
  );
  await test('select', () => d.tabs.length == 3 && cur()['name'] == 'Orders');
  await test(
    'moveRequest',
    () => d.saved.first['group'] == 'Archive' && cur()['group'] == 'Archive',
  );
  await test(
    'duplicateRequest',
    () => d.saved.length == 3 && d.saved.last['name'] == 'Copy',
  );
  await test(
    'deleteRequest',
    () => d.saved.length == 1 && d.saved.first['name'] == 'Books',
  );
  await test(
    'renameGroup',
    () =>
        d.saved.every((r) => r['group'] == 'NewDemo') &&
        cur()['group'] == 'NewDemo',
  );
  await test('setEnv', () => d.activeVars['limit'] == '30');
  await test('switchEnv', () => d.data['env'] == 'qa');
  await test('cloneEnv', () => d.envs['staging']?['limit'] == '5');
  await test(
    'renameEnv',
    () => d.data['env'] == 'local' && d.activeVars['limit'] == '5',
  );
  await test('deleteEnv', () => !d.envs.containsKey('qa'));
  await test(
    'renameVar',
    () => d.activeVars['count'] == '5' && !d.vars.containsKey('limit'),
  );
  await test(
    'enableVar',
    () => !d.activeVars.containsKey('limit') && d.vars['limit'] == '5',
  );
  await test('removeVar', () => d.vars.isEmpty);
  await test('switchTab', () => cur()['name'] == 'Books');
  await test('closeTab', () => d.tabs.length == 1 && cur()['name'] == 'Books');
  await test(
    'openHistory',
    () =>
        d.tabs.length == 3 &&
        !cur().containsKey('response') &&
        cur()['name'] == 'Orders',
  );
  await test('favorite', () => d.history.first['star'] == true);
  await test('setTheme', () => d.dark);
  await test('open', () => d.page == '环境');
  await test('reply', () => d.messages.first['text'].startsWith('OK'));
  await test('configure', () => d.page == '设置' && d.section == 3);
  await test(
    'compare',
    () => elements()
        .where((e) => e.widget is Text && (e.widget as Text).data == '响应对比')
        .isNotEmpty,
  );
  if (d.nav.currentState!.canPop()) d.nav.currentState!.pop();
  await wait(360);
  await test(
    'send',
    () =>
        calls.join() == "/orders" &&
        cur()['response'] == 'ok' &&
        cur()['status'] == 200,
  );
  await test(
    'runGroup',
    () => calls.join(',') == '/orders,/books' && d.history.length == 4,
  );
  await test(
    'prepareSocket',
    () => d.page == 'WebSocket' && d.message.text == 'hello' && d.ws == null,
  );
  await test('connectSocket', () => d.ws != null);
  await test(
    'sendSocket',
    () => received == 'hello' && d.socketRows.toString().contains('hello'),
    reset: false,
  );
  await test(
    'disconnectSocket',
    () => d.ws == null && d.messages.isNotEmpty,
    reset: false,
  );
  await test('selectStream', () => d.responseTab == 3 && d.page == '编辑');
  await test('useCapture', () => cur()['url'] == '$base/captured');
  await test(
    'exportHar',
    () =>
        jsonDecode(
          File('$dir/polar.har').readAsStringSync(),
        )['log']['entries'].length ==
        1,
  );
  await test(
    'exportCollection',
    () =>
        jsonDecode(
          File('$dir/polar-requests.json').readAsStringSync(),
        ).length ==
        2,
  );
  await test(
    'backup',
    () =>
        File('$dir/polar-backup.json').existsSync() &&
        !File('$dir/polar-backup.json').readAsStringSync().contains('Orders'),
  );
  await test(
    'restoreBackup',
    () => d.saved.length == 2 && d.saved.first['name'] == 'Orders',
  );
  await test('privateVar', () => d.flags['limit']['private'] == true);
  await test('setFont', () => d.cfg['fontScale'] == 16 / 13);
  await test(
    'setProxy',
    () => d.cfg['proxyEnabled'] == true && d.cfg['proxy'] == '127.0.0.1:18766',
  );
  await test(
    'generateCode',
    () =>
        d.messages.first['text'].contains('import requests') &&
        d.messages.first['text'].contains('sort=id'),
  );
  await test(
    'postman',
    () => jsonDecode(
      File('$dir/polar.postman_collection.json').readAsStringSync(),
    )['info']['schema'].contains('v2.1.0'),
  );
  await test('startCapture', () async {
    await wait(2200);
    return d.capture != null &&
        calls.contains('/') &&
        d.traffic.any((r) => r['url'] == '$base/');
  });
  final started = d.capture;
  await test(
    'stopCapture',
    () => started != null && d.capture == null && d.messages.isNotEmpty,
    reset: false,
  );
  await test('startProxy', () async {
    final res = await send(
      req('$base/orders'),
      {},
      proxy: '127.0.0.1:18766',
      bypass: '',
    );
    await wait(250);
    return res['status'] == 200 && d.traffic.first['url'] == '$base/orders';
  });
  await test(
    'filterCapture',
    () =>
        d.filter == 'orders' &&
        d.matchesTraffic(d.traffic.first) &&
        !d.matchesTraffic(d.traffic.last),
    reset: false,
  );
  await test('pauseCapture', () async {
    final n = d.traffic.length;
    await send(req('$base/books'), {}, proxy: '127.0.0.1:18766', bypass: '');
    await wait(200);
    return d.capture?.paused == true && d.traffic.length == n;
  }, reset: false);
  await d.capture?.stop();
  d.capture = null;
  d.open(req('http://127.0.0.1:18766/disconnected'));
  await test(
    'failNet',
    () => d.messages.first['text'].contains('失败') && d.current['status'] == 0,
    reset: false,
  );
  cancelFile = true;
  await test('exportHar', () => d.messages.isEmpty);
  await test('restoreBackup', () => d.messages.isEmpty);
  await test('exportCollection', () => d.messages.isEmpty);
  await test('backup', () => d.messages.isEmpty);
  await test('stopCapture', () => d.messages.isEmpty);
  await server.close(force: true);
  record('DONE');
  exit(
    log.readAsLinesSync().any((s) => !s.startsWith('PASS ') && s != 'DONE')
        ? 1
        : 0,
  );
}
