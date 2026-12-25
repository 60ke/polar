# Polar 验收矩阵

编号对应桌面 01–18 与手机 M1–M4。下列为复现路径及证据范围，不代表像素一致或真机验收。运行方式见 README，真实服务用例不进公共 CI。

| 编号 | 用户路径 | 验证与边界 |
|---|---|---|
| 01 | 新建、粘贴 cURL、自然语言生成 | ui_test、responses_live。生成不会自动发送 |
| 02 | HTTP 编辑、发送、复制、停止 | live、redirect_live、body_test。手动处理重定向，单次文本响应上限 5 MB |
| 03 | 深色主题、原始正文、表单及文件 | ui_test、body_test。上传字节留在当前会话 |
| 04 | Bearer、Basic、API Key、自定义请求头 | ui_test 覆盖面板布局，真实身份服务未接入 |
| 05 | WebSocket 连接、消息方向、筛选、详情、重新填入 | live 回声、ui_test 消息视图。二进制接收可查 Hex |
| 06 | 桌面启动独立 Chrome、手动本机代理 | live、forward_test。仅授权主机，不改操作系统代理 |
| 07 | 流量列表、筛选、暂停、详情、转请求 | live、forward_test、ui_test。CDP 限当前标签，HTTPS 代理隧道不解密 |
| 08 | 选两条历史对比 | ui_test 手机单列，桌面双列。有限前瞻对齐，非最短编辑脚本 |
| 09 | 集合筛选、批量移动复制、顺序运行 | ui_test 与 Linux 桌面三次本机发送。仅一级分组 |
| 10 | 环境切换、变量停用、保密、改名 | actions_test、archive_test、ui_test。保密标记不加密本机存储 |
| 11 | 历史、收藏、打开记录 | workflows_test、ui_test。保留最近 80 条 |
| 12 | 导入预览及导出 | formats_test、ui_test。OpenAPI JSON/YAML、Postman、HAR 为基础字段，不运行脚本 |
| 13 | AI 计划勾选、依赖校验、确认、撤销 | actions_test、workflows_test、ui_test、responses_live。外部操作不撤销 |
| 14 | 通用设置、主题、字号、快捷键 | ui_test 覆盖多尺寸布局和 Ctrl+Enter。按键固定 |
| 15 | AI 服务、模型列表、协议和权限 | models_test、body_test、live、responses_live。Claude 和 Ollama 未用真实账号联调 |
| 16 | 加密备份和恢复 | archive_test、workflows_test。GitHub 私有仓库接口以本地模拟验证，未上传个人数据 |
| 17 | 代理路由、自定义 PEM 与指纹 | archive_test、trust_live。证书限定会话与指定请求主机，不安装系统 CA |
| 18 | SSE 首帧、事件详情、暂停显示、导出 | live 与 ui_test 分片、心跳、多行、ID。仅最近 2000 条进入列表 |
| M1 | 新建、编辑和响应切换 | ui_test 320×568、390×844 |
| M2 | 本机代理、流量详情、返回列表 | ui_test 模拟记录与 forward_test 本机连接，无移动端独立 Chrome |
| M3 | 集合、历史、AI 导航 | ui_test 窄屏布局，触摸键盘待真机验证 |
| M4 | 设置、环境、权限 | ui_test 窄屏布局与环境切换，移动端文件选择器待真机验证 |

## 构建

工作流 verify.yml 为 Linux、Windows、macOS、Android APK、未签名 iOS 应用生成独立产物。以同一提交的 Actions 结果为准。Linux 运行本机回环集成测试与无头 Chrome，其他作业只做构建。打包成功不代表安装、签名、公证、系统权限或端到端真机操作通过。
