import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';
import 'core.dart';

/// Memory-only custom roots for a single HTTPS editor host.
/// Never attached to the model, backup, proxy or browser clients.
class HostTrust {
  final String host, pem, fingerprint;
  final SecurityContext _context;
  HostTrust._(this.host, this.pem, this.fingerprint, this._context);
  static Future<HostTrust> parse(String target, String raw) async {
    final hosts = domains(target);
    if (hosts.length != 1) throw FormatException('请指定单个主机名，不含协议和端口');
    final block = RegExp(
      r'^-----BEGIN CERTIFICATE-----\s+([a-zA-Z0-9+/=\s]+)\s+-----END CERTIFICATE-----$',
    ).firstMatch(raw.trim());
    if (block == null) throw FormatException('请选择单张 PEM 公钥证书，不包含私钥');
    final der = base64Decode(block[1]!.replaceAll(RegExp(r'\s'), ''));
    if (der.isEmpty || der.length > 65536) throw FormatException('证书大小无效');
    final pem = '${raw.trim()}\n';
    final context = SecurityContext(withTrustedRoots: true);
    try {
      context.setTrustedCertificatesBytes(
        Platform.isIOS ? der : Uint8List.fromList(ascii.encode(pem)),
      );
    } catch (_) {
      throw FormatException('无法载入证书，请检查证书格式');
    }
    final digest = await Sha256().hash(der);
    final fingerprint = digest.bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join(':')
        .toUpperCase();
    return HostTrust._(hosts.single, pem, fingerprint, context);
  }

  HttpClient forRequest(Uri uri) => HttpClient(
    context: uri.scheme == 'https' && uri.host == host ? _context : null,
  );
}
