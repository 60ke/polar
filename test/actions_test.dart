import 'package:polar/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:polar/actions.dart';
import 'package:polar/core.dart';

void main() {
  test(
    'initial and current values share backup privacy but remain independent',
    () {
      final state = <String, dynamic>{
        'env': 'dev',
        'envs': {
          'dev': {'value': 'current'},
        },
        'variableFlags': {
          'dev': {
            'value': {'private': true, 'initial': 'previous'},
          },
        },
      };
      final safe = archiveData(state, {'环境'});
      expect(safe['variableFlags']['dev']['value']['initial'], '');
      expect(safe['envs']['dev']['value'], '');
      final recovered = validateArchive(
        archiveData(state, {'环境'}, redact: false),
      );
      expect(metadata(recovered, 'dev')['value']['initial'], 'previous');
      expect(effectiveVariables(recovered)['value'], 'current');
    },
  );

  test('reviewed library operations and opt-in network permissions', () {
    final r = req('https://example.test/item', name: 'item', group: 'A');
    final base = <String, dynamic>{
      'saved': [r],
      'tabs': [r],
      'index': 0,
      'envs': {},
    };
    final x = Proposed(
      base,
      [
        {'op': 'moveRequest', 'group': 'A', 'name': 'item', 'toGroup': 'B'},
        {
          'op': 'duplicateRequest',
          'group': 'B',
          'name': 'item',
          'toName': 'copy',
        },
      ],
      [],
      {},
    );
    expect(x.state['tabs'].first['group'], 'B');
    expect(x.state['saved'].length, 2);
    expect(r['group'], 'A');
    for (final J cmd in <J>[
      {'op': 'connectSocket', 'url': 'ws://localhost:1111'},
      {'op': 'sendSocket', 'text': 'hi'},
      {'op': 'runGroup', 'group': 'A'},
      {'op': 'startProxy', 'hosts': 'localhost', 'port': 8001},
    ]) {
      expect(() => Proposed(base, [cmd], [], {}), throwsFormatException);
      final enabled = {permission(cmd['op']): true};
      expect(Proposed(base, [cmd], [], enabled).effects.single, cmd);
    }
    expect(
      () => Proposed(
        base,
        [
          {'op': 'startProxy', 'hosts': '', 'port': 8001},
        ],
        [],
        {'浏览器抓包': true},
      ),
      throwsFormatException,
    );
  });

  test('AI variable state, rename, backup redaction, form review', () {
    final state = <String, dynamic>{
      'env': 'qa',
      'envs': {
        'qa': {'password': 'abc', 'size': '2'},
      },
      'tabs': [],
      'saved': [],
      'index': -1,
    };
    final result = Proposed(
      state,
      [
        {'op': 'renameVar', 'name': 'qa', 'key': 'password', 'to': 'code'},
        {'op': 'enableVar', 'name': 'qa', 'key': 'size', 'enabled': false},
        {'op': 'cloneEnv', 'from': 'qa', 'to': 'copy'},
        {'op': 'switchEnv', 'name': 'copy'},
      ],
      [],
      {},
    ).state;
    expect(effectiveVariables(result), {'code': 'abc'});
    expect(archiveData(result, {'环境'})['envs']['copy']['code'], '');
    final restored = validateArchive(
      archiveData(result, {'环境'}, redact: false),
    );
    expect(effectiveVariables(restored), {'code': 'abc'});
    final r = curl(
      "curl https://example.test -H 'Content-Type: application/x-www-form-urlencoded' -d 'value={{size}}'",
    );
    expect(
      () => resolvedRequest(r, effectiveVariables(result)),
      throwsFormatException,
    );
    expect(
      asCurl(resolvedRequest(r, {'size': 'one & two'})),
      contains('value=one+%26+two'),
    );
  });
  test('fields-only update preserves body type and strips private values', () {
    final r = curl("curl https://example.test/post -F 'tag=a'");
    final state = {
      'tabs': [r],
      'saved': [],
      'envs': {},
      'index': 0,
    };
    final x = Proposed(
      state,
      [
        {
          'op': 'update',
          'fields': [
            {'key': 'token', 'value': '{{secret}}'},
            {'key': 'password', 'value': 'demo'},
          ],
        },
      ],
      [],
      {},
    );
    final item = stripped(x.state['tabs'].first);
    expect(item['bodyType'], 'form-data');
    expect(item['fields'][0]['value'], '{{secret}}');
    expect(item['fields'][1]['value'], '');
    expect(x.changes.first.$2, contains('2 项'));
  });

  test('取消重命名不能覆盖原环境或改写目标集合', () {
    expect(
      () => choose(
        [
          {'op': 'renameEnv', 'from': 'prod', 'to': 'prod_bak'},
          {
            'op': 'setEnv',
            'name': 'prod',
            'values': {'baseUrl': 'test'},
          },
        ],
        {1},
      ),
      throwsFormatException,
    );
    expect(
      () => choose(
        [
          {'op': 'renameGroup', 'from': 'A', 'to': 'B'},
          {'op': 'create', 'group': 'B'},
          {'op': 'save'},
        ],
        {1, 2},
      ),
      throwsFormatException,
    );
  });
  test('部分选择不改动原请求，保留变量与片段', () {
    final state = {
      'tabs': [req('{{base}}/orders?token={{apiToken}}#foo')],
      'index': 0,
      'envs': {},
      'saved': [],
    };
    final copy = Proposed(
      state,
      [
        {
          'op': 'setQuery',
          'values': {'p': 2},
        },
      ],
      [],
      {},
    );
    expect(
      copy.state['tabs'][0]['url'],
      '{{base}}/orders?token={{apiToken}}&p=2#foo',
    );
    expect(
      (state['tabs'] as List).first['url'],
      '{{base}}/orders?token={{apiToken}}#foo',
    );
    for (final op in ['send', 'deleteRequest', 'startCapture']) {
      expect(
        () => Proposed(
          state,
          [
            {'op': op},
          ],
          [],
          {},
        ),
        throwsFormatException,
      );
    }
  });
}
