# Spec: Compose Plus-Alias Generator & Recipient Domain Matrix（写信 `+别名` 隐私生成与外部收件人分组矩阵）

## 1. 背景与痛点
在撰写对外邮件或多人抄送邮件时，重度用户常面临两大隐私与误发痛点：
1. **外部群发收件人结构不透明**：To/Cc/Bcc 混杂内外部多个域名、重复收件人地址，或把多个外部客户误填在 To/Cc 导致彼此邮箱泄露，发送前缺少一眼看清「按域名分组的收件人矩阵」与一键清理/转密送工具。
2. **缺少零摩擦的 `+tag` 隐私子地址（RFC 5233 Plus-Addressing）**：对陌生服务商、客户或工单发信时，用户常希望用 `alice+vendor@fastmail.com` 追踪回复与防泄露，却需要手动拼写并记忆是否支持 `+` 子地址。

## 2. 产品目标与核心能力
1. **收件人域名矩阵分析引擎（`ComposeRecipientMatrixEngine`）**：
   - 解析 `to` / `cc` / `bcc` 字符串中的标准收件人列表（兼容 `Display Name <user@domain.com>` 与裸邮箱）。
   - 自动依据当前发件账号域名将收件人归类为 **内部域（Internal）** 与 **外部域（External）**，统计各域名人数及所属字段（To/Cc/Bcc）。
   - **重复收件人检测与一键去重**：识别跨字段或同字段重复邮箱（大小写无关），提供保留高优先级字段（To > Cc > Bcc）的无损一键去重变换。
   - **隐私转密送（Move External to Bcc）**：当存在 ≥ 2 个外部收件人位于 To/Cc 时，提供一键将外部收件人安全移至 Bcc 的变换（保留内部同事在 To/Cc）。
2. **RFC 5233 `+别名` 隐私生成器**：
   - 根据发件账号域名/服务商（Gmail、Fastmail、Outlook/M365、iCloud、Proton、自定义等）识别子地址支持能力。
   - 根据首个外部收件人域名或主题自动推荐干净的 ASCII slug 标签（如 `stripe`、`acme`、`invoice`），支持自定义标签输入与最近标签历史（`UserDefaults` 持久化，最多 8 条）。
   - 一键复制生成的 `local+tag@domain` 隐私别名，或一键插入到剪贴板/草稿签名提示（零破坏现有发件人字段，不依赖后端新增 RPC）。
3. **写信头部轻量入口 + Atelier 矩阵浮层**：
   - 在 `ComposeWindowView+Header.swift` 的 `From` 行右侧新增紧凑的「收件人矩阵 & +别名」胶囊按钮（有外部域或重复地址时自动高亮计数微标，如 `2 外部域` / `1 重复`）。
   - 点击打开 `ComposeRecipientMatrixPopoverView`，分两栏/两段呈现：
     - **收件人域名矩阵**：内外域分组清单、重复警告条 +「一键去重」、外部多人提示 +「外部转密送」；
     - **`+别名` 隐私生成器**：当前账号子地址支持状态、自动推荐标签胶囊、自定义输入框、实时预览结果与一键复制。
   - `--demo` 模式下提供「填充多域演示样本」按钮，便于一键预览完整矩阵、去重与 `+别名` 生成体验。

## 3. 技术与架构约束
- 零第三方 Swift 依赖；全部纯逻辑引擎与 L10n 放在 `PlumeModels`。
- 严格避让 `ComposeWindowView+Toolbar.swift`（已被在途票占用），仅在 `ComposeWindowView+Header.swift`（当前 635 行）做 ≤ 25 行轻量接入，保持远低于 800 行红线。
- 完整单元测试覆盖：多格式地址解析、内外域分类、跨字段去重优先级、外部转 Bcc 保护逻辑、RFC 5233 子地址生成与非法字符清洗、以及 EN/ZH L10n 键对称性。
