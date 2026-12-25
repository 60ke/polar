import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:polar/core.dart';
import 'package:polar/archive.dart';

void main() {
  test(
    'encrypted file, password, damaged input, secrets and duplicate parameters',
    () async {
      final r = req(
        'https://a:secret@{{host}}/p?x=1&token=secret&x=2',
        headers: {'Authorization': 'secret'},
      );

      final data = archiveData(
        {
          'config': {'key': 'secret'},
          'env': 'dev',
          'envs': {
            'dev': {'token': 'secret'},
          },
          'history': [
            {
              ...r,
              'responseHeaders': {'Set-Cookie': 'secret'},
            },
          ],
          'saved': [r],
        },
        {'历史', '集合', '环境'},
      );
      expect(jsonEncode(data), isNot(contains('secret')));
      expect(data['saved'][0]['url'], 'https://{{host}}/p?x=1&x=2');
      final file = await seal(data, 'correct-password');
      expect(file, isNot(contains('host')));
      final recovered = validateArchive(await unseal(file, 'correct-password'));
      expect(recovered['env'], 'dev');
      expect(recovered['saved'], data['saved']);
      await expectLater(unseal(file, 'wrong-password'), throwsFormatException);
      for (final corrupted in [
        '[]',
        '{}',
        '{"format":"polar-v1","salt":"-"}',
      ]) {
        await expectLater(
          unseal(corrupted, 'correct-password'),
          throwsFormatException,
        );
      }
      expect(() => validateArchive({'envs': []}), throwsFormatException);
      expect(uniqueImports([r], [r, r]).last['name'], 'p (3)');
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
  test('proxy bypass, invalid addresses and suffix boundaries', () {
    final route = routing('127.0.0.1:8888', '$defaultBypass,*.internal.com');
    for (final host in ['localhost', '127.0.0.1', '[::1]', 'a.internal.com']) {
      expect(route(Uri.parse('https://$host/')), 'DIRECT');
    }
    expect(route(Uri.parse('https://notinternal.com')), 'PROXY 127.0.0.1:8888');
    for (final value in [
      'http://test',
      'test:65536',
      'user:test@proxy:8888',
      'test:0',
      'host:80;DIRECT',
    ]) {
      expect(() => checkedProxy(value), throwsFormatException);
    }
  });
}
