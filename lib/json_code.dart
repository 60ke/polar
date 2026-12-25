import 'dart:convert';
import 'package:material_ui/material_ui.dart';

// Retain original spelling of numbers, escapes and duplicate properties.
final _tokens = RegExp(
  r'"(?:[^"\\]|\\.)*"|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?|true|false|null|[^\s]',
);
String? formatJsonCode(String input) {
  try {
    jsonDecode(input);
  } on FormatException {
    return null;
  }
  final out = StringBuffer();
  int depth = 0;
  String last = '';
  void newline() => out.write('\n${'  ' * depth}');
  for (final m in _tokens.allMatches(input)) {
    final t = m[0]!;
    final open = last == '{' || last == '[';
    if (t == '}' || t == ']') {
      depth--;
      if (!open) newline();
    } else if (open || last == ',') {
      newline();
    }
    out.write(t == ':' ? ': ' : t);
    if (t == '{' || t == '[') depth++;
    last = t;
    if (out.length > 1000000) return null;
  }
  return out.toString();
}

final _strings = RegExp(r'"(?:[^"\\]|\\.)*"(\s*:)?');
String foldValues(String text) => text.replaceAllMapped(_strings, (m) {
  final s = m[0]!;
  if (m[1] != null || s.length <= 122) return s;
  final chars = s.substring(1, s.length - 1).runes.toList();
  if (chars.length <= 120) return s;
  return '"${String.fromCharCodes(chars.take(26))}… 〔${chars.length} 字符〕 …${String.fromCharCodes(chars.skip(chars.length - 10))}"';
});

TextStyle codeStyle(bool dark) => TextStyle(
  fontFamily: 'DejaVu Sans Mono',
  fontFamilyFallback: const [
    'SF Mono',
    'Consolas',
    'monospace',
    'Noto Sans CJK SC',
    'Microsoft YaHei',
    'PingFang SC',
  ],
  fontSize: 13.5,
  height: 1.56,
  letterSpacing: 0,
  color: Color(dark ? 0xffc6cfdb : 0xff465265),
);

final _syntax = RegExp(
  r'"(?:[^"\\\n]|\\.)*"(?<key>\s*:)?|\b(?:true|false|null)\b|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?',
);
TextSpan highlight(String text, TextStyle style, bool dark) {
  if (text.length > 100000) return TextSpan(text: text, style: style);
  final spans = <TextSpan>[];
  int start = 0;
  for (final m in _syntax.allMatches(text)) {
    if (m.start > start)
      spans.add(TextSpan(text: text.substring(start, m.start)));
    final suffix = m.namedGroup('key') ?? '';
    final end = m.end - suffix.length;
    final token = text.substring(m.start, end);
    final color = suffix.isNotEmpty
        ? (dark ? 0xff90c8ff : 0xff1f5196)
        : token.startsWith('"')
        ? (dark ? 0xff85d9ba : 0xff087455)
        : token == 'null' || token == 'true' || token == 'false'
        ? (dark ? 0xffd5aaff : 0xff8142af)
        : (dark ? 0xffffc789 : 0xffa34b09);
    spans.add(
      TextSpan(
        text: token,
        style: TextStyle(color: Color(color)),
      ),
    );
    start = end;
  }
  spans.add(TextSpan(text: text.substring(start)));
  return TextSpan(style: style, children: spans);
}

class _Controller extends TextEditingController {
  _Controller(String text) : super(text: text);
  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    if (withComposing &&
        value.isComposingRangeValid &&
        !value.composing.isCollapsed) {
      return super.buildTextSpan(
        context: context,
        style: style,
        withComposing: true,
      );
    }
    return highlight(
      text,
      style ?? const TextStyle(),
      Theme.of(context).brightness == Brightness.dark,
    );
  }
}

class JsonCode extends StatefulWidget {
  const JsonCode(this.source, {super.key, this.onChanged});
  final String source;
  final ValueChanged<String>? onChanged;
  @override
  State<JsonCode> createState() => _JsonCodeState();
}

class _JsonCodeState extends State<JsonCode> {
  late final controller = _Controller(widget.source);
  @override
  void didUpdateWidget(JsonCode old) {
    super.didUpdateWidget(old);
    if (widget.source != controller.text) controller.text = widget.source;
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final style = codeStyle(dark);
    final strut = StrutStyle.fromTextStyle(style, forceStrutHeight: true);
    final editable = widget.onChanged != null;
    final span = highlight(widget.source, style, dark);
    final child = editable
        ? TextField(
            controller: controller,
            style: style,
            strutStyle: strut,
            autocorrect: false,
            enableSuggestions: false,
            smartQuotesType: SmartQuotesType.disabled,
            smartDashesType: SmartDashesType.disabled,
            maxLines: null,
            onChanged: widget.onChanged,
            decoration: const InputDecoration(
              isCollapsed: true,
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
              hintText: 'JSON 或原始文本',
            ),
          )
        : SelectableText.rich(span, style: style, strutStyle: strut);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: LayoutBuilder(
        builder: (context, c) {
          if (widget.source.length > 50000 || c.maxWidth < 180)
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: child,
            );
          final scaler = MediaQuery.textScalerOf(context);
          final gutter = scaler.scale(
            widget.source.split('\n').length.toString().length * 8.5 + 24,
          );
          final layout =
              TextPainter(
                text: span,
                textDirection: TextDirection.ltr,
                textScaler: scaler,
                strutStyle: strut,
              )..layout(
                maxWidth: (c.maxWidth - gutter - 22).clamp(1, double.infinity),
              );
          final metrics = layout.computeLineMetrics();
          layout.dispose();
          int number = 0;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: gutter,
                  padding: const EdgeInsets.only(right: 10),
                  decoration: BoxDecoration(
                    border: Border(
                      right: BorderSide(
                        color: Color(dark ? 0xff383c45 : 0xffe7ebf0),
                      ),
                    ),
                  ),
                  child: Text(
                    [
                      for (int i = 0; i < metrics.length; i++)
                        if (i == 0 || metrics[i - 1].hardBreak)
                          '${++number}'
                        else
                          '',
                    ].join('\n'),
                    textAlign: TextAlign.right,
                    style: style.copyWith(
                      color: Color(dark ? 0xff8994a5 : 0xff8793a4),
                    ),
                    strutStyle: strut,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(child: child),
              const SizedBox(width: 10),
            ],
          );
        },
      ),
    );
  }
}
