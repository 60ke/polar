import 'bodies.dart';
import 'dart:convert';
import 'core.dart';

const labels = {
  'privateVar': '切换变量保密状态',
  'setFont': '修改字号',
  'setProxy': '设置上游代理',
  'generateCode': '生成代码',
  'moveRequest': '移动或重命名请求',
  'duplicateRequest': '复制请求',
  'runGroup': '运行集合',
  'connectSocket': '连接 WebSocket',
  'sendSocket': '发送 WebSocket 消息',
  'disconnectSocket': '断开 WebSocket',
  'startProxy': '启动本机代理',
  'selectStream': '查看事件流',
  'renameVar': '重命名变量',
  'enableVar': '切换变量状态',
  'cloneEnv': '复制环境',
  'deleteEnv': '删除环境',
  'removeVar': '删除变量',
  'setHeaders': '合并请求头',
  'removeHeader': '移除请求头',
  'removeQuery': '移除查询参数',
  'switchTab': '切换标签页',
  'closeTab': '关闭标签页',
  'openHistory': '打开历史记录',
  'pauseCapture': '暂停或继续抓包',
  'filterCapture': '筛选抓包',
  'exportHar': '导出 HAR',
  'importCurl': '导入 cURL',
  'exportCollection': '导出集合',
  'backup': '本地加密备份',
  'restoreBackup': '从本地恢复',
  'configure': '打开设置分类',
  'prepareSocket': '准备 WebSocket',
  'compare': '对比两次响应',

  'create': '创建请求',
  'update': '更新请求',
  'renameEnv': '重命名环境',
  'renameGroup': '重命名集合',
  'setEnv': '设置环境变量',
  'switchEnv': '切换环境',
  'deleteRequest': '删除请求',
  'select': '打开请求',
  'setQuery': '修改查询参数',
  'favorite': '收藏请求',
  'setTheme': '切换主题',
  'useCapture': '转为请求',
  'startCapture': '启动独立浏览器',
  'stopCapture': '停止浏览器抓包',
  'open': '打开页面',
  'reply': '模型说明',
  'save': '保存到集合',
  'send': '发送请求',
};
const sensitive = {'修改网络设置', '删除环境与变量', '文件操作', '发送请求', '删除请求', '浏览器抓包'};
const external = {
  'generateCode',
  'connectSocket',
  'sendSocket',
  'disconnectSocket',
  'runGroup',
  'startProxy',
  'selectStream',
  'pauseCapture',
  'filterCapture',
  'exportHar',
  'exportCollection',
  'backup',
  'restoreBackup',
  'configure',
  'prepareSocket',
  'compare',
  'send',
  'startCapture',
  'stopCapture',
};
const dependent = {
  'setHeaders',
  'removeHeader',
  'removeQuery',
  'update',
  'setQuery',
  'save',
  'send',
};
const produces = {
  'importCurl',
  'switchTab',
  'closeTab',
  'openHistory',
  'setHeaders',
  'removeHeader',
  'removeQuery',
  'create',
  'update',
  'select',
  'useCapture',
  'setQuery',
};
String permission(String op) => switch (op) {
  'privateVar' => '管理环境',
  'setProxy' => '修改网络设置',
  'connectSocket' || 'sendSocket' || 'disconnectSocket' || 'runGroup' => '发送请求',
  'startProxy' => '浏览器抓包',
  'moveRequest' || 'duplicateRequest' => '管理集合',
  'deleteEnv' || 'removeVar' => '删除环境与变量',
  'renameVar' || 'enableVar' || 'cloneEnv' => '管理环境',
  'exportCollection' || 'backup' || 'restoreBackup' || 'exportHar' => '文件操作',
  'pauseCapture' || 'filterCapture' => '浏览器抓包',

  'startCapture' || 'stopCapture' || 'useCapture' => '浏览器抓包',
  'send' => '发送请求',
  'deleteRequest' => '删除请求',
  'setEnv' || 'renameEnv' || 'switchEnv' => '管理环境',
  'save' || 'renameGroup' || 'favorite' => '管理集合',
  _ => '生成与编辑',
};
bool allowed(J cfg, String category) =>
    cfg[category] ?? !sensitive.contains(category);
List<J> choose(List<J> all, Set<int> selected) {
  final result = <J>[];
  bool shifted = false;
  bool broken = false, missingEnv = false, missingGroup = false;
  for (int i = 0; i < all.length; i++) {
    final op = all[i]['op'];
    if (!selected.contains(i)) {
      if (op == "moveRequest" ||
          op == "duplicateRequest" ||
          op == "renameGroup" ||
          op == "save" ||
          op == "deleteRequest")
        missingGroup = true;
      if (produces.contains(op)) broken = true;
      if (op == 'closeTab' ||
          [
            'create',
            'select',
            'openHistory',
            'importCurl',
            'useCapture',
          ].contains(op)) {
        shifted = true;
      }
      if ([
        'setEnv',
        'switchEnv',
        'renameEnv',
        'cloneEnv',
        'deleteEnv',
        'renameVar',
        'enableVar',
        'privateVar',
        'removeVar',
      ].contains(op))
        missingEnv = true;
      continue;
    }
    if (shifted && ['closeTab', 'switchTab'].contains(op))
      throw FormatException('取消前序操作后标签页编号会变化');
    if (broken && dependent.contains(op) ||
        missingEnv &&
            [
              'send',
              'renameEnv',
              'switchEnv',
              'setEnv',
              'cloneEnv',
              'deleteEnv',
              'renameVar',
              'enableVar',
              'privateVar',
              'removeVar',
            ].contains(op) ||
        missingGroup &&
            [
              'moveRequest',
              'duplicateRequest',
              'renameGroup',
              'create',
              'update',
              'select',
              'deleteRequest',
              'save',
            ].contains(op))
      throw FormatException('请同时选择「${labels[op]}」依赖的前序步骤');
    if (['create', 'select', 'useCapture'].contains(op)) broken = false;
    result.add(all[i]);
  }
  return result;
}

String requiredText(J a, String k) {
  final value = a[k];
  if (value is! String || value.trim().isEmpty)
    throw FormatException('缺少有效字段 $k');
  return value.trim();
}

J snapshotCopy(J src) => jsonDecode(jsonEncode(src));

class Proposed {
  final J state;
  final List<(String, String)> changes = [];
  final List<J> effects = [];
  Proposed(
    J snapshot,
    List<J> actions,
    List<J> traffic,
    J cfg, {
    bool direct = false,
    List history = const [],
  }) : state = snapshotCopy(snapshot) {
    final List tabs = state['tabs'], saved = state['saved'];
    final Map envs = state['envs'];
    J current() {
      if (state['index'] < 0) throw FormatException('请先打开一个请求');
      return tabs[state['index']];
    }

    void show(J r, {bool replace = false}) {
      if (replace) {
        tabs[state['index']] = r;
      } else {
        tabs.add(r);
        state['index'] = tabs.length - 1;
      }
      state['page'] = '编辑';
    }

    J lookup(List pool, J a) {
      final name = requiredText(a, 'name');
      final matches = pool
          .where(
            (e) =>
                e['name'] == name &&
                (a['group'] == null || a['group'] == e['group']),
          )
          .toList();
      if (matches.isEmpty) throw FormatException('未找到请求 $name');
      if (matches.length > 1) throw FormatException('请求 $name 重名，请指定唯一集合与请求名');
      return matches.single;
    }

    for (final a in actions) {
      final op = requiredText(a, 'op');
      if (!labels.containsKey(op)) throw FormatException('不支持的操作 $op');
      if (!(direct && op == 'create') && !allowed(cfg, permission(op)))
        throw FormatException('AI 权限未开启 · ${permission(op)}');
      if (effects.isNotEmpty) throw FormatException('发送或浏览器操作只能单独置于计划最后一步');
      var before = '', after = '';
      switch (op) {
        case 'importCurl':
          final r = curl(requiredText(a, 'text'));
          show(r);
          after = r['url'];
        case 'switchTab':
        case 'closeTab':
          final i = a['index'];
          if (i is! int || i < 0 || i >= tabs.length)
            throw FormatException('无效标签编号');
          after = tabs[i]['name'];
          if (op == 'closeTab') {
            final old = state['index'];
            tabs.removeAt(i);
            state['index'] = old > i
                ? old - 1
                : old == i
                ? tabs.length - 1
                : old;
          } else {
            state['index'] = i;
          }
          state['page'] = state['index'] < 0 ? '新建请求' : '编辑';
        case 'openHistory':
          final i = a['index'];
          if (i is! int || i < 0 || i >= history.length)
            throw FormatException('历史编号无效');
          final r = snapshotCopy(history[i]);
          r.remove('star');
          r.remove('stream');
          for (final k in [
            'status',
            'stream',
            'response',
            'time',
            'size',
            'ms',
            'responseHeaders',
          ]) {
            r.remove(k);
          }
          show(r);
          after = r['url'];
        case 'setHeaders':
        case 'removeHeader':
        case 'removeQuery':
          final r = current();
          if (op == 'removeQuery') {
            final key = requiredText(a, 'key');
            final q = queryParts(r['url']);
            final count = q.length;
            q.removeWhere((e) => queryKey(e) == key);
            if (q.length == count) throw FormatException('参数不存在');
            before = r['url'];
            after = withParts(before, q);
            r['url'] = after;
          } else {
            final headers = r['headers'] as Map;
            r.remove('authMode');
            final vals = op == 'setHeaders'
                ? stringMap(a['values'])
                : {requiredText(a, 'key'): ''};
            for (final key in vals.keys) {
              if (key.contains(RegExp(r'[\s:]')) ||
                  vals[key]!.contains(RegExp(r'[\r\n]')))
                throw FormatException('无效请求头');
              (r['extraHeaders'] as List?)?.removeWhere(
                (x) => x['key'].toLowerCase() == key.toLowerCase(),
              );
              final matches = headers.keys
                  .where((k) => k.toLowerCase() == key.toLowerCase())
                  .toList();
              if (matches.isEmpty && op == 'removeHeader')
                throw FormatException('请求头不存在');
              for (final k in matches) {
                headers.remove(k);
              }
              if (op == 'setHeaders') headers[key] = vals[key];
            }
            after = vals.keys.join(', ');
          }
          for (final key in [
            'status',
            'stream',
            'response',
            'responseHeaders',
            'time',
            'size',
            'ms',
          ]) {
            r.remove(key);
          }
          state['page'] = '编辑';
        case 'cloneEnv':
          before = requiredText(a, 'from');
          after = requiredText(a, 'to');
          if (!envs.containsKey(before) || envs.containsKey(after))
            throw FormatException('环境不存在或名称冲突');
          envs[after] = {...envs[before] as Map};
          metadata(
            state,
            after,
          ).addAll(jsonDecode(jsonEncode(metadata(state, before))));
        case 'privateVar':
        case 'renameVar':
        case 'enableVar':
          final name = requiredText(a, 'name'), key = requiredText(a, 'key');
          if (envs[name] is! Map || !envs[name].containsKey(key))
            throw FormatException('变量不存在');
          final flags = metadata(state, name);
          before = '$name / $key';
          if (op == 'privateVar') {
            if (a['private'] is! bool) throw FormatException('缺少保密状态');
            if (secret(key) && a['private'] == false)
              throw FormatException('敏感变量不能取消保护');
            (flags[key] ??= <String, dynamic>{})['private'] = a['private'];
            after = a['private'] ? '保密' : '公开';
          } else if (op == 'renameVar') {
            final to = requiredText(a, 'to');
            if (envs[name].containsKey(to)) throw FormatException('变量已存在');
            envs[name][to] = envs[name].remove(key);
            flags[to] = <String, dynamic>{
              ...?flags.remove(key) as Map?,
              if (secret(key)) 'private': true,
            };
            after = '$name / $to';
          } else {
            if (a['enabled'] is! bool) throw FormatException('缺少启用状态');
            (flags[key] ??= <String, dynamic>{})['disabled'] = !a['enabled'];
            after = a['enabled'] ? '启用' : '停用';
          }
        case 'deleteEnv':
        case 'removeVar':
          before = requiredText(a, 'name');
          if (!envs.containsKey(before)) throw FormatException('找不到环境');
          if (op == 'deleteEnv') {
            if (before == state['env']) throw FormatException('请先切换到其他环境');
            envs.remove(before);
            state['variableFlags']?.remove(before);
          } else {
            final key = requiredText(a, 'key');
            if (envs[before].remove(key) == null)
              throw FormatException('变量不存在');
            metadata(state, before).remove(key);
            before = '$before / $key';
          }
        case 'moveRequest':
        case 'duplicateRequest':
          final src = lookup(saved, a);
          final dst = snapshotCopy(src);
          if (a.containsKey('toGroup'))
            dst['group'] = requiredText(a, 'toGroup');
          if (a.containsKey('toName')) dst['name'] = requiredText(a, 'toName');
          if (saved.any(
            (e) => e['name'] == dst['name'] && e['group'] == dst['group'],
          ))
            throw FormatException('目标集合存在同名请求');
          before = "${src['group']} / ${src['name']}";
          after = "${dst['group']} / ${dst['name']}";
          if (op == 'duplicateRequest') {
            saved.add(dst);
          } else {
            for (final tab in tabs) {
              if (tab['group'] == src['group'] && tab['name'] == src['name']) {
                tab['group'] = dst['group'];
                tab['name'] = dst['name'];
              }
            }
            src.addAll(dst);
          }
        case 'generateCode':
        case 'runGroup':
        case 'connectSocket':
        case 'sendSocket':
        case 'disconnectSocket':
        case 'startProxy':
        case 'selectStream':
        case 'configure':
        case 'pauseCapture':
        case 'filterCapture':
        case 'prepareSocket':
        case 'exportHar':
        case 'backup':
        case 'restoreBackup':
        case 'exportCollection':
        case 'compare':
          if (op == 'generateCode') requiredText(a, 'target');
          if (op == 'exportHar' &&
              a.containsKey('includeRequest') &&
              a['includeRequest'] is! bool)
            throw FormatException('请求详情开关需要布尔值');
          if (op == 'exportCollection' &&
              !['polar', 'postman', null].contains(a['format']))
            throw FormatException('请指定导出格式');
          if (actions.length > 1) throw FormatException('请单独执行此操作');
          if (op == 'pauseCapture' && a['paused'] is! bool)
            throw FormatException('缺少暂停状态');
          if (op == 'filterCapture' && a['text'] is! String)
            throw FormatException('缺少过滤条件');
          if (op == 'runGroup' && !saved.any((e) => e['group'] == a['group']))
            throw FormatException('未找到集合');
          if (op == 'sendSocket') requiredText(a, 'text');
          if (op == 'startProxy' &&
              (domains(requiredText(a, 'hosts')).isEmpty ||
                  a['port'] is! int ||
                  a['port'] < 1 ||
                  a['port'] > 65535))
            throw FormatException('请指定允许的主机和端口');
          if (['prepareSocket', 'connectSocket'].contains(op) &&
              (![
                    'ws',
                    'wss',
                  ].contains(Uri.parse(requiredText(a, 'url')).scheme) ||
                  Uri.parse(a['url']).host.isEmpty))
            throw FormatException('请输入 ws 或 wss 地址');
          if (op == 'configure' &&
              !['通用', 'AI 服务', '数据管理', '网络与证书'].contains(a['section']))
            throw FormatException('未知设置页');
          if (op == 'compare') {
            for (final k in ['left', 'right']) {
              final i = a[k];
              if (i is! int || i < 0 || i >= history.length)
                throw FormatException('历史编号无效');
            }
          }
          after = [
            labels[op]!,
            for (final k in [
              'url',
              'hosts',
              'port',
              'group',
              'section',
              'target',
              'format',
              'text',
            ])
              if (a[k] != null) a[k],
          ].join(' · ');
          effects.add(a);
        case 'create':
        case 'update':
          final old = op == 'create' ? req(requiredText(a, 'url')) : current();
          final r = {
            ...old,
            for (final k in [
              'url',
              'method',
              'name',
              'group',
              'headers',
              'body',
            ])
              if (a.containsKey(k)) k: a[k],
          };
          if (direct && op == 'create') r.addAll(requestOptions(a));
          if (!verbs.contains(r['method']) ||
              r['headers'] is! Map ||
              r['body'] is! String)
            throw FormatException('请求方法、请求头或正文无效');
          for (final k in ['name', 'group', 'url']) {
            requiredText(r, k);
          }
          if (a.containsKey('bodyType') || a.containsKey('fields')) {
            final mode = a['bodyType'] ?? kind(old);
            if (a.containsKey('fields') &&
                ![
                  'binary',
                  'form-data',
                  'x-www-form-urlencoded',
                ].contains(mode))
              throw FormatException('请指定表单类型');
            final info = bodyInfo({
              'bodyType': mode,
              'fields':
                  a['fields'] ?? (kind(old) == mode ? old['fields'] : null),
            });
            r.remove('fields');
            r.addAll(info);
            if (kind(r) != 'raw') r['body'] = '';
          } else if (a.containsKey('body')) {
            r.remove('fields');
            r.remove('bodyType');
          }
          if (a.containsKey('headers')) {
            if (!direct) r.remove('extraHeaders');
            r.remove('authMode');
          }
          r['headers'] = stringMap(r['headers']);
          for (final k in [
            'stream',
            'response',
            'responseHeaders',
            'status',
            'ms',
            'size',
            'time',
          ]) {
            r.remove(k);
          }
          if (op == 'update') before = "${old['method']} ${old['url']}";
          after = "${r['method']} ${r['url']} · ${r['group']} / ${r['name']}";
          if (a.containsKey('fields') ||
              a.containsKey('bodyType') ||
              a.containsKey('body')) {
            String summary(J v) => kind(v) == 'raw'
                ? 'raw · ${v["body"].length} 字符'
                : '${kind(v)} · ${fieldsOf(v).length} 项';
            if (op == 'update') before += ' · ${summary(old)}';
            after += ' · ${summary(r)}';
          }
          show(r, replace: op == 'update');
        case 'select':
          final r = lookup(saved, a);
          after = "${r['group']} / ${r['name']}";
          show(snapshotCopy(r));
        case 'setQuery':
          final r = current();
          before = r['url'];
          after = patchQuery(before, stringMap(a['values']));
          final next = {...r, 'url': after};
          for (final k in [
            'stream',
            'response',
            'responseHeaders',
            'status',
            'ms',
            'size',
            'time',
          ]) {
            next.remove(k);
          }
          show(next, replace: true);
        case 'save':
          final r = current();
          final record = {
            ...bodyInfo(r),
            ...requestOptions(r),
            for (final k in [
              'name',
              'group',
              'url',
              'method',
              'headers',
              'body',
            ])
              k: r[k],
          };
          after = "${r['group']} / ${r['name']} · ${r['url']}";
          final duplicate = saved
              .where((e) => e['name'] == r['name'] && e['group'] == r['group'])
              .toList();
          if (duplicate.length > 1) throw FormatException('集合中存在重复请求');
          if (duplicate.isNotEmpty) {
            before = '覆盖 ${duplicate.first['url']}';
            saved.remove(duplicate.first);
          }
          saved.add(snapshotCopy(record));
        case 'deleteRequest':
          final r = lookup(saved, a);
          before = "${r['group']} / ${r['name']} · ${r['url']}";
          saved.remove(r);
        case 'renameEnv':
        case 'renameGroup':
          before = requiredText(a, 'from');
          after = requiredText(a, 'to');
          if (op == 'renameEnv') {
            if (!envs.containsKey(before) || envs.containsKey(after))
              throw FormatException('环境不存在或已重名');
            envs[after] = envs.remove(before);
            if (state['variableFlags'] != null)
              state['variableFlags'][after] =
                  state['variableFlags'].remove(before) ?? {};
            if (state['env'] == before) state['env'] = after;
          } else {
            if (!saved.any((r) => r['group'] == before) ||
                saved.any((r) => r['group'] == after))
              throw FormatException('集合不存在或已重名');
            for (final r in [...saved, ...tabs]) {
              if (r['group'] == before) r['group'] = after;
            }
          }
        case 'setEnv':
          final name = requiredText(a, 'name');
          final values = stringMap(a['values']);
          final old = envs[name] ?? {};
          before = pretty({
            for (final k in values.keys)
              if (old.containsKey(k))
                k: masked(state, name, k) ? '••••' : old[k],
          });
          after =
              '$name · ${pretty({for (final k in values.keys) k: masked(state, name, k) ? '••••' : values[k]})}';
          for (final k in values.keys) {
            final Map flags = metadata(state, name)[k] ??= <String, dynamic>{};
            flags['initial'] ??= old[k] ?? values[k];
          }
          envs[name] = {...old as Map, ...values};
        case 'switchEnv':
          before = state['env'];
          after = requiredText(a, 'name');
          if (!envs.containsKey(after)) throw FormatException('环境不存在');
          state['env'] = after;
        case 'favorite':
          final names = state['historyNames'] as List;
          final pos = a['index'];
          final name =
              a['name'] == null && pos is int && pos >= 0 && pos < names.length
              ? names[pos]
              : requiredText(a, 'name');
          if (a['index'] == null && names.where((e) => e == name).length > 1)
            throw FormatException('重名历史需要提供编号');
          final idx = a['index'] ?? names.indexOf(name);
          if (idx is! int ||
              idx >= names.length ||
              idx < 0 ||
              names[idx] != name)
            throw FormatException('历史编号与名称不匹配');

          state['stars'][idx] = a['enabled'] != false;
          after = name;
        case 'setFont':
          final size = a['size'];
          if (size is! num || size < 10 || size > 22)
            throw FormatException('字号应在 10–22 之间');
          state['fontScale'] = size / 13;
          after = '$size px';
        case 'setProxy':
          final enabled = a['enabled'];
          if (enabled is! bool) throw FormatException('请明确是否启用代理');
          if (a['address'] != null) state['proxy'] = checkedProxy(a['address']);
          if (enabled && (state['proxy'] ?? '') == '')
            throw FormatException('请指定上游代理');
          state['proxyEnabled'] = enabled;
          after = enabled ? '启用 ${state["proxy"]}' : '禁用上游代理';
        case 'setTheme':
          if (a['dark'] is! bool) throw FormatException('主题参数无效');
          state['systemTheme'] = false;
          state['dark'] = a['dark'];
          after = a['dark'] ? '深色' : '浅色';
        case 'useCapture':
          final i = a['index'] ?? 0;
          if (i is! int || i < 0 || i >= traffic.length)
            throw FormatException('找不到该抓包记录');
          final r = traffic[i];
          if (!verbs.contains(r["method"]))
            throw FormatException("加密隧道没有可重放请求");
          show(
            req(
              r['url'],
              method: r['method'],
              headers: Map.from(r['headers']),
              body: r['body'],
            ),
          );
          after = r['url'];
        case 'open':
          after = requiredText(a, 'page');
          if (![
            '集合',
            '历史',
            '环境',
            '抓包',
            '设置',
            '新建请求',
            '导入',
            'WebSocket',
          ].contains(after))
            throw FormatException('未知页面');
          state['page'] = after;
        case 'reply':
          after = requiredText(a, 'text');
        case 'send':
          after = requiredText(current(), 'url');
          effects.add(a);
          state['page'] = '编辑';
        case 'startCapture':
          after = requiredText(a, 'url');
          if (!['http', 'https'].contains(Uri.parse(after).scheme) ||
              Uri.parse(after).host.isEmpty)
            throw FormatException('浏览器地址无效');
          effects.add(a);
        case 'stopCapture':
          before = '关闭独立浏览器';
          effects.add(a);
      }
      if (state['env'] != null && envs[state['env']] is! Map)
        throw FormatException('当前环境无效');
      changes.add((before, after));
    }
  }
}

Map<String, String> stringMap(dynamic input) {
  if (input is! Map ||
      input.keys.any((k) => k is! String || k.trim().isEmpty) ||
      input.values.any((v) => v is! String && v is! num && v is! bool))
    throw FormatException('需要有效的键值对');
  return {for (final e in input.entries) e.key.toString(): e.value.toString()};
}
