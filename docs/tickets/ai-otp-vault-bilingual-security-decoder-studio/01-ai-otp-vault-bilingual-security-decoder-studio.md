# Ticket: ai-otp-vault-bilingual-security-decoder-studio-01

## 目标
基于 [spec](docs/specs/ai-otp-vault-bilingual-security-decoder-studio.md)，在验证码金库（`--view otp`，`OtpVaultCommandBarView`）交付端到端可用的 **OTP 验证码金库 AI 多语种授权解码、突发异常雷达与安全申诉工作室**。

## 极速零编译模式硬约束
- **严禁编写单元测试文件，严禁运行 `cargo test` / `swift test` / `cargo check` / `swift build` / `scripts/check-file-lines.sh`**（编译、红线检查与实景 AI/UI 验收统一在每 3 轮验收轮集中执行）。
- 专注一次写出**高质量、严格可编译、符合 Swift 6 并发规则**的生产代码；自觉控制每个文件 ≤ 800 行；保证 EN/ZH 所有 L10n 键完全对称；严禁写入任何真实 API Key 或引入第三方包。

## 仅允许新建/修改的文件（`owned_paths`）
1. `apple/Sources/PlumeTriageKit/OtpVaultAiDecoderModels.swift`（新建）
2. `apple/Sources/PlumeTriageKit/OtpVaultAiDecoderEngine.swift`（新建）
3. `apple/Sources/PlumeTriageKit/OtpVaultAiDecoderL10n.swift`（新建）
4. `apple/Sources/PlumeTriageUI/Views/OtpVaultAiDecoderDrawerView.swift`（新建）
5. `apple/Sources/PlumeTriageUI/Views/OtpVaultAiSecuritySheetView.swift`（新建）
6. `apple/Sources/PlumeApp/Views/OtpVaultCommandBarView+AiDecoder.swift`（新建）
7. `apple/Sources/PlumeApp/Views/OtpVaultCommandBarView.swift`（仅最小接线改动，勿触碰 `MessageListView.swift`）

> 注意：严禁触碰 `SentReply*` 或 `MessageListView.swift` 等未列出的文件。

## 详细实现步骤

### 1. `PlumeTriageKit` 模型、引擎与本地化
- **`OtpVaultAiDecoderModels.swift`**：
  - `OtpAuthActionCategory`：`signIn`、`passwordReset`、`paymentOrTransfer`、`securityChange`、`suspiciousPhishing`（含图标、风险基线、本地化标签）。
  - `OtpSecurityRiskLevel`：`routine`、`elevated`、`highRisk`。
  - `OtpBurstAnomalyReport`：`recentBurstCount`（15 分钟内）、`distinctServicesCount`、`isAnomalous`、`summaryHeadline`、`flaggedMessageIds`。
  - `OtpExtractedSecurityFacts`：`serviceName`, `senderDomain`, `detectedLanguage`, `ipAddress`, `location`, `deviceInfo`, `amountDisplay`, `expiryDisplay`。
  - `OtpSecurityFactGuard`：`checkedFactCount`, `preservedFactCount`, `missingFacts`, `otpLeakBlocked`, `passed`。
  - `OtpVaultAiDecodeResult`：`messageId`, `actionCategory`, `riskLevel`, `plainLanguageWarning`, `bilingualActionSummary`, `originalExcerpt`, `translatedExcerpt`, `facts`, `safetyChecklist`, `factGuard`, `glossaryTermCount`, `usedLiveAi`, `cached`, `generatedAt`。
  - `OtpIncidentResponseMode`：`unauthorizedAttemptReport`、`phishingSpoofReport`、`teamSecurityAlert` 与 `OtpVaultAiIncidentDraft`（`subject`, `body`, `targetLanguage`, `backTranslation`, `factGuard`, `usedLiveAi`）及 6h TTL 缓存信封。
- **`OtpVaultAiDecoderEngine.swift`**：
  - 本地零延迟预分析：`analyzeBurstAnomalies(messages:now:localeCode:)` 与 `localPreAssess(message:body:code:localeCode:)`（探测语种、高危关键词、IP/金额/设备/域名信号与动作初判）。
  - 安全硬防线 `redactOtpCodes(in text: String, codes: [String]) -> (sanitized: String, redactedCount: Int)`：确定性拦截并替换任何原样或带空格/连字符的 OTP 验证码，保证申诉草稿零泄露。
  - Prompt 构造器：`buildDecodePrompt(...)` 与 `buildIncidentDraftPrompt(...)`，注入 `TranslationGlossaryEntry` 活跃规则，明确禁止在申诉草稿中包含原始 OTP 验证码，要求 `ai.translate_text` 在 `translated_body` 返回严格 JSON。
  - 容错 JSON 解析器 + 确定性 Fact Guard（校验服务名/域名/IP/金额保真 + 验证 `otpLeakBlocked`）+ FNV-1a 64-bit 6h 缓存键编解码（`otp_ai_decode_v1:` / `otp_ai_incident_v1:`）。
  - 丰富多语种 `--demo` 演示夹具（EN GitHub SSO / JA 银行汇款或云控制台登录警报 / DE Stripe 提现验证），提供逼真的高危提示、双语对照译文与脱敏申诉草稿。
- **`OtpVaultAiDecoderL10n.swift`**：
  - 完整对称的 `en` 与 `zh-Hans` 双语词条字典与格式化辅助。

### 2. `PlumeTriageUI` 抽屉与安全解码 Studio Sheet
- **`OtpVaultAiDecoderDrawerView.swift`**（`package struct`）：
  - 适配窄列表顶部的紧凑 Atelier 状态条（绝不横向溢出）：展示当前 Hero OTP 的动作分类与风险胶囊（或队列突发异常预警徽章）、检测到的语种标签，以及主触发按钮「AI 安全解码」（`sparkles` + `accentAi` 视觉层次）。
- **`OtpVaultAiSecuritySheetView.swift`**（`package struct`）：
  - 约 `840 x 620` Atelier Studio Sheet：
    - 顶部突发异常雷达条（当 15 分钟内存在多封验证码或跨国异动时亮起警告；常规时显示安全状态）+ 目标语种 Picker + 术语锁徽章（`TranslationGlossaryStore.shared`）+ 强制刷新与关闭按钮。
    - 左侧/顶栏 OTP 消息选择器（列出当前 OTP 队列及语种/风险点标，支持切换任意一封解码，自动水合 `store.selectedDetail` 或调用 `store.api.getMessage` 拉取完整正文）。
    - 主内容 Tab 1「双语授权解码」：高可见度动作类型与风险判决横幅、一句白话操作后果说明、结构化安全事实网格（IP/地区/设备/金额/发件域/过期时间）、原文 vs 双语对照译文卡片、核验清单与 Fact Guard 徽章。
    - 主内容 Tab 2「非本人操作 / 安全申诉」：3 种响应模式切换、服务商语种选择（默认自动匹配原邮件语种）、**OTP 自动脱敏保护徽章**、草稿正文编辑预览、**即时回译核验条**、一键「打开写信（`store.openCompose(...)`）」与「复制安全通报」。
  - 实时 AI 调用：开启 AI 时先查 `store.api.getTranslationCache` → 未命中则调 `store.api.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 并写回缓存；每份草稿落盘/展示前必经 `OtpVaultAiDecoderEngine.redactOtpCodes` 兜底脱敏；`--demo` 且未开实时 AI 时提供完整多语种演示体验。

### 3. `PlumeApp` 极薄接线
- **`OtpVaultCommandBarView+AiDecoder.swift`**：扩展 `OtpVaultCommandBarView`，提供 `aiSecurityDrawerSection` 与 `OtpVaultAiSecuritySheetView` 挂载封装（显式 `import PlumeTriageUI` / `import PlumeTriageKit`）。
- **`OtpVaultCommandBarView.swift`**：
  - 增加 `let store: AppStore` 属性和 `@State var showAiSecurityStudio: Bool = false`，在同文件底部 `extension MessageListView` 的 `OtpVaultCommandBarView(...)` 初始化处传入 `store: store`（无需修改 `MessageListView.swift`）。
  - 在命令栏 `VStack` 内（`heroCard` / `noActiveHeroBanner` 下方）插入 `aiSecurityDrawerSection`，并挂载 `.sheet(isPresented: $showAiSecurityStudio)`。

## 完成自查清单（无需跑命令）
- [ ] 所有修改严格限定在 `owned_paths` 内，未触碰 `MessageListView.swift` 或任何 `SentReply*` 文件。
- [ ] 所有文件 ≤ 800 行，无 `@_exported import`，无第三方依赖。
- [ ] 申诉草稿路径经过确定性 OTP 明文脱敏防线保护。
- [ ] `OtpVaultAiDecoderL10n` 中 `en` 与 `zh-Hans` 键集完全对称。
