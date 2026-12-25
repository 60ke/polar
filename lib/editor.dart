part of 'main.dart';

extension Editor on Desk {
  Widget editor() {
    final r = current;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tools([
            btn(r['name'], () async {
              final n = await ask('请求名称', r['name']);
              if (n != null && n != '') {
                r['name'] = n;
                refresh();
              }
            }, icon: Icons.edit_outlined),
            btn('保存', save, icon: Icons.save_outlined),
            btn('另存为', () async {
              final n = await ask('集合名称', r['group']);
              if (n != null && n != '') {
                r['group'] = n;
                save();
                notice('已保存');
              }
            }, icon: Icons.save_outlined),
            btn(
              '代码',
              () => openCode(r),
              icon: Icons.code,
              active: showingCode && ai && width >= 1040,
            ),
            btn('复制 cURL', () => copy(asCurl(r))),
          ]),
          Row(
            children: [
              Expanded(
                child: box(
                  Row(
                    children: [
                      pick(r['method'], verbs, (s) {
                        r['method'] = s;
                        refresh();
                      }, color: green),
                      Expanded(
                        child: input(
                          'https://',
                          controller: address,
                          changed: (v) {
                            if (isCurlCommand(v) && v.length > 6) {
                              try {
                                final imported = curl(v);
                                open(imported);
                              } on FormatException catch (e) {
                                address.text = r['url'];
                                notice(e.message);
                              }
                              return;
                            }
                            r['url'] = v;
                            refresh();
                          },
                          submit: (_) => runRequest(),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              btn(busy ? '停止' : '发送', runRequest, fill: blue),
            ],
          ),
          if (mobile)
            tools([
              for (final b in [false, true])
                btn(b ? '响应' : '编辑', () {
                  showResponse = b;
                  refresh();
                }, active: showResponse == b),
            ]),
          if (!mobile || !showResponse) ...[
            strip(['参数', '认证', '请求头', '请求体', '设置'], sub, (i) {
              sub = i;
              refresh();
            }),
            Expanded(
              flex: 4,
              child: ListView(
                children: [
                  switch (sub) {
                    0 => pairs(r),
                    1 => authFields(r),
                    2 => pairs(r, header: true),
                    3 => bodyEditor(r),
                    _ => proxyControl(),
                  },
                ],
              ),
            ),
          ],
          if (!mobile) Divider(height: 1, color: line),
          if (!mobile || showResponse) Expanded(flex: 6, child: response(r)),
        ],
      ),
    );
  }

  Widget authFields(J r) {
    final Map h = r['headers'];
    final authKey = h.keys.firstWhere(
      (k) => k.toLowerCase() == 'authorization',
      orElse: () => 'Authorization',
    );
    final apiKey = h.keys.firstWhere(
      (k) => k.toLowerCase() == 'x-api-key',
      orElse: () => 'X-API-Key',
    );
    final raw = h[authKey] ?? '';
    final mode =
        r['authMode'] ??
        (h.containsKey(apiKey)
            ? 'API Key'
            : raw.startsWith('Basic ')
            ? 'Basic'
            : raw.startsWith('Bearer ')
            ? 'Bearer'
            : raw.isNotEmpty
            ? '自定义'
            : '无认证');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tools([
          pick(mode, ['无认证', 'Bearer', 'Basic', 'API Key', '自定义'], (v) {
            r['authMode'] = v;
            if (mode == v && v != '无认证') return;
            h.removeWhere(
              (k, _) =>
                  ['authorization', 'x-api-key'].contains(k.toLowerCase()),
            );
            (r['extraHeaders'] as List?)?.removeWhere(
              (x) => [
                'authorization',
                'x-api-key',
              ].contains(x['key'].toLowerCase()),
            );
            refresh();
          }),
        ]),
        if (mode == 'Basic')
          tools([
            btn('设置用户名与密码', () async {
              final user = await ask('用户名', '');
              if (user == null) return;
              final pass = await ask('密码', '', password: true);
              if (pass == null) return;
              h[authKey] = 'Basic ' + base64Encode(utf8.encode('$user:$pass'));
              refresh();
            }, color: blue),
            txt(raw.isEmpty ? '未设置' : '已设置', color: muted),
          ])
        else if (mode != '无认证')
          box(
            input(
              mode == 'API Key'
                  ? 'X-API-Key'
                  : mode == 'Bearer'
                  ? 'Bearer Token 或 {{token}}'
                  : 'Authorization',
              key: ValueKey(mode),
              value: mode == 'API Key'
                  ? h[apiKey] ?? ''
                  : mode == 'Bearer'
                  ? raw.replaceFirst('Bearer ', '')
                  : raw,
              obscure: true,
              changed: (v) {
                final key = mode == 'API Key' ? apiKey : authKey;
                if (v.isEmpty) {
                  h.remove(key);
                } else {
                  h[key] = mode == 'Bearer' ? 'Bearer $v' : v;
                }
                refresh();
              },
            ),
          ),
        txt('凭据会随请求保存。建议使用环境变量。', lines: 3, color: muted),
      ],
    );
  }

  Widget pairs(J r, {bool header = false}) {
    final url = r['url'] as String;
    final entries = <MapEntry<String, String>>[];
    final parts = queryParts(url);
    if (header) {
      entries.addAll(headerEntries(r));
    } else {
      try {
        for (final item in parts) {
          entries.add(
            MapEntry(
              queryKey(item),
              Uri.decodeQueryComponent(item.split('=').skip(1).join('=')),
            ),
          );
        }
      } catch (_) {
        return txt('请检查 URL 中的百分号编码', color: orange);
      }
    }
    final offKey = header ? 'offHeaders' : 'offQuery';
    final List disabled = r[offKey] ?? <J>[];
    void commit() {
      if (disabled.isEmpty) {
        r.remove(offKey);
      } else {
        r[offKey] = disabled;
      }
      if (header) {
        r.remove('authMode');
        setHeaderEntries(r, entries);
      } else {
        address.text = withParts(url, parts);
        r['url'] = address.text;
      }
      refresh();
    }

    bool duplicate(String name, int? except) =>
        header &&
        singleHeader(name) &&
        entries.indexed.any(
          (e) => e.$1 != except && e.$2.key.toLowerCase() == name.toLowerCase(),
        );
    Future<void> edit([int? index]) async {
      var n = index == null ? '' : entries[index].key,
          v = index == null ? '' : entries[index].value;
      final ok = await showDialog<bool>(
        context: nav.currentContext!,
        builder: (ctx) => AlertDialog(
          title: Text(header ? '编辑请求头' : '编辑查询参数'),
          content: SizedBox(
            width: 410,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  box(
                    input('名称', value: n, focus: true, changed: (s) => n = s),
                  ),
                  const SizedBox(height: 10),
                  box(
                    input(
                      '值',
                      value: v,
                      obscure: secret(n),
                      changed: (s) => v = s,
                      submit: (_) => Navigator.pop(ctx, true),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            btn('取消', () => Navigator.pop(ctx)),
            btn('确定', () => Navigator.pop(ctx, true), fill: blue),
          ],
        ),
      );
      n = n.trim();
      if (ok != true || n.isEmpty) return;
      if (duplicate(n, index)) {
        notice('已存在同名字段');
        return;
      }
      if (index == null) {
        entries.add(MapEntry(n, v));
        if (!header) parts.add(queryItem(n, v));
      } else {
        entries[index] = MapEntry(n, v);
        if (!header) parts[index] = queryItem(n, v);
      }
      commit();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          color: panel,
          height: 32,
          child: Row(
            children: [
              const SizedBox(width: 10),
              Expanded(child: txt(header ? '请求头' : '参数名', color: muted)),
              Expanded(flex: 2, child: txt('值', color: muted)),
              const SizedBox(width: 36),
            ],
          ),
        ),
        for (final (i, row) in disabled.indexed)
          Row(
            children: [
              Checkbox(
                value: false,
                onChanged: (_) {
                  if (duplicate(row['key'], null)) {
                    notice('已存在同名字段');
                    return;
                  }
                  final int pos = (row['index'] as int).clamp(
                    0,
                    entries.length,
                  );
                  entries.insert(pos, MapEntry(row['key'], row['value']));
                  if (!header) parts.insert(pos, row['part']);
                  disabled.removeAt(i);
                  commit();
                },
              ),
              Expanded(child: txt(row['key'], color: muted)),
              Expanded(
                flex: 2,
                child: txt(
                  secret(row['key']) ? '••••••' : row['value'],
                  color: muted,
                ),
              ),
              btn('', () {
                disabled.removeAt(i);
                commit();
              }, icon: Icons.close),
            ],
          ),
        for (final (i, e) in entries.indexed)
          InkWell(
            onTap: () => edit(i),
            child: Row(
              children: [
                Checkbox(
                  value: true,
                  activeColor: ink,
                  checkColor: bg,
                  onChanged: (_) {
                    disabled.add(<String, dynamic>{
                      'index': i,
                      'key': e.key,
                      'value': e.value,
                      if (!header) 'part': parts.removeAt(i),
                    });
                    entries.removeAt(i);
                    commit();
                  },
                ),
                Expanded(child: txt(e.key)),
                Expanded(
                  flex: 2,
                  child: txt(secret(e.key) ? '••••••' : e.value),
                ),
                btn('', () {
                  entries.removeAt(i);
                  if (!header) parts.removeAt(i);
                  commit();
                }, icon: Icons.close),
              ],
            ),
          ),
        btn(
          header ? '添加请求头' : '添加参数',
          () => edit(),
          icon: Icons.add,
          color: blue,
        ),
      ],
    );
  }

  Widget eventRows(J r, String raw) {
    final feed = feeds[r] ??= EventFeed();
    feed.append(raw);
    return Inspector(this, feed.rows, key: ObjectKey(feed));
  }

  Widget response(J r) {
    final s = r['status'] ?? 0;
    final raw = r['response'] ?? '';
    final events = responseTab == 3 && page != '抓包' && r['stream'] == true;
    final text = events
        ? raw
        : responseTab == 3
        ? pretty(r['headers'])
        : responseTab == 4
        ? pretty(r['body'])
        : responseTab == 1
        ? pretty(r['responseHeaders'] ?? {})
        : responseTab == 2
        ? raw
        : raw.length > 100000
        ? raw
        : pretty(raw);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tools([
          strip(
            [
              '响应体',
              '响应头',
              '原始',
              if (page == '抓包') ...['请求头', '请求体'],
              if (r['stream'] == true && page != '抓包') '事件流',
            ],
            responseTab,
            (i) {
              responseTab = i;
              refresh();
            },
          ),
          if (s != 0)
            txt(
              '  $s   ${r['ms']} ms   ${r['size']} B',
              color: s >= 400 ? Colors.red : green,
            ),
          btn('', () => copy(text), icon: Icons.copy_outlined, tip: '复制'),
        ]),
        Expanded(
          child: events
              ? eventRows(r, raw)
              : raw == '' && responseTab == 0
              ? Center(
                  child: txt(
                    busy
                        ? '等待响应…'
                        : s != 0
                        ? '响应体为空（0 B）'
                        : '发送请求后在这里查看响应',
                    color: muted,
                  ),
                )
              : text.length > 100000
              ? ListView.builder(
                  itemCount: (text.length / 4096).ceil(),
                  itemBuilder: (ctx, i) => SelectableText(
                    text.substring(
                      i * 4096,
                      ((i + 1) * 4096).clamp(0, text.length),
                    ),
                    style: TextStyle(
                      color: ink,
                      fontFamily: 'monospace',
                      fontSize: 13,
                    ),
                  ),
                )
              : SingleChildScrollView(
                  child: Align(
                    alignment: Alignment.topLeft,
                    child: SelectableText.rich(
                      TextSpan(
                        children: [
                          for (final m in RegExp(
                            r'"(?:\\.|[^"\\])*"\s*:|"(?:\\.|[^"\\])*"|[^"]+|"',
                          ).allMatches(text))
                            TextSpan(
                              text: m[0],
                              style: TextStyle(
                                color: m[0]!.startsWith('"')
                                    ? (m[0]!.endsWith(':')
                                          ? Colors.redAccent
                                          : dark
                                          ? Colors.lightBlueAccent
                                          : blue)
                                    : ink,
                              ),
                            ),
                        ],
                      ),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        height: 1.5,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ),
        ),
      ],
    );
  }

  void diff() {
    if (compare.length != 2) {
      notice('请先选择两条历史记录');
      return;
    }
    final a = compare.map((r) => pretty(r['response']).split('\n')).toList();
    final changes = alignLines(a.first, a.last);
    showDialog(
      context: nav.currentContext!,
      builder: (ctx) => Dialog(
        child: SizedBox(
          width: 950,
          height: 600,
          child: Column(
            children: [
              tools([
                txt('响应对比', bold: true),
                btn('关闭', () => Navigator.pop(ctx)),
              ]),
              Expanded(
                child: ListView.builder(
                  itemCount: changes.length,
                  itemBuilder: (_, i) {
                    final row = changes[i];
                    final changed = row.left != row.right;
                    Widget side(String? text, bool old) => Container(
                      color: changed
                          ? (old ? Colors.red : green).withAlpha(35)
                          : null,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      child: SelectableText(
                        (mobile && changed ? (old ? '− ' : '+ ') : '') +
                            (text ?? ''),
                        style: const TextStyle(fontFamily: 'monospace'),
                      ),
                    );
                    if (mobile)
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (row.left != null) side(row.left, true),
                          if (changed && row.right != null)
                            side(row.right, false),
                        ],
                      );
                    return Row(
                      children: [
                        Expanded(child: side(row.left, true)),
                        Expanded(child: side(row.right, false)),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget variableValue(String k, {bool initial = false}) => input(
    initial ? '初始值' : '当前值',
    value: initial
        ? (flags[k]?['initial'] ?? vars[k].toString())
        : vars[k].toString(),
    key: ValueKey((data['env'], k, initial)),
    obscure: masked(data, data['env'], k) && revealed != '${data["env"]}:$k',
    changed: (v) {
      final meta = flags[k] ??= <String, dynamic>{};
      if (initial) {
        meta['initial'] = v;
      } else {
        meta['initial'] ??= vars[k];
        vars[k] = v;
      }
      persist();
    },
  );
  Widget environment() => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      tools([
        txt('环境管理', bold: true, size: 16),
        const SizedBox(width: 20),
        for (final label in ['新建', '重命名'])
          btn(label, () async {
            final n = await ask(label + '环境', '');
            if (n == null || n == '' || envs.containsKey(n)) return;
            if (label == '重命名' && data['variableFlags'] != null)
              data['variableFlags'][n] =
                  data['variableFlags'].remove(data['env']) ?? {};
            envs[n] = label == '新建' ? {} : envs.remove(data['env']);
            data['env'] = n;
            persist();
            refresh();
          }),
        btn('复制环境', () async {
          final name = await ask('新环境名称', '');
          if (name == null ||
              name.trim().isEmpty ||
              envs.containsKey(name.trim()))
            return;
          envs[name.trim()] = {...vars};
          metadata(data, name.trim()).addAll(jsonDecode(jsonEncode(flags)));
          data['env'] = name.trim();
          persist();
          refresh();
        }),
        if (envs.length > 1)
          btn('删除当前环境', () async {
            if (await ask('确认删除环境', data['env'], confirm: true) == null) return;
            envs.remove(data['env']);
            data['variableFlags']?.remove(data['env']);
            data['env'] = envs.keys.first;
            persist();
            refresh();
          }, color: Colors.red),
      ]),
      strip(
        envs.keys.cast<String>().toList(),
        envs.keys.toList().indexOf(data['env']),
        (i) {
          data['env'] = envs.keys.elementAt(i);
          revealed = null;
          persist();
          refresh();
        },
      ),
      const SizedBox(height: 12),
      Row(
        children: [
          if (!mobile) ...[
            txt('变量列表 · ${vars.length}', bold: true),
            const Spacer(),
          ],
          Flexible(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 240),
              child: box(
                input(
                  '搜索变量',
                  value: filter,
                  changed: (s) {
                    filter = s;
                    refresh();
                  },
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
          btn(
            '添加变量',
            () async {
              final k = await ask('变量名称', '');
              if (k == null || k == '') return;
              if (vars.containsKey(k)) {
                notice('变量已存在');
                return;
              }
              vars[k] = '';
              metadata(data, data['env'])[k] = <String, dynamic>{'initial': ''};
              persist();
              refresh();
            },
            icon: Icons.add,
            fill: blue,
          ),
        ],
      ),
      const SizedBox(height: 12),
      if (!mobile)
        Container(
          color: panel,
          height: 34,
          child: Row(
            children: [
              Expanded(child: txt('变量名', color: muted)),
              Expanded(flex: 2, child: txt('  初始值', color: muted)),
              Expanded(flex: 2, child: txt('  当前值', color: muted)),
              SizedBox(
                width: 188,
                child: txt('保密    启用          操作', color: muted),
              ),
            ],
          ),
        ),
      for (final k in vars.keys.where(
        (k) => k.toString().toLowerCase().contains(filter.toLowerCase()),
      ))
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final n = (await ask('重命名变量', k))?.trim();
                      if (n == null || n == '' || n == k) return;
                      if (vars.containsKey(n)) {
                        notice('变量已存在');
                        return;
                      }
                      flags[n] = <String, dynamic>{
                        ...?flags.remove(k) as Map?,
                        if (secret(k)) 'private': true,
                      };
                      vars[n] = vars.remove(k);
                      revealed = null;
                      persist();
                      refresh();
                    },
                    child: txt(k),
                  ),
                ),
                if (!mobile) ...[
                  Expanded(flex: 2, child: variableValue(k, initial: true)),
                  Expanded(flex: 2, child: variableValue(k)),
                ],
                btn(
                  '',
                  () {
                    final f = flags[k] ??= <String, dynamic>{};
                    if (secret(k)) {
                      notice('敏感变量默认保密');
                      return;
                    }
                    f['private'] = f['private'] != true;
                    revealed = null;
                    refresh();
                    persist();
                  },
                  icon: masked(data, data['env'], k)
                      ? Icons.lock_outline
                      : Icons.lock_open,
                  tip: '保密变量',
                ),
                Checkbox(
                  value: flags[k]?['disabled'] != true,
                  onChanged: (v) {
                    (flags[k] ??= <String, dynamic>{})['disabled'] = v != true;
                    persist();
                    refresh();
                  },
                ),
                if (masked(data, data['env'], k))
                  btn(
                    '',
                    () {
                      final key = '${data['env']}:$k';
                      revealed = revealed == key ? null : key;
                      refresh();
                    },
                    icon: revealed == '${data['env']}:$k'
                        ? Icons.visibility_off
                        : Icons.visibility,
                    tip: '显示或隐藏',
                  ),
                btn(
                  '',
                  () => copy(vars[k].toString()),
                  icon: Icons.copy,
                  tip: '复制变量',
                ),
                btn('', () {
                  vars.remove(k);
                  flags.remove(k);
                  refresh();
                  persist();
                }, icon: Icons.delete_outline),
              ],
            ),
            if (mobile) ...[
              Row(
                children: [
                  txt('初始值', color: muted),
                  Expanded(child: variableValue(k, initial: true)),
                ],
              ),
              Row(
                children: [
                  txt('当前值', color: muted),
                  Expanded(child: variableValue(k)),
                ],
              ),
            ],
            Divider(height: 1, color: line),
          ],
        ),
    ],
  );
  Widget proxyControl() {
    String info;
    bool valid = true;
    try {
      final address = checkedProxy(cfg['proxy'] ?? '');
      domains(cfg['noProxy'] ?? defaultBypass, wildcard: true);
      info = activeProxy(cfg) == '' ? '当前直连' : 'HTTP · ' + address;
    } on FormatException catch (e) {
      valid = false;
      info = e.message;
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            txt('启用上游代理', bold: true),
            const Spacer(),
            Switch(
              value: cfg['proxyEnabled'] != false,
              onChanged: (v) {
                cfg['proxyEnabled'] = v;
                persist();
                refresh();
              },
            ),
          ],
        ),
        setting('HTTP 代理', 'proxy', 'host:port，留空直连'),
        setting('绕过代理', 'noProxy', 'localhost,127.0.0.1,*.internal.com'),
        txt(info, color: valid ? muted : orange, lines: 3),
      ],
    );
  }

  Widget setting(String label, String k, String hint) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        SizedBox(width: mobile ? 70 : 100, child: txt(label)),
        Expanded(
          child: box(
            input(
              hint,
              key: ValueKey(
                '$k${cfg['provider']}${k == 'key'
                    ? cfg['endpoint']
                    : k == 'model'
                    ? modelRevision
                    : ''}',
              ),
              value: k == 'key' ? keyValue : cfg[k] ?? '',
              obscure: k == 'key',
              changed: (v) {
                if (k == 'key') {
                  keyValue = v;
                } else {
                  if (k == 'endpoint' && keyValue.isNotEmpty) {
                    keyValue = '';
                    refresh();
                  }
                  cfg[k] = v.trim();
                  if (k == 'proxy' || k == 'noProxy') refresh();
                  if (k == 'endpoint') refresh();
                  persist();
                }
              },
            ),
          ),
        ),
        if (k == 'model')
          btn(
            mobile ? '获取' : '获取模型',
            chooseModel,
            icon: Icons.expand_more,
            color: blue,
            tip: '获取模型列表',
          ),
      ],
    ),
  );
  Widget appearance(String mode) {
    final follows = mode == '跟随系统';
    final selected = cfg['systemTheme'] == true
        ? follows
        : mode == (dark ? '深色' : '浅色');
    final dim = mode == '深色' || follows && dark;
    final base = dim ? const Color(0xff202225) : Colors.white;
    final shade = dim ? Colors.white12 : Colors.black12;
    return InkWell(
      onTap: () {
        cfg['systemTheme'] = follows;
        if (!follows) cfg['dark'] = dim;
        persist();
        refresh();
      },
      child: Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Column(
          children: [
            Container(
              width: 108,
              height: 66,
              padding: const EdgeInsets.all(5),
              decoration: BoxDecoration(
                color: base,
                border: Border.all(
                  color: selected ? orange : line,
                  width: selected ? 2 : 1,
                ),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                children: [
                  Row(
                    children: [
                      for (final c in [Colors.red, Colors.amber, green])
                        Icon(Icons.circle, color: c, size: 4),
                      const Spacer(),
                      Container(color: shade, width: 42, height: 3),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Expanded(
                    child: Row(
                      children: [
                        Container(width: 17, color: shade),
                        const SizedBox(width: 5),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Container(height: 7, color: shade),
                                  ),
                                  Container(width: 12, height: 7, color: blue),
                                ],
                              ),
                              for (final n in [0.85, 0.62, 0.91])
                                Padding(
                                  padding: const EdgeInsets.only(top: 5),
                                  child: FractionallySizedBox(
                                    widthFactor: n,
                                    child: Container(height: 3, color: shade),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        if (follows)
                          Container(
                            width: 18,
                            color: dim ? Colors.white70 : Colors.black87,
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            txt(mode, color: selected ? orange : muted),
          ],
        ),
      ),
    );
  }

  Widget settings() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      strip(['通用', 'AI 服务', '数据管理', '网络与证书'], section, (i) {
        section = i;
        refresh();
      }),
      Expanded(
        child: ListView(
          padding: const EdgeInsets.all(18),
          children: [
            if (section == 0) ...[
              txt('外观', bold: true),
              tools([
                for (final mode in ['浅色', '深色', '跟随系统']) appearance(mode),
              ]),
              tools([
                txt('界面字号'),
                for (final e in {
                  '小': 0.94,
                  '标准': 1.0,
                  '大': 1.1,
                  if (![null, 0.94, 1.0, 1.1].contains(cfg['fontScale']))
                    '${(cfg['fontScale'] * 13).round()} px':
                        cfg['fontScale'] as double,
                }.entries)
                  btn(e.key, () {
                    cfg['fontScale'] = e.value;
                    persist();
                    refresh();
                  }, active: (cfg['fontScale'] ?? 1.0) == e.value),
              ]),
              Divider(color: line),
              txt('快捷键', bold: true),
              for (final e in {
                '新建请求': 'Ctrl N',
                '保存请求': 'Ctrl S',
                '集合': 'Ctrl K',
                '生成或发送': 'Ctrl Enter',
              }.entries)
                ListTile(
                  title: txt(e.key),
                  trailing: txt(e.value, color: muted),
                ),
            ],
            if (section == 1) ...[
              tools([
                pick(
                  cfg['provider'],
                  ['Responses', 'OpenAI 兼容', 'Claude', 'Ollama'],
                  (v) {
                    cfg['provider'] = v;
                    cfg['endpoint'] = switch (v) {
                      'Responses' => 'https://api.openai.com/v1/responses',
                      'Claude' => 'https://api.anthropic.com/v1/messages',
                      'Ollama' => 'http://localhost:11434/v1/chat/completions',
                      _ => 'https://api.openai.com/v1/chat/completions',
                    };
                    keyValue = '';
                    persist();
                    refresh();
                  },
                ),
              ]),
              setting('完整接口地址', 'endpoint', 'https://…'),
              if (cfg['provider'] == 'Responses')
                txt('可填服务根地址、/v1 或完整 /v1/responses。', lines: 3, color: muted),
              if ((cfg['endpoint'] ?? '').toString().startsWith('http://'))
                txt('HTTP 会明文传输密钥与指令，请仅在可信网络中使用。', lines: 3, color: orange),
              setting('模型', 'model', '模型 ID'),
              setting('API Key', 'key', '仅保留在本次运行中'),
              Align(
                alignment: Alignment.centerLeft,
                child: btn(
                  '测试连接',
                  () => guard(() async {
                    if (cfg['model'] == '') throw Exception('请填写模型名称');
                    await plan('请只返回一项 reply，text 为 OK', cfg, keyValue, {});
                    notice('模型连接成功');
                  }),
                  icon: Icons.bolt_outlined,
                  color: blue,
                ),
              ),
              for (final label in [
                '浏览器抓包',
                '生成与编辑',
                '管理集合',
                '管理环境',
                '发送请求',
                '删除请求',
                '删除环境与变量',
                '文件操作',
                '修改网络设置',
              ])
                SwitchListTile(
                  title: txt(label),
                  value: allowed(cfg, label),
                  onChanged: (v) {
                    cfg[label] = v;
                    persist();
                    refresh();
                  },
                ),

              txt(
                '指令、请求路径、集合中的请求名和环境名会发给模型。发送和修改操作需确认。',
                lines: 5,
                color: muted,
              ),
            ],
            if (section == 2) ...backupWidgets(),
            if (section == 3) ...[
              proxyControl(),
              tools([
                btn(
                  '检查路由',
                  () => guard(() async {
                    final url = await ask('测试网址（仅检查路由）', target.text);
                    if (url != null)
                      notice(
                        routing(activeProxy(cfg), activeBypass(cfg))(
                          Uri.parse(url),
                        ),
                      );
                  }),
                  color: blue,
                ),
              ]),
              const Divider(height: 28),
              txt('证书管理', size: 16),
              const SizedBox(height: 8),
              txt(
                '仅对指定主机的 HTTPS 请求和 SSE 生效。保留域名与有效期校验，退出应用后移除。',
                color: muted,
                lines: 5,
              ),
              const SizedBox(height: 10),
              txt(
                trust == null ? '使用系统信任库' : '已添加 · ${trust!.host}',
                color: trust == null ? muted : green,
              ),
              if (trust != null)
                SelectableText('SHA-256  ${trust!.fingerprint}'),
              tools([
                btn(
                  trust == null ? '导入 PEM 证书' : '更换证书',
                  () => guard(() async {
                    final host = await ask(
                      '信任证书的主机名',
                      trust?.host ?? 'localhost',
                    );
                    if (host == null) return;
                    final f = await openFile();
                    if (f == null) return;
                    if (await f.length() > 100000)
                      throw FormatException('请选择单张 PEM 证书');
                    final next = await HostTrust.parse(
                      host,
                      await f.readAsString(),
                    );
                    if (await ask(
                          '确认信任 · ${next.host}',
                          '请核对 SHA-256 指纹\n${next.fingerprint}',
                          confirm: true,
                        ) ==
                        null)
                      return;
                    trust = next;
                    refresh();
                  }),
                  color: blue,
                ),
                if (trust != null) ...[
                  btn(
                    '导出 PEM',
                    () => guard(() async {
                      await exportDocument('polar-trust.pem', trust!.pem);
                    }),
                  ),
                  btn('移除信任', () {
                    trust = null;
                    refresh();
                  }, color: orange),
                ],
              ]),
              const Divider(height: 28),
              setting('浏览器路径', 'browser', '默认 Google Chrome'),
              txt('独立 Chrome 会话使用浏览器自身的证书信任，无需安装根证书。', lines: 4, color: muted),
            ],
          ],
        ),
      ),
    ],
  );
  Future<void> startCapture({bool browserOnly = false}) async {
    if (capture != null) throw Exception('已有抓包会话');
    final proxy = proxyMode && !browserOnly;
    if (!proxy && (Platform.isAndroid || Platform.isIOS))
      throw Exception('请在桌面端启动独立 Chrome');
    final CaptureSession session = proxy ? ForwardSession() : BrowserSession();
    captureDetail = false;
    capture = session;
    captureMethod = '全部';
    captureStatus = '状态';
    go('抓包');
    void update(J row) {
      if (!identical(capture, session) || session.paused) return;
      if (!traffic.contains(row)) {
        traffic.insert(0, row);
        if (traffic.length > 150) traffic.removeLast();
      }
      if (!captureDetail &&
          (selected.isEmpty ||
              !traffic.contains(selected) ||
              row['type'] == 'Fetch' && selected['type'] == 'Document'))
        selected = row;
      refresh();
    }

    try {
      if (session is ForwardSession) {
        final port = int.tryParse(proxyPort.text);
        if (port == null || port < 1 || port > 65535)
          throw FormatException('请输入 1–65535 的端口号');
        await session.start(port, domains(hosts.text).toSet(), update);
      } else {
        await (session as BrowserSession).start(
          target.text.trim(),
          update,
          () {
            if (identical(capture, session)) {
              capture = null;
              session.stop();
              refresh();
            }
          },
          binary: cfg['browser'] ?? '',
          proxy: activeProxy(cfg),
          bypass: activeBypass(cfg),
          extraHosts: browserOnly ? '' : hosts.text,
        );
      }
      refresh();
    } catch (_) {
      if (identical(capture, session)) capture = null;
      await session.stop();
      refresh();
      rethrow;
    }
  }

  bool matchesTraffic(J row) {
    final code = row['status'] ?? 0;
    return (captureMethod == '全部' || row['method'] == captureMethod) &&
        (captureStatus == '状态' ||
            captureStatus == '失败' && code == 0 ||
            captureStatus == '${code ~/ 100}xx') &&
        '${row['method']} ${row['url']} $code'.toLowerCase().contains(
          filter.toLowerCase(),
        );
  }

  Widget capturePage() {
    final c = capture;
    if (mobile && captureDetail && selected.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          tools([
            btn('列表', () {
              captureDetail = false;
              responseTab = 0;
              refresh();
            }, icon: Icons.arrow_back),
            if (selected['method'] != 'CONNECT') ...[
              btn('转为请求', () => open(draft(selected)), fill: blue),
              btn('代码', () => openCode(selected), icon: Icons.code),
              btn('复制 cURL', () => copy(asCurl(selected))),
            ],
          ]),
          txt("${selected['method']}  ${selected['url']}", lines: 3),
          Expanded(child: response(selected)),
        ],
      );
    }
    if (c == null && traffic.isEmpty)
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          txt('浏览器抓包', size: 17, bold: true),
          const SizedBox(height: 18),
          if (!Platform.isAndroid && !Platform.isIOS)
            tools([
              for (final mode in [false, true])
                btn(mode ? '本机 HTTP 代理' : '独立浏览器', () {
                  proxyMode = mode;
                  refresh();
                }, active: proxyMode == mode),
            ]),
          const SizedBox(height: 10),
          if (!proxyMode && Platform.isMacOS)
            txt(
              '若系统沙盒不允许启动独立 Chrome，请改用本机 HTTP 代理或导入 HAR。',
              color: muted,
              lines: 4,
            ),
          if (!proxyMode)
            box(input('https://', controller: target))
          else ...[
            txt(
              '在本机测试客户端配置 HTTP 代理 127.0.0.1，端口如下。仅转发允许的主机，HTTPS 隧道不解密。',
              lines: 5,
            ),
            box(input('端口', controller: proxyPort)),
          ],
          const SizedBox(height: 12),
          txt(proxyMode ? '允许的目标主机（必填）' : '额外允许的主机（可选，默认仅起始主机）', lines: 2),
          box(input('api.example.org,static.example.org', controller: hosts)),
          tools([btn('导入 HAR', () => go('导入'), color: blue)]),
          const SizedBox(height: 12),
          txt(
            '请仅调试已获授权的站点。请求和响应正文可能包含敏感信息。关闭抓包后可清空记录。',
            lines: 5,
            color: muted,
          ),
          const SizedBox(height: 16),
          Align(
            alignment: Alignment.centerLeft,
            child: btn(
              proxyMode ? '启动代理' : '启动浏览器',
              () => guard(startCapture),
              fill: blue,
              icon: Icons.play_arrow_outlined,
            ),
          ),
        ],
      );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        tools([
          txt(
            c == null
                ? '已停止'
                : c.paused
                ? '已暂停'
                : c is ForwardSession
                ? '127.0.0.1:${c.port}'
                : '抓包中 · ${traffic.length}',
            color: green,
          ),
          if (c is ForwardSession)
            btn(
              '',
              () => copy('127.0.0.1:${c.port}'),
              icon: Icons.copy,
              tip: '复制代理地址',
            ),
          if (c != null && c.ignored.isNotEmpty)
            btn(
              '已忽略 ${c.ignored.length} 个主机',
              () => ask('未记录的主机', c.ignored.join('\n'), confirm: true),
            ),
          if (c != null) ...[
            btn(c.paused ? '继续' : '暂停', () {
              c.paused = !c.paused;
              refresh();
            }),
            btn('停止', () {
              capture = null;
              c.stop();
              refresh();
            }),
          ],
          btn('复制 HAR', () => copy(har(traffic))),
          btn(
            '导出 HAR',
            () => guard(() async {
              await exportDocument('polar.har', har(traffic));
            }),
          ),
          if (c == null)
            btn('新会话', () async {
              if (await ask('开始新会话', '清空当前抓包记录并返回配置？', confirm: true) != null) {
                traffic.clear();
                selected = {};
                captureDetail = false;
                refresh();
              }
            }),
          btn('清空', () {
            c?.clear();
            traffic.clear();
            selected = {};
            captureDetail = false;
            refresh();
          }),
        ]),
        tools([
          pick(captureMethod, ['全部', ...verbs, 'CONNECT'], (v) {
            captureMethod = v;
            refresh();
          }),
          pick(captureStatus, ['状态', '2xx', '3xx', '4xx', '5xx', '失败'], (v) {
            captureStatus = v;
            refresh();
          }),
          SizedBox(
            width: 160,
            child: input(
              '过滤路径',
              changed: (s) {
                filter = s;
                refresh();
              },
            ),
          ),
        ]),
        Expanded(
          child: table(traffic.where(matchesTraffic).toList(), cap: true),
        ),
        if (!mobile && selected.isNotEmpty) ...[
          tools([
            if (selected['method'] != 'CONNECT')
              btn('转为请求', () => open(draft(selected)), fill: blue),
            if (selected['method'] != 'CONNECT')
              btn('代码', () => openCode(selected), icon: Icons.code),
            btn('复制 cURL', () => copy(asCurl(selected))),
            txt(selected['url']),
          ]),
          Expanded(child: response(selected)),
        ],
      ],
    );
  }

  void logSocket(dynamic text, {String event = '连接'}) {
    if (!mounted) return;
    final binary = text is List<int>;
    final value = binary ? base64Encode(text) : text.toString();
    socketRows.add({
      'event': event,
      'time': nowStamp(),
      'id': '',
      'data': value,
      'binary': binary,
    });
    int total = 0;
    for (int i = socketRows.length - 1; i >= 0; i--) {
      total += (socketRows[i]['data'] as String).length;
      if (total > 2000000 || socketRows.length - i > 500) {
        socketRows.removeRange(0, i + 1);
        break;
      }
    }
    refresh();
  }

  Future<void> toggleSocket() async {
    if (wsStarting) return;
    if (ws != null) {
      await ws!.close();
      return;
    }
    final url = expand(wsUrl.text.trim(), activeVars);
    final uri = Uri.parse(url);
    if (!['ws', 'wss'].contains(uri.scheme) || uri.host.isEmpty)
      throw FormatException('请填写有效的 ws:// 或 wss:// 地址');
    final route = routing(activeProxy(cfg), activeBypass(cfg));
    final client = HttpClient()..findProxy = route;
    wsClient = client;
    wsStarting = true;
    refresh();
    try {
      final live = await WebSocket.connect(
        url,
        customClient: client,
      ).timeout(const Duration(seconds: 15));
      if (!mounted) {
        await live.close();
        client.close(force: true);
        return;
      }
      ws = live;
      logSocket('已连接 ' + uri.host);
      live.listen(
        (s) => logSocket(s, event: '接收'),
        onError: (e) => logSocket('错误 $e'),
        onDone: () {
          client.close(force: true);
          if (identical(ws, live)) {
            ws = null;
            wsClient = null;
            logSocket('连接已关闭');
          }
        },
      );
    } catch (_) {
      client.close(force: true);
      wsClient = null;
      rethrow;
    } finally {
      wsStarting = false;
      refresh();
    }
  }

  Widget socketPage() => Padding(
    padding: const EdgeInsets.all(12),
    child: Column(
      children: [
        Row(
          children: [
            Expanded(
              child: box(
                input(
                  'wss://',
                  controller: wsUrl,
                  submit: (_) => guard(toggleSocket),
                ),
              ),
            ),
            btn(
              wsStarting
                  ? '连接中'
                  : ws == null
                  ? '连接'
                  : '断开',
              () => guard(toggleSocket),
              fill: blue,
            ),
          ],
        ),
        tools([
          txt(ws == null ? '未连接' : '已连接', color: ws == null ? muted : green),
          btn('复制日志', () => copy(pretty(socketRows))),
          btn('清空', () {
            socketRows = [];
            refresh();
          }),
        ]),
        Expanded(
          child: Inspector(
            this,
            socketRows,
            key: ObjectKey(socketRows),
            socket: true,
          ),
        ),
        tools([
          txt('发送消息', bold: true),
          pick(wsFormat, ['Text', 'JSON'], (v) {
            wsFormat = v;
            refresh();
          }),
          if (wsFormat == 'JSON') ...[
            btn(
              '格式化',
              () => guard(() async {
                message.text = pretty(jsonDecode(message.text));
              }),
            ),
            btn('压缩发送', () {
              compactJson = !compactJson;
              refresh();
            }, active: compactJson),
          ],
        ]),
        Row(
          children: [
            Expanded(child: box(input('发送消息', controller: message, lines: 2))),
            btn('发送', () {
              if (ws == null) {
                notice('请先连接');
                return;
              }
              var s = expand(message.text, activeVars);
              if (wsFormat == 'JSON') {
                try {
                  final obj = jsonDecode(s);
                  if (compactJson) s = jsonEncode(obj);
                } catch (_) {
                  notice('JSON 格式错误');
                  return;
                }
              }
              ws!.add(s);
              logSocket(s, event: '发送');
              message.clear();
            }, fill: blue),
          ],
        ),
      ],
    ),
  );
}
