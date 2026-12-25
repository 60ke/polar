part of 'main.dart';

extension ModelPicker on Desk {
  Future<void> chooseModel() async {
    final config = Map<String, dynamic>.from(cfg);
    final key = keyValue;
    var query = '';
    Future<List<String>>? pending;
    final id = await showDialog<String>(
      context: nav.currentContext!,
      builder: (ctx) => Dialog(
        insetPadding: const EdgeInsets.all(16),
        child: SizedBox(
          width: 440,
          height: 460,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: StatefulBuilder(
              builder: (ctx, change) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: txt('选择模型', bold: true, size: 16)),
                      btn(
                        '',
                        () => change(() {
                          pending = null;
                        }),
                        icon: Icons.refresh,
                        tip: '刷新列表',
                      ),
                      btn(
                        '',
                        () => Navigator.pop(ctx),
                        icon: Icons.close,
                        tip: '关闭',
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  box(
                    input(
                      '搜索模型 ID',
                      changed: (s) =>
                          change(() => query = s.trim().toLowerCase()),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: FutureBuilder<List<String>>(
                      future: pending ??= fetchModels(config, key),
                      builder: (ctx, s) {
                        if (s.connectionState != ConnectionState.done)
                          return const Center(
                            child: CircularProgressIndicator(),
                          );
                        if (s.hasError) {
                          final error = s.error;
                          return Center(
                            child: txt(
                              error is FormatException
                                  ? error.message
                                  : '获取失败，请稍后重试',
                              lines: 4,
                            ),
                          );
                        }
                        final rows = s.requireData
                            .where((id) => id.toLowerCase().contains(query))
                            .toList();
                        if (rows.isEmpty) return Center(child: txt('没有匹配的模型'));
                        return ListView.builder(
                          itemCount: rows.length,
                          itemBuilder: (_, i) => ListTile(
                            dense: true,
                            selected: rows[i] == cfg['model'],
                            title: Text(rows[i]),
                            trailing: rows[i] == cfg['model']
                                ? const Icon(Icons.check, size: 16)
                                : null,
                            onTap: () => Navigator.pop(ctx, rows[i]),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (!mounted ||
        id == null ||
        config['provider'] != cfg['provider'] ||
        config['endpoint'] != cfg['endpoint'] ||
        keyValue != key)
      return;
    cfg['model'] = id;
    modelRevision++;
    persist();
    refresh();
  }
}
