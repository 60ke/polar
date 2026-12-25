import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:polar/main.dart';
import 'browser_curl_test.dart' show browser;

void main() {
  testWidgets('Paste and Generate both open the browser request locally', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1440, 900);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final desk = t.state<Desk>(find.byType(Polar));
    desk.cfg['model'] = 'should-not-be-used';
    desk.cfg['endpoint'] = 'invalid';
    await t.enterText(find.byType(EditableText).at(1), browser);
    await t.pumpAndSettle();
    expect(desk.page, '编辑');
    expect(desk.current['headers']['Cookie'], 'x-token=demo.value==; lang=zh');
    desk.go('新建请求');
    await t.pumpAndSettle();
    desk.prompt.text = browser.replaceAll('demo.value', 'second');
    await t.tap(find.text('生成 ↵'));
    await t.pumpAndSettle();
    expect(desk.page, '编辑');
    expect(desk.current['headers']['Cookie'], 'x-token=second==; lang=zh');
    expect(desk.current['headers']['x-token'], 'second==');
    expect(desk.current['method'], 'POST');
    expect(desk.history, isEmpty);
    expect(desk.messages.toString(), isNot(contains('second==')));
    await t.pump(const Duration(milliseconds: 300));
  });
  testWidgets(
    'Split paste, URL bar and unconfigured AI sidebar preserve drafts',
    (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = const Size(1440, 900);
      await t.pumpWidget(const Polar());
      await t.pumpAndSettle();
      final d = t.state<Desk>(find.byType(Polar));
      final field = find.byType(EditableText).at(1);
      await t.enterText(field, browser.split(' \\').first);
      await t.pump(const Duration(milliseconds: 40));
      expect(d.page, '新建请求');
      await t.enterText(field, browser);
      await t.pumpAndSettle();
      expect(d.current['method'], 'POST');
      expect(d.sub, 2);
      expect(find.text('添加请求头'), findsOneWidget);
      final address = find.byWidgetPredicate(
        (w) => w is EditableText && w.controller == d.address,
      );
      await t.enterText(address, browser.replaceFirst('getMenu', 'other'));
      await t.pumpAndSettle();
      expect(d.current['url'], endsWith('/other'));
      expect(d.current['method'], 'POST');
      expect(d.current['headers']['x-token'], 'demo.value==');
      d.cfg['endpoint'] = 'invalid';
      d.cfg['model'] = '';
      d.chat.text = '做一个获取当前公网ip的curl请求';
      await t.tap(find.byTooltip('发送指令'));
      await t.pumpAndSettle();
      expect(find.textContaining('请在设置中配置 AI 模型'), findsOneWidget);
      expect(d.current['url'], endsWith('/other'));
      expect(d.current['method'], 'POST');
      expect(d.history, isEmpty);
      await t.pump(const Duration(milliseconds: 300));
    },
  );
}
