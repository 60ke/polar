import 'dart:convert';

String responsesText(String data) {
  try {
    return _parse(data);
  } on FormatException catch (e) {
    if (e.source == null) rethrow;
    throw FormatException('Responses 数据无效');
  } catch (_) {
    throw FormatException('Responses 数据结构无效');
  }
}

String _parse(String data) {
  String extract(Map response) {
    if (response['error'] != null ||
        [
          'failed',
          'incomplete',
          'cancelled',
          'in_progress',
        ].contains(response['status'])) {
      throw FormatException('Responses 请求未完整结束，未执行操作');
    }
    if (response['output_text'] is String &&
        response['output_text'].trim().isNotEmpty)
      return response['output_text'];
    final out = StringBuffer();
    for (final item in response['output'] ?? []) {
      if (item['type'] != 'message') continue;
      for (final part in item['content'] ?? []) {
        if (part['type'] == 'refusal') throw FormatException('模型拒绝了此请求');
        if (part['type'] == 'output_text') out.write(part['text'] as String);
      }
    }
    return out.toString();
  }

  final raw = data.trim();
  if (raw.startsWith('{')) {
    final result = extract(jsonDecode(raw));
    if (result.trim().isEmpty) throw FormatException('Responses 没有返回文本');
    return result;
  }
  final deltas = StringBuffer();
  for (final frame in raw.split(RegExp(r'\r?\n\r?\n'))) {
    final value = const LineSplitter()
        .convert(frame)
        .where((s) => s.startsWith('data:'))
        .map((s) => s.substring(5).trimLeft())
        .join('\n');
    if (value.isEmpty || value == '[DONE]') continue;
    final event = jsonDecode(value);
    switch (event['type']) {
      case 'response.output_text.delta':
        deltas.write(event['delta'] as String);
      case 'response.completed':
        final result = extract(event['response'] ?? {});
        if (result.isNotEmpty) return result;
        if (deltas.isNotEmpty) return deltas.toString();
      case 'response.incomplete':
      case 'response.cancelled':
      case 'response.refusal.delta':
      case 'response.failed':
      case 'error':
        throw FormatException('Responses 流返回错误，未执行操作');
    }
  }
  throw FormatException('Responses 流未正常结束，未执行操作');
}

String responsesEndpoint(String input) {
  final uri = Uri.parse(input.trim());
  final path = uri.path
      .replaceFirst(RegExp(r'/chat/completions/?$'), '')
      .replaceFirst(RegExp(r'/+$'), '');
  return uri
      .replace(
        path: path.endsWith('/responses')
            ? path
            : path.isEmpty
            ? '/v1/responses'
            : '$path/responses',
      )
      .toString();
}

// Do not execute streamed argument fragments. Only the completed envelope counts.
Map<String, dynamic> completedResponse(String raw) {
  if (raw.trimLeft().startsWith('{')) return jsonDecode(raw);
  for (final frame in raw.split(RegExp(r'\r?\n\r?\n'))) {
    final data = const LineSplitter()
        .convert(frame)
        .where((s) => s.startsWith('data:'))
        .map((s) => s.substring(5).trimLeft())
        .join('\n');
    if (data.isEmpty || data == '[DONE]') continue;
    final event = jsonDecode(data);
    final type = event['type'];
    if ([
      'response.failed',
      'response.incomplete',
      'response.cancelled',
      'response.refusal.delta',
      'error',
    ].contains(type))
      throw FormatException('模型没有完成请求');
    if (type == 'response.completed') {
      final Map<String, dynamic> r = event['response'] ?? {};
      if ((r['output'] ?? []).isEmpty && r['output_text'] == null)
        r['output_text'] = responsesText(raw);
      return r;
    }
  }
  throw FormatException('模型流未结束');
}
