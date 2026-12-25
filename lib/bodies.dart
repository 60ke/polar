import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'core.dart' show J, expand;

const bodyKinds = [
  'none',
  'raw',
  'x-www-form-urlencoded',
  'form-data',
  'binary',
];
const limitBytes = 32 * 1024 * 1024;
String kind(J r) {
  final k = r['bodyType'] ?? ((r['body'] ?? '') == '' ? 'none' : 'raw');
  if (k is! String || !bodyKinds.contains(k))
    throw FormatException('不支持的请求体格式');
  return k;
}

bool activeField(J e) =>
    e['disabled'] != true &&
    (e['key'] != '' || e['value'] != '' || e['file'] == true);
String fileLabel(String s) =>
    s.split(RegExp(r'[/\\]')).last.replaceAll(RegExp(r'[\x00-\x1f";]'), '_');
List<J> fieldsOf(J r) {
  final fields = r['fields'] ?? [];
  if (fields is! List || fields.length > 1000) throw FormatException('表单字段无效');
  return [for (final v in fields) checkedField(v)];
}

J checkedField(dynamic v) {
  if (v is! Map || v['key'] is! String || v['value'] is! String)
    throw FormatException('需要表单字段名和值');
  final file = v['file'] == true;
  return {
    'key': v['key'],
    'value': file ? fileLabel(v['value']) : v['value'],
    if (file) 'file': true,
    if (v['disabled'] == true) 'disabled': true,
  };
}

J bodyInfo(J r) {
  final k = kind(r);
  if (!bodyKinds.contains(k)) throw FormatException('不支持的请求体格式');
  if (r['bodyType'] == null) return {};
  final fields = fieldsOf(r);
  if (k == 'binary' && (fields.length != 1 || fields.first['file'] != true))
    throw FormatException('二进制请求需要一个文件');
  if (k == 'x-www-form-urlencoded' && fields.any((e) => e['file'] == true))
    throw FormatException('URL 表单不能包含文件');
  return {
    'bodyType': k,
    if (['form-data', 'binary', 'x-www-form-urlencoded'].contains(k))
      'fields': fields,
  };
}

String encodeFields(List<J> fields, Map vars) => fields
    .where(activeField)
    .map((row) {
      String part(String v) => Uri.encodeQueryComponent(expand(v, vars));
      return '${part(row['key'])}=${part(row['value'])}';
    })
    .join('&');
List<J> decodeFields(String s) {
  try {
    return <J>[
      for (final item in s.split('&'))
        if (item.isNotEmpty)
          {
            'key': Uri.decodeQueryComponent(item.split('=').first),
            'value': Uri.decodeQueryComponent(
              item.split('=').skip(1).join('='),
            ),
          },
    ];
  } on ArgumentError {
    throw FormatException('表单百分号编码无效');
  }
}

typedef Upload = ({String name, Uint8List bytes});
({String? type, List<int> bytes}) payload(
  J r,
  Map vars,
  Map<int, Upload> files,
) {
  final k = kind(r);
  if (k == 'none') return (type: null, bytes: []);
  if (k == 'raw')
    return (type: null, bytes: utf8.encode(expand(r['body'], vars)));
  final fields = fieldsOf(r);
  bodyInfo(r);
  if (k == 'x-www-form-urlencoded')
    return (
      type: 'application/x-www-form-urlencoded',
      bytes: utf8.encode(encodeFields(fields, vars)),
    );
  Upload requiredFile(int i) {
    final f = files[i];
    if (i >= fields.length ||
        f == null ||
        fields[i]['file'] != true ||
        fields[i]['value'] != fileLabel(f.name))
      throw FormatException('请手动选择文件，历史和导入不会自动读取本机路径');
    if (f.bytes.length > limitBytes) throw FormatException('文件过大');
    return f;
  }

  if (k == 'binary')
    return (type: 'application/octet-stream', bytes: requiredFile(0).bytes);
  if (k != 'form-data') throw FormatException('未知请求体');
  final random = Random.secure();
  final boundary =
      '----Polar' +
      base64UrlEncode(List.generate(18, (_) => random.nextInt(256)));
  final b = BytesBuilder(copy: false);
  void line(String v) => b.add(utf8.encode('$v\r\n'));
  String quoted(String text) => text
      .replaceAll('\r', '%0D')
      .replaceAll('\n', '%0A')
      .replaceAll('"', '%22')
      .replaceAll('\\', '%5C');
  for (final (i, row) in fields.indexed) {
    if (!activeField(row)) continue;
    final name = quoted(expand(row['key'], vars));
    line('--$boundary');
    final label = 'Content-Disposition: form-data; name="$name"';
    if (row['file'] == true) {
      final file = requiredFile(i);
      if (b.length + file.bytes.length > limitBytes)
        throw FormatException('上传总量不能超过 32 MiB');
      line('$label; filename="${quoted(fileLabel(file.name))}"');
      line('Content-Type: application/octet-stream');
      line('');
      b.add(file.bytes);
      line('');
    } else {
      line(label);
      line('');
      line(expand(row['value'], vars));
    }
    if (b.length > limitBytes) throw FormatException('表单总量不能超过 32 MiB');
  }
  line('--$boundary--');
  return (
    type: 'multipart/form-data; boundary=$boundary',
    bytes: b.takeBytes(),
  );
}

J postmanBody(dynamic body) {
  if (body is! Map) return {};
  final mode = body['mode'];
  if (mode == 'file')
    return {
      'bodyType': 'binary',
      'fields': [
        {
          'key': 'file',
          'value': fileLabel(body['file']?['src'] ?? ''),
          'file': true,
        },
      ],
    };
  if (mode != 'urlencoded' && mode != 'formdata') return {};
  final rows = <J>[];
  for (final field in body[mode] ?? []) {
    final file = mode == 'formdata' && field['type'] == 'file';
    final source = file ? field['src'] : field['value'];
    for (final entry in source is List ? source : [source]) {
      rows.add(
        checkedField({
          'key': field['key'],
          'value': entry ?? '',
          'file': file,
          'disabled': field['disabled'],
        }),
      );
    }
  }
  return {
    'bodyType': mode == 'formdata' ? 'form-data' : 'x-www-form-urlencoded',
    'fields': rows,
  };
}
