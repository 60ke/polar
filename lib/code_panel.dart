part of 'main.dart';

extension CodePanel on Desk {
  void openCode(J r) {
    if (width >= 1040 && page == '编辑' && identical(r, current)) {
      ai = true;
      showingCode = true;
      refresh();
      return;
    }
    showDialog<void>(
      context: nav.currentContext!,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(10),
        child: SizedBox(
          width: 620,
          height: 660,
          child: StatefulBuilder(
            builder: (context, rebuild) => codePanel(
              r,
              redraw: () => rebuild(() {}),
              dismiss: () => Navigator.pop(ctx),
            ),
          ),
        ),
      ),
    );
  }

  Widget codePanel(J r, {VoidCallback? redraw, VoidCallback? dismiss}) {
    final update = redraw ?? refresh;
    final target = snippetTarget;
    final indent = snippetIndent;
    final data = jsonEncode(snippetRequest(r));
    return Padding(
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (dismiss == null)
                btn('Polar AI', () {
                  showingCode = false;
                  refresh();
                }),
              btn('代码', () {}, active: true),
              const Spacer(),
              btn(
                '',
                dismiss ??
                    () {
                      showingCode = false;
                      refresh();
                    },
                icon: Icons.close,
                tip: '关闭代码',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: box(
                  pick(target, snippetTargets.keys, (s) {
                    snippetTarget = s;
                    update();
                  }),
                ),
              ),
              PopupMenuButton<int>(
                tooltip: '缩进',
                icon: const Icon(Icons.tune, size: 18),
                initialValue: indent,
                onSelected: (v) {
                  snippetIndent = v;
                  update();
                },
                itemBuilder: (_) => [
                  for (final i in [2, 4, 0])
                    PopupMenuItem(
                      value: i,
                      child: txt(i == 0 ? 'Tab' : '$i 个空格'),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Expanded(
            child: SnippetPreview(
              key: ValueKey((data, target, indent)),
              request: data,
              target: target,
              indent: indent,
              desk: this,
            ),
          ),
          txt('仅在本机生成。复制前请检查密钥和请求内容。', size: 11, lines: 3, color: muted),
          if (['binary', 'form-data'].contains(kind(r)))
            txt('请补全文件路径并核对表单。', size: 11, color: muted),
        ],
      ),
    );
  }
}

class SnippetPreview extends StatefulWidget {
  final String request, target;
  final int indent;
  final Desk desk;
  const SnippetPreview({
    super.key,
    required this.request,
    required this.target,
    required this.indent,
    required this.desk,
  });
  @override
  State<SnippetPreview> createState() => _SnippetPreviewState();
}

Future<String> _renderCode(
  String script,
  String request,
  String target,
  int indent,
) => Isolate.run(() {
  final engine = SnippetEngine(script);
  try {
    return engine.generate(target, jsonDecode(request), indent: indent);
  } finally {
    engine.close();
  }
});

class _SnippetPreviewState extends State<SnippetPreview> {
  String? result, error;
  late final Timer timer;
  @override
  void initState() {
    super.initState();
    timer = Timer(const Duration(milliseconds: 240), generate);
  }

  @override
  void dispose() {
    timer.cancel();
    super.dispose();
  }

  Future<void> generate() async {
    try {
      if (widget.request.length > 512 * 1024) throw const FormatException();
      final script = await rootBundle.loadString('assets/snippets.js');
      if (!mounted) return;
      final out = await _renderCode(
        script,
        widget.request,
        widget.target,
        widget.indent,
      );
      if (mounted) setState(() => result = out);
    } catch (_) {
      if (mounted)
        setState(
          () => error = widget.request.length > 512 * 1024
              ? '请求过大，请精简正文。'
              : '无法生成，请检查 URL 或切换客户端。',
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.desk;
    if (error != null) return Center(child: d.txt(error!, lines: 3));
    if (result == null) return const Center(child: CircularProgressIndicator());
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            child: SelectableText(
              result!,
              style: TextStyle(
                fontFamily: 'monospace',
                color: d.ink,
                fontSize: 13,
                height: 1.55,
              ),
            ),
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: d.btn(
            '复制代码',
            () => d.copy(result!),
            icon: Icons.copy_outlined,
          ),
        ),
      ],
    );
  }
}
