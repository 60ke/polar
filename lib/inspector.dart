part of 'main.dart';

class Inspector extends StatefulWidget {
  final Desk desk;
  final List<J> rows;
  final bool socket;
  const Inspector(this.desk, this.rows, {super.key, this.socket = false});
  @override
  State<Inspector> createState() => _Inspection();
}

class _Inspection extends State<Inspector> {
  List<J>? paused;
  String filter = '', mode = 'Pretty', category = '全部';
  J? active;
  bool follow = true;
  final scroll = ScrollController();
  @override
  void dispose() {
    scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.desk;
    final rows = (paused ?? widget.rows)
        .where(
          (r) =>
              (category == '全部' || category == r['event']) &&
              '${r['event']} ${r['id']} ${r['data']}'.toLowerCase().contains(
                filter.toLowerCase(),
              ),
        )
        .toList();
    final current = follow
        ? rows.lastOrNull
        : rows.contains(active)
        ? active
        : rows.firstOrNull;
    if (follow && paused == null)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients && follow)
          scroll.jumpTo(scroll.position.maxScrollExtent);
      });
    final value = current?['data'] as String? ?? '';
    final binary = current?['binary'] == true;
    final bytes = mode == 'Hex'
        ? (binary ? base64Decode(value) : utf8.encode(value))
        : const <int>[];
    final size = binary
        ? (value.length ~/ 4) * 3 -
              (value.endsWith('==')
                  ? 2
                  : value.endsWith('=')
                  ? 1
                  : 0)
        : utf8.encode(value).length;
    final text = mode == 'Hex'
        ? hexView(bytes.take(16384).toList()) +
              (bytes.length > 16384 ? '\n… 前 16 KiB' : '')
        : mode == 'Pretty' && value.length <= 100000
        ? pretty(value)
        : value;
    final list = ListView.builder(
      controller: scroll,
      itemCount: rows.length,
      itemExtent: 31,
      itemBuilder: (_, i) {
        final row = rows[i];
        return InkWell(
          onTap: () => setState(() {
            active = row;
            follow = false;
          }),
          child: Container(
            decoration: BoxDecoration(
              color: identical(current, row) ? d.hilite : null,
              border: Border(bottom: BorderSide(color: d.line)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 5),
            child: Row(
              children: [
                SizedBox(
                  width: 84,
                  child: d.txt(row['time'], color: d.muted, size: 11),
                ),
                SizedBox(
                  width: 78,
                  child: d.txt(
                    row['event'],
                    size: 12,
                    color: row['event'] == '发送' ? blue : green,
                  ),
                ),
                if (row['id'] != '')
                  SizedBox(width: 60, child: d.txt(row['id'], size: 11)),
                Expanded(child: d.txt(row['data'], size: 12)),
              ],
            ),
          ),
        );
      },
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        d.tools([
          for (final m in ['Pretty', 'Raw', 'Hex'])
            d.btn(m, () => setState(() => mode = m), active: m == mode),
          if (current != null) ...[
            d.btn('', () => d.copy(value), icon: Icons.copy, tip: '复制原始消息'),
            if (widget.socket &&
                current['binary'] != true &&
                current['event'] != '连接')
              d.btn('填入消息', () {
                d.message.text = value;
              }),
            d.txt('$size B', color: d.muted),
          ],
        ]),
        Expanded(
          child: SingleChildScrollView(
            child: SelectableText(
              text,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                color: d.ink,
              ),
            ),
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (_, box) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          d.tools([
            d.txt(
              '${widget.socket ? "消息" : "事件"} (${rows.length})',
              bold: true,
            ),
            if (widget.socket)
              d.pick(category, [
                '全部',
                '接收',
                '发送',
                '连接',
              ], (v) => setState(() => category = v)),
            SizedBox(
              width: 123,
              child: d.box(
                d.input('筛选内容', changed: (v) => setState(() => filter = v)),
              ),
            ),
            d.btn(
              paused == null ? '暂停显示' : '继续显示',
              () => setState(
                () => paused = paused == null ? List.of(widget.rows) : null,
              ),
            ),
            d.btn(
              '跟随最新',
              () => setState(() => follow = !follow),
              active: follow,
            ),
            d.btn(
              '导出 JSON',
              () => d.guard(() async {
                if (await d.ask(
                      '导出明文消息？',
                      '将保存 ${rows.length} 条记录。消息可能包含敏感信息，请确认保存位置安全。',
                      confirm: true,
                    ) ==
                    null)
                  return;
                await d.exportDocument(
                  widget.socket ? 'messages.json' : 'events.json',
                  pretty(rows),
                );
              }),
            ),
          ]),
          if (box.maxWidth >= 660 && widget.socket)
            Expanded(
              child: Row(
                children: [
                  Expanded(child: list),
                  VerticalDivider(color: d.line),
                  Expanded(child: details),
                ],
              ),
            )
          else if (box.maxHeight >= 175) ...[
            Expanded(child: list),
            Divider(height: 1, color: d.line),
            Expanded(child: details),
          ] else
            Expanded(child: list),
        ],
      ),
    );
  }
}
