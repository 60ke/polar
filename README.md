# Polar 0.4.0 · Flutter API 客户端

桌面端默认展开右侧 Polar AI。首页支持自然语言生成、粘贴完整 cURL 自动导入、直接新建 HTTP 请求、WebSocket 和浏览器抓包。生成后使用常规编辑器，生成或导入不会自动发出请求。窄屏下用底部导航切换请求、抓包、AI 和设置。

## 快速开始

Linux x64 解压后在 bundle 目录运行 ./polar，保留同级 data 和 lib。需要 GTK 3 和支持 OpenGL 的桌面环境。

使用 Flutter 3.50.4、Dart 3.14.4。进入源码目录执行

```sh
flutter pub get
dart analyze
flutter test
dart test/live.dart
dart test/redirect_live.dart
dart test/trust_live.dart
flutter build linux --release
```

Dart 集成测试使用本地 HTTP、SSE、WebSocket、模型协议模拟服务和已安装的 Google Chrome 及 OpenSSL 1.1.1 以上版本。五平台构建记录见 [Actions](https://github.com/60ke/polar/actions)。iOS 构建未签名，Android 仅供测试。Android 导出走系统文件选择器，iOS 导出到应用文稿目录。

## 编辑与调试

- Ctrl+N 新建，Ctrl+S 保存，Ctrl+K 打开集合，Ctrl+Enter 根据焦点生成或发送。右侧 AI 输入框优先处理快捷键。
- 参数、请求头可禁用。认证支持 Bearer、Basic、X-API-Key 与自定义 Authorization。保存请求会保存其中的凭据，建议使用 {{token}} 等变量引用。
- 历史最多 80 条，每条响应最多保留 10 万字符。单次读取最多 5 MB，适合文本请求。SSE 事件流支持逐条查看，选两条历史记录可以并排对比。
- 导入支持 cURL、URL、Polar JSON、Postman Collection、HAR 和 OpenAPI JSON / YAML 的基础字段。解析后选择目标集合，重名项自动编号。不执行脚本或远程引用，复杂认证继承尚未覆盖。
- 设置可选择深浅主题或跟随系统、字号、上游 HTTP 代理及绕过列表。绕过项以逗号分隔，支持主机名、IP 和 *.internal.com 形式的后缀规则。

- 支持 raw、URL 编码表单、multipart 和二进制文件。附件最多 32 MiB。仅当前标签保留手动选取的文件内容，历史、导入及备份仅含文件名占位。导出的 cURL 文件占位符需要手动替换。
- 集合可筛选、多选、批量移动、复制、导出与顺序运行。发送前检查请求清单，停止运行不会撤销已发送请求。变量支持初始值和当前值，发请求时使用当前值。变量可停用或标为保密，保密仅影响显示和脱敏导出。
- 可为指定主机临时添加一张 PEM 信任证书，仅影响编辑器的 HTTPS 和 SSE，保留证书有效期和主机名检查，不改变系统或浏览器。

## AI 操作

在设置的 AI 服务页输入完整接口地址、模型 ID 和本次会话密钥。支持 Responses、OpenAI 兼容、Claude 和 Ollama 的 OpenAI 兼容接口。模型需能按提示返回 JSON 操作数组。未配置模型时支持 cURL、URL、带明确网址的简单指令和部分环境改名指令。

可尝试“创建 GET https://example.org 并保存到演示集合”“把当前请求的 pageSize 改为 50”“复制 dev 环境为 qa 并切换过去”。模型默认只能使用已开启的操作类别。请求发送、删除、抓包和文件操作需手动授权。可逐项审查操作，发送请求和打开独立浏览器另有确认。撤销仅覆盖最近一次本地修改，不会撤回网络或文件操作。AI 无法指定文件路径、执行 shell、修改自己的权限或获取本机密钥。

指令、路径、参数名、请求与环境名称、标签名、状态码和记录数量等上下文会发给配置的模型。不要在指令、路径或名称中放入私密数据。

## 抓包

只调试获得授权的地址。macOS 默认使用本机代理，沙盒可能限制独立启动 Chrome。独立 Chrome 会话使用临时配置，通过 CDP 查看当前标签的 HTTP 和 HTTPS 请求。默认只记录起始主机，可填写额外主机名。关闭抓包时关闭该浏览器。新标签页不在记录范围内。仅获取部分小于 2 MB 的文本响应。

本机 HTTP 代理只绑定 127.0.0.1。填写端口和允许的目标主机，然后将同一设备上的测试客户端指向该端口。不修改系统代理。未经允许的目标会被拒绝。HTTP 明文转发保留最多 256 KiB 请求体和 512 KiB 未压缩文本响应。HTTPS CONNECT 只显示隧道连接，不解密。暂停只停止记录，停止会终止连接。该模式独立直连目标，不能作为局域网开放代理。

记录上限 150 条，支持按方法、状态和路径筛选。捕获的文本可能包含隐私。HAR 导出只含请求元数据，省略查询参数、请求头、正文及 CONNECT 隧道。

## 数据和备份

集合、环境和历史默认明文保存在当前用户的应用数据目录。备份默认只选集合、环境和外观，过滤常见敏感头、查询参数及环境变量值。路径、正文、自定义字段仍可能含敏感信息。模型密钥、GitHub 令牌、浏览器路径及代理配置不进入备份。

本地和 GitHub 备份使用 AES-256-GCM 和 PBKDF2-HMAC-SHA256。密码至少 10 位，遗失无法恢复。恢复会先解密校验，再展示受影响分类，经确认后替换。未包含的分类保持原状。

GitHub 为手动备份。填写已有私有仓库 owner/repo 以及只授予该仓库 Contents 读写权限的令牌。确认后会更新默认分支的 polar-backup.json，历史版本保留在 Git 中。GitHub 备份限制 1 MB，较大备份请保存本地。测试使用本机模拟接口，没有上传用户数据。


## 可选的真实模型测试

通过安全的环境变量注入 POLAR_TEST_ENDPOINT、POLAR_TEST_MODEL 和 POLAR_TEST_KEY，运行 `dart test/responses_live.dart`。测试仅向所选模型发送固定示例，检查创建、保存与改名的预演结果。HTTP 会明文传输密钥，建议优先使用 HTTPS。公共 CI 不依赖真实密钥。
