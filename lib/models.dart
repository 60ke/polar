import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'core.dart';

Uri modelListUri(String endpoint, String provider) {
  final u = Uri.tryParse(endpoint.trim());
  if (u == null ||
      !['http', 'https'].contains(u.scheme) ||
      u.host.isEmpty ||
      u.userInfo.isNotEmpty) {
    throw const FormatException('请检查模型服务地址');
  }
  final path = u.path.replaceFirst(RegExp(r'/+$'), '');
  final native = provider == 'Ollama';
  final base = path.replaceFirst(
    RegExp(
      r'/(chat/completions|messages|responses|models|api/(tags|chat|generate))$',
    ),
    '',
  );
  final api = native
      ? '${base.replaceFirst(RegExp(r"/v1$"), "")}/api/tags'
      : '${base.isEmpty ? "/v1" : base}/models';
  return u.replace(path: api).removeFragment();
}

Future<List<String>> fetchModels(J config, String key) async {
  final provider = config['provider'];
  final claude = provider == 'Claude';
  final endpoint = modelListUri(config['endpoint'], provider);
  final ids = <String>{};
  final cursors = <String>{};
  var uri = endpoint;
  try {
    for (var page = 0; page < 20; page++) {
      final client = HttpClient();
      final J r;
      try {
        r = await send(
          req(
            uri.toString(),
            headers: {
              if (claude) 'anthropic-version': '2023-06-01',
              if (key.trim().isNotEmpty)
                if (claude)
                  'x-api-key': key.trim()
                else
                  'Authorization': 'Bearer ${key.trim()}',
            },
          ),
          {},
          client: client,
          proxy: activeProxy(config),
          bypass: activeBypass(config),
        ).timeout(const Duration(seconds: 15));
      } finally {
        client.close(force: true);
      }
      final status = r['status'];
      if (status != 200) {
        final reason = switch (status) {
          401 || 403 => '请检查 API Key 和访问权限',
          404 || 405 => '服务未提供模型列表，请手填模型 ID',
          _ => '请检查接口地址或稍后重试',
        };
        throw FormatException('HTTP $status · $reason');
      }
      final dynamic obj;
      try {
        obj = jsonDecode(r['response']);
      } catch (_) {
        throw const FormatException('服务未返回 JSON，请检查接口地址');
      }
      final rows = obj is Map ? obj['data'] ?? obj['models'] : obj;
      if (rows is! List) throw const FormatException('无法识别模型列表，请手填模型 ID');
      for (final row in rows) {
        final id = row is Map ? row['id'] ?? row['name'] ?? row['model'] : row;
        if (id is String && id.trim().isNotEmpty) ids.add(id.trim());
      }
      if (!claude || obj is! Map || obj['has_more'] != true) {
        if (ids.isEmpty) throw const FormatException('没有可用模型，请检查权限或手填模型 ID');
        return ids.toList()..sort();
      }
      final cursor = obj['last_id'];
      if (cursor is! String || cursor.isEmpty || !cursors.add(cursor))
        throw const FormatException('模型列表分页异常');
      uri = endpoint.replace(
        queryParameters: {...endpoint.queryParameters, 'after_id': cursor},
      );
    }
    throw const FormatException('模型列表分页过多，请手填模型 ID');
  } on TimeoutException {
    throw const FormatException('获取超时，请检查网络或代理');
  } on FormatException {
    rethrow;
  } catch (_) {
    throw const FormatException('连接失败，请检查地址、网络和代理');
  }
}
