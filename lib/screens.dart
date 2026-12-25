part of 'main.dart';

extension Screens on Desk {
  Widget txt(
    String s, {
    double size = 13,
    Color? color,
    bool bold = false,
    int lines = 1,
  }) => Text(
    s,
    maxLines: lines,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: size,
      height: 1.4,
      color: color ?? ink,
      fontWeight: bold ? FontWeight.w600 : FontWeight.w400,
    ),
  );
  Widget btn(
    String s,
    VoidCallback f, {
    IconData? icon,
    Color? fill,
    Color? color,
    bool active = false,
    String? tip,
  }) {
    final c = color ?? (fill != null ? Colors.white : ink);
    final b = TextButton(
      onPressed: f,
      style: TextButton.styleFrom(
        foregroundColor: c,
        backgroundColor: fill ?? (active ? hilite : null),
        minimumSize: const Size(30, 32),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) Icon(icon, size: 17, color: c),
          if (icon != null && s != '') const SizedBox(width: 7),
          if (s != '') txt(s, color: c),
        ],
      ),
    );
    return tip == null ? b : Tooltip(message: tip, child: b);
  }

  Widget scroll(List<Widget> ws) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(children: ws),
  );
  Widget input(
    String hint, {
    TextEditingController? controller,
    String? value,
    ValueChanged<String>? changed,
    ValueChanged<String>? submit,
    bool obscure = false,
    int? lines = 1,
    Key? key,
    bool focus = false,
  }) => TextFormField(
    key: key,
    focusNode: identical(controller, chat) ? chatFocus : null,
    controller: controller,
    initialValue: value,
    obscureText: obscure,
    autofocus: focus,
    maxLines: lines,
    onChanged: changed,
    onFieldSubmitted: submit,
    style: TextStyle(fontSize: 13, color: ink, height: 1.55),
    decoration: InputDecoration(
      isDense: true,
      hintText: hint,
      hintStyle: TextStyle(color: muted, fontSize: 13),
      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      border: InputBorder.none,
    ),
  );
  Widget box(Widget child, {Color? border, double radius = 6}) => Container(
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: border ?? line),
    ),
    child: child,
  );
  Widget pick(
    String value,
    Iterable<String> options,
    ValueChanged<String> select, {
    Color? color,
  }) => PopupMenuButton<String>(
    onSelected: select,
    itemBuilder: (_) => [
      for (final s in options)
        PopupMenuItem(value: s, height: 34, child: txt(s)),
    ],
    child: Padding(
      padding: const EdgeInsets.all(8),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: mobile ? 68 : 130),
            child: txt(value, color: color),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.expand_more, size: 16),
        ],
      ),
    ),
  );
  Widget strip(List<String> labels, int index, ValueChanged<int> change) =>
      Container(
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: line)),
        ),
        child: scroll([
          for (int i = 0; i < labels.length; i++)
            InkWell(
              onTap: () => change(i),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  vertical: 11,
                  horizontal: 13,
                ),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      width: 2,
                      color: index == i ? orange : Colors.transparent,
                    ),
                  ),
                ),
                child: txt(
                  labels[i],
                  bold: i == index,
                  color: index == i ? ink : muted,
                ),
              ),
            ),
        ]),
      );
  Widget header() => Container(
    height: 46,
    color: panel,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    child: Row(
      children: [
        if (mobile)
          btn('', () => scaffold.currentState?.openDrawer(), icon: Icons.menu),
        Image.asset(
          'assets/bear.png',
          width: 29,
          filterQuality: FilterQuality.medium,
        ),
        const SizedBox(width: 7),
        if (width >= 360) txt('Polar', size: 18, bold: true),
        if (!mobile) ...[
          const VerticalDivider(indent: 13, endIndent: 13, width: 26),
          btn('新建', () => go('新建请求'), icon: Icons.add),
          btn('导入', () => go('导入'), icon: Icons.file_download_outlined),
          const Spacer(),
          SizedBox(
            width: 205,
            child: box(
              Row(
                children: [
                  const SizedBox(width: 8),
                  Icon(Icons.search, size: 16, color: muted),
                  Expanded(
                    child: input(
                      '搜索请求    Ctrl K',
                      changed: (v) {
                        filter = v;
                        librarySearch.text = v;
                        marked.clear();
                        groupFilter = null;
                        page = '集合';
                        refresh();
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (width > 1120) ...[
            const Spacer(),
            btn('浏览器抓包', () => go('抓包'), icon: Icons.monitor_heart_outlined),
          ],
        ],
        const Spacer(),
        Icon(Icons.circle, size: 8, color: green),
        pick(data['env'], envs.keys.cast<String>(), (s) {
          data['env'] = s;
          persist();
          refresh();
        }),
        btn('', () => go('设置'), icon: Icons.settings_outlined, tip: '设置'),
        if (!mobile && (!ai || width < 1040))
          btn('AI', () {
            if (width < 1040) {
              go('AI');
            } else {
              ai = true;
              refresh();
            }
          }, icon: Icons.auto_awesome_outlined),
      ],
    ),
  );
  Widget method(J r) => SizedBox(
    width: 48,
    child: txt(
      r['method'],
      size: 11,
      bold: true,
      color: switch (r['method']) {
        'GET' => dark ? Colors.lightGreen : green,
        'POST' => const Color(0xffbe7900),
        'DELETE' => Colors.red,
        _ => blue,
      },
    ),
  );
  Widget sidebar() {
    void visit(String p) {
      scaffold.currentState?.closeDrawer();
      go(p);
    }

    return Container(
      color: panel,
      child: ListView(
        padding: const EdgeInsets.all(8),
        children: [
          for (final e in {
            '集合': Icons.layers_outlined,
            '环境': Icons.tune,
            '历史': Icons.history,
            '抓包': Icons.monitor_heart_outlined,
          }.entries)
            InkWell(
              onTap: () => visit(e.key),
              child: Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: page == e.key || page == '新建请求' && e.key == '集合'
                      ? hilite
                      : null,
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Row(
                  children: [
                    Icon(e.value, size: 17),
                    const SizedBox(width: 13),
                    txt(e.key),
                  ],
                ),
              ),
            ),
          Divider(color: line, height: 24),
          for (final group
              in saved.map((e) => e['group'] as String).toSet()) ...[
            InkWell(
              onTap: () {
                if (!folded.add(group)) folded.remove(group);
                refresh();
              },
              child: Row(
                children: [
                  Icon(
                    folded.contains(group)
                        ? Icons.chevron_right
                        : Icons.expand_more,
                    size: 16,
                  ),
                  const SizedBox(width: 5),
                  Expanded(child: txt(group, bold: true)),
                ],
              ),
            ),
            if (!folded.contains(group))
              for (final r in saved.where((r) => r['group'] == group))
                InkWell(
                  onTap: () {
                    scaffold.currentState?.closeDrawer();
                    final opened = tabs
                        .where(
                          (t) =>
                              t['name'] == r['name'] &&
                              t['group'] == r['group'],
                        )
                        .firstOrNull;
                    open(opened ?? r, existing: opened != null);
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(left: 15, top: 7, bottom: 5),
                    child: Row(
                      children: [
                        method(r),
                        Expanded(child: txt(r['name'], size: 12)),
                      ],
                    ),
                  ),
                ),
            const SizedBox(height: 12),
          ],
          if (saved.isEmpty)
            Padding(
              padding: const EdgeInsets.all(8),
              child: txt('保存请求后在这里查看', color: muted, lines: 3, size: 12),
            ),
          if (mobile)
            btn('导入', () => visit('导入'), icon: Icons.file_download_outlined),
        ],
      ),
    );
  }

  Widget docBar() => SizedBox(
    height: 41,
    child: scroll([
      if (page != '编辑')
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: orange, width: 2)),
          ),
          child: txt(page, bold: true),
        ),
      for (final tab in tabs)
        Container(
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                width: 2,
                color: page == '编辑' && identical(tab, current)
                    ? orange
                    : Colors.transparent,
              ),
              right: BorderSide(color: line),
            ),
          ),
          child: Row(
            children: [
              InkWell(
                onTap: () => open(tab, existing: true),
                child: Padding(
                  padding: const EdgeInsets.only(left: 10, top: 10, bottom: 10),
                  child: Row(
                    children: [
                      method(tab),
                      ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: mobile ? 100 : 145,
                        ),
                        child: txt(tab['name']),
                      ),
                      if (dirty(tab))
                        const Text(' •', style: TextStyle(color: orange)),
                    ],
                  ),
                ),
              ),
              btn(
                '',
                () async {
                  if (dirty(tab) &&
                      await ask('关闭未保存的请求？', tab['name'], confirm: true) ==
                          null)
                    return;
                  tabs.remove(tab);
                  if (identical(current, tab)) {
                    if (tabs.isEmpty) {
                      current = req('');
                      address.clear();
                      go('新建请求');
                    } else {
                      open(tabs.last, existing: true);
                    }
                  } else {
                    refresh();
                  }
                },
                icon: Icons.close,
                tip: '关闭请求',
              ),
            ],
          ),
        ),
      btn('', () => go('新建请求'), icon: Icons.add, tip: '新建请求'),
    ]),
  );
  Widget screen() => switch (page) {
    '新建请求' => home(),
    '编辑' => editor(),
    'AI' => assistantPanel(),
    '集合' => collection(),
    '环境' => environment(),
    '历史' => records(history),
    '抓包' => capturePage(),
    '设置' => settings(),
    '导入' => importPage(),
    'WebSocket' => socketPage(),
    _ => home(),
  };
  Widget assistantPanel() => Padding(
    padding: const EdgeInsets.all(13),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.auto_awesome_outlined, color: orange, size: 19),
            const SizedBox(width: 7),
            Expanded(child: txt('Polar AI', bold: true, size: 16)),
            if (page == '编辑')
              btn('', () => openCode(current), icon: Icons.code, tip: '生成代码'),
            btn(
              '',
              () {
                messages.clear();
                refresh();
              },
              icon: Icons.add,
              tip: '新对话',
            ),
            btn(
              '',
              () {
                ai = false;
                if (page == 'AI') go('新建请求');
                refresh();
              },
              icon: Icons.last_page,
              tip: '收起',
            ),
          ],
        ),
        const SizedBox(height: 15),
        txt('最近任务', bold: true),
        const SizedBox(height: 7),
        Expanded(
          child: ListView(
            children: [
              if (page == '抓包' && selected.isNotEmpty) ...[
                txt('当前请求', bold: true),
                txt(
                  safeUrl(selected['url']).split('?').first,
                  lines: 3,
                  color: muted,
                ),
                txt("${selected['status']}    ${selected['ms'] ?? '…'} ms"),
                Divider(color: line),
              ],
              if (page == '编辑') ...[
                txt("${current['method']}  ${current['name']}", bold: true),
                btn(
                  '查看 cURL',
                  () => ask('cURL', asCurl(current), multi: true),
                  icon: Icons.code,
                ),
                Divider(color: line),
              ],
              if (messages.isEmpty) ...[
                if (cfg['model'] == '')
                  btn(
                    '配置 AI 服务',
                    () {
                      go('设置');
                      section = 1;
                    },
                    icon: Icons.tune,
                    color: blue,
                  ),
                for (final hint in [
                  '生成 GET https://example.org',
                  '将本地开发环境改名为 dev',
                ])
                  InkWell(
                    onTap: () => chat.text = hint,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                        children: [
                          Icon(Icons.north_west, size: 14, color: muted),
                          const SizedBox(width: 8),
                          Expanded(child: txt(hint, lines: 2, size: 12)),
                        ],
                      ),
                    ),
                  ),
              ],
              for (final r in messages) ...[
                Divider(color: line),
                txt(r['q'], lines: 4),
                const SizedBox(height: 5),
                SelectableText(
                  r['text'],
                  style: TextStyle(color: muted, fontSize: 12),
                ),
              ],
              if (undo != null)
                btn(
                  '撤销上次本地修改',
                  () {
                    restore(undo!);
                    persist();
                  },
                  icon: Icons.undo,
                  color: blue,
                ),
            ],
          ),
        ),
        if (thinking) const LinearProgressIndicator(),
        box(
          Column(
            children: [
              input(
                '问 Polar AI…',
                controller: chat,
                submit: (_) => generate(chat),
              ),
              Row(
                children: [
                  const Spacer(),
                  btn(
                    '',
                    () => generate(chat),
                    fill: blue,
                    icon: Icons.send_outlined,
                    tip: '发送指令',
                  ),
                  const SizedBox(width: 6),
                ],
              ),
              const SizedBox(height: 6),
            ],
          ),
        ),
      ],
    ),
  );
  Widget home() => Padding(
    padding: EdgeInsets.symmetric(horizontal: mobile ? 10 : 26),
    child: Column(
      children: [
        SizedBox(height: mobile ? 14 : 48),
        box(
          Padding(
            padding: const EdgeInsets.all(9),
            child: Row(
              children: [
                Expanded(
                  child: input(
                    '描述要创建的请求，或粘贴 cURL',
                    controller: prompt,
                    lines: 2,
                    changed: (v) {
                      final delta = v.length - promptLength;
                      promptLength = v.length;
                      if (isCurlCommand(v) && delta > 6) {
                        try {
                          final r = curl(v);
                          if (r['url'].startsWith('http') ||
                              r['url'].startsWith('{{')) {
                            open(r);
                            prompt.clear();
                            promptLength = 0;
                          }
                        } on FormatException catch (e) {
                          notice(e.message);
                        }
                      }
                    },
                  ),
                ),
                btn(
                  thinking ? '生成中' : '生成 ↵',
                  () => generate(prompt),
                  fill: orange,
                ),
              ],
            ),
          ),
          border: orange,
        ),
        const SizedBox(height: 14),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: mobile ? 0 : 28,
          children: [
            btn('HTTP 请求', () => open(req('')), icon: Icons.code),
            btn('WebSocket', () => go('WebSocket'), icon: Icons.hub_outlined),
            btn('导入文件', () => go('导入'), icon: Icons.file_download_outlined),
            btn('浏览器抓包', () => go('抓包'), icon: Icons.web),
          ],
        ),
        SizedBox(height: mobile ? 12 : 32),
        Expanded(child: records(history, home: true)),
      ],
    ),
  );
  Widget records(List rows, {bool home = false}) {
    final list = section == 2
        ? traffic
        : section == 1
        ? rows.where((e) => e['star'] == true).toList()
        : rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        strip([home ? '最近请求' : '请求历史', '收藏', if (home) '最近抓包'], section, (i) {
          section = i;
          refresh();
        }),
        if (!home)
          tools([
            btn('对比响应 (${compare.length}/2)', diff, icon: Icons.compare_arrows),
            btn('清空历史', () async {
              if (await ask('清空历史', '同时删除历史中的收藏', confirm: true) != null) {
                history.clear();
                compare.clear();
                persist();
                refresh();
              }
            }),
          ]),
        Expanded(child: table(list, check: !home)),
      ],
    );
  }

  Widget tools(List<Widget> children) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: scroll(children),
  );
  Widget table(
    List rows, {
    bool check = false,
    bool cap = false,
    bool manage = false,
  }) {
    Widget row(J r, {bool title = false}) => Container(
      height: 35,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(
        color: identical(r, selected) ? hilite : null,
        border: Border(bottom: BorderSide(color: line)),
      ),
      child: Row(
        children: [
          if (manage)
            SizedBox(
              width: 30,
              child: title
                  ? null
                  : Checkbox(
                      value: marked.contains(r),
                      onChanged: (_) {
                        if (!marked.remove(r)) marked.add(r);
                        refresh();
                      },
                    ),
            ),
          if (check)
            SizedBox(
              width: 30,
              child: title
                  ? null
                  : Checkbox(
                      value: compare.contains(r),
                      onChanged: (v) {
                        if (!compare.remove(r)) {
                          if (compare.length == 2) compare.removeAt(0);
                          compare.add(r);
                        }
                        refresh();
                      },
                    ),
            ),
          if (title)
            SizedBox(width: 48, child: txt('方法', color: muted))
          else
            method(r),
          if (!mobile && !cap) Expanded(child: txt(title ? '名称' : r['name'])),
          Expanded(
            flex: 2,
            child: txt(
              title ? '路径' : r['url'],
              size: 12,
              color: title ? muted : ink,
            ),
          ),
          if (!manage)
            SizedBox(
              width: 48,
              child: txt(
                title ? '状态' : '${r['status'] ?? ''}',
                color: title
                    ? muted
                    : (r['status'] ?? 0) >= 400
                    ? Colors.deepOrange
                    : green,
              ),
            ),
          if (!mobile)
            SizedBox(
              width: 90,
              child: txt(
                title
                    ? (manage
                          ? '集合'
                          : cap
                          ? '耗时'
                          : '时间')
                    : manage
                    ? r['group']
                    : cap
                    ? '${r['ms'] ?? '…'} ms'
                    : r['time'] ?? '',
                size: 12,
                color: muted,
              ),
            ),
          if (cap && !mobile) ...[
            SizedBox(
              width: 70,
              child: txt(
                title ? '大小' : '${r['size'] ?? 0} B',
                size: 12,
                color: muted,
              ),
            ),
            SizedBox(
              width: 82,
              child: title
                  ? txt('耗时分布', size: 12, color: muted)
                  : LinearProgressIndicator(
                      color: blue.withAlpha(140),
                      backgroundColor: hilite,
                      value: ((r['ms'] ?? 0) / 1000.0).clamp(0.03, 1.0),
                    ),
            ),
          ],
          if (title && !cap)
            const SizedBox(width: 36)
          else if (manage)
            btn('', () async {
              if (await ask('删除请求', r['name'], confirm: true) != null) {
                saved.remove(r);
                persist();
                refresh();
              }
            }, icon: Icons.delete_outline)
          else if (!cap)
            btn(
              '',
              () {
                r['star'] = r['star'] != true;
                refresh();
                persist();
              },
              icon: r['star'] == true ? Icons.star : Icons.star_outline,
              color: r['star'] == true ? orange : muted,
            ),
        ],
      ),
    );
    return Column(
      children: [
        row({}, title: true),
        Expanded(
          child: rows.isEmpty
              ? Center(child: txt('暂无记录', color: muted))
              : ListView.builder(
                  itemCount: rows.length,
                  itemBuilder: (_, i) => InkWell(
                    onTap: () {
                      if (cap) {
                        selected = rows[i];
                        captureDetail = true;
                        responseTab = 0;
                        refresh();
                      } else {
                        open(rows[i]);
                      }
                    },
                    child: row(rows[i]),
                  ),
                ),
        ),
      ],
    );
  }
}
