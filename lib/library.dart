part of 'main.dart';

extension Library on Desk {
  Future<void> runSelection({bool reviewed = false}) async {
    if (busy || (thinking && !reviewed) || marked.isEmpty) return;
    final rows = marked.map(snapshotCopy).toList();
    final resolved = rows.map((r) => resolvedRequest(r, activeVars)).toList();
    final proxy = activeProxy(cfg), bypass = activeBypass(cfg), root = trust;
    for (final r in resolved) {
      final uri = Uri.tryParse(r['url']);
      if (uri == null ||
          uri.host.isEmpty ||
          !['http', 'https'].contains(uri.scheme))
        throw FormatException('请检查地址 · ${r["name"]}');
      if (kind(r) == 'binary' ||
          fieldsOf(r).any((f) => activeField(f) && f['file'] == true))
        throw FormatException('请单独选择文件后发送 · ${r["name"]}');
    }
    final preview = resolved.map(asCurl).join('\n\n');
    if (await ask(
              '依次发送 ${rows.length} 个请求 · ${data["env"]}',
              preview,
              confirm: true,
            ) ==
            null ||
        busy ||
        !mounted) {
      if (reviewed) throw Exception('已取消运行');
      return;
    }
    cancelQueue = false;
    busy = runningQueue = true;
    var done = 0, errors = 0;
    try {
      for (final (i, r) in resolved.indexed) {
        if (cancelQueue || !mounted) break;
        queueStatus = '${i + 1} / ${rows.length} · ${r["name"]}';
        refresh();
        http = root?.forRequest(Uri.parse(r['url'])) ?? HttpClient();
        J result;
        try {
          result = await send(
            r,
            {},
            client: http,
            proxy: proxy,
            bypass: bypass,
          );
        } catch (e) {
          if (cancelQueue) break;
          result = {'status': 0, 'response': e.toString()};
        }
        if (!mounted) break;
        if (result['status'] == 0 || result['status'] >= 400) errors++;
        if (result['response'].length > 100000)
          result['response'] = result['response'].substring(0, 100000);
        history.insert(0, {
          ...rows[i],
          ...result,
          'time': DateTime.now().toString().substring(5, 16),
        });
        if (history.length > 80) history.removeLast();
        done++;
        persist();
      }
    } finally {
      busy = runningQueue = false;
      queueStatus =
          '${cancelQueue ? "已停止" : "已完成"} · $done / ${rows.length} · $errors 个失败';
      if (mounted) refresh();
    }
  }

  void moveRequests(List<J> rows, String name, {bool rename = false}) {
    final target = name.trim();
    if (target.isEmpty || rows.isEmpty) return;
    final old = rows.first['group'];
    if (rename && target == old) return;
    if (rename && target != old && saved.any((r) => r['group'] == target)) {
      notice('集合名称已存在');
      return;
    }
    final keys = {for (final r in rows) (r['group'], r['name'])};
    final others = saved.where((r) => !rows.contains(r)).toList();
    final moved = uniqueImports(others, [
      for (final r in rows) {...r, 'group': target},
    ]);
    for (final tab in tabs) {
      final key = (tab['group'], tab['name']);
      if (rename && tab['group'] == old) tab['group'] = target;
      if (keys.contains(key)) {
        final i = rows.indexWhere(
          (r) => r['group'] == key.$1 && r['name'] == key.$2,
        );
        tab['group'] = target;
        tab['name'] = moved[i]['name'];
      }
    }
    for (final (i, r) in rows.indexed) {
      r.addAll(moved[i]);
    }
    marked.clear();
    groupFilter = target;
    persist();
    refresh();
  }

  Widget collection() {
    final groups = saved.map((r) => r['group'] as String).toSet();
    if (!groups.contains(groupFilter)) groupFilter = null;
    marked.removeWhere((r) => !saved.contains(r));
    final rows = saved
        .cast<J>()
        .where(
          (e) =>
              (groupFilter == null || e['group'] == groupFilter) &&
              '${e["name"]} ${e["url"]} ${e["group"]}'.toLowerCase().contains(
                filter.toLowerCase(),
              ),
        )
        .toList();
    final all = rows.isNotEmpty && rows.every(marked.contains);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tools([
          pick(groupFilter ?? '全部集合', ['全部集合', ...groups], (v) {
            groupFilter = v == '全部集合' ? null : v;
            marked.clear();
            refresh();
          }),
          btn(
            '添加请求',
            () => open(req('', group: groupFilter ?? '我的请求')),
            icon: Icons.add,
          ),
          btn('导入 / 导出', () => go('导入')),
          if (groupFilter != null)
            btn('重命名集合', () async {
              final group = groupFilter;
              final name = await ask('新名称', group!);
              if (name != null)
                moveRequests(
                  saved.cast<J>().where((e) => e['group'] == group).toList(),
                  name,
                  rename: true,
                );
            }),
        ]),
        tools([
          SizedBox(
            width: mobile ? 130 : 190,
            child: box(
              input(
                '搜索集合或请求',
                controller: librarySearch,
                changed: (s) {
                  filter = s;
                  marked.clear();
                  refresh();
                },
              ),
            ),
          ),
          btn(all ? '取消全选' : '全选', () {
            if (all) {
              marked.clear();
            } else {
              marked.addAll(rows);
            }
            refresh();
          }),
          txt('${marked.length} / ${rows.length}', color: muted),
        ]),
        if (queueStatus.isNotEmpty)
          tools([
            txt(queueStatus, color: muted),
            if (runningQueue)
              btn('停止', () {
                cancelQueue = true;
                http?.close(force: true);
              }, color: orange)
            else
              btn('查看历史', () => go('历史')),
          ]),
        if (marked.isNotEmpty)
          tools([
            if (!busy) btn('运行所选', () => guard(runSelection), fill: blue),
            btn('移动', () async {
              final target = await ask('移动到集合，重名项自动编号', '');
              if (target != null) moveRequests(marked.toList(), target);
            }),
            btn('复制副本', () {
              saved.addAll(
                uniqueImports(saved, marked.map(snapshotCopy).toList()),
              );
              marked.clear();
              persist();
              refresh();
            }),
            btn(
              '导出所选',
              () => guard(() async {
                if (await ask(
                      '导出所选请求',
                      '将过滤常见敏感字段，正文和路径仍可能包含敏感信息。',
                      confirm: true,
                    ) !=
                    null) {
                  await exportDocument(
                    'polar-selection.json',
                    pretty(marked.map(stripped).toList()),
                  );
                }
              }),
            ),
            btn('删除', () async {
              if (await ask(
                    '删除所选请求',
                    marked.map((r) => r['name']).join('\n'),
                    confirm: true,
                  ) ==
                  null)
                return;
              saved.removeWhere(marked.contains);
              marked.clear();
              persist();
              refresh();
            }, color: Colors.red),
          ]),
        Expanded(child: table(rows, manage: true)),
      ],
    );
  }
}
