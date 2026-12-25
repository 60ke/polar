import 'dart:io';
import '../lib/actions.dart';
import '../lib/core.dart';

Future<void> main() async {
  final cfg = <String, dynamic>{
    'provider': 'Responses',
    'endpoint': Platform.environment['POLAR_TEST_ENDPOINT']!,
    'model': Platform.environment['POLAR_TEST_MODEL']!,
  };
  final key = Platform.environment['POLAR_TEST_KEY']!;
  final state = <String, dynamic>{
    'tabs': [],
    'saved': [],
    'index': -1,
    'env': 'dev',
    'envs': {
      'dev': {'baseUrl': 'https://example.test'},
    },
  };
  final actions = await plan(
    '依次创建 GET https://example.test/orders?page=2 请求，命名为 orders，保存到 Demo 集合，最后将 dev 环境重命名为 qa。不要发送。',
    cfg,
    key,
    {
      'env': 'dev',
      'envs': ['dev'],
      'groups': [],
      'requests': [],
    },
  );
  print(actions.map((a) => a['op']).toList());
  final preview = Proposed(state, actions, [], cfg);
  final saved = preview.state['saved'] as List;
  if (preview.effects.isNotEmpty ||
      preview.state['env'] != 'qa' ||
      saved.length != 1 ||
      saved.single['method'] != 'GET' ||
      saved.single['group'] != 'Demo' ||
      saved.single['url'] != 'https://example.test/orders?page=2' ||
      state['env'] != 'dev')
    throw StateError('Unexpected action plan');
  print('PASS Responses create, save and rename; no HTTP action executed');
}
