import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'package:cryptography/cryptography.dart';
import 'core.dart';

const maxArchive = 16 * 1024 * 1024;
Future<SecretKey> _derive(String pass, List<int> salt) => Pbkdf2(
  macAlgorithm: Hmac.sha256(),
  iterations: 600000,
  bits: 256,
).deriveKeyFromPassword(password: pass, nonce: salt);
Future<String> seal(J data, String pass) => Isolate.run(() async {
  if (pass.length < 10) throw FormatException('请使用至少 10 位备份密码');
  final random = Random.secure();
  final salt = List.generate(16, (_) => random.nextInt(256));
  final plain = utf8.encode(jsonEncode(data));
  if (plain.length > maxArchive * 0.7) throw FormatException('备份过大，请减少备份范围');
  final box = await AesGcm.with256bits().encrypt(
    plain,
    secretKey: await _derive(pass, salt),
  );
  return jsonEncode({
    'format': 'polar-v1',
    'salt': base64Encode(salt),
    'data': base64Encode(box.concatenation()),
  });
});
Future<J> unseal(String text, String pass) async {
  try {
    return await _unseal(text, pass);
  } on FormatException catch (e) {
    throw FormatException(e.message.contains('密码') ? e.message : '备份文件损坏或格式无效');
  } catch (_) {
    throw FormatException('备份文件损坏或格式无效');
  }
}

Future<J> _unseal(String text, String pass) => Isolate.run(() async {
  if (text.length > maxArchive) throw FormatException('文件过大');
  final J envelope = jsonDecode(text);
  if (envelope['format'] != 'polar-v1') throw FormatException('请选择 Polar 加密备份');
  final salt = base64Decode(envelope['salt']);
  if (salt.length != 16) throw FormatException('备份损坏');
  final box = SecretBox.fromConcatenation(
    base64Decode(envelope['data']),
    nonceLength: 12,
    macLength: 16,
  );
  try {
    final bytes = await AesGcm.with256bits().decrypt(
      box,
      secretKey: await _derive(pass, salt),
    );
    return jsonDecode(utf8.decode(bytes)) as J;
  } on SecretBoxAuthenticationError {
    throw FormatException('密码不正确或文件已被修改');
  }
});
J validateArchive(J src) {
  try {
    return _validate(src);
  } catch (_) {
    throw FormatException('备份数据结构无效');
  }
}

J _validate(J src) {
  final out = <String, dynamic>{};
  for (final key in ['saved', 'history']) {
    if (!src.containsKey(key)) continue;
    final List rows = src[key];
    if (key == 'history' &&
        (rows.length > 80 ||
            rows.any((r) => (r['response'] ?? '').length > 100000)))
      throw FormatException();
    final checked = rows.isEmpty ? <J>[] : importRequests(jsonEncode(rows));
    if (key == 'history') {
      for (int i = 0; i < rows.length; i++) {
        final row = rows[i];
        for (final k in ['response', 'time']) {
          if (row[k] is String) checked[i][k] = row[k];
        }
        for (final k in ['ms', 'size', 'status']) {
          if (row[k] is int) checked[i][k] = row[k];
        }
        checked[i]['star'] = row['star'] == true;
        if (row['responseHeaders'] is Map)
          checked[i]['responseHeaders'] = Map<String, String>.from(
            row['responseHeaders'],
          );
      }
    }
    out[key] = checked;
  }
  if (src.containsKey('envs')) {
    final Map envs = src['envs'];
    if (!envs.containsKey(src['env']) ||
        envs.keys.any((e) => e.toString().trim().isEmpty))
      throw FormatException('备份环境无效');
    out['envs'] = {
      for (final k in envs.keys) k: Map<String, String>.from(envs[k]),
    };
    out['env'] = src['env'];
    out['variableFlags'] = {
      for (final name in envs.keys)
        name: {
          for (final key in envs[name].keys)
            key: <String, dynamic>{
              'disabled':
                  src['variableFlags']?[name]?[key]?['disabled'] == true,
              if (src['variableFlags']?[name]?[key]?['initial'] is String)
                'initial': src['variableFlags'][name][key]['initial'],
              'private': src['variableFlags']?[name]?[key]?['private'] == true,
            },
        },
    };
  }
  if (src['dark'] is bool) out['dark'] = src['dark'];
  if (out.isEmpty) throw FormatException('没有可恢复的数据');
  return out;
}

List<J> uniqueImports(List existing, List<J> added) {
  final names = {for (final r in existing) (r['group'], r['name'])};
  return [
    for (final row in added)
      (() {
        final r = {...row};
        var n = 1;
        while (!names.add((r['group'], r['name']))) {
          r['name'] = '${row['name']} (${++n})';
        }
        return r;
      })(),
  ];
}

class RepositoryBackup {
  final String repo, token;
  final HttpClient client;
  RepositoryBackup(this.repo, this.token, {HttpClient? http})
    : client = http ?? HttpClient() {
    if (!RegExp(r'^[\w-]+/[a-zA-Z0-9_.-]+$').hasMatch(repo) ||
        ['.', '..'].contains(repo.split('/').last) ||
        token.trim().isEmpty)
      throw FormatException('请填写 owner/repo 与访问令牌');
    client.connectionTimeout = const Duration(seconds: 12);
  }
  Future<J> _request(String path, {J? body, bool optional = false}) async {
    final r = await client.openUrl(
      body == null ? 'GET' : 'PUT',
      Uri.https('api.github.com', '/repos/$repo$path'),
    );
    r.followRedirects = false;
    r.headers.set('Authorization', 'Bearer ${token.trim()}');
    r.headers.set('User-Agent', 'Polar');
    if (body != null) {
      r.headers.contentType = ContentType.json;
      r.add(utf8.encode(jsonEncode(body)));
    }
    final res = await r.close().timeout(const Duration(seconds: 30));
    var size = 0;
    final text = await utf8.decoder
        .bind(
          res.timeout(const Duration(seconds: 30)).map((chunk) {
            size += chunk.length;
            if (size > 2000000) throw FormatException('文件过大');
            return chunk;
          }),
        )
        .join();
    if (res.statusCode == 409) throw Exception('远端备份已更新，请重新检查后再提交');
    if (optional && res.statusCode == 404) return {};
    if (![200, 201].contains(res.statusCode))
      throw Exception('GitHub HTTP ${res.statusCode}，请检查私有仓库与 Contents 权限');
    return jsonDecode(text);
  }

  Future<String> sync({String? upload}) async {
    const file = '/contents/polar-backup.json';
    try {
      if ((await _request(''))['private'] != true) throw Exception('只允许使用私有仓库');
      final old = await _request(file, optional: upload != null);
      if (upload == null) {
        if (old['encoding'] != 'base64')
          throw FormatException('请使用小于 1 MB 的备份');
        return utf8.decode(
          base64Decode((old['content'] as String).replaceAll('\n', '')),
        );
      }
      if (upload.length > 1000000)
        throw FormatException('GitHub 备份限制 1 MB，请缩小范围或使用本地文件');
      await _request(
        file,
        body: {
          'message': 'Update encrypted Polar backup',
          'content': base64Encode(utf8.encode(upload)),
          if (old.isNotEmpty) 'sha': old['sha'],
        },
      );
      return '';
    } finally {
      client.close(force: true);
    }
  }
}

J stripped(J r) {
  final row = {...r};
  bool keep(k, v) =>
      !secret(k) || RegExp(r'^\{\{[\w.-]+\}\}$').hasMatch(v.toString());
  row['headers'] = {
    for (final e in (r['headers'] as Map).entries)
      if (keep(e.key, e.value)) e.key: e.value,
  };
  row.remove('response');
  if (r['body'] is String && r['body'] != '')
    row['body'] = redactedBody(r['body']);
  for (final k in ['offHeaders', 'offQuery', 'extraHeaders']) {
    if (r[k] != null)
      row[k] = [
        for (final e in r[k])
          if (keep(e['key'], e['value'])) e,
      ];
  }
  if (r['fields'] is List)
    row['fields'] = [
      for (final field in r['fields'])
        {
          ...field as Map,
          if (!keep(field['key'], field['value']) && field['file'] != true)
            'value': '',
        },
    ];
  if (r['responseHeaders'] is Map)
    row['responseHeaders'] = clean(r['responseHeaders']);
  final url = (r['url'] as String).replaceFirstMapped(
    RegExp(r'^(https?://)[^/?#]*@', caseSensitive: false),
    (m) => m[1]!,
  );
  final base = url.split('#').first;
  final i = base.indexOf('?');
  if (i < 0) {
    row['url'] = url;
  } else {
    final parts = base
        .substring(i + 1)
        .split('&')
        .where((s) {
          final pair = s.split('=');
          return keep(
            Uri.decodeQueryComponent(pair.first),
            Uri.decodeQueryComponent(pair.skip(1).join('=')),
          );
        })
        .join('&');
    row['url'] =
        base.substring(0, i) +
        (parts.isEmpty ? '' : '?$parts') +
        url.substring(base.length);
  }
  return row;
}

J archiveData(J data, Set<String> scope, {bool redact = true}) {
  final result = <String, dynamic>{};
  if (scope.contains('集合'))
    result['saved'] = [for (final r in data['saved']) redact ? stripped(r) : r];
  if (scope.contains('历史'))
    result['history'] = [
      for (final r in data['history']) redact ? stripped(r) : r,
    ];
  if (scope.contains('环境')) {
    result['env'] = data['env'];
    result['variableFlags'] = {
      for (final name in (data['envs'] as Map).keys)
        name: {
          for (final k in (data['envs'][name] as Map).keys)
            k: {
              'disabled': data['variableFlags']?[name]?[k]?['disabled'] == true,
              'private': data['variableFlags']?[name]?[k]?['private'] == true,
              if (data['variableFlags']?[name]?[k]?['initial'] is String)
                'initial': redact && masked(data, name, k)
                    ? ''
                    : data['variableFlags'][name][k]['initial'],
            },
        },
    };
    result['envs'] = {
      for (final e in (data['envs'] as Map).entries)
        e.key: {
          for (final v in (e.value as Map).entries)
            v.key: redact && masked(data, e.key, v.key) ? '' : v.value,
        },
    };
  }
  if (scope.contains('外观')) result['dark'] = data['config']['dark'] == true;
  return result;
}

String redactedBody(String value) {
  dynamic scrub(dynamic obj) {
    if (obj is List) return obj.map(scrub).toList();
    if (obj is Map)
      return {
        for (final e in obj.entries)
          e.key: secret(e.key) ? '••••' : scrub(e.value),
      };
    return obj;
  }

  try {
    return jsonEncode(scrub(jsonDecode(value)));
  } on FormatException {
    return value.replaceAllMapped(
      RegExp(
        r'((?:token|authorization|password|secret|api[-_]?key|cookie|session)\s*[:=]\s*)[^&\n]*',
        caseSensitive: false,
      ),
      (m) => '${m[1]}••••',
    );
  }
}

// Detailed HAR is local, opt-in and excludes responses and credentials.
String replayHar(List<J> rows) =>
    har(rows.map(stripped).toList(), includeRequest: true);
