part of 'main.dart';

extension Review on Desk {
  Future<List<J>?> review(List<J> actions, J snapshot, List<J> records) {
    final checked = Set<int>.from(List.generate(actions.length, (i) => i));
    return showDialog<List<J>>(
      context: nav.currentContext!,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, change) {
          List<J> selected = [];
          Proposed? preview;
          String? error;
          try {
            selected = choose(actions, checked);
            preview = Proposed(
              snapshot,
              selected,
              records,
              cfg,
              history: history,
            );
          } catch (e) {
            error = e.toString();
          }
          var item = 0;
          return AlertDialog(
            backgroundColor: bg,
            title: Text('确认操作 · ${checked.length} / ${actions.length}'),
            content: SizedBox(
              width: 540,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = 0; i < actions.length; i++) ...[
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        value: checked.contains(i),
                        onChanged: (v) => change(() {
                          if (v == true) {
                            checked.add(i);
                          } else {
                            checked.remove(i);
                          }
                        }),
                        title: Text(labels[actions[i]['op']] ?? '未知操作'),
                        subtitle: external.contains(actions[i]['op'])
                            ? const Text('外部操作无法撤销')
                            : null,
                      ),
                      if (checked.contains(i) && preview != null)
                        for (final diff in [preview.changes[item++]]) ...[
                          if (diff.$1 != '')
                            SelectableText(
                              '− ${diff.$1}',
                              style: const TextStyle(color: Colors.red),
                            ),
                          if (diff.$2 != '')
                            SelectableText(
                              '+ ${diff.$2}',
                              style: const TextStyle(color: Colors.green),
                            ),
                        ],
                      ExpansionTile(
                        title: const Text('操作详情'),
                        children: [SelectableText(pretty(actions[i]))],
                      ),
                    ],
                    if (error != null)
                      Text(error, style: const TextStyle(color: Colors.red)),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: preview == null || selected.isEmpty
                    ? null
                    : () => Navigator.pop(ctx, selected),
                child: const Text('确认执行'),
              ),
            ],
          );
        },
      ),
    );
  }
}
