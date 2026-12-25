import 'models.dart';
import 'dart:isolate';
import 'snippet_targets.dart';
import 'snippets.dart';
import 'events.dart';
import 'difference.dart';
import 'trust.dart';
import 'bodies.dart';
import 'forward.dart';
import 'archive.dart';
import 'package:file_selector/file_selector.dart';
import 'actions.dart';
import 'dart:ui' show AppExitResponse;
import 'dart:async';
import 'dart:io';
import 'dart:convert';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'core.dart';
import 'capture.dart';
part 'screens.dart';
part 'code_panel.dart';
part 'editor.dart';
part 'model_picker.dart';
part 'library.dart';
part 'inspector.dart';
part 'body_editor.dart';
part 'review.dart';
part 'transfer.dart';

const orange = Color(0xffff610f),
    blue = Color(0xff1268eb),
    green = Color(0xff168343);
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dir = await getApplicationSupportDirectory();
  await dir.create(recursive: true);
  runApp(Polar(file: File('${dir.path}/polar.json')));
}

class Polar extends StatefulWidget {
  final File? file;
  const Polar({super.key, this.file});
  @override
  State<Polar> createState() => Desk();
}

class Desk extends State<Polar> with WidgetsBindingObserver {
  final messenger = GlobalKey<ScaffoldMessengerState>(),
      nav = GlobalKey<NavigatorState>(),
      scaffold = GlobalKey<ScaffoldState>();
  final librarySearch = TextEditingController();
  final importText = TextEditingController(),
      destination = TextEditingController(),
      githubKey = TextEditingController();
  List<J> previewRows = [];
  String captureMethod = '全部', captureStatus = '状态';
  String exportGroup = '全部集合';
  final scope = {'集合', '环境', '外观'};
  bool redact = true, transferring = false;
  double width = 0;
  final uploads = Expando<Map<int, Upload>>();
  int promptLength = 0;
  Timer? pendingPaste;

  void promptChanged(String value) {
    final delta = value.length - promptLength;
    promptLength = value.length;
    final continuing = pendingPaste?.isActive ?? false;
    pendingPaste?.cancel();
    if (!isCurlCommand(value) || (!continuing && delta <= 6)) return;
    // Some clipboard/IME implementations deliver multiline text in chunks.
    pendingPaste = Timer(const Duration(milliseconds: 100), () {
      if (!mounted || page != '新建请求' || prompt.text != value || thinking)
        return;
      if (value.trimRight().endsWith(r'\')) return;
      try {
        final request = curl(value);
        open(request);
        prompt.clear();
        promptLength = 0;
      } on FormatException catch (e) {
        notice(e.message);
      }
    });
  }

  int initialTab(J request) {
    if (kind(request) != 'none') return 3;
    if (!request['url'].toString().contains('?') &&
        (request['headers'] as Map).isNotEmpty)
      return 2;
    return 0;
  }

  final wsUrl = TextEditingController(text: 'wss://'),
      prompt = TextEditingController(),
      chat = TextEditingController(),
      address = TextEditingController(),
      target = TextEditingController(text: 'https://example.org'),
      message = TextEditingController();
  J data = {
    'env': '本地开发',
    'envs': <String, dynamic>{
      '本地开发': {'baseUrl': 'https://example.org'},
      '测试环境': {},
    },
    'saved': <J>[],
    'history': <J>[],
    'config': <String, dynamic>{
      'model': '',
      'endpoint': 'https://api.openai.com/v1/chat/completions',
      'provider': 'OpenAI 兼容',
      'proxy': '',
      'noProxy': defaultBypass,
      'browser': '',
    },
  };
  J get cfg => data['config'];
  Map get envs => data['envs'];
  Map get flags => metadata(data, data['env']);
  Map get activeVars => effectiveVariables(data);
  Map get vars => envs[data['env']];
  List get saved => data['saved'];
  List get history => data['history'];
  final List<J> tabs = [], traffic = [], messages = [];
  J current = req(''), selected = {};
  final marked = <J>{};
  String? groupFilter;
  String? revealed;
  final Set<String> folded = {};
  final List<J> compare = [];
  int modelRevision = 0;
  String page = '新建请求', filter = '', keyValue = '';
  List<J> socketRows = <J>[];
  final feeds = Expando<EventFeed>();
  String wsFormat = 'Text';
  bool compactJson = false;
  int section = 0, sub = 0, responseTab = 0, version = 0;
  bool showingCode = false;
  String snippetTarget = 'Python · Requests';
  int snippetIndent = 2;
  bool ai = true, busy = false, thinking = false, mobile = false;
  bool get dark => cfg['systemTheme'] == true
      ? WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.dark
      : cfg['dark'] == true;
  @override
  void didChangePlatformBrightness() {
    if (cfg['systemTheme'] == true) refresh();
  }

  Color get bg => dark ? const Color(0xff191b1e) : Colors.white;
  Color get panel => dark ? const Color(0xff15171a) : const Color(0xfffafafa);
  Color get line => dark ? Colors.white12 : const Color(0xffe6e7e9);
  Color get ink => dark ? Colors.white : const Color(0xff212225);
  Color get muted => dark ? Colors.white60 : const Color(0xff71757a);
  Color get hilite => dark ? Colors.white10 : const Color(0xffededee);
  CaptureSession? capture;
  bool cancelQueue = false, runningQueue = false;
  String queueStatus = '';
  bool captureDetail = false;
  bool proxyMode = Platform.isAndroid || Platform.isIOS || Platform.isMacOS;
  bool showResponse = false;
  final proxyPort = TextEditingController(text: '8899');
  final hosts = TextEditingController();
  WebSocket? ws;
  HttpClient? wsClient;
  bool wsStarting = false;
  HttpClient? http;
  String? undo;
  Timer? timer;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.file?.existsSync() == true) {
      try {
        data = jsonDecode(widget.file!.readAsStringSync());
      } catch (_) {
        widget.file!.copySync('${widget.file!.path}.bak');
      }
    }
    cfg.putIfAbsent("noProxy", () => defaultBypass);
  }

  void persist({bool retainUndo = false}) {
    if (!retainUndo) undo = null;
    timer?.cancel();
    timer = Timer(const Duration(milliseconds: 200), flush);
  }

  void flush() {
    final f = widget.file;
    if (f == null) return;
    try {
      final temp = File('${f.path}.tmp');
      temp.writeAsStringSync(jsonEncode(data), flush: true);
      temp.renameSync(f.path);
    } catch (e) {
      notice('保存失败 $e');
    }
  }

  @override
  Future<AppExitResponse> didRequestAppExit() async {
    flush();
    await capture?.stop();
    return AppExitResponse.exit;
  }

  @override
  void dispose() {
    pendingPaste?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    flush();
    capture?.stop();
    ws?.close();
    wsClient?.close(force: true);
    http?.close(force: true);
    for (final c in [
      librarySearch,
      githubKey,
      importText,
      destination,
      wsUrl,
      prompt,
      chat,
      address,
      target,
      message,
    ]) {
      c.dispose();
    }
    proxyPort.dispose();
    hosts.dispose();
    chatFocus.dispose();
    super.dispose();
  }

  void refresh() {
    if (mounted) setState(() {});
  }

  void notice(Object s) {
    messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text('$s'), duration: const Duration(seconds: 3)),
      );
  }

  Future<void> guard(Future<void> Function() fn) async {
    try {
      await fn();
    } catch (e) {
      notice(e);
    }
  }

  void copy(String s) {
    Clipboard.setData(ClipboardData(text: s));
    notice('已复制');
  }

  final chatFocus = FocusNode();
  String guardState() {
    final J state = jsonDecode(snapshotNow());
    state.remove('page');
    state.remove('index');
    return jsonEncode(state);
  }

  String? undoGuard;
  String snapshotNow() => jsonEncode({
    'saved': saved,
    'envs': envs,
    'variableFlags': data['variableFlags'] ?? {},
    'env': data['env'],
    'dark': dark,
    'systemTheme': cfg['systemTheme'] == true,
    'tabs': tabs,
    'index': tabs.indexOf(current),
    'page': page,
    'historyNames': history.map((e) => e['name']).toList(),
    'stars': history.map((r) => r['star'] == true).toList(),
  });
  HostTrust? trust;
  int tabSerial = 0;
  void applyState(J state) {
    for (final J tab in state['tabs']) {
      final existing = tabs
          .where((e) => e['_tabId'] != null && e['_tabId'] == tab['_tabId'])
          .firstOrNull;
      if (existing != null &&
          uploads[existing] != null &&
          jsonEncode(draft(existing)) == jsonEncode(draft(tab))) {
        uploads[tab] = uploads[existing];
      }
      tab['_tabId'] ??= ++tabSerial;
    }

    for (final k in ['saved', 'envs', 'env', 'variableFlags']) {
      data[k] = state[k];
    }
    cfg['dark'] = state['dark'];
    cfg['systemTheme'] = state['systemTheme'] == true;
    for (var i = 0; i < history.length; i++) {
      history[i]['star'] = state['stars'][i];
    }
    tabs
      ..clear()
      ..addAll((state['tabs'] as List).cast<J>());
    current = state['index'] < 0 ? req('') : tabs[state['index']];
    address.text = current['url'];
    version++;
    sub = initialTab(current);
    go(state['page']);
  }

  void restore(String snapshot) {
    if (busy || undoGuard != guardState()) {
      notice('内容已更改，无法撤销');
      return;
    }
    applyState(jsonDecode(snapshot));
    undo = null;
    persist();
  }

  void go(String p) {
    pendingPaste?.cancel();
    responseTab = 0;
    marked.clear();
    revealed = null;
    groupFilter = null;
    librarySearch.clear();
    page = p;
    section = 0;
    filter = '';
    refresh();
  }

  void open(J r, {bool existing = false}) {
    showResponse = false;
    current = existing
        ? r
        : Map<String, dynamic>.from(jsonDecode(jsonEncode(r)));
    if (!existing) {
      current['_tabId'] = ++tabSerial;
      tabs.add(current);
    }
    address.text = current['url'];
    sub = initialTab(current);
    responseTab = 0;
    version++;
    go('编辑');
  }

  J draft(J r) => req(
    r['url'],
    name: r['name'],
    group: r['group'],
    method: r['method'],
    body: r['body'],
    headers: Map.from(r['headers']),
  )..addAll(bodyInfo(r));
  bool dirty(J r) =>
      r['url'] != '' &&
      !saved.any((a) => jsonEncode(draft(a)) == jsonEncode(draft(r)));
  void save() {
    final r = draft(current);
    saved.removeWhere(
      (x) => x['group'] == r['group'] && x['name'] == r['name'],
    );
    saved.add(r);
    persist();
    refresh();
  }

  Future<String?> ask(
    String title,
    String value, {
    bool password = false,
    bool multi = false,
    bool confirm = false,
  }) async {
    final c = TextEditingController(text: value);
    return showDialog<String>(
      context: nav.currentContext!,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: 500,
          child: confirm
              ? SingleChildScrollView(child: SelectableText(value))
              : TextField(
                  controller: c,
                  obscureText: password,
                  enableSuggestions: !password,
                  autocorrect: !password,
                  autofocus: true,
                  minLines: multi ? 6 : 1,
                  maxLines: multi ? 14 : 1,
                  onSubmitted: multi ? null : (v) => Navigator.pop(ctx, v),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, c.text.trim()),
            child: Text(confirm ? '确认执行' : '确定'),
          ),
        ],
      ),
    );
  }

  Future<void> runRequest() async {
    if (busy) {
      cancelQueue = true;
      http?.close(force: true);
      return;
    }
    final r = current;
    r.removeWhere(
      (k, v) => ['status', 'responseHeaders', 'ms', 'size'].contains(k),
    );
    r['url'] = address.text;
    if (mobile) showResponse = true;
    busy = true;

    feeds[r] = null;
    r.remove('stream');
    r.remove('response');
    refresh();
    try {
      final sent = draft(r);
      final resolved = resolvedRequest(sent, activeVars);
      http = trust?.forRequest(Uri.parse(resolved['url'])) ?? HttpClient();
      final result = await send(
        resolved,
        {},
        client: http,
        files: uploads[r] ?? {},
        proxy: activeProxy(cfg),
        bypass: activeBypass(cfg),
        chunk: (s) {
          if (r['stream'] != true && identical(current, r)) responseTab = 3;
          (feeds[r] ??= EventFeed()).append(s);
          r['stream'] = true;
          r['response'] = s;
          refresh();
        },
      );
      r.addAll(result);
      r['time'] = DateTime.now().toString().substring(5, 16);
      final item = {
        ...sent,
        ...result,
        if (r['stream'] == true) 'stream': true,
        'time': r['time'],
      };
      if (item['response'].length > 100000)
        item['response'] = item['response'].substring(0, 100000);
      history.insert(0, item);
      if (history.length > 80) history.removeLast();
      persist();
    } catch (e) {
      if (r['stream'] == true) {
        notice('事件流已结束 · $e');
      } else {
        r['response'] = '$e';
        r['status'] = 0;
      }
    } finally {
      busy = false;
      refresh();
    }
  }

  Future<void> generate(TextEditingController c) async {
    final q = c.text.trim();
    pendingPaste?.cancel();
    promptLength = 0;
    if (q == '' || thinking) return;
    thinking = true;
    refresh();
    try {
      final direct = isCurlCommand(q) || RegExp('^https?://').hasMatch(q);
      final snapshot = snapshotNow();
      final J original = jsonDecode(snapshot);
      final records = traffic.map(snapshotCopy).toList();
      final originalSession = capture;
      final originalSocket = ws;
      final oldConfig = jsonEncode(cfg);
      final oldHistory = List.of(history);
      var actions = await plan(q, cfg, keyValue, {
        'method': current['method'],
        'path': safeUrl(current['url']).split('?').first,
        'env': data['env'],
        'envs': envs.keys.toList(),
        'queryKeys': current['url']
            .toString()
            .split('?')
            .skip(1)
            .join()
            .split('&')
            .map((v) => v.split('=').first)
            .toList(),
        'captureCount': traffic.length,
        'socketConnected': ws != null,
        'groupRequests': saved.map((r) => [r['group'], r['name']]).toList(),
        'historyCount': history.length,
        'tabNames': tabs.map((e) => e['name']).toList(),
        'currentTab': tabs.indexOf(current),
        'status': current['status'],
        'groups': saved.map((e) => e['group']).toSet().toList(),
        'requests': saved.map((r) => r['name']).toList(),
      });
      if (actions.isEmpty) throw Exception('没有可执行操作');
      if (actions.length != 1 ||
          !['reply', 'create'].contains(actions.first['op'])) {
        final accepted = await review(actions, original, records);
        if (accepted == null) return;
        actions = accepted;
      }
      final proposal = Proposed(
        original,
        actions,
        records,
        cfg,
        history: oldHistory,
        direct: direct,
      );
      final next = proposal.state;
      final effect = proposal.effects.firstOrNull;
      if (effect?['op'] == 'startCapture' &&
          await ask('确认打开独立浏览器并访问', effect!['url'], confirm: true) == null)
        return;
      if (effect?['op'] == 'send') {
        final J request = next['tabs'][next['index']];
        if (kind(request) == "binary" ||
            fieldsOf(
              request,
            ).any((f) => f['file'] == true && f['disabled'] != true))
          throw FormatException('文件上传请在编辑器手动选择文件并点击发送');
        final command = asCurl(
          resolvedRequest(request, effectiveVariables(next)),
        );
        if (await ask('确认发送请求', command, confirm: true) == null) return;
      }
      if ([
            'sendSocket',
            'connectSocket',
            'disconnectSocket',
          ].contains(effect?['op']) &&
          (!identical(ws, originalSocket) || wsStarting))
        throw Exception('连接已更改，请重试');
      if (jsonEncode(cfg) != oldConfig ||
          oldHistory.length != history.length ||
          oldHistory.asMap().entries.any(
            (e) => !identical(e.value, history[e.key]),
          ))
        throw Exception('配置或历史已变化，请重试');
      if ([
            'pauseCapture',
            'stopCapture',
            'startCapture',
            'startProxy',
            'filterCapture',
            'exportHar',
          ].contains(effect?['op']) &&
          !identical(capture, originalSession))
        throw Exception('抓包会话已变化');
      if (snapshot != snapshotNow() || busy) throw Exception('请求或环境已更改，请重新生成');
      if (actions.any(
        (a) => a['op'] != 'reply' && !external.contains(a['op']),
      )) {
        applyState(next);
        undo = effect == null ? snapshot : null;
        undoGuard = undo == null ? null : guardState();
      }
      switch (effect?['op']) {
        case 'startProxy':
          if (capture != null) throw Exception('请先停止已有抓包');
          if (await ask(
                '开启本机代理？',
                '仅本机 127.0.0.1:${effect!["port"]}\n允许主机 ${effect["hosts"]}',
                confirm: true,
              ) ==
              null)
            return;
          proxyMode = true;
          hosts.text = effect['hosts'];
          proxyPort.text = effect['port'].toString();
          await startCapture();
        case 'runGroup':
          go('集合');
          groupFilter = effect!['group'];
          marked.addAll(
            saved.cast<J>().where((r) => r['group'] == groupFilter),
          );
          refresh();
          await runSelection(reviewed: true);
        case 'connectSocket':
          if (ws != null) throw Exception('请先断开当前连接');
          if (await ask('确认连接 WebSocket', effect!['url'], confirm: true) ==
              null)
            return;
          wsUrl.text = effect['url'];
          go('WebSocket');
          await toggleSocket();
        case 'disconnectSocket':
          if (ws == null) throw Exception('没有活动连接');
          await toggleSocket();
        case 'sendSocket':
          if (ws == null) throw Exception('请先连接 WebSocket');
          final value = expand(effect!['text'], activeVars);
          if (value.contains('{{')) throw FormatException('存在未解析变量');
          if (await ask('发送到当前 WebSocket', value, confirm: true) == null)
            return;
          if (originalSocket == null || !identical(ws, originalSocket))
            throw Exception('连接已断开');
          originalSocket.add(value);
          logSocket(value, event: '发送');
          go('WebSocket');
        case 'selectStream':
          if (current['stream'] != true) throw Exception('当前请求没有事件流');
          go('编辑');
          responseTab = 3;
          showResponse = true;
          refresh();
        case 'pauseCapture':
          if (capture == null) throw Exception('未启动抓包');
          capture!.paused = effect!['paused'];
          go('抓包');
        case 'filterCapture':
          go('抓包');
          filter = effect!['text'];
          refresh();
        case 'configure':
          go('设置');
          section = [
            '通用',
            'AI 服务',
            '数据管理',
            '网络与证书',
          ].indexOf(effect!['section']);
          refresh();
        case 'prepareSocket':
          if (ws != null) throw Exception('请先断开当前连接');
          wsUrl.text = effect!['url'];
          message.text = effect['text'] ?? '';
          go('WebSocket');
        case 'compare':
          compare
            ..clear()
            ..addAll([history[effect!['left']], history[effect['right']]]);
          diff();
        case 'exportHar':
          await exportDocument('polar.har', har(records));
        case 'exportCollection':
          await exportDocument(
            'polar-requests.json',
            pretty(saved.map((r) => stripped(r)).toList()),
          );
        case 'backup':
        case 'restoreBackup':
          go('设置');
          section = 2;
          await transfer(
            restore: effect!['op'] == 'restoreBackup',
            cloud: false,
            reviewed: true,
          );
        case 'send':
          go('编辑');
          address.text = current['url'];
          await runRequest();
        case 'startCapture':
          target.text = effect!['url'];
          await startCapture(browserOnly: true);
        case 'stopCapture':
          final old = capture;
          capture = null;
          await old?.stop();
      }
      messages.insert(0, {
        'q': direct ? '已导入请求' : q,
        'text': actions
            .map(
              (e) =>
                  e['text'] ??
                  switch (e['op']) {
                    'create' => '已生成 ${e['method'] ?? 'GET'} 请求',
                    'renameEnv' || 'renameGroup' => '${e['from']} → ${e['to']}',
                    'save' => '已保存',
                    'update' || 'setQuery' => '已更新请求',
                    'setEnv' => '已修改环境',
                    'deleteRequest' => '已删除请求',
                    'send' => '发送步骤结束',
                    _ => e['op'],
                  },
            )
            .join(' · '),
      });
      c.clear();
      persist(retainUndo: true);
    } catch (e) {
      notice(e);
    } finally {
      thinking = false;
      refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = ThemeData(
      useMaterial3: true,
      brightness: dark ? Brightness.dark : Brightness.light,
      colorSchemeSeed: blue,
      scaffoldBackgroundColor: bg,
      fontFamily: Platform.isLinux ? 'DejaVu Sans' : null,
      fontFamilyFallback: const [
        'Source Han Sans CN',
        'Noto Sans CJK SC',
        'PingFang SC',
        'Microsoft YaHei',
      ],
      visualDensity: VisualDensity.compact,
    );
    return MaterialApp(
      navigatorKey: nav,
      scaffoldMessengerKey: messenger,
      debugShowCheckedModeBanner: false,
      theme: theme,
      title: 'Polar',
      locale: const Locale('zh', 'CN'),
      supportedLocales: const [Locale('zh', 'CN')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(
          textScaler: TextScaler.linear(
            MediaQuery.textScalerOf(ctx).scale(1) * (cfg['fontScale'] ?? 1.0),
          ),
        ),
        child: DefaultTextStyle(
          style: TextStyle(color: ink, fontSize: 13),
          child: child!,
        ),
      ),
      home: LayoutBuilder(
        builder: (ctx, size) {
          final w = size.maxWidth;
          width = w;
          mobile = w < 820;
          return CallbackShortcuts(
            bindings: {
              const SingleActivator(
                LogicalKeyboardKey.keyN,
                control: true,
              ): () =>
                  go('新建请求'),
              const SingleActivator(
                LogicalKeyboardKey.keyS,
                control: true,
              ): () {
                if (page == '编辑') save();
              },
              const SingleActivator(
                LogicalKeyboardKey.enter,
                control: true,
              ): () {
                if (chatFocus.hasFocus) {
                  generate(chat);
                } else if (page == '编辑') {
                  runRequest();
                } else {
                  generate(prompt);
                }
              },
              const SingleActivator(
                LogicalKeyboardKey.keyK,
                control: true,
              ): () =>
                  go('集合'),
            },
            child: Focus(
              autofocus: true,
              child: Scaffold(
                key: scaffold,
                drawer: mobile
                    ? Drawer(width: 230, child: SafeArea(child: sidebar()))
                    : null,
                body: SafeArea(
                  child: Column(
                    children: [
                      header(),
                      Divider(height: 1, color: line),
                      Expanded(
                        child: Row(
                          children: [
                            if (!mobile) ...[
                              SizedBox(
                                width: (w * .128).clamp(156, 205),
                                child: sidebar(),
                              ),
                              VerticalDivider(width: 1, color: line),
                            ],
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  docBar(),
                                  Expanded(
                                    child: KeyedSubtree(
                                      key: ValueKey('$page-$version'),
                                      child: screen(),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (ai && w >= 1040) ...[
                              VerticalDivider(width: 1, color: line),
                              SizedBox(
                                width: showingCode && page == '编辑'
                                    ? (w * .29).clamp(300, 480)
                                    : (w * .19).clamp(226, 300),
                                child: showingCode && page == '编辑'
                                    ? codePanel(current)
                                    : assistantPanel(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                bottomNavigationBar: mobile
                    ? SafeArea(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                            for (final e in {
                              '请求': Icons.send_outlined,
                              '抓包': Icons.monitor_heart_outlined,
                              'AI': Icons.auto_awesome_outlined,
                              '我的': Icons.person_outline,
                            }.entries)
                              btn(
                                e.key,
                                () {
                                  if (e.key == '请求' && tabs.isNotEmpty) {
                                    open(
                                      tabs.contains(current)
                                          ? current
                                          : tabs.last,
                                      existing: true,
                                    );
                                    return;
                                  }
                                  go(
                                    {'请求': '新建请求', '我的': '设置'}[e.key] ?? e.key,
                                  );
                                },
                                active:
                                    (page == '设置'
                                        ? '我的'
                                        : ['抓包', 'AI'].contains(page)
                                        ? page
                                        : '请求') ==
                                    e.key,
                                icon: e.value,
                              ),
                          ],
                        ),
                      )
                    : null,
              ),
            ),
          );
        },
      ),
    );
  }
}
