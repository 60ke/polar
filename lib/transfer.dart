part of 'main.dart';

extension Transfer on Desk {
  Future<String?> readDocument() async {
    final f = await openFile();
    if (f == null) return null;
    if (await f.length() > maxArchive) throw FormatException('文件不能超过 16 MB');
    try {
      final content = await f.readAsBytes();
      if (content.length > maxArchive) throw Exception('文件不能超过 16 MB');
      return utf8.decode(content);
    } on FormatException {
      throw FormatException('请选择 UTF-8 编码的文本文件');
    }
  }

  Future<bool> exportDocument(String name, String content) async {
    String path;
    if (Platform.isAndroid) {
      final ok = await const MethodChannel('dev.polar/export')
          .invokeMethod<bool>('save', {
            'name': name,
            'bytes': utf8.encode(content),
          });
      if (ok == true) notice('文件已保存');
      return ok == true;
    }
    if (Platform.isIOS) {
      final dir = await getApplicationDocumentsDirectory();
      path = '${dir.path}/${DateTime.now().millisecondsSinceEpoch}-$name';
    } else {
      final loc = await getSaveLocation(suggestedName: name);
      if (loc == null) return false;
      path = loc.path;
    }
    if (path == widget.file?.path) throw FormatException('不能覆盖当前数据库');
    await File(path).writeAsString(content, flush: true);
    notice('已保存到 $path');
    return true;
  }

  Future<bool> transfer({
    required bool restore,
    required bool cloud,
    bool reviewed = false,
  }) async {
    if (transferring || busy || (thinking && !reviewed)) return false;
    transferring = true;
    refresh();
    try {
      final repo = cfg['repo'] ?? '';
      String? raw;
      if (restore) {
        raw = cloud
            ? await RepositoryBackup(
                repo,
                githubToken,
                http: HttpClient()
                  ..findProxy = routing(activeProxy(cfg), activeBypass(cfg)),
              ).sync()
            : await readDocument();
        if (raw == null) return false;
      }
      final pass = await ask('备份密码 · 至少 10 位', '', password: true);
      if (pass == null) return false;
      if (restore) {
        final recovered = validateArchive(await unseal(raw!, pass));
        final summary = [
          if (recovered.containsKey('saved'))
            '集合内请求 ${recovered['saved'].length} 条',
          if (recovered.containsKey('envs')) '环境 ${recovered['envs'].length} 个',
          if (recovered.containsKey('history'))
            '历史 ${recovered['history'].length} 条',
          if (recovered.containsKey('dark')) '外观',
        ].join('、');
        if (await ask(
              '替换以下本地数据？',
              '$summary\n备份中未包含的分类保持不变。已脱敏的变量需要重新填写。',
              confirm: true,
            ) ==
            null)
          return false;
        if (busy || (thinking && !reviewed)) throw Exception('请等待当前操作结束');
        final next = {...data, ...recovered};
        if (next.containsKey('dark')) {
          final flag = next.remove('dark');
          next['config'] = {...cfg, 'systemTheme': false, 'dark': flag};
        }
        final f = widget.file;
        if (f != null) {
          final tmp = File('${f.path}.restore');
          tmp.writeAsStringSync(jsonEncode(next), flush: true);
          tmp.renameSync(f.path);
        }
        data = next;
        compare.clear();
        undo = null;
        persist();
        notice('恢复完成');
      } else {
        if (scope.isEmpty) throw Exception('请选择备份范围');
        if (await ask('确认备份密码', '', password: true) != pass)
          throw FormatException('两次密码不一致');
        if (cloud &&
            await ask(
                  '上传加密备份到 GitHub？',
                  '$repo / polar-backup.json\n会更新私有仓库的默认分支，旧版本会保留在提交历史中。',
                  confirm: true,
                ) ==
                null)
          return false;
        final payload = await seal(
          archiveData(data, scope, redact: redact),
          pass,
        );
        if (cloud) {
          await RepositoryBackup(
            repo,
            githubToken,
            http: HttpClient()
              ..findProxy = routing(activeProxy(cfg), activeBypass(cfg)),
          ).sync(upload: payload);
          notice('私有仓库备份完成');
        } else {
          return await exportDocument('polar-backup.json', payload);
        }
      }
      return true;
    } finally {
      transferring = false;
      refresh();
    }
  }

  List<Widget> backupWidgets() => [
    txt('本地数据与恢复', bold: true, size: 16),
    const SizedBox(height: 8),
    txt('AES-256-GCM 加密。密码仅在本次操作使用，丢失后无法找回。', color: muted, lines: 4),
    tools([
      for (final label in ['导出本地备份', '从文件恢复'])
        btn(
          label,
          () => guard(() => transfer(restore: label == '从文件恢复', cloud: false)),
          icon: label.startsWith('导') ? Icons.download_outlined : Icons.restore,
        ),
    ]),
    Divider(color: line),
    txt('GitHub 备份', bold: true, size: 15),
    setting('私有仓库', 'repo', 'owner/repo'),
    box(
      input(
        '访问令牌 · 仅本次会话，需 Contents 读写权限',
        obscure: true,
        controller: githubKey,
      ),
    ),
    tools([
      btn(
        '备份至 GitHub',
        () => guard(() => transfer(restore: false, cloud: true)),
        icon: Icons.cloud_upload_outlined,
      ),
      btn(
        '从 GitHub 恢复',
        () => guard(() => transfer(restore: true, cloud: true)),
        icon: Icons.cloud_download_outlined,
      ),
    ]),
    Divider(color: line),
    txt('备份范围', bold: true),
    Wrap(
      children: [
        for (final k in ['集合', '环境', '历史', '外观'])
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Checkbox(
                value: scope.contains(k),
                onChanged: (v) {
                  if (v == true) {
                    scope.add(k);
                  } else {
                    scope.remove(k);
                  }
                  refresh();
                },
              ),
              txt(k),
            ],
          ),
      ],
    ),
    redactToggle(),
    txt('模型密钥、浏览器路径和代理配置不会备份。正文、路径和自定义字段仍可能包含敏感信息。', lines: 5, color: muted),
    if (transferring) const LinearProgressIndicator(),
    tools([btn('导入与导出', () => go('导入'), color: blue)]),
  ];
  String get githubToken => githubKey.text.trim();
  Widget redactToggle() => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: txt('隐藏敏感请求头、查询参数和环境变量', lines: 3),
    value: redact,
    onChanged: (v) {
      redact = v;
      refresh();
    },
  );
  Widget importPage() {
    final options = ['全部集合', ...saved.map((e) => e['group'] as String).toSet()];
    if (!options.contains(exportGroup)) exportGroup = options.first;
    final rows = [
      for (final r in saved)
        if (exportGroup == options.first || r['group'] == exportGroup)
          redact ? stripped(r) : r,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        strip(['粘贴文本', '文件导入', '导出'], section, (i) {
          section = i;
          refresh();
        }),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(15),
            children: [
              if (section == 2) ...[
                tools([
                  pick(exportGroup, options, (v) {
                    exportGroup = v;
                    refresh();
                  }),
                  txt('${rows.length} 个请求'),
                ]),
                redactToggle(),
                txt('请求正文和路径可能包含敏感信息，分享前请检查。', lines: 4, color: muted),
                tools([
                  btn(
                    '保存 JSON',
                    () => guard(
                      () => exportDocument(
                        'polar-requests.json',
                        pretty(rows),
                      ).then((_) {}),
                    ),
                    fill: blue,
                  ),
                  btn('复制 JSON', () => copy(pretty(rows))),
                  btn(
                    '复制 cURL',
                    () => copy(rows.map((r) => asCurl(r)).join('\n')),
                  ),
                  btn(
                    '保存 HAR',
                    () => guard(() async {
                      await exportDocument('polar.har', har(rows.cast<J>()));
                    }),
                  ),
                ]),
                SelectableText(
                  pretty(rows),
                  style: TextStyle(
                    fontFamily: 'monospace',
                    color: ink,
                    fontSize: 13,
                  ),
                ),
              ] else ...[
                if (section == 1)
                  tools([
                    btn(
                      '选择文件',
                      () => guard(() async {
                        final text = await readDocument();
                        if (text == null) return;
                        importText.text = text;
                        previewRows = [];
                        refresh();
                        parseImport();
                      }),
                      icon: Icons.folder_open,
                    ),
                  ]),
                box(
                  input(
                    'cURL、URL、Polar、Postman、HAR 或 OpenAPI JSON / YAML',
                    controller: importText,
                    lines: 5,
                    changed: (_) {
                      previewRows = [];
                      refresh();
                    },
                  ),
                ),
                tools([
                  btn(
                    '解析并预览',
                    () => guard(() async {
                      parseImport();
                    }),
                    fill: blue,
                  ),
                  btn('清空', () {
                    importText.clear();
                    previewRows = [];
                    refresh();
                  }),
                ]),
                if (previewRows.isNotEmpty) ...[
                  Divider(color: line),
                  txt('解析结果 · ${previewRows.length} 个请求', bold: true),
                  if (saved.isNotEmpty)
                    tools([
                      pick(
                        '选择已有集合',
                        saved.map((r) => r['group'] as String).toSet(),
                        (v) {
                          destination.text = v;
                          refresh();
                        },
                      ),
                    ]),
                  box(input('目标集合 · 留空保留原分组', controller: destination)),
                  tools([
                    btn('导入集合', () {
                      final group = destination.text.trim();
                      final entries = uniqueImports(saved, [
                        for (final r in previewRows)
                          {...r, if (group.isNotEmpty) 'group': group},
                      ]);
                      saved.addAll(entries);
                      persist();
                      previewRows = [];
                      importText.clear();
                      destination.clear();
                      go('集合');
                      notice('已导入 ${entries.length} 个请求，重名项自动编号');
                    }, fill: blue),
                    if (previewRows.length == 1)
                      btn('打开请求', () => open(previewRows.single)),
                  ]),
                  for (final r in previewRows.take(100))
                    ExpansionTile(
                      title: txt("${r['method']}   ${stripped(r)['url']}"),
                      subtitle: txt(r['name'], color: muted),
                      children: [
                        SelectableText(
                          pretty({
                            '查询参数': queryParts(stripped(r)['url']),
                            '请求头': stripped(r)['headers'],
                            '请求体': kind(r),
                            if (r['fields'] != null)
                              '表单字段': stripped(r)['fields'],
                          }),
                        ),
                        btn('打开请求', () => open(r)),
                      ],
                    ),
                  if (previewRows.length > 100) txt('仅预览前 100 条，导入包含全部解析结果。'),
                ],
              ],
            ],
          ),
        ),
      ],
    );
  }

  void parseImport() {
    previewRows = importRequests(importText.text.trim());
    refresh();
  }
}
