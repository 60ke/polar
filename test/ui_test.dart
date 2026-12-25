import 'package:polar/events.dart';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:polar/main.dart';
import 'package:polar/core.dart';

void main() {
  test('cURL preserves body, headers and variables', () {
    final r = curl(
      """curl '{{baseUrl}}/orders' -H 'X-Client: Polar' --json '{"id":42}'""",
    );
    expect(curl(asCurl(r)), r);
    expect(
      expand(r['url'], {'baseUrl': 'http://localhost'}),
      'http://localhost/orders',
    );
  });
  testWidgets('real app navigation, cURL and responsive layout', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final d = t.state<Desk>(find.byType(Polar));
    await t.enterText(
      find.byType(EditableText).at(1),
      'curl https://example.org/orders?page=2',
    );
    await t.pumpAndSettle();
    expect(d.page, '编辑');
    expect(find.text('page'), findsOneWidget);
    d.save();
    d.history.add({...d.current, 'status': 200, 'response': '{}'});
    for (final size in [
      const Size(1440, 900),
      const Size(1024, 620),
      const Size(768, 560),
      const Size(390, 844),
      const Size(320, 568),
    ]) {
      t.view.physicalSize = size;
      for (final page in [
        '新建请求',
        '编辑',
        '集合',
        '环境',
        '抓包',
        '历史',
        '导入',
        '设置',
        'WebSocket',
        'AI',
      ]) {
        d.go(page);
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$size $page');
      }
    }
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('Ctrl Enter during IME preedit does not create a draft', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final d = t.state<Desk>(find.byType(Polar));
    d.chatFocus.requestFocus();
    await t.pumpAndSettle();
    d.chat.value = const TextEditingValue(
      text: 'https://example.test/chakan',
      selection: TextSelection.collapsed(offset: 27),
      composing: TextRange(start: 21, end: 27),
    );
    final before = d.tabs.length;
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    expect(d.tabs.length, before);
    expect(d.chat.text, endsWith('chakan'));
    expect(d.history, isEmpty);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('Ctrl Enter in chat opens draft without sending HTTP', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final d = t.state<Desk>(find.byType(Polar));
    d.open(req('http://localhost/untouched'));
    await t.pumpAndSettle();
    d.chat.text = 'https://example.test/draft';
    d.chatFocus.requestFocus();
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.enter);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    expect(d.current['url'], 'https://example.test/draft');
    expect(d.history, isEmpty);
    expect(d.http, isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('AI environment rename requires confirmation and undo', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final d = t.state<Desk>(find.byType(Polar));
    d.chat.text = '将本地开发环境改名为 dev';
    d.generate(d.chat);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(d.data['env'], '本地开发');
    await t.tap(find.text('确认执行'));
    await t.pumpAndSettle();
    expect(d.data['env'], 'dev');
    d.go('环境');
    await t.pumpAndSettle();
    await t.tap(find.text('撤销上次本地修改'));
    await t.pumpAndSettle();
    expect(d.data['env'], '本地开发');
  });
  testWidgets('settings, isolated import preview and mobile editor', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(390, 844);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final d = t.state<Desk>(find.byType(Polar));
    d.prompt.text = 'keep my draft';
    d.go('导入');
    await t.pumpAndSettle();
    d.importText.text = 'curl https://example.test/orders';
    await t.tap(find.text('解析并预览'));
    await t.pumpAndSettle();
    expect(d.saved, isEmpty);
    expect(d.previewRows.length, 1);
    await t.tap(find.text('导入集合'));
    await t.pumpAndSettle();
    expect(d.prompt.text, 'keep my draft');
    expect(d.saved.length, 1);
    d.open(d.saved.single);
    await t.pumpAndSettle();
    d.current['response'] = 'ok';
    d.current['status'] = 200;
    await t.tap(find.text('响应'));
    await t.pumpAndSettle();
    expect(d.showResponse, true);
    await t.tap(find.text('我的'));
    await t.pumpAndSettle();
    for (final size in [
      const Size(320, 568),
      const Size(820, 600),
      const Size(1050, 700),
    ]) {
      t.view.physicalSize = size;
      for (int n = 0; n < 4; n++) {
        d.section = n;
        d.refresh();
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: "$size $n");
      }
      d.open(d.tabs.first, existing: true);
      for (int n = 0; n < 5; n++) {
        d.sub = n;
        d.refresh();
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: "$size $n");
      }
      d.go('设置');
      await t.pumpAndSettle();
    }
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('form editor reindexes same-name attachments across sizes', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final d = t.state<Desk>(find.byType(Polar));
    d.open(curl("curl https://example.test -F 'a=@demo.png' -F 'b=@demo.png'"));
    await t.pumpAndSettle();
    final r = d.current;
    final files = d.uploads[r]!;
    files[0] = (name: 'demo.png', bytes: Uint8List.fromList([1]));
    files[1] = (name: 'demo.png', bytes: Uint8List.fromList([2]));
    final close = find.descendant(
      of: find.byKey(ObjectKey(r['fields'][0])),
      matching: find.byIcon(Icons.close),
    );
    await t.ensureVisible(close);
    await t.tap(close);
    await t.pumpAndSettle();
    expect(files.keys, [0]);
    expect(files[0]!.bytes, [2]);
    final unchanged = d.snapshotNow();
    expect(unchanged, isNot(contains('Uint8List')));
    expect(r['fields'].single['key'], 'b');
    await t.tap(find.text('添加字段'));
    await t.pumpAndSettle();
    await t.tap(find.byType(Checkbox).last);
    await t.pumpAndSettle();
    expect(r['fields'].last['disabled'], true);
    d.applyState(jsonDecode(d.snapshotNow()));
    await t.pumpAndSettle();
    expect(d.uploads[d.current]![0]!.bytes, [2]);
    for (final size in [
      const Size(320, 568),
      const Size(390, 844),
      const Size(1024, 650),
    ]) {
      t.view.physicalSize = size;
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('mobile capture drill-down, environment switch and compare', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final d = t.state<Desk>(find.byType(Polar));
    d.envs['qa'] = {};
    d.traffic.add({
      ...req('http://localhost/orders'),
      'response': 'ok',
      'status': 200,
    });
    d.go('抓包');
    await t.pumpAndSettle();
    await t.tap(find.text('http://localhost/orders').first);
    await t.pumpAndSettle();
    expect(find.text('转为请求'), findsOneWidget);
    await t.tap(find.text('列表'));
    await t.pumpAndSettle();
    expect(d.captureDetail, false);
    await t.tap(find.text('本地开发').first);
    await t.pumpAndSettle();
    await t.tap(find.text('qa').last);
    await t.pumpAndSettle();
    expect(d.data['env'], 'qa');
    d.compare.addAll([
      {'response': 'a\nb'},
      {'response': 'a\nx\nb'},
    ]);
    d.diff();
    await t.pumpAndSettle();
    expect(find.text('+ x'), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('bulk move synchronizes tabs and run requires approval', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final d = t.state<Desk>(find.byType(Polar));
    final r = req('https://example.test/x', name: 'X', group: 'old');
    d.saved.addAll(<J>[
      r,
      req('https://example.test/y', name: 'X', group: 'new'),
    ]);
    d.open(r);
    d.go('集合');
    d.moveRequests([r], 'new');
    await t.pumpAndSettle();
    expect(d.current['name'], 'X (2)');
    expect(d.current['group'], 'new');
    await t.tap(find.text('全选'));
    await t.pumpAndSettle();
    await t.tap(find.text('运行所选'));
    await t.pumpAndSettle();
    expect(find.textContaining('依次发送 2'), findsOneWidget);
    await t.tap(find.text('取消'));
    await t.pumpAndSettle();
    expect(d.history, isEmpty);
    expect(d.busy, false);
    await t.pumpWidget(const SizedBox());
  });
  test(
    'SSE ignores heartbeat, preserves ID and multi-line data across network chunks',
    () {
      const data =
          ': heartbeat\r\n\r\nid: 8\r\nevent: sample\r\ndata: one\r\ndata:  two\r\n\r\ndata: last\n\ndata: not complete';
      final feed = EventFeed();
      for (int i = 1; i <= data.length; i++) {
        feed.append(data.substring(0, i));
      }
      expect(feed.rows, hasLength(2));
      expect(feed.rows.first['event'], 'sample');
      expect(feed.rows.first['data'], 'one\n two');
      expect(feed.rows.last['id'], '8');
      expect(hexView([0, 255, 10]), '00 ff 0a');
    },
  );
  testWidgets('stream inspector, freeze, resume, narrow frame views', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final d = t.state<Desk>(find.byType(Polar));
    d.go('WebSocket');
    d.logSocket('{"a":1}', event: '接收');
    await t.pumpAndSettle();
    await t.tap(find.text('暂停显示'));
    await t.pumpAndSettle();
    d.logSocket([0, 255], event: '接收');
    await t.pumpAndSettle();
    expect(find.text('消息 (1)'), findsOneWidget);
    await t.tap(find.text('继续显示'));
    await t.pumpAndSettle();
    await t.tap(find.text('Hex'));
    await t.pumpAndSettle();
    expect(find.text('00 ff'), findsOneWidget);
    for (final size in [
      const Size(320, 568),
      const Size(390, 844),
      const Size(1040, 640),
    ]) {
      t.view.physicalSize = size;
      d.go('WebSocket');
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      d.open({
        ...req('https://example.test'),
        'stream': true,
        'response': 'data: one\n\n',
      });
      d.showResponse = true;
      d.responseTab = 3;
      d.refresh();
      await t.pumpAndSettle();
      expect(find.text('事件 (1)'), findsOneWidget);
      expect(t.takeException(), isNull);
    }
    await t.pumpWidget(const SizedBox());
  });
}
