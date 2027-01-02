# OTP Vault AI Multilingual Authorization Decoder, Burst-Anomaly Radar & Security Escalation Studio

## 1. 背景与痛点
验证码金库（`--view otp`，`OtpVaultCommandBarView`）是 Plume Mail 的核心智能视图之一，目前已支持按新鲜度分组、Hero 快捷复制和自动归档。但跨国办公用户在收到海外银行、云平台或 SaaS 服务发来的外语验证码邮件（英文 / 日文 / 德文 / 法文等）时，经常面临极高风险盲区：
- **看不清授权动作性质**：同样是 6 位数字，究竟是普通登录验证、重置密码、新增 API Key，还是大额汇款/打款确认（如 `¥450,000` / `$4,500`）？
- **难以察觉撞库/突发攻击**：短时间内连续收到多家海外服务登录验证码，缺乏全局突发异常（Burst Anomaly）预警；
- **疑似非本人操作时响应慢**：发现异常登录或可疑钓鱼验证码后，需要立刻用对方服务商语种起草一封**不泄露原始验证码**的「非本人操作 / 安全冻结申诉」邮件。

## 2. 产品目标与核心能力
在 `OtpVaultCommandBarView` 顶部命令栏内无缝集成紧凑的 **AI 验证码安全双语解码条** 及完整的 **OTP 安全解码与安全申诉工作室 Sheet**（`PlumeTriageKit` + `PlumeTriageUI` + `PlumeApp`）：

1. **确定性本地预扫描 + 突发异常雷达（Zero-Latency Local Signal）**：
   - 自动扫描当前 OTP 视图邮件队列，计算突发频次（如 15 分钟内 ≥ 3 封验证码或跨服务连发）、发件域与正文语种分布、疑似高危授权动作关键词（密码重置、提现/转账、MFA/密钥绑定、新设备登录）、以及提取 IP/地区/设备/金额/有效期等关键事实。
   - **安全铁律**：严禁在外发安全申诉草稿中泄露原始验证码数字（自动脱敏为 `[REDACTED OTP]`）！

2. **真实 Responses API 多语种授权解码与双语对照**：
   - 经由 `store.api.aiTranslateText(subject:body:targetLanguage:tone:glossary:)` 发送结构化 JSON 提示词（注入活跃 `TranslationGlossaryStore` 术语锁），将外语验证码邮件解码为：
     - **授权动作分类（Action Category）**：`signIn`（登录验证）、`passwordReset`（密码重置）、`paymentOrTransfer`（支付/转账授权）、`securityChange`（MFA/API 密钥/设备变更）、`suspiciousPhishing`（高疑钓鱼诱导）。
     - **风险评级（Risk Level）**：`routine`（常规低风险）、`elevated`（需核对上下文）、`highRisk`（高危！输入前务必确认）。
     - **白话双语动作解读 + 原文逐段双语译文**：用用户母语（ZH/EN）一句话讲清「如果你输入这个验证码，将立即生效什么操作」，并提供原文对照译文。
     - **结构化上下文事实卡片**：服务商、请求 IP/地理位置、设备/浏览器、涉及金额（若有）、过期时间、发件人域名一致性检查。
   - **确定性 Fact Guard 事实守卫**：校验 IP、金额、过期分钟数、发件域名与服务名在 AI 解码与申诉草稿中的保真性，同时反向强制校验「申诉草稿绝对未包含原始 OTP 验证码明文」（`otpLeakBlocked == true`）。

3. **一键「非本人操作」跨语言安全申诉 / 账户保护草稿工作室**：
   - 支持 3 种应急响应模式：`unauthorizedAttemptReport`（非本人操作紧急通报与冻结）、`phishingSpoofReport`（向安全团队举报仿冒钓鱼邮件）、`teamSecurityAlert`（内部 IT/安全团队双语预警）。
   - 自动匹配服务商/邮件原语种（支持手动切换 `EN/JA/ZH/DE/FR/ES/KO`），预填脱敏后的时间戳、来源 IP、设备与邮件主题，附带**即时回译核验条（Back-Translation）**，支持一键「打开写信（`store.openCompose(...)`）」或「复制双语安全记录」。

4. **FNV-1a 6h SQLite KV 持久化缓存 & 高保真 `--demo` 多语种验证码夹具**：
   - 按消息 ID + 内容哈希 + 界面语种 + 术语指纹生成 FNV-1a 缓存键（`otp_ai_decode_v1:` / `otp_ai_incident_v1:`），读写 `translation.cache_get`/`set`（6 小时 TTL）。
   - `--demo` 模式下提供高保真多语种验证码安全解码演示（含英文 GitHub 新设备授权、日文 AWS Tokyo / 银行转账高危验证码警示、德文 Stripe 结算验证与 10 分钟突发异常信号），离线流畅可用，开启 AI 后无缝走真实 Responses API。

## 3. 架构与模块划分
- **`PlumeTriageKit`**（纯 Swift，全部 `public`）：
  - `OtpVaultAiDecoderModels.swift`：授权动作分类、风险等级、突发异常雷达、提取上下文事实、Fact Guard + OTP 防泄露守卫、安全解码结果、3 种申诉模式与草稿模型、6h 缓存信封。
  - `OtpVaultAiDecoderEngine.swift`：多语种识别、本地突发异常与高危线索扫描、Prompt 构造器、容错 JSON 解析器、Fact Guard + OTP 明文泄露硬拦截校验器（自动抹除任何误入草稿的 OTP 明文）、FNV-1a 缓存编解码与 `--demo` 多语种演示引擎。
  - `OtpVaultAiDecoderL10n.swift`：完整对称的 `en` / `zh-Hans` 双语词条。
- **`PlumeTriageUI`**（纯 SwiftUI，全部 `package`）：
  - `OtpVaultAiDecoderDrawerView.swift`：嵌入在 `OtpVaultCommandBarView` 中的紧凑 Atelier AI 安全状态条（显示当前 Hero OTP 授权动作徽章、突发异常预警芯片与「AI 安全解码」入口按钮）。
  - `OtpVaultAiSecuritySheetView.swift`：完整的 OTP 安全双语解码与安全申诉 Studio Sheet（顶部异常雷达 + 左侧/顶栏 OTP 队列切换 + 右侧双语授权解读/原文译文/事实卡片 + 「非本人操作」跨语言安全申诉草稿与回译核验）。
- **`PlumeApp` 极薄接线**：
  - `OtpVaultCommandBarView+AiDecoder.swift`：承载 AI 抽屉嵌入与 Studio Sheet 挂载扩展。
  - `OtpVaultCommandBarView.swift`：仅在 `OtpVaultCommandBarView` 增加 `store: AppStore`（并在同文件底部的 `extension MessageListView` 传入 `store: store`，**无需修改 `MessageListView.swift`**）及 `@State var showAiSecurityDecoder = false`、嵌入 `aiSecurityStrip` 与 `.sheet`（严控行数 ≤ 610 行）。

## 4. 非功能与红线约束
- 绝对禁止在任何安全申诉草稿或导出文本中输出原始 OTP 验证码明文（确定性脱敏守卫兜底）；
- 零第三方 Swift 依赖；无 `@_exported import`；单文件 ≤ 800 行；严禁写入真实 API Key；EN/ZH 双语键 100% 对称。
