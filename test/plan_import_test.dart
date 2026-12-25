import 'package:flutter_test/flutter_test.dart';
import 'package:polar/core.dart';
import 'browser_curl_test.dart' show browser;

void main() {
  test('Flattened continuation, partial paste and Markdown model replies', () {
    expect(curl(browser.replaceAll('\n', '')), curl(browser));
    expect(() => curl(browser.split('\n').first + '\n'), throwsFormatException);
    expect(decodePlan('示例如下：\n```bash\n$browser\n```\n完成').single, {
      'op': 'create',
      ...curl(browser),
    });
    const action =
        '{"op":"create","url":"https://example.test","method":"GET"}';
    for (final reply in [
      action,
      '[$action]',
      '{"actions":[$action]}',
      '如下：\n```json\n[$action]\n```',
    ]) {
      expect(decodePlan(reply).single['op'], 'create');
    }
    expect(() => decodePlan('示例 [$action]'), throwsFormatException);
    expect(() => decodePlan('[$action'), throwsFormatException);
  });
}
