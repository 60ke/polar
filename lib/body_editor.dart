part of 'main.dart';

extension BodyEditor on Desk {
  Widget bodyEditor(J r) {
    final mode = kind(r);
    final mime =
        (r['headers'] as Map).entries
            .where((e) => e.key.toString().toLowerCase() == 'content-type')
            .firstOrNull
            ?.value
            ?.toString() ??
        'application/json';
    final files = uploads[r] ??= <int, Upload>{};
    final List rows = r['fields'] ?? [];
    void change(String next) {
      if (mode == next) return;
      final structured = ['x-www-form-urlencoded', 'form-data'];
      if (structured.contains(mode) &&
          structured.contains(next) &&
          rows.every((f) => f['file'] != true)) {
        r['bodyType'] = next;
      } else {
        if (rows.isNotEmpty || r['body'] != '') {
          r['_draftBodies'] ??= <String, dynamic>{};
          r['_draftBodies'][mode] = {'body': r['body'], 'fields': rows};
        }
        final old = r['_draftBodies']?[next];
        r['bodyType'] = next;
        r['body'] = old?['body'] ?? '';
        r['fields'] =
            old?['fields'] ??
            (next == 'binary'
                ? [
                    {'key': 'file', 'value': '', 'file': true},
                  ]
                : <J>[]);
        files.clear();
      }
      (r['headers'] as Map).removeWhere(
        (k, v) => k.toLowerCase() == 'content-type',
      );
      refresh();
    }

    Future<void> attach(int index) async {
      final original = rows[index];
      final file = await openFile();
      if (file == null || !identical(current, r) || kind(r) != mode) return;
      final total = files.entries
          .where((e) => e.key != index)
          .fold<int>(0, (v, e) => v + e.value.bytes.length);
      if (await file.length() + total > limitBytes)
        throw FormatException('文件总量不能超过 32 MiB');
      final bytes = await file.readAsBytes();
      if (bytes.length + total > limitBytes)
        throw FormatException('文件大小已变化，请重新选择');
      if (!identical(current, r) ||
          kind(r) != mode ||
          index >= rows.length ||
          !identical(original, rows[index]))
        return;
      final name = fileLabel(file.name);
      files[index] = (name: name, bytes: bytes);
      rows[index]['value'] = name;
      refresh();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        tools([
          for (final item in bodyKinds)
            btn(
              item,
              () => change(item),
              active: mode == item,
              color: item == mode ? blue : muted,
            ),
        ]),
        if (mode == 'none') txt('此请求没有正文', color: muted),
        if (mode == 'raw') ...[
          tools([
            pick(
              mime,
              [
                'application/json',
                'text/plain',
                'application/xml',
                'text/html',
              ],
              (v) {
                (r['headers'] as Map).removeWhere(
                  (k, v) => k.toLowerCase() == 'content-type',
                );
                r['headers']['Content-Type'] = v;
                refresh();
              },
            ),
            btn(
              '格式化 JSON',
              () => guard(() async {
                r['body'] =
                    formatJsonCode(r['body']) ??
                    (throw FormatException('请检查 JSON 格式或内容大小'));
                r['_revision'] = (r['_revision'] ?? 0) + 1;
                refresh();
              }),
              color: blue,
            ),
          ]),
          box(
            mime.toLowerCase().contains('json')
                ? JsonCode(
                    r['body'],
                    key: ObjectKey(r),
                    onChanged: (value) {
                      r['body'] = value;
                      refresh();
                    },
                  )
                : input(
                    'JSON 或原始文本',
                    key: ValueKey(r['_revision'] ?? 0),
                    lines: null,
                    value: r['body'],
                    changed: (v) {
                      r['body'] = v;
                      refresh();
                    },
                  ),
          ),
        ],
        if (mode == 'binary' ||
            mode == 'form-data' ||
            mode == 'x-www-form-urlencoded') ...[
          for (final (i, row) in rows.indexed)
            Row(
              key: ObjectKey(row),
              children: [
                if (mode != 'binary') ...[
                  Checkbox(
                    value: row['disabled'] != true,
                    onChanged: (v) {
                      row['disabled'] = v != true;
                      refresh();
                    },
                  ),
                  Expanded(
                    child: box(
                      input(
                        '字段名',
                        value: row['key'],
                        changed: (v) {
                          row['key'] = v;
                          refresh();
                        },
                      ),
                    ),
                  ),
                ],
                if (row['file'] == true) ...[
                  btn(
                    '',
                    () => guard(() => attach(i)),
                    icon: Icons.attach_file,
                    tip: '选择文件',
                  ),
                  Expanded(
                    flex: 2,
                    child: InkWell(
                      onTap: () => guard(() => attach(i)),
                      child: txt(
                        files[i] == null
                            ? '选择文件 ${row['value']}'
                            : '${files[i]!.name} · ${files[i]!.bytes.length} B',
                        color: blue,
                        lines: 2,
                      ),
                    ),
                  ),
                ] else
                  Expanded(
                    flex: 2,
                    child: box(
                      input(
                        '值',
                        value: row['value'],
                        changed: (v) {
                          row['value'] = v;
                          refresh();
                        },
                      ),
                    ),
                  ),
                btn('', () {
                  if (mode == 'binary') {
                    files.clear();
                    row['value'] = '';
                  } else {
                    rows.removeAt(i);
                    files.remove(i);
                    for (int j = i; j < rows.length; j++) {
                      final old = files.remove(j + 1);
                      if (old != null) files[j] = old;
                    }
                  }
                  refresh();
                }, icon: Icons.close),
              ],
            ),
          if (mode != 'binary')
            tools([
              for (final file in [false, if (mode == 'form-data') true])
                btn(
                  file ? '添加文件' : '添加字段',
                  () {
                    final List fields = r['fields'] ??= <J>[];
                    fields.add(<String, dynamic>{
                      'key': '',
                      'value': '',
                      if (file) 'file': true,
                    });
                    refresh();
                  },
                  icon: Icons.add,
                  color: blue,
                ),
            ]),
          if (mode != 'x-www-form-urlencoded')
            txt('文件仅绑定当前编辑页，重新打开或 AI 修改后需重新选择。', color: muted, lines: 3),
        ],
      ],
    );
  }
}
