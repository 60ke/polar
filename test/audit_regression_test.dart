import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:polar/actions.dart';
import 'package:polar/core.dart';
import 'package:polar/archive.dart';
import 'package:polar/main.dart';

void main() {
  test('opt-in HAR round trip retains non-secret request data', () {
    final draft = req(
      'https://example.test/items?page=2&token=hidden',
      method: 'POST',
      headers: {'Authorization': 'hidden', 'X-Locale': 'zh'},
      body: '{"name":"book","password":"hidden"}',
    )..['response'] = 'hidden';
    final dump = replayHar([draft]);
    expect(dump, isNot(contains('hidden')));
    final row = importRequests(dump).single;
    expect(row['url'], 'https://example.test/items?page=2');
    expect(row['method'], 'POST');
    expect(row['headers']['X-Locale'], 'zh');
    expect(jsonDecode(row['body'])['name'], 'book');
  });

  testWidgets(
    'switching sessions restores only that conversation and does not forward assistant content',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1440, 900);
      await t.pumpWidget(const Polar());
      await t.pumpAndSettle();
      final d = t.state<Desk>(find.byType(Polar));
      d.cfg['endpoint'] = 'https://first.test';
      d.messages.add({
        'q': 'session one',
        'text': 'confidential reply',
        'endpoint': d.cfg['endpoint'],
        'context': {'user': 'previous instruction'},
      });
      expect(jsonEncode(d.agentContext()), contains('previous instruction'));
      expect(
        jsonEncode(d.agentContext()),
        isNot(contains('confidential reply')),
      );
      d.cfg['endpoint'] = 'https://second.test';
      expect(d.agentContext()['conversation'], isEmpty);
      d.newChat();
      d.messages.add({'q': 'session two', 'text': 'new reply'});
      final switching = d.switchChat();
      await t.pumpAndSettle();
      await t.tap(find.text('session one').last);
      await t.pumpAndSettle();
      await switching;
      expect(d.messages.single['q'], 'session one');
      expect(d.conversations.single.single['q'], 'session two');
    },
  );

  testWidgets('Rendering a generated draft must not invalidate undo', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final d = t.state<Desk>(find.byType(Polar));
    d.chat.text = 'https://example.test/orders?page=1';
    await d.generate(d.chat);
    await t.pumpAndSettle();
    await t.tap(find.text('撤销上次本地修改'));
    await t.pumpAndSettle();
    expect(d.tabs, isEmpty);
  });
  testWidgets('lowercase API key is visible and removed by no authentication', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final d = t.state<Desk>(find.byType(Polar));
    d.open(req('https://example.test/', headers: {'x-api-key': 'fixture'}));
    await t.pumpAndSettle();
    await t.tap(find.text('认证'));
    await t.pumpAndSettle();
    await t.tap(find.text('API Key'));
    await t.pumpAndSettle();
    await t.tap(find.text('无认证').last);
    await t.pumpAndSettle();
    expect(d.current['headers'], isEmpty);
  });
  test(
    'AI save preserves disabled fields, editing a stream invalidates it',
    () {
      final r = req('https://example.test')
        ..addAll({
          'stream': true,
          'offQuery': [
            {'key': 'p', 'value': 'off', 'index': 0, 'part': 'p=off'},
          ],
          'offHeaders': [
            {'key': 'B', 'value': 'abc', 'index': 0},
          ],
        });
      for (final action in <J>[
        {'op': 'update', 'method': 'POST'},
        {
          'op': 'setQuery',
          'values': {'limit': '2'},
        },
        {
          'op': 'setHeaders',
          'values': {'X': 'y'},
        },
      ]) {
        final s = Proposed(
          {
            'tabs': [r],
            'saved': [],
            'envs': {},
            'index': 0,
          },
          [
            action,
            {'op': 'save'},
          ],
          [],
          {},
        ).state;
        expect(s['tabs'][0]['stream'], isNull);
        final saved = importRequests(jsonEncode(s['saved'])).single;
        for (final k in ['offQuery', 'offHeaders']) {
          expect(saved[k], r[k]);
        }
      }
    },
  );
  test('redact nested JSON and response', () {
    final r = req(
      'https://a.test',
      body: '{"items":[{"access_token":"hidden"}]}',
    )..['response'] = 'response-hidden';
    expect(jsonEncode(stripped(r)), isNot(contains('hidden')));
  });
  test('Swagger respects scheme and Postman inherits auth', () {
    expect(
      importRequests(
        '{"swagger":"2.0","schemes":["http"],"host":"demo.test","paths":{"/path":{"get":{}}}}',
      ).single['url'],
      'http://demo.test/path',
    );
    final r = importRequests(
      '{"auth":{"type":"bearer","bearer":[{"key":"token","value":"demo"}]},"item":[{"name":"auth","request":{"method":"GET","url":"https://demo.test"}}]}',
    ).single;
    expect(r['headers']['Authorization'], 'Bearer demo');
  });
}
