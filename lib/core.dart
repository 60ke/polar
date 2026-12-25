import 'openapi.dart';
import 'bodies.dart';
import 'agent.dart' show runAgent;
import 'dart:async';
import 'dart:convert';
import 'dart:io';

typedef J = Map<String, dynamic>;
const verbs = ['GET', 'POST', 'PUT', 'PATCH', 'DELETE', 'HEAD', 'OPTIONS'];
String pretty(dynamic v) {
  try {
    return const JsonEncoder.withIndent(
      '  ',
    ).convert(v is String ? jsonDecode(v) : v);
  } catch (_) {
    return v.toString();
  }
}

String expand(String s, Map vars) => s.replaceAllMapped(
  RegExp(r'\{\{([^{}]+)\}\}'),
  (m) => vars[m[1]]?.toString() ?? m[0]!,
);
bool secret(String k) => RegExp(
  r'authorization|cookie|token|password|secret|api.?key|session|signature',
  caseSensitive: false,
).hasMatch(k);
J clean(Map h) => {
  for (final k in h.keys)
    if (!secret('$k')) '$k': '${h[k]}',
};
String safeUrl(String s) {
  var u = Uri.tryParse(s);
  if (u == null) return '';
  return u
      .replace(
        userInfo: '',
        queryParameters: u.hasQuery ? clean(u.queryParameters) : null,
      )
      .toString();
}

J req(
  String url, {
  String method = 'GET',
  String name = '',
  String group = '我的请求',
  Map? headers,
  String body = '',
}) => {
  'name': name.isEmpty
      ? (Uri.tryParse(url)?.pathSegments.lastOrNull ?? '未命名请求')
      : name,
  'url': url,
  'method': method,
  'group': group,
  'headers': headers ?? <String, String>{},
  'body': body,
};
bool isCurlCommand(String text) =>
    RegExp(r'^\s*curl(?:\.exe)?(?:\s|$)', caseSensitive: false).hasMatch(text);

J curl(String raw) {
  // Single-line text fields remove the LF in a pasted shell continuation.
  if (!raw.contains('\n')) {
    raw = raw.replaceAll(RegExp(r'''(?<=['"])[ \t]+\\[ \t]+(?=-)'''), ' ');
  }
  if (raw.trimRight().endsWith(r'\')) throw FormatException('cURL 续行未完成');
  // Rich text can escape continuation slashes, indentation and URL punctuation.
  final rich = RegExp(
    r'\\+[ \t]*\r?\n[ \t]*&#(?:x20|32);',
    caseSensitive: false,
  ).hasMatch(raw);
  final s =
      (rich
              ? raw.replaceAll(
                  RegExp(
                    r'\\+[ \t]*\r?\n(?:[ \t]*&#(?:x20|32);)+',
                    caseSensitive: false,
                  ),
                  ' ',
                )
              : raw)
          .replaceAll(RegExp(r'\\\r?\n'), ' ')
          .trim();
  if (RegExp('^https?://|^\\{\\{').hasMatch(s)) return req(s);
  final tokens = <String>[];
  var q = '';
  final t = StringBuffer();
  bool started = false;
  bool esc = false;
  for (final c in s.split('')) {
    if (c.trim().isNotEmpty) started = true;
    if (esc) {
      t.write(c);
      esc = false;
    } else if (c == '\\' && q != "'") {
      esc = true;
    } else if (q != '') {
      if (c == q) {
        q = '';
      } else {
        t.write(c);
      }
    } else if (c == "'" || c == '"') {
      q = c;
    } else if (c.trim().isEmpty) {
      if (started) tokens.add(t.toString());
      t.clear();
      started = false;
    } else {
      t.write(c);
    }
  }
  if (started) tokens.add(t.toString());
  if (esc || q != '' || tokens.isEmpty || !isCurlCommand(tokens.first))
    throw FormatException('请输入完整 cURL 或 URL');
  var url = '', method = '', body = '';
  final h = <String, String>{};
  final repeated = <J>[];
  bool getQuery = false, head = false;
  final cookies = <String>[];
  final fields = <J>[];
  String? mode;
  for (int i = 1; i < tokens.length; i++) {
    final v = tokens[i];
    String next() {
      if (++i >= tokens.length) throw FormatException('参数缺少值');
      return tokens[i];
    }

    if (v == '-G' || v == '--get') {
      getQuery = true;
    } else if (v == '-I' || v == '--head') {
      head = true;
    } else if (v == '-u' ||
        v == '--user' ||
        v.startsWith('--user=') ||
        v.startsWith('-u')) {
      final value = v == '-u' || v == '--user'
          ? next()
          : v.startsWith('--user=')
          ? v.substring(7)
          : v.substring(2);
      if (!value.contains(':')) throw FormatException('请提供用户名和密码');
      h['Authorization'] = 'Basic ' + base64Encode(utf8.encode(value));
    } else if (v == '--data-urlencode' || v.startsWith('--data-urlencode=')) {
      if (mode != null && mode != 'raw') throw FormatException('不能混用不同请求体');
      final value = v == '--data-urlencode' ? next() : v.substring(17);
      final i = value.indexOf('=');
      if (i < 0 && value.contains('@')) throw FormatException('不读取本地文件');
      final encoded =
          (i > 0 ? value.substring(0, i + 1) : '') +
          Uri.encodeComponent(value.substring(i + 1));
      body = mode == null ? encoded : '$body&$encoded';
      mode = 'raw';
    } else if (v == '-X' || v == '--request') {
      method = next().toUpperCase();
    } else if (v.startsWith('-X')) {
      method = v.substring(2).toUpperCase();
    } else if (v == '-H' || v == '--header') {
      final a = next();
      int at = a.indexOf(':');
      if (at <= 0) throw FormatException('请求头格式错误');
      final name = a.substring(0, at).trim();
      var value = a.substring(at + 1).trim();
      if (rich && ['origin', 'referer'].contains(name.toLowerCase()))
        value = value.replaceFirst(r'\://', '://');
      if (rich && name.toLowerCase() == 'accept')
        value = value.replaceAll(r'\*', '*');
      if (name.toLowerCase() == 'cookie') {
        if (value.isNotEmpty) cookies.add(value);
      } else {
        appendHeader(h, repeated, name, value);
      }
    } else if (v.startsWith('-b') ||
        v == '--cookie' ||
        v.startsWith('--cookie=')) {
      final value =
          (v == '-b' || v == '--cookie'
                  ? next()
                  : v.startsWith('-b')
                  ? v.substring(2)
                  : v.substring('--cookie='.length))
              .trim();
      if (value.isEmpty) continue;
      if (!value.contains('='))
        throw const FormatException('不读取 Cookie 文件，请改用 -b "名称=值"');
      if (value.contains(RegExp(r'[\r\n]')))
        throw const FormatException('Cookie 不能包含换行');
      cookies.add(value);
    } else if (['--form', '-F', '--form-string'].contains(v)) {
      if (mode != null && mode != 'form-data')
        throw FormatException('不能混用不同请求体');
      mode = 'form-data';
      final value = next();
      final split = value.indexOf('=');
      if (split < 1) throw FormatException('表单格式应为 name=value');
      final part = value.substring(split + 1);
      final file =
          v != '--form-string' &&
          (part.startsWith('@') || part.startsWith('<'));
      fields.add({
        'key': value.substring(0, split),
        'value': file ? fileLabel(part.substring(1).split(';').first) : part,
        if (file) 'file': true,
      });
    } else if ([
      '-d',
      '--data',
      '--data-raw',
      '--data-binary',
      '--json',
    ].contains(v)) {
      if (mode != null && mode != 'raw') throw FormatException('不能混用不同请求体');
      final value = next();
      if (v != '--data-raw' && value.startsWith('@')) {
        if (mode != null) throw FormatException('请单独选择二进制文件');
        mode = 'binary';
        fields.add({
          'key': 'file',
          'file': true,
          'value': fileLabel(value.substring(1)),
        });
      } else {
        body = mode == null ? value : '$body&$value';
        mode = 'raw';
      }
      if (v == '--json') h['Content-Type'] = 'application/json';
    } else if (v == '--url' || v.startsWith('--url=')) {
      url = v == '--url' ? next() : v.substring(6);
    } else if ([
      '-s',
      '-L',
      '--location',
      '--compressed',
      '--silent',
    ].contains(v)) {
      continue;
    } else if (v.startsWith('-')) {
      throw FormatException('暂不支持 $v');
    } else {
      if (url.isNotEmpty) throw FormatException('请检查 cURL 中的参数或多个 URL');
      url = v;
    }
  }
  if (cookies.isNotEmpty) h['Cookie'] = cookies.join('; ');
  url = url.replaceFirst(r'\://', '://');
  if (url.isEmpty) throw FormatException('缺少 URL');
  if (!RegExp(r'^(?:https?://|\{\{)', caseSensitive: false).hasMatch(url)) {
    throw FormatException('请检查 cURL 中的 URL 或换行符');
  }
  if (method.isNotEmpty && !verbs.contains(method))
    throw FormatException('不支持该请求方法');
  if (getQuery && mode != null) {
    if (mode != 'raw') throw FormatException('GET 查询仅支持文本参数');
    url = withParts(url, [...queryParts(url), ...body.split('&')]);
    mode = null;
    body = '';
  }
  if (head && mode != null) throw FormatException('HEAD 不支持请求体');
  if (head && method.isEmpty) method = 'HEAD';
  if (mode == 'raw' &&
      h.entries.any(
        (e) =>
            e.key.toLowerCase() == 'content-type' &&
            e.value.toLowerCase().split(';').first.trim() ==
                'application/x-www-form-urlencoded',
      )) {
    mode = 'x-www-form-urlencoded';
    fields.addAll(decodeFields(body));
    body = '';
  }
  return req(
    url,
    method: method.isEmpty ? (mode == null ? 'GET' : 'POST') : method,
    headers: h,
    body: body,
  )..addAll({
    if (repeated.isNotEmpty) 'extraHeaders': repeated,
    if (mode != null && mode != 'raw') ...{'bodyType': mode, 'fields': fields},
  });
}

String asCurl(J r) {
  if (!verbs.contains(r['method'])) throw FormatException('不支持该请求方法');
  final headers = Map.of(r['headers'] as Map);
  if (['form-data', 'x-www-form-urlencoded'].contains(kind(r))) {
    headers.removeWhere((k, v) => k.toLowerCase() == 'content-type');
    if (kind(r) == 'x-www-form-urlencoded')
      headers['Content-Type'] = 'application/x-www-form-urlencoded';
  }
  String quote(String a) => "'${a.replaceAll("'", "'\\''")}'";
  return [
    'curl -X ${r['method']} ${quote(r['url'])}',
    for (var e in headerEntries({...r, 'headers': headers}))
      '-H ${quote('${e.key}: ${e.value}')}',
    if (kind(r) == 'raw') '--data-raw ${quote(r['body'])}',
    if (kind(r) == 'x-www-form-urlencoded')
      '--data-raw ${quote(encodeFields(fieldsOf(r), {}))}',
    if (kind(r) == 'binary') '--data-binary @SELECT_FILE',
    if (kind(r) == 'form-data')
      for (final entry in fieldsOf(r))
        if (activeField(entry))
          entry['file'] == true
              ? '-F ${quote(entry['key'] + '=@SELECT_FILE')}'
              : '--form-string ${quote(entry['key'] + '=' + entry['value'])}',
  ].join(' ');
}

Future<J> send(
  J r,
  Map vars, {
  String proxy = '',
  String bypass = defaultBypass,
  HttpClient? client,
  Map<int, Upload> files = const {},
  void Function(String)? chunk,
}) async {
  final c = client ?? HttpClient();
  c.connectionTimeout = const Duration(seconds: 15);
  c.findProxy = routing(proxy, bypass);
  final sw = Stopwatch()..start();
  try {
    final url = expand(r['url'], vars);
    final u = Uri.parse(url);
    if (!['http', 'https'].contains(u.scheme) || u.host.isEmpty)
      throw FormatException('请检查 URL 和环境变量');
    final content = payload(r, vars, files);
    final out = await c.openUrl(r['method'], u);
    out.followRedirects = false;
    for (final entry in headerEntries(r)) {
      final k = entry.key, v = entry.value;
      if (k != '' &&
          !['content-length', 'transfer-encoding'].contains(k.toLowerCase()))
        out.headers.add(k, expand(v, vars));
    }
    if (content.type != null) out.headers.set('Content-Type', content.type!);
    if (kind(r) != 'none') {
      out.headers.contentType ??= ContentType.json;
      out.contentLength = content.bytes.length;
      out.add(content.bytes);
    }
    final res = await out.close().timeout(const Duration(seconds: 45));
    final h = <String, String>{};
    res.headers.forEach((k, v) => h[k] = v.join(', '));
    var bytes = 0;
    final b = StringBuffer();
    await for (final s
        in res
            .timeout(const Duration(seconds: 60))
            .map((x) {
              bytes += x.length;
              if (bytes > 5000000) throw Exception('响应超过 5 MB');
              return x;
            })
            .transform(const Utf8Decoder(allowMalformed: true))) {
      b.write(s);
      if (res.headers.contentType?.mimeType == 'text/event-stream')
        chunk?.call(b.toString());
    }
    return {
      'status': res.statusCode,
      'ms': sw.elapsedMilliseconds,
      'size': bytes,
      'response': b.toString(),
      'responseHeaders': h,
    };
  } finally {
    c.close(force: true);
  }
}

List<J> decodePlan(String text) {
  var raw = text.trim();
  final blocks = RegExp(
    r'```(?:json|bash|shell|sh|curl|zsh|text)?[ \t]*\r?\n([\s\S]*?)```',
    caseSensitive: false,
  ).allMatches(raw).toList();
  if (blocks.length == 1) raw = blocks.single[1]!.trim();
  if (isCurlCommand(raw))
    return [
      {'op': 'create', ...curl(raw)},
    ];
  dynamic data;
  try {
    data = jsonDecode(raw);
  } on FormatException {
    throw FormatException('模型未返回可导入的 cURL 或操作 JSON，请重试');
  }
  if (data is J) {
    if (data['op'] is String) {
      data = [data];
    } else if (data['actions'] is List) {
      data = data['actions'];
    } else if (data['curl'] is String && isCurlCommand(data['curl'])) {
      return [
        {'op': 'create', ...curl(data['curl'])},
      ];
    } else if (data['url'] is String && data['method'] is String) {
      data = [
        {...data, 'op': 'create'},
      ];
    }
  }
  if (data is! List ||
      data.isEmpty ||
      data.length > 30 ||
      data.any((e) => e is! J || e['op'] is! String)) {
    throw FormatException('模型应返回 1–30 个有效操作');
  }
  return List<J>.from(data);
}

Future<List<J>> plan(String prompt, J config, String key, J current) async {
  if (isCurlCommand(prompt) || isUrlInput(prompt))
    return [
      {'op': 'create', ...curl(prompt)},
    ];
  final url = RegExp(
    r'^(?:(?:生成|创建|新建)\s*)?(?:(?:GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS)\s+)?(https?://[^\s，。]+)$',
    caseSensitive: false,
  ).firstMatch(prompt)?.group(1);
  final rename = RegExp(
    r'^(?:将|把)?(?:环境)?\s*(\S+?)\s*(?:环境)?(?:重命名为|改名为|改为)\s*(\S+)$',
  ).firstMatch(prompt);
  if (config['model'] == '' || config['model'] == null) {
    if (rename != null && prompt.contains('环境'))
      return [
        {'op': 'renameEnv', 'from': rename[1], 'to': rename[2]},
      ];
    if (url != null)
      return [
        {
          'op': 'create',
          ...req(
            url,
            method:
                RegExp(
                  r'^(?:(?:生成|创建|新建)\s*)?(GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS)\s+',
                  caseSensitive: false,
                ).firstMatch(prompt)?.group(1)?.toUpperCase() ??
                'GET',
          ),
        },
      ];
    throw Exception('请在设置中配置 AI 模型，或直接粘贴 cURL / URL');
  }
  // Preview and connection checks never execute model commands.
  List<J>? preview;
  final answer = await runAgent(prompt, config, key, current, (actions) async {
    preview = actions;
    return null;
  }, (scope) async => throw FormatException('预览模式不能读取工作数据'));
  if (preview != null) return preview!;
  if (answer == null || answer.isEmpty) throw FormatException('没有可用的回复');
  if (answer.contains('```') ||
      isCurlCommand(answer) ||
      answer.startsWith('[') ||
      answer.startsWith('{'))
    return decodePlan(answer);
  return [
    {'op': 'reply', 'text': answer},
  ];
}

List<J> importRequests(String text) {
  text = text.trim();
  if (isCurlCommand(text) ||
      text.startsWith('{{') ||
      RegExp('^https?://').hasMatch(text))
    return [curl(text)];
  final json = text.startsWith('[') || text.startsWith('{')
      ? jsonDecode(text)
      : parseSpec(text);
  final items = <J>[];
  if (json is List) {
    for (final e in json) {
      if (e['url'] is! String || !verbs.contains(e['method']))
        throw FormatException('无效请求');
      items.add(
        req(
            e['url'],
            method: e['method'],
            name: e['name'] ?? '',
            group: e['group'] ?? '导入',
            headers: e['headers'],
            body: e['body'] ?? '',
          )
          ..addAll(bodyInfo(e))
          ..addAll(requestOptions(e)),
      );
    }
  } else if (json['log'] != null) {
    for (final e in json['log']['entries']) {
      final r = e['request'];
      items.add(
        req(
          r['url'],
          method: r['method'],
          group: 'HAR',
          headers: clean({
            for (final v in r['headers'] ?? []) v['name']: v['value'],
          }),
          body: r['postData']?['text'] ?? '',
        ),
      );
    }
  } else if (json['item'] != null) {
    void folder(List list, String name, dynamic inherited) {
      for (final item in list) {
        if (item['item'] != null) {
          folder(item['item'], item['name'], item['auth'] ?? inherited);
          continue;
        }
        final raw = item['request'];
        final r = raw is String ? {'url': raw, 'method': 'GET'} : raw as Map;
        final request = req(
          r['url'] is String ? r['url'] : r['url']['raw'],
          method: r['method'] ?? 'GET',
          name: item['name'],
          group: name,
          body: r['body']?['raw'] ?? '',
        )..addAll(postmanBody(r['body']));
        setHeaderEntries(request, [
          for (final h in r['header'] ?? [])
            if (h['disabled'] != true)
              MapEntry<String, String>(h['key'], h['value']),
        ]);
        applyAuth(request, r['auth'] ?? inherited);
        items.add(request);
      }
    }

    folder(json['item'], json['info']?['name'] ?? 'Postman', json['auth']);
  } else if (json['paths'] != null) {
    items.addAll(specRequests(json));
  }
  if (items.isEmpty) throw FormatException('没有可导入的接口');
  for (final r in items) {
    if (r['name'] is! String ||
        r['group'] is! String ||
        r['body'] is! String ||
        !verbs.contains(r['method']))
      throw FormatException('不支持的接口');
    r['headers'] = Map<String, String>.from(r['headers']);
  }
  return items;
}

String har(List<J> rows, {bool includeRequest = false}) {
  List<J> pairs(Map m) => [
    for (final e in clean(m).entries) {'name': e.key, 'value': e.value},
  ];
  return pretty({
    'log': {
      'version': '1.2',
      'creator': {'name': 'Polar', 'version': '0.1'},
      'entries': [
        for (final r in rows)
          if (verbs.contains(r['method']))
            {
              'startedDateTime':
                  r['date'] ?? DateTime.now().toUtc().toIso8601String(),
              'time': r['ms'] ?? 0,
              'request': {
                'method': r['method'],
                'url': includeRequest
                    ? r['url']
                    : safeUrl(r['url']).split('?').first,
                'httpVersion': '',
                'headers': includeRequest ? pairs(r['headers'] ?? {}) : [],
                'cookies': [],
                'queryString': [
                  if (includeRequest)
                    for (final part in queryParts(r['url']))
                      {
                        'name': queryKey(part),
                        'value': Uri.decodeQueryComponent(
                          part.split('=').skip(1).join('='),
                        ),
                      },
                ],
                if (includeRequest && (r['body'] ?? '') != '')
                  'postData': {
                    'mimeType':
                        (r['headers'] as Map).entries
                            .where(
                              (e) =>
                                  e.key.toString().toLowerCase() ==
                                  'content-type',
                            )
                            .firstOrNull
                            ?.value ??
                        'text/plain',
                    'text': r['body'],
                  },
                'headersSize': -1,
                'bodySize': -1,
              },
              'response': {
                'status': r['status'],
                'statusText': '',
                'httpVersion': '',
                'headers': pairs({}),
                'cookies': [],
                'content': {
                  'size': r['size'] ?? 0,
                  'mimeType': r['mime'] ?? '',
                },
                'redirectURL': '',
                'headersSize': -1,
                'bodySize': -1,
              },
              'cache': {},
              'timings': {'send': 0, 'wait': r['ms'] ?? 0, 'receive': 0},
            },
      ],
    },
  });
}

List<String> queryParts(String url) {
  final base = url.split('#').first;
  final i = base.indexOf('?');
  return i < 0 || i == base.length - 1 ? [] : base.substring(i + 1).split('&');
}

String queryKey(String item) => Uri.decodeQueryComponent(item.split('=').first);
String withParts(String url, List<String> parts) {
  final hash = url.indexOf('#');
  final fragment = hash < 0 ? '' : url.substring(hash);
  return url.split('#').first.split('?').first +
      (parts.isEmpty ? '' : '?${parts.join('&')}') +
      fragment;
}

String queryItem(String name, String value) =>
    Uri(queryParameters: {name: value}).query.replaceAllMapped(
      RegExp(r'%7B%7B([\w.-]+)%7D%7D', caseSensitive: false),
      (m) => '{{' + m[1]! + '}}',
    );
String patchQuery(String url, Map<String, String> values) {
  final remaining = Map.of(values);
  final parts = <String>[];
  for (final part in queryParts(url)) {
    final key = queryKey(part);
    if (!values.containsKey(key)) {
      parts.add(part);
    } else if (remaining.containsKey(key)) {
      parts.add(queryItem(key, remaining.remove(key)!));
    }
  }
  for (final e in remaining.entries) {
    parts.add(queryItem(e.key, e.value));
  }
  return withParts(url, parts);
}

const defaultBypass = 'localhost,127.0.0.1,::1';
List<String> domains(String value, {bool wildcard = false}) {
  final hosts = value
      .toLowerCase()
      .split(',')
      .map((s) => s.trim())
      .where((s) => s != '')
      .toSet()
      .toList();
  for (final raw in hosts) {
    final host = wildcard && raw.startsWith('*.') ? raw.substring(2) : raw;
    if (InternetAddress.tryParse(host) == null &&
        !RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)*$').hasMatch(host))
      throw FormatException('无效主机名 $raw，请去掉协议、端口和路径');
  }
  return hosts;
}

String checkedProxy(String proxy) {
  if (proxy.isEmpty) return '';
  final u = Uri.tryParse('http://$proxy');
  if (u == null ||
      u.host.isEmpty ||
      !RegExp(r":\d+$").hasMatch(proxy) ||
      u.port < 1 ||
      u.port > 65535 ||
      u.userInfo != '' ||
      u.path != '' ||
      u.hasQuery ||
      u.hasFragment ||
      proxy.contains(RegExp(r'[\s;@]')))
    throw FormatException('代理地址应为主机名:端口');
  domains(u.host);
  return proxy;
}

String Function(Uri) routing(String proxy, String bypass) {
  checkedProxy(proxy);
  final rules = domains(bypass, wildcard: true);
  return (u) =>
      proxy == '' ||
          rules.any(
            (rule) => rule.startsWith('*.')
                ? u.host.endsWith(rule.substring(1))
                : u.host == rule,
          )
      ? 'DIRECT'
      : 'PROXY $proxy';
}

abstract interface class CaptureSession {
  bool get paused;
  set paused(bool v);
  Set<String> get ignored;
  Future<void> stop();
  void clear();
}

String activeProxy(Map config) =>
    config['proxyEnabled'] == false ? '' : config['proxy'] ?? '';
String activeBypass(Map config) => config['proxyEnabled'] == false
    ? defaultBypass
    : config['noProxy'] ?? defaultBypass;

Map effectiveVariables(Map state) {
  final name = state['env'];
  return {
    for (final e in (state['envs'][name] as Map).entries)
      if (state['variableFlags']?[name]?[e.key]?['disabled'] != true)
        e.key: e.value,
  };
}

bool masked(Map state, String name, String key) =>
    secret(key) || state['variableFlags']?[name]?[key]?['private'] == true;
Map metadata(Map state, String name) {
  final Map all = state['variableFlags'] ??= <String, dynamic>{};
  return all[name] ??= <String, dynamic>{};
}

J resolvedRequest(J r, Map vars) {
  String resolve(String s) {
    final result = expand(s, vars);
    if (RegExp(r'\{\{[\w.-]+\}\}').hasMatch(result))
      throw FormatException('存在未定义或已禁用的变量');
    return result;
  }

  return {
    ...r,
    'url': resolve(r['url']),
    'headers': {
      for (final e in (r['headers'] as Map).entries) e.key: resolve(e.value),
    },
    if (r['extraHeaders'] != null)
      'extraHeaders': [
        for (final h in r['extraHeaders'])
          {'key': h['key'], 'value': resolve(h['value'])},
      ],
    'body': kind(r) == 'raw' ? resolve(r['body']) : '',
    if (r['fields'] != null)
      'fields': [
        for (final f in fieldsOf(r))
          if (!activeField(f))
            f
          else
            <String, dynamic>{
              ...f,
              'key': resolve(f['key']),
              'value': f['file'] == true ? f['value'] : resolve(f['value']),
            },
      ],
  };
}

bool singleHeader(String k) => const {
  'authorization',
  'x-api-key',
  'host',
  'content-length',
  'transfer-encoding',
  'content-type',
  'cookie',
  'proxy-authorization',
}.contains(k.toLowerCase());
void appendHeader(
  Map<String, String> h,
  List<J> extra,
  String name,
  String value,
) {
  final old = h.keys
      .where((k) => k.toLowerCase() == name.toLowerCase())
      .firstOrNull;
  if (old != null) {
    if (singleHeader(name)) throw FormatException('单值请求头不能重复: $name');
    extra.add({'key': old, 'value': h.remove(old)});
  }
  h[name] = value;
}

Iterable<MapEntry<String, String>> headerEntries(J r) sync* {
  for (final item in r['extraHeaders'] ?? [])
    yield MapEntry(item['key'], item['value']);
  yield* Map<String, String>.from(r['headers']).entries;
}

void setHeaderEntries(J r, Iterable<MapEntry<String, String>> entries) {
  final h = <String, String>{};
  final extra = <J>[];
  for (final e in entries) appendHeader(h, extra, e.key, e.value);
  r['headers'] = h;
  if (extra.isEmpty) {
    r.remove('extraHeaders');
  } else {
    r['extraHeaders'] = extra;
  }
}

J requestOptions(J r) {
  final out = <String, dynamic>{};
  for (final k in ['offHeaders', 'offQuery', 'extraHeaders']) {
    final rows = r[k];
    if (rows == null) continue;
    if (rows is! List) throw FormatException('字段格式错误');
    final result = <J>[];
    for (final item in rows) {
      if (item is! Map ||
          item['key'] is! String ||
          item['value'] is! String ||
          k != 'extraHeaders' && item['index'] is! int)
        throw FormatException('字段格式错误');
      if (k == 'extraHeaders' && singleHeader(item['key']))
        throw FormatException('重复请求头不合法');
      result.add({
        'key': item['key'],
        'value': item['value'],
        if (k != 'extraHeaders') 'index': item['index'],
        if (k == 'offQuery')
          'part': item['part'] is String
              ? item['part']
              : queryItem(item['key'], item['value']),
      });
    }
    if (result.isNotEmpty) out[k] = result;
  }
  return out;
}

void applyAuth(J r, dynamic auth) {
  if (auth == null || auth['type'] == 'noauth') return;
  final type = auth['type'];
  final values = {
    for (final item in auth[type] ?? []) item['key']: item['value'],
  };
  final h = r['headers'] as Map;
  void add(String name, String value) {
    if (!h.keys.any((k) => k.toLowerCase() == name.toLowerCase()))
      h[name] = value;
  }

  switch (type) {
    case 'bearer':
      add('Authorization', 'Bearer ${values["token"] ?? ""}');
    case 'basic':
      add(
        'Authorization',
        'Basic ' +
            base64Encode(
              utf8.encode(
                '${values["username"] ?? ""}:${values["password"] ?? ""}',
              ),
            ),
      );
    case 'apikey':
      final name = values['key'] as String, v = values['value'] as String;
      if (values['in'] == 'query') {
        r['url'] = patchQuery(r['url'], {name: v});
      } else {
        add(name, v);
      }
    default:
      throw FormatException('未支持的 Postman 认证类型 $type');
  }
}

String postmanCollection(List<J> rows) {
  J item(J r) {
    final mode = kind(r);
    final form = mode == 'form-data' ? 'formdata' : 'urlencoded';
    return {
      'name': r['name'],
      'request': {
        'method': r['method'],
        'url': r['url'],
        'header': [
          for (final h in headerEntries(r)) {'key': h.key, 'value': h.value},
          for (final h in r['offHeaders'] ?? [])
            {'key': h['key'], 'value': h['value'], 'disabled': true},
        ],
        if (mode == 'raw') 'body': {'mode': 'raw', 'raw': r['body']},
        if (mode == 'binary')
          'body': {
            'mode': 'file',
            'file': {'src': 'SELECT_FILE'},
          },
        if (mode == 'form-data' || mode == 'x-www-form-urlencoded')
          'body': {
            'mode': form,
            form: [
              for (final f in fieldsOf(r))
                {
                  'key': f['key'],
                  'disabled': f['disabled'] == true,
                  if (f['file'] == true) ...{
                    'type': 'file',
                    'src': 'SELECT_FILE',
                  } else ...{
                    'type': 'text',
                    'value': f['value'],
                  },
                },
            ],
          },
      },
    };
  }

  return pretty({
    'info': {
      'name': 'Polar',
      'schema':
          'https://schema.getpostman.com/json/collection/v2.1.0/collection.json',
    },
    'item': [
      for (final g in rows.map((r) => r['group']).toSet())
        {
          'name': g,
          'item': [
            for (final r in rows)
              if (r['group'] == g) item(r),
          ],
        },
    ],
  });
}

bool isUrlInput(String text) =>
    RegExp(r'^https?://[^\s]+$', caseSensitive: false).hasMatch(text);
