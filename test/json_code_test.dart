import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:polar/json_code.dart';
import 'package:polar/core.dart';
import 'package:polar/main.dart';

void main() {
  test(
    'format preserves escapes, duplicate keys, large numbers and empty arrays',
    () {
      const raw =
          r'{"text":"hello \"x\"","x":1.00e+3,"x":12345678901234567891234,"items":[{},[]]}';
      final formatted = formatJsonCode(raw)!;
      expect(formatted, contains('1.00e+3'));
      expect(formatted, contains('12345678901234567891234'));
      expect('"x":'.allMatches(formatted), hasLength(2));
      expect(jsonDecode(formatted), jsonDecode(raw));
      expect(formatJsonCode('{bad'), isNull);
      expect(
        highlight(formatted, codeStyle(false), false).toPlainText(),
        formatted,
      );
    },
  );
  test(
    'long strings fold without splitting emoji or shortening field names',
    () {
      final key = 'z' * 160;
      final folded = foldValues(jsonEncode({key: '🎈' * 140, 'ok': true}));
      expect(folded, contains(key));
      expect(folded, contains('140 字符'));
      expect(folded, contains('"ok":true'));
    },
  );
  testWidgets(
    'narrow dark editor keeps wrapped lines separate from line numbers',
    (t) async {
      const source =
          '{"field": "a line that must wrap inside this narrow pane",\n"ok":true}';
      await t.pumpWidget(
        MaterialApp(
          theme: ThemeData.dark(),
          home: const Scaffold(
            body: SizedBox(width: 260, child: JsonCode(source)),
          ),
        ),
      );
      await t.pumpAndSettle();
      final numbered = t
          .widgetList<Text>(find.byType(Text))
          .where((w) => w.data?.startsWith('1\n') == true);
      expect(numbered.single.data, matches(RegExp(r'^1\n{2,}2$')));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets('editing, folding, copying full data and switching to raw', (
    t,
  ) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1430, 900);
    await t.pumpWidget(const Polar());
    await t.pumpAndSettle();
    final desk = t.state<Desk>(find.byType(Polar));
    final raw = jsonEncode({
      'nested': [
        {'long': 'abcdef' * 300, 'n': 1, 'ok': true},
      ],
    });
    desk.open(
      req(
        'https://example.test',
        method: 'POST',
        body: '{}',
        headers: {'Content-Type': 'application/json'},
      ),
    );
    desk.current['response'] = raw;
    desk.sub = 3;
    desk.refresh();
    await t.pumpAndSettle();
    final field = find.descendant(
      of: find.byType(JsonCode),
      matching: find.byType(TextField),
    );
    await t.enterText(field.first, '{"hello":42}');
    await t.pumpAndSettle();
    await t.tap(find.text('格式化 JSON'));
    await t.pumpAndSettle();
    expect(desk.current['body'], '{\n  "hello": 42\n}');
    expect(
      t.widgetList<JsonCode>(find.byType(JsonCode)).last.source,
      contains('1800 字符'),
    );
    String? copied;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = call.arguments['text'];
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );
    await t.tap(find.byTooltip('复制').last);
    await t.pump();
    expect(jsonDecode(copied!), jsonDecode(raw));
    await t.tap(find.text('展开长值'));
    await t.pumpAndSettle();
    expect(
      t.widgetList<JsonCode>(find.byType(JsonCode)).last.source,
      contains('abcdef' * 300),
    );
    await t.tap(find.text('收起长值'));
    await t.pumpAndSettle();
    await t.tap(find.text('原始'));
    await t.pumpAndSettle();
    expect(find.text(raw), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
