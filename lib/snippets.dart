import 'dart:convert';
import 'package:dart_qjs/dart_qjs.dart';
import 'core.dart';
import 'bodies.dart';
import 'snippet_targets.dart';

J snippetRequest(J r) {
  final mode = kind(r);
  final headers = Map<String, String>.from(r['headers']);
  if (mode == 'form-data' || mode == 'x-www-form-urlencoded') {
    headers.removeWhere((k, v) => k.toLowerCase() == 'content-type');
    if (mode == 'x-www-form-urlencoded')
      headers['Content-Type'] = 'application/x-www-form-urlencoded';
  }
  final form = mode == 'form-data' ? 'formdata' : 'urlencoded';
  return {
    'url': r['url'],
    'method': r['method'],
    'header': [
      for (final e in headerEntries({...r, 'headers': headers}))
        {'key': e.key, 'value': e.value},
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
          for (final e in fieldsOf(r))
            if (activeField(e))
              e['file'] == true
                  ? {'key': e['key'], 'type': 'file', 'src': 'SELECT_FILE'}
                  : {'key': e['key'], 'type': 'text', 'value': e['value']},
        ],
      },
  };
}

class SnippetEngine {
  final vm = FlutterQjs(
    stackSize: 2 * 1024 * 1024,
    timeout: 4000,
    memoryLimit: 96 * 1024 * 1024,
  );
  SnippetEngine(String script) {
    try {
      vm.evaluate(script);
    } catch (_) {
      close();
      rethrow;
    }
  }
  String generate(String target, J request, {int indent = 2}) {
    final pair = snippetTargets[target]!;
    final data = jsonEncode({
      'language': pair.first,
      'variant': pair.last,
      'request': request,
      'options': {
        'indentType': indent == 0 ? 'Tab' : 'Space',
        'indentCount': indent == 0 ? 1 : indent,
        'followRedirect': false,
        'trimRequestBody': false,
        'addCacheHeader': false,
      },
    });
    return Uri.decodeComponent(
      vm.evaluate('renderSnippet(${jsonEncode(data)})') as String,
    );
  }

  void close() => vm.close();
}
