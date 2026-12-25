import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:polar/bodies.dart';
import 'package:polar/core.dart';
import 'package:polar/responses.dart';

void main() {
  test(
    'Responses accepts complete JSON and SSE, rejects truncated or refused output',
    () {
      expect(
        responsesEndpoint('http://localhost:1234/'),
        'http://localhost:1234/v1/responses',
      );
      expect(
        responsesEndpoint('https://example.test/v1/chat/completions'),
        'https://example.test/v1/responses',
      );
      expect(
        responsesText(
          '{"output":[{"type":"message","content":[{"type":"output_text","text":"ok"}]}]}',
        ),
        'ok',
      );
      const delta =
          'data: {"type":"response.output_text.delta","delta":"[]"}\r\n\r\n';
      expect(
        responsesText(
          '${delta}data: {"type":"response.completed","response":{"status":"completed"}}\n\n',
        ),
        '[]',
      );
      for (final s in [
        delta,
        '${delta}data: [DONE]',
        '${delta}data: {"type":"response.failed"}',
        '{"status":"incomplete","output_text":"[]"}',
        '{"output":[{"type":"message","content":[{"type":"refusal"}]}]}',
        'data: {bad}',
      ]) {
        expect(() => responsesText(s), throwsFormatException);
      }
    },
  );
  test('form roundtrip and no local reads on import', () {
    final r = curl(
      "curl https://example.test -H 'content-type: application/x-www-form-urlencoded' -d 'x=one&x=&a=b%2Bc'",
    );
    expect(fieldsOf(curl(asCurl(r))), fieldsOf(r));
    expect(() => decodeFields('a=100%'), throwsFormatException);
    final upload = curl(
      "curl https://example.test -F 'img=@/not/a/real/file.png' --form-string 'alt=@literal'",
    );
    expect(jsonEncode(upload), isNot(contains('/not/a/')));
    expect(() => payload(upload, {}, {}), throwsFormatException);
    expect(
      () => payload({'bodyType': 'binary'}, {}, {}),
      throwsFormatException,
    );
    expect(
      () => asCurl(req('https://example.test', method: 'GET;echo')),
      throwsFormatException,
    );
    expect(
      postmanBody({
        'mode': 'formdata',
        'formdata': [
          {
            'key': 'img',
            'type': 'file',
            'src': ['/tmp/a', '/tmp/b'],
          },
        ],
      })['fields'],
      hasLength(2),
    );
  });
  test(
    'wire format, repeated fields, interpolation, binary bytes and escaping',
    () async {
      final server = await HttpServer.bind('127.0.0.1', 0);
      addTearDown(() => server.close(force: true));
      final received = <List<int>>[];
      final types = <ContentType>[];
      server.listen((r) async {
        types.add(r.headers.contentType!);
        received.add(
          await r.fold(<int>[], (List<int> bytes, b) => bytes..addAll(b)),
        );
        await r.response.close();
      });
      final url = 'http://127.0.0.1:${server.port}/';
      final r =
          req(url, method: 'POST', headers: {'Content-Type': 'text/plain'})
            ..addAll({
              'bodyType': 'x-www-form-urlencoded',
              'fields': [
                {'key': 'x', 'value': '{{v}}'},
                {'key': 'x', 'value': ''},
                {'key': 'y', 'value': 'secret', 'disabled': true},
                {'key': '', 'value': ''},
              ],
            });
      await send(r, {'v': 'a b&'});
      expect(utf8.decode(received.first), 'x=a+b%26&x=');
      expect(types.first.mimeType, 'application/x-www-form-urlencoded');
      final file = (
        name: 'a;1.bin',
        bytes: Uint8List.fromList([0, 255, 10, 23]),
      );
      final f = {
        'key': 'input"\r\nInjected: bad',
        'value': file.name,
        'file': true,
      };
      r['bodyType'] = 'form-data';
      r['fields'].add(f);
      await send(r, {'v': 'hello'}, files: {4: file});
      final wire = latin1.decode(received.last);
      expect(wire, startsWith('--${types.last.parameters["boundary"]}\r\n'));
      expect(wire, contains('filename="a_1.bin"'));
      expect(wire, contains(latin1.decode(file.bytes)));
      expect(wire, isNot(contains('\r\nInjected:')));
      expect(wire, isNot(contains('secret')));
      expect('name="x"'.allMatches(wire), hasLength(2));
      await send(
        {
          ...r,
          'bodyType': 'binary',
          'fields': [f],
        },
        {},
        files: {0: file},
      );
      expect(received.last, file.bytes);
      expect(types.last.mimeType, 'application/octet-stream');
    },
  );
}
