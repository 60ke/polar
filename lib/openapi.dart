import 'dart:convert';
import 'package:yaml/yaml.dart';
import 'core.dart';

Map parseSpec(String text) {
  int remaining = 100000;
  dynamic standard(dynamic v, int depth) {
    if (--remaining < 0 || depth > 64) throw FormatException('YAML 嵌套或引用过多');
    if (v is Map)
      return {
        for (final e in v.entries)
          e.key.toString(): standard(e.value, depth + 1),
      };
    if (v is List) return [for (final i in v) standard(i, depth + 1)];
    return v;
  }

  final data = standard(loadYaml(text), 0);
  if (data is! Map || data['paths'] is! Map)
    throw FormatException('需要 OpenAPI YAML 或 cURL');
  return data;
}

Iterable<J> specRequests(Map doc) sync* {
  final paths = doc['paths'];
  if (paths is! Map) throw FormatException('OpenAPI paths 格式错误');
  for (final entry in paths.entries) {
    final path = entry.key as String;
    final route = entry.value as Map;
    for (final op in route.entries) {
      final verb = op.key.toString().toUpperCase();
      if (!verbs.contains(verb)) continue;
      final operation = op.value as Map;
      final servers =
          operation['servers'] ?? route['servers'] ?? doc['servers'];
      final schemes = operation['schemes'] ?? doc['schemes'];
      final scheme = schemes is List && schemes.isNotEmpty
          ? schemes.first
          : 'https';
      if (doc['host'] != null && !['http', 'https'].contains(scheme))
        throw FormatException('不支持的 Swagger 协议');
      final base = servers is List && servers.isNotEmpty
          ? servers.first['url'] as String
          : doc['host'] != null
          ? '$scheme://${doc["host"]}${doc["basePath"] ?? ""}'
          : '{{baseUrl}}';
      var url = base.replaceFirst(RegExp(r'/+$'), '') + path;
      final q = <String, String>{}, headers = <String, String>{};
      for (final p in [...?route['parameters'], ...?operation['parameters']]) {
        final key = p['name'];
        if (key is! String) continue;
        final sample =
            p['example'] ??
            p['schema']?['example'] ??
            p['schema']?['default'] ??
            p['default'];
        final value = sample?.toString() ?? '{{$key}}';
        switch (p['in']) {
          case 'path':
            url = url.replaceAll(
              '{$key}',
              sample == null ? value : Uri.encodeComponent(value),
            );
          case 'query':
            if (sample != null || p['required'] == true) q[key] = value;
          case 'header':
            if (sample != null || p['required'] == true) headers[key] = value;
        }
      }
      if (q.isNotEmpty) url = patchQuery(url, q);
      final content = operation['requestBody']?['content'];
      var body = '';
      if (content is Map && content.isNotEmpty) {
        final type = content.containsKey('application/json')
            ? 'application/json'
            : content.keys.first;
        final obj = content[type];
        headers['Content-Type'] = type;
        final sample = obj['example'] ?? obj['schema']?['example'];
        if (sample != null)
          body = type.contains('json') ? jsonEncode(sample) : sample.toString();
      }
      yield req(
        url,
        name: operation['summary'] ?? operation['operationId'] ?? path,
        method: verb,
        group: doc['info']?['title'] ?? 'OpenAPI',
        headers: headers,
        body: body,
      );
    }
  }
}
