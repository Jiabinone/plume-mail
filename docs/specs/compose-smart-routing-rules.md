# Spec: Compose Smart Routing Rules Studio (`compose-smart-routing-rules-01`)

## 1. 背景与痛点
同时管理 2 个以上邮箱账号或客户项目的创始人、工程师、顾问与运营人员，在写信时极易犯下代价高昂的疏漏：
- 给客户发信忘记切换成正确的 `From` 工作账号/身份；
- 给特定客户域名发信忘记抄送（`CC`）法务、PM 或合伙人；
- 发送报价/账单/合同类邮件忘记密送（`BCC`）CRM 或归档邮箱；
- 忘记在主题前添加统一项目前缀（如 `[Acme]`）。

Plume Mail 现有的 `ComposeIdentityMatcher` 仅做基于账号邮箱域名的被动启发式提醒，用户无法自定义可执行的 `From + CC + BCC + 主题前缀` 智能路由规则。

## 2. 产品目标与核心能力
1. **规则模型与草稿输入（`ComposeRoutingModels.swift`）**：
   - `ComposeRoutingMatchField`：`.recipientDomain`、`.recipientAddress`、`.subjectKeyword`。
   - `ComposeRoutingMatchOperator`：`.equals`、`.endsWith`、`.contains`。
   - `ComposeRoutingRule`：`id`、`name`、`isEnabled`、`priority`、`matchField`、`matchOperator`、`pattern`、`targetAccountId`（可选）、`autoCcAddresses`、`autoBccAddresses`、`subjectPrefix`（可选）、`note`。
   - `ComposeRoutingDraftInput`：当前 `accountId`、`to`、`cc`、`bcc`、`subject`、`availableAccounts`。
   - `ComposeRoutingActionDiff` / `ComposeRoutingSuggestion` / `ComposeRoutingEvaluation`：精确表达每条命中规则仍需补齐的动作（切换 `From`、缺失 `CC`、缺失 `BCC`、缺失主题前缀），并自动检测多条规则之间的 **`targetAccountId` 冲突**。
2. **纯 Swift 确定性匹配与幂等应用引擎（`ComposeRoutingEngine.swift`）**：
   - 安全解析 `"显示名" <user@domain.com>` 与逗号/分号分隔的多收件人字符串，规范化小写与域提取。
   - 100% 幂等：已在 `From`、`CC`、`BCC` 或主题前缀中的项自动跳过，绝不重复追加。
   - 提供纯函数 `apply(suggestions:to:)` 返回更新后的 `(accountId, cc, bcc, subject, addedBcc)`，按优先级解决多规则冲突并保留最高优先级 `From` 目标。
   - 内置 3 条即插即用起始模板（客户域名自动抄送、发票/报价自动密送归档、高管/董事会身份切换）与 JSON 导入/导出（带去重）。
   - `--demo` 模式预置 2 条中英双语示例规则（如 `@acme-client.example` -> 自动切换工作账号/抄送 `ops@` 并加 `[Acme]`；`invoice` / `发票` -> 自动密送 `finance@`）。
3. **本地持久化（`ComposeRoutingStore.swift`）**：
   - `UserDefaults` JSON 持久化（可注入测试 suite；`--demo` 下纯内存隔离不触碰用户真实偏好）。
   - 支持 CRUD、启停切换、上下优先级调序及批量合并导入。
4. **干净无冗余原生 UI**：
   - **写信窗智能路由建议条（`ComposeRoutingSuggestionBarView.swift`）**：挂载在 `ComposeWindowView+Header.swift` 的 `ComposeIdentityBannerView` 正下方。**重要设计约束（吸取 UI QA #9 教训）**：当无规则命中时返回 `EmptyView()`，绝不在默认写信窗占用多余空行！命中时展示紧凑 Atelier 建议条（列出将切换的 `From` / 追加 `CC` / `BCC` / 主题前缀，如有 `From` 冲突给出警告徽章），提供「应用」、「全部应用」、「管理规则」与「忽略」按钮；若追加了 `BCC` 自动展开 `showBccField = true`。
   - **设置页入口卡片（`ComposeRoutingSettingsCardView.swift`）**：在 `SettingsView+Rules.swift`（当前仅 431 行）中以最小接线挂载独立卡片，显示已启用规则计数与「管理路由规则…」按钮打开工坊弹窗。
   - **路由规则工坊弹窗（`ComposeRoutingStudioSheetView.swift`，`760×580`）**：
     - 规则列表（启停开关、优先级 `↑`/`↓`、动作摘要胶囊、编辑/删除）；
     - 内联规则编辑器（名称、匹配字段/操作符/模式、目标 `From` 账号选择、自动 CC/BCC 输入、主题前缀、备注）；
     - 实时演练模拟器（输入测试收件人与主题，即时高亮命中规则与预期 diff）；
     - 一键模板库与 JSON 导入/导出（`NSOpenPanel` / `NSSavePanel`）。
5. **100% EN / ZH-Hans 双语对齐（`ComposeRoutingL10n.swift`）**。

## 3. 架构约束与非目标
- **严禁第三方 Swift 依赖包**；遵循文件行数红线（`ComposeWindowView+Header.swift` 683 行仅增 ~20 行 -> ~703 行，`SettingsView+Rules.swift` 431 行仅增 ~4 行）。
- 无命中规则时不在写信窗渲染任何额外占位行或独立按钮行。
- **非目标**：不自动静默修改用户草稿（必须显式点击「应用 / 全部应用」以保证零意外发信）；不修改 Rust 后端与 IMAP/SMTP 发送管线。

## 4. 验证方案
- 单元测试（`ComposeRoutingRulesTests.swift`）：覆盖 `"Name <addr>"` 解析、域名/地址/主题关键词 3 类匹配与 3 种操作符、幂等去重应用、多规则优先级与 `From` 冲突检测、Store 持久化/调序/合并导入与 `--demo` 隔离、JSON 编解码往返、L10n EN/ZH 100% 键与占位符对称性。
- 视觉 QA：`--demo --open-settings rules`（Light/Dark × EN/ZH）验证设置卡片与工坊弹窗排版。
