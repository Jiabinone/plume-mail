# 原生本地 .eml / .mbox 归档浏览器与安全预览工坊

## 1. 背景与痛点
Plume Mail 坚持「本地优先、零数据锁定」，在 Rust CLI 侧已具备 `plume archive inspect` 与 `mbox`/`eml` 导出能力。但 macOS 原生客户端内目前**没有任何 GUI** 可以直接打开、浏览、检索或安全预览磁盘上的 `.eml` 单封邮件或 `.mbox` 归档文件（如 Gmail Takeout 导出、Apple Mail / Thunderbird 归档、法务/财务证据邮件）。用户不得不切回终端或依赖臃肿的第三方客户端。

## 2. 目标
1. **纯 Swift 零依赖解析引擎 (`LocalArchiveParser`)**：
   - 支持单封 `.eml`（RFC 5322）与多封 `.mbox`（`From ` 分隔符与 `>From ` 反转义）解析；
   - 支持折叠邮件头展开、`From`/`To`/`Cc`/`Subject`/`Date`/`Message-ID` 提取与 **RFC 2047 编码字解码**（Base64 `=?...?B?...?=` 与 Quoted-Printable `=?...?Q?...?=`，覆盖 UTF-8、ISO-8859-1、GB18030/GBK/GB2312）；
   - 支持基础 MIME `multipart/*`（嵌套 `alternative` / `mixed` / `related`）、`text/plain`、`text/html` 正文解码（Base64 / Quoted-Printable）及附件元数据与原始字节提取（严格限制单文件与总大小上限以防 OOM）；
   - 隐私安全净化：为 HTML 正文提取纯文本安全预览，识别并统计 `<script>`、远程 `http(s)` `<img src>` 与 CSS `url(...)` 追踪器数量，默认完全阻断远程加载与脚本执行（仅纯文本/安全渲染，绝不发起任何网络请求）；
   - 安全导出：支持单封导出 `.eml`、筛选结果导出标准 `.mbox`、单封/批量复制 Markdown 纪要、保存附件（严格清理文件名防止 `../` 路径穿越）。
2. **原生浏览与检索工坊 (`LocalArchiveInspectorSheetView`)**：
   - 入口：`SettingsView+ConnectionPrivacy.swift` 的 `ConnectionSettingsTab` 内嵌 `LocalArchiveSettingsCardView`（紧邻 `StorageAndSyncHealthView`，只新增 1 行组件引用，保持宿主清爽）；
   - 支持 `NSOpenPanel` 选择 `.eml`/`.mbox` 及窗口内**拖拽打开（Drag & Drop）**；
   - 左侧消息列表支持关键词（主题/发件人/收件人/正文）、仅含附件筛选与排序（最新/最旧/最大）；
   - 右侧预览区呈现结构化邮件头（发件人/收件人/抄送/时间/Message-ID）、隐私安全徽章（已拦截脚本与远程追踪器数）、`纯文本 / 原始源码` 切换、附件清单与一键安全保存按钮；
   - 顶部工具栏提供「打开文件…」「加载示例归档」「导出筛选 `.mbox`」；
   - 内置高质量 `--demo` 示例归档（中英混合 5 封真实感 `.mbox` 样例，含 HTML 追踪像素演示、RFC 2047 中文主题、附件元数据），在 `--demo` 模式下首次打开自动加载，方便无文件环境体验与 Zero-Hijack 视觉验收。
3. **双语本地化 (`LocalArchiveL10n`)**：独立 `en` / `zh-Hans` 字典，双语键集对称并受单测校验。

## 3. 非目标（Non-Goals）
- 不修改任何 Rust crate、daemon RPC 或 SQLite 数据库；
- 不将归档内容自动写入远程 IMAP/Gmail 账户；
- 不在预览中使用允许 JS 或外网请求的 WebView；
- 不支持读取加密 S/MIME/PGP 密文信体（仅标注附件/MIME 类型）。

## 4. 安全与性能红线
- 零第三方 Swift 依赖；
- 单文件读取与解析设置显式大小保护（如默认读取上限 64 MB，单封解析上限 500 封并展示「已达预览上限」提示），防止超大 Takeout `.mbox` 撑爆内存；
- 附件文件名导出前强制剥离目录分量、空字符与危险控制字符，杜绝路径穿越；
- 所有新建生产 `.swift` 文件 ≤ 800 行，测试文件 ≤ 1,000 行；`SettingsView+ConnectionPrivacy.swift` 现 431 行，改后 ≤ 440 行。
