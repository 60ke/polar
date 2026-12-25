import 'dart:io';
import 'package:flutter_test/flutter_test.dart';
import 'package:polar/snippets.dart';
import 'package:polar/snippet_targets.dart';
import 'package:polar/core.dart';

void main() {
  test('Postman targets offline', () {
    final engine = SnippetEngine(File('assets/snippets.js').readAsStringSync());
    addTearDown(engine.close);
    final r = snippetRequest(
      curl(
        "curl 'https://example.org/orders?page=2' -H 'Content-Type: application/json' --data-raw '{\"name\":\"中文\"}'",
      ),
    );
    final errors = <String>[];
    for (final t in snippetTargets.keys) {
      try {
        final code = engine.generate(t, r);
        if (!code.contains('orders')) errors.add('$t: $code');
      } catch (e) {
        errors.add('$t: $e');
      }
    }
    expect(errors, isEmpty);
  });
  test('Form values, file placeholders, disabled fields and escaping', () {
    final engine = SnippetEngine(File('assets/snippets.js').readAsStringSync());
    addTearDown(engine.close);
    final input = req('https://example.org/test?tag=a&tag=b', method: 'POST')
      ..['bodyType'] = 'form-data'
      ..['fields'] = [
        {'key': 'file', 'value': 'private-path', 'file': true},
        {'key': 'tag', 'value': 'first'},
        {'key': 'tag', 'value': 'second'},
        {'key': 'off', 'value': 'excluded', 'disabled': true},
      ];
    final request = snippetRequest(input);
    final code = engine.generate('Python · Requests', request);
    expect(code, contains('SELECT_FILE'));
    expect(code, isNot(contains('private-path')));
    expect(code, isNot(contains('excluded')));
    expect(code, contains('tag=a&tag=b'));
    expect(request['body']['formdata'], hasLength(3));
    final tricky = req(
      'https://example.org/echo',
      method: 'POST',
      body: "x'); throw Error('test'); // 中文",
    );
    expect(
      engine.generate('JavaScript · Fetch', snippetRequest(tricky)),
      contains('中文'),
    );
    expect(
      engine.generate(
        'Python · Requests',
        snippetRequest(req('https://example.org/ok')),
      ),
      contains('/ok'),
    );
  });
}
