# Privacy & Cloud-Translation Data-Boundary AI Auditor & Sender Policy Guard Studio

## 1. 背景与痛点
作为本地优先、强调数据主权的原生 macOS 邮件客户端，用户在开启云端 AI 翻译（OpenAI Chat / Responses API）时最核心的顾虑是**敏感邮件数据边界失控**：
1. **敏感发件人/域名误入云端自动翻译**：用户在阅读器随手勾选「外语自动翻译」或为某些发件人开启 `autoTranslate = true` 后，法务（legal/law）、金融银行（bank/stripe/billing）、税务薪资（hr/payroll/tax）、医疗（health/clinic）、安全凭据或 NDA 合作方邮件可能被自动发往云端模型翻译，而用户毫不知情。
2. **写信云端翻译开关与远程图片白名单缺乏风险审计**：`Settings -> Privacy` 已提供 `composeTranslateLocalOnly`（写信仅本地翻译）、`trustedSenders`（远程图片信任白名单）与 `senderPreferences`（发件人自动翻译/引擎策略），但彼此孤立展示，用户无法一眼看出哪些白名单发件人属于高追踪风险营销域名，或哪些发件人策略与隐私最小化原则冲突。
3. **缺少一键加固与双语合规文档输出**：企业/自由职业用户希望一键将所有高敏发件人降级为「仅 Apple 本机翻译（`.system`）」或「永不自动翻译（`autoTranslate = false`）」，一键撤回高追踪风险图片白名单，并导出中英双语的「个人/团队 AI 翻译与隐私数据边界策略说明」留档。

注：本功能聚焦 **Privacy × AI Translation 数据防泄漏边界与发件人策略守卫**（挂载于 `Settings -> Privacy`），与 `Settings -> AI` 下的 SQLite 翻译缓存记忆库（`ai-translation-memory-and-policy-hub-studio`）以及域名 SPF/DKIM/DMARC 认证态势（`ai-security-posture-bilingual-strategist-studio`）职责完全正交。

## 2. 产品目标与核心能力
在 `PlumePrivacyKit` 与 `PlumePrivacyUI` 中构建 **Privacy & Cloud-Translation Boundary AI Auditor & Sender Policy Guard Studio**，嵌入 `SettingsView+ConnectionPrivacy.swift` 的 `PrivacySettingsTab`：
1. **本地确定性「隐私 × 翻译边界」风险扫描引擎（`PrivacyTranslationGuardEngine`）**：
   - 实时扫描 `store.settings.ai`（是否云端 provider / 是否开启外语自动翻译）、`store.composeTranslateLocalOnly`、`store.senderPreferences`、`store.trustedSenders` 以及 `store.messages` 中的敏感发件人/主题线索；
   - 自动检测 4 类高价值数据边界风险：
     - `confidentialCloudAutoTranslate`：金融/法务/HR/医疗/政府/保密域名被配置为云端自动翻译（`autoTranslate == true` 且引擎非 `.system`）；
     - `composeCloudExposure`：当前存在敏感通信对象但 `composeTranslateLocalOnly == false`；
     - `trackerTrustedImageSender`：`trustedSenders` 白名单中包含营销追踪/群发/广告域（自动加载像素泄露 IP 与打开时间）；
     - `globalAutoTranslateUnguarded`：开启了全局外语自动翻译 + 云端模型，但尚未对检测到的敏感发件人设置「本机翻译 / 永不翻译」例外保护。
   - 计算 0–100 的 **Translation Privacy Guard Score** 与风险等级（`strong / moderate / attention`）。
2. **AI 双语数据边界深度审计官（Responses API）**：
   - 仅将**脱敏后的域名类别、策略元数据与风险计数**（严禁发送邮件正文或敏感明文内容！）发送给 `store.client.aiCompleteText(system:prompt:scenario:"analysis", outputLanguage:..., responseFormat:"json")`，输出：
     - 双语高管级隐私边界评估（EN + ZH-Hans 总结与核心建议）；
     - 逐项可执行的加固动作建议（带风险说明、推荐动作类型：`pinOnDeviceSystemTranslation` / `disableAutoTranslate` / `enableComposeLocalOnly` / `revokeTrustedSender`）；
     - 一份可直接复制分享的 **中英双语 AI 翻译数据边界策略备忘录（Bilingual Data-Boundary Policy Brief）**，清晰列出本地隔离域、云端允许范围与写信保护约定。
   - `--demo` 模式下未启用真实 AI 时，提供高度逼真的多域名隐私×翻译边界审计演示数据（覆盖 `billing@globalbank.example`、`legal@partner-law.example`、`promo@tracker-mail.example` 等），并允许真实体验每项一键加固动作。
3. **一键实时加固闭环**：
   - 点击「切换为本机翻译」：调用 `await store.rememberSenderTranslationPreference(for: sender, autoTranslate: true, displayMode: .bilingual, engine: .system)`；
   - 点击「设为永不自动翻译」：调用 `await store.rememberSenderTranslationPreference(for: sender, autoTranslate: false, displayMode: nil, engine: nil)`；
   - 点击「开启写信仅本机翻译」：调用 `store.setComposeTranslateLocalOnly(true)`；
   - 点击「撤回远程图片白名单」：调用 `await store.untrustSender(sender)`；
   - 支持「一键应用全部推荐加固（Apply All Recommended Guards）」批量闭环并实时重算健康分。

## 3. UI 入口与视觉规范
- **隐私设置摘要卡片（`PrivacyTranslationGuardCardView`）**：挂载于 `SettingsView+ConnectionPrivacy.swift` 的 `PrivacySettingsTab` 中（位于 `compose_translate_section` 下方、`trusted_section` 上方），采用 Plume Atelier 风格：显示边界健康分胶囊、检测到的风险计数（敏感云译 / 白名单追踪 / 写信保护状态）与「打开 AI 翻译隐私边界审计台」按钮。
- **工作室弹窗（`PrivacyTranslationGuardStudioSheetView`）**：`760x560` 3 标签工作台：
  - Tab 1：**数据边界风险雷达（Boundary Risk Radar）** — 健康分仪表卡、本地扫描出的风险项卡片与每项直达的一键加固按钮 + 「一键全部加固」按钮；
  - Tab 2：**AI 双语合规审计（AI Bilingual Audit）** — 强调「零正文上传，仅分析脱敏策略元数据」隐私徽章，展示 AI 双语评估与策略建议；
  - Tab 3：**双语隐私策略备忘（Bilingual Policy Brief）** — EN / ZH-Hans / 双语平行切换视图，一键复制 Markdown 备忘录。
- 全量 EN / ZH-Hans 双语对称文案（`PrivacyTranslationGuardL10n`），深浅色与高对比度模式清晰可读，零第三方依赖。

## 4. 非目标与约束
- 严禁向 AI 接口发送任何邮件正文、敏感凭据或完整个人邮箱隐私内容（Prompt 仅含脱敏域名/风险类别与策略开关状态）；
- 不触碰 `SettingsView+AI.swift`、`PrivacyPolicyDashboardView.swift` 或 Rust 后端；
- `PlumePrivacyKit` 仅依赖 `Foundation` 与 `PlumeModels`；
- 所有新增与修改文件严格控制在 ≤ 800 行。
