import 'dart:convert';
import 'core.dart';

String nowStamp() => DateTime.now().toIso8601String().substring(11, 23);

class EventFeed {
  final rows = <J>[];
  String _id = '';
  String _pending = '';
  int _count = 0;
  int offset = 0;
  void append(String raw) {
    if (raw.length <= offset) return;
    final text = _pending + raw.substring(offset);
    offset = raw.length;
    int start = 0;
    for (final sep in RegExp(
      r'(?:\r\n|\r(?!\n)|\n)(?:\r\n|\r(?!\n)|\n)',
    ).allMatches(text)) {
      final frame = text.substring(start, sep.start);
      start = sep.end;
      var label = '';
      final data = <String>[];
      for (final line in const LineSplitter().convert(frame)) {
        final split = line.indexOf(':');
        final key = split < 0 ? line : line.substring(0, split);
        final value = split < 0
            ? ''
            : line.substring(split + 1).replaceFirst(RegExp('^ '), '');
        switch (key) {
          case 'id':
            if (!value.contains('\u0000')) _id = value;
          case 'event':
            label = value;
          case 'data':
            data.add(value);
        }
      }
      if (data.isEmpty) continue;
      rows.add({
        'seq': ++_count,
        'time': nowStamp(),
        'event': label.isEmpty ? 'message' : label,
        'id': _id,
        'data': data.join('\n'),
      });
    }
    _pending = text.substring(start);
    if (rows.length > 2000) rows.removeRange(0, rows.length - 2000);
  }
}

String hexView(List<int> bytes) {
  final out = StringBuffer();
  for (final (i, b) in bytes.indexed) {
    if (i > 0) out.write(i % 16 == 0 ? '\n' : ' ');
    out.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return out.toString();
}
