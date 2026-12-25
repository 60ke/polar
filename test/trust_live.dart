import 'dart:io';
import '../lib/trust.dart';
import '../lib/core.dart';

Future<void> main() async {
  final tmp = await Directory.systemTemp.createTemp('polar-tls-');
  HttpServer? server;
  try {
    final cert = '${tmp.path}/cert.pem', key = '${tmp.path}/key.pem';
    final out = await Process.run('openssl', [
      'req',
      '-x509',
      '-newkey',
      'rsa:2048',
      '-nodes',
      '-days',
      '1',
      '-keyout',
      key,
      '-out',
      cert,
      '-subj',
      '/CN=localhost',
      '-addext',
      'subjectAltName=IP:127.0.0.1',
    ]);
    if (out.exitCode != 0) throw StateError('OpenSSL 1.1.1+ required');
    final pem = await File(cert).readAsString();
    final context = SecurityContext()
      ..useCertificateChain(cert)
      ..usePrivateKey(key);
    server = await HttpServer.bindSecure('127.0.0.1', 0, context);
    server.listen((r) async {
      r.response.write('OK');
      await r.response.close();
    }, onError: (_) {});
    final u = Uri.parse('https://127.0.0.1:${server.port}/');
    for (final host in ['localhost', '127.0.0.1']) {
      final root = await HostTrust.parse(host, pem);
      try {
        final result = await send(
          req(u.toString()),
          {},
          client: root.forRequest(u),
        );
        if (host != '127.0.0.1' || result['status'] != 200)
          throw StateError('unexpected host trust');
      } on HandshakeException {
        if (host == '127.0.0.1') rethrow;
      }
    }
    try {
      await HostTrust.parse('localhost', pem + await File(key).readAsString());
      throw StateError('mixed PEM accepted');
    } on FormatException {}
    print('PASS TLS host scope, explicit trust, private-key rejection');
  } finally {
    await server?.close(force: true);
    await tmp.delete(recursive: true);
  }
}
