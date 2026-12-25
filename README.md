# Polar 0.5.2 · Flutter API 客户端

桌面端默认展开右侧 Polar AI。首页支持自然语言生成、粘贴完整 cURL 自动导入、直接新建 HTTP 请求、WebSocket 和浏览器抓包。生成后使用常规编辑器，生成或导入不会自动发出请求。窄屏下用底部导航切换请求、抓包、AI 和设置。

## 快速开始

Linux x64 解压后在 bundle 目录运行 ./polar，保留同级 data 和 lib。需要 GTK 3 和支持 OpenGL 的桌面环境。

使用 Flutter 3.50.4、Dart 3.14.4。进入源码目录执行

```sh
flutter pub get
dart analyze
flutter test
tool/linux/isolated.sh dart test/live.dart
tool/linux/isolated.sh dart test/redirect_live.dart
tool/linux/isolated.sh dart test/trust_live.dart
flutter build linux --debug --no-pub -t test/desktop_agent.dart
tool/linux/isolated.sh build/linux/x64/debug/bundle/polar
flutter build linux --release
```

Linux 测试入口需要 Xvfb、xauth 和 dbus-run-session。它使用独立 HOME、显示器和无服务激活目录的私有总线，不连接日常桌面或钱包。桌面回归用本机模型协议服务和测试文件选择器，使用回环端口 18765、18766。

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

## Linux 中文输入

KDE Wayland 使用 KWin 管理的 Fcitx 5 时，Polar 会优先通过 Wayland 定位输入法候选框，避免副屏窗口坐标被当作全局坐标。不修改系统输入法设置。X11、未启用 KWin 输入法或使用其他输入法时沿用原有配置。输入法组词期间，Ctrl+Enter 不触发生成或发送。

## JSON 阅读与编辑

JSON 请求体支持实时语法高亮和手动格式化。格式化保留原始数字写法、转义字符及同名字段。响应体中超过 120 个字符的字符串默认显示首尾预览，点击「展开长值」查看全部。工具栏复制始终保留完整值，「原始」显示服务返回的文本。为避免大响应阻塞界面，格式化后超过 5 万字符时隐藏行号，原文超过 10 万字符时使用分块查看。

## AI 操作

在设置的 AI 服务页输入完整接口地址、模型 ID 和本次会话密钥。支持 Responses、OpenAI 兼容、Claude 和 Ollama 的 OpenAI 兼容接口。配置模型后，使用原生工具调用。模型通过 inspect 申请读取数据，通过 execute 提交有序操作，接收执行回执并决定下一步。普通回复中的 JSON 或 cURL 不会自动执行。模型须支持对应接口的工具调用。每轮任务最多 9 次模型请求和 12 次工具调用。失败后禁止模型自动重试，取消后终止执行。直接粘贴 cURL 或 URL 时在本地解析。未配置模型时支持 cURL、URL、带明确网址的简单指令和部分环境改名指令。

可尝试“创建 GET https://example.org 并保存到演示集合”“把当前请求的 pageSize 改为 50”“复制 dev 环境为 qa 并切换过去”。模型默认只能使用已开启的操作类别。请求发送、删除、抓包和文件操作需手动授权。可逐项审查操作，发送请求和打开独立浏览器另有确认。撤销仅覆盖最近一次本地修改，不会撤回网络或文件操作。AI 无法指定文件路径、执行 shell、修改自己的权限或获取本机密钥。

在右侧加号上右键或长按可切换本次运行中的最近 20 个对话。仅向同一接口发送当前对话最近 6 次指令和操作摘要。读取参数值、请求正文、响应、历史、变量和抓包数据时，先预览脱敏结果并确认，单次最多 16000 字符。

指令、路径、参数名、请求与环境名称、标签名、状态码和记录数量等上下文会发给配置的模型。不要在指令、路径或名称中放入私密数据。

## 抓包

只调试获得授权的地址。macOS 默认使用本机代理，沙盒可能限制独立启动 Chrome。独立 Chrome 会话使用临时配置，通过 CDP 查看当前标签的 HTTP 和 HTTPS 请求。默认只记录起始主机，可填写额外主机名。关闭抓包时关闭该浏览器。新标签页不在记录范围内。仅获取部分小于 2 MB 的文本响应。

本机 HTTP 代理只绑定 127.0.0.1。填写端口和允许的目标主机，然后将同一设备上的测试客户端指向该端口。不修改系统代理。未经允许的目标会被拒绝。HTTP 明文转发保留最多 256 KiB 请求体和 512 KiB 未压缩文本响应。HTTPS CONNECT 只显示隧道连接，不解密。暂停只停止记录，停止会终止连接。该模式独立直连目标，不能作为局域网开放代理。

记录上限 150 条，支持按方法、状态和路径筛选。捕获的文本可能包含隐私。默认 HAR 只含请求元数据。向 AI 明确要求导出可重放的 HAR，确认后可额外保留脱敏查询、请求头和文本请求体。不会导出响应正文及 CONNECT 隧道。

## 数据和备份

集合、环境和历史默认明文保存在当前用户的应用数据目录。备份默认只选集合、环境和外观，过滤常见敏感头、查询参数及环境变量值。路径、正文、自定义字段仍可能含敏感信息。模型密钥、GitHub 令牌、浏览器路径及代理配置不进入备份。

本地和 GitHub 备份使用 AES-256-GCM 和 PBKDF2-HMAC-SHA256。密码至少 10 位，遗失无法恢复。恢复会先解密校验，再展示受影响分类，经确认后替换。未包含的分类保持原状。

GitHub 为手动备份。填写已有私有仓库 owner/repo 以及只授予该仓库 Contents 读写权限的令牌。确认后会更新默认分支的 polar-backup.json，历史版本保留在 Git 中。GitHub 备份限制 1 MB，较大备份请保存本地。测试使用本机模拟接口，没有上传用户数据。


## 可选的真实模型测试

通过安全的环境变量注入 POLAR_TEST_ENDPOINT、POLAR_TEST_MODEL 和 POLAR_TEST_KEY，运行 `dart test/responses_live.dart`。测试仅向所选模型发送固定示例，检查创建、保存与改名的预演结果。HTTP 会明文传输密钥，建议优先使用 HTTPS。公共 CI 不依赖真实密钥。

## 多语言代码生成

新建页粘贴 cURL，进入编辑器后选择「代码」。宽屏与 Polar AI 共用右栏，窄屏和抓包详情使用弹窗。选择客户端和缩进后复制代码。生成不会发送请求、调用 AI 或执行脚本。请求中手写的认证信息会出现在代码中，请在分享或运行前检查。环境变量保留模板，附件使用 SELECT_FILE 占位，实际支持情况取决于目标客户端。不要直接运行来自未知来源的请求生成的代码。

使用 [Postman Code Generators 2.1.1](https://github.com/postmanlabs/postman-code-generators) 的 35 种输出组合。生成器通过 QuickJS 本地运行。assets/snippets.js 为浏览器适配后打包压缩的依赖，许可证见 assets/snippets.LICENSE.txt。Flutter 构建需 Git 和 CMake，dart_qjs 构建钩子会下载 quickjs-ng。用户无需安装 Node。更新生成器时在 tool/codegen 运行 npm ci 和 npm run build，然后在项目根目录运行 flutter test test/snippets_test.dart。

## Linux x86_64 安装与打包

从 Actions 下载 polar-linux 并解压，进入版本目录运行 `sha256sum -c SHA256SUMS` 核对文件。三种格式任选其一，建议使用带 GTK 3 和 glibc 2.38 或更高版本的现代 Linux 桌面。

- 单文件版运行 `chmod +x Polar-0.5.2-linux-x86_64 && ./Polar-0.5.2-linux-x86_64`。无需安装，运行时解包到独立的临时目录，正常退出自动清理。如果 /tmp 禁止执行，可指定允许执行的 TMPDIR。
- Debian / Ubuntu 运行 `sudo apt install ./polar_0.5.2-1_amd64.deb`。
- Fedora 运行 `sudo dnf install ./polar-0.5.2-1.x86_64.rpm`。

安装后可从应用菜单或终端运行 `polar`。打包需 Go 1.23+、zip、dpkg-deb 和 rpmbuild。先构建 Flutter Linux release，运行 `tool/linux/package.sh`，产物位于 build/dist/版本号。用 `xvfb-run -a tool/linux/check.sh` 校验并启动三种产物，测试还需要 xdotool、desktop-file-utils、rpm2cpio 和 cpio。

## 模型列表与图标

在「设置 → AI 服务」填写接口地址及所需的 API Key，点击「获取模型」。支持搜索、刷新、选择后自动保存，也可直接输入模型 ID。Responses、OpenAI 兼容及 Claude 使用对应服务路径下的 models 接口，Claude 支持分页。Ollama 使用 /api/tags。列表请求沿用网络代理，不跟随 HTTP 重定向。列表只表示服务返回了该 ID，能否调用请使用「测试连接」验证。密钥只在本次运行中保留。

各平台图标来自 assets/polar.svg。需要更新图标时，在装有 ImageMagick 和 @resvg/resvg-js 2.6.2 的开发环境运行 `node tool/linux/render_icon.cjs`。生成的图标已纳入版本控制，常规构建无需执行该步骤。

## 浏览器 cURL 导入

将浏览器复制的多行 cURL 粘贴到新建页，会在本地解析并打开编辑器。支持 -b、--cookie 和 Cookie 请求头，独立的 x-token 等请求头会保留。导入不会自动发送请求，也不会读取 Cookie 文件。请求可能包括登录凭据，分享、导出或保存前请先检查。
