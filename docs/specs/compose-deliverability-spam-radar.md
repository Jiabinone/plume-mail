# Spec: 写信投递可达性与反垃圾风险雷达（Compose Deliverability & Spam-Risk Radar）

## 1. 背景与产品价值
创始人、销售、招聘、运营及独立开发者发出重要合作信、产品公告或冷启动邮件时，最怕的不是拼写错别字，而是**邮件直接落入收件人的垃圾箱**。Plume 已有发送前防误操作护栏（`ComposePreflightGuard`：漏附件/密钥泄露/外部域名/大群组）和清晰度教练（`ComposeClarityEngine`：阅读时长/长段/占位符），但缺少**面向收件箱送达率的本地启发式反垃圾评分雷达**。

## 2. 核心设计
### 2.1 纯 Swift 本地确定性评分引擎（`apple/Sources/PlumeModels/ComposeDeliverabilityEngine.swift`）
零第三方依赖、零网络调用、< 1ms 实时评估；先剥离引用块（`> ...`）与 RFC 3676 签名（复用 `ComposeSignatureHelper.splitBodyAndSignature`），仅分析用户新撰写内容：
1. **主题垃圾风险信号**：
   - 大写字母占比过高（仅统计拉丁字母，长度 ≥ 12 且大写占比 ≥ 65%）；
   - 连续感叹号/美元符号（`!!!`、`$$$`、`¥¥¥`）；
   - 中英双语高频垃圾触发词（如 `FREE`, `URGENT`, `ACT NOW`, `100%`, `GUARANTEED`, `CLICK HERE`, `WIRE TRANSFER`, `免费`, `限时`, `立即领取`, `中奖`, `稳赚`, `点击领奖`, `汇款确认`），避免误报普通商务用语。
2. **正文促发词密度**：
   - 对独立命中的风险短语去重计分，保留命中证据片段（最多 6 条），并按词频控制上限防止单一词误判成高危。
3. **链接与 URL 风险信号**：
   - 识别公开短链服务（`bit.ly`、`tinyurl.com`、`t.co`、`goo.gl`、`ow.ly`、`is.gd`、`dwz.cn`、`suo.im`）；
   - 识别裸 IP 地址 URL（如 `http://192.0.2.1/...`）；
   - 识别 Markdown 锚文本伪装链接（如 `[https://safe.example](https://other.example)` 中显示域名与目标域名不一致）；
   - 识别高风险免费 TLD（如 `.xyz`、`.top`、`.click`、`.zip`、`.tk`）或单封邮件链接总数过多（> 6 个）且正文极短（链接密度过高）。
4. **结构卫生检查**：
   - 纯链接/极短正文缺少有效上下文说明；
   - 过度符号/Emoji 堆积（连续 ≥ 4 个情绪或强调符号）。
5. **总分与分级**：
   - 初始 100 分，按信号扣分并钳位到 `0...100`；
   - 等级：`.clean`（85–100，可放心送达）、`.caution`（60–84，建议优化）、`.risky`（0–59，垃圾箱风险偏高）。
   - 空主题+空正文返回 `.empty`（界面不打扰）。
6. **安全的一键修复纯函数**：
   - `normalizeSubject(_ subject: String) -> String`：收敛连续感叹号/问号、去掉多余前后空白，并将整句全大写英文主题转为自然句首大写（保留常见缩写如 `API`/`CEO`/`PR`/`Q1`–`Q4`）。

### 2.2 双语本地化（`ComposeDeliverabilityL10n.swift`）
- 完整对齐 `en` 与 `zh-Hans` 键值与格式化占位符（状态徽章、各风险标题/解释/修复建议、一键修复与撤销提示、正常状态空态）。

### 2.3 SwiftUI 工具栏胶囊与诊断浮层（`ComposeDeliverabilityPopoverView.swift`）
- 复用 `ComposeMarkdownToolbarView`（仅 273 行，绝不触碰底部 Footer 或在途 `ComposeMailMerge*` 文件）在清晰度胶囊旁渲染紧凑的 **送达率徽章按钮**（仅在有内容时显示，如 `92 · 送达良好` / `64 · 需留意`，宽度紧张时自动折叠为图标+分数）。
- 点击展开 340pt 宽度 Atelier 卡片浮层：
  - 顶部评分环/横条（`0–100`、等级色彩语义、命中项数量）；
  - 分项信号清单（每条含严重度色点、说明、命中词/URL 证据胶囊）；
  - 存在主题异常时提供 **「一键规范主题」** 按钮（支持即时 **撤销**）；
  - 零风险时展示干净的「符合主流邮箱送达规范」状态卡。
- 严格支持 `accessibilityReduceMotion` 与 Light/Dark 双模式；在 `ComposeWindowView.swift`（609 行）仅增加约 15 行计算属性与参数透传（绝不触碰 `ComposeWindowView+Toolbar.swift` 或 `ComposeWindowView+Header.swift`）。

## 3. 非目标（Out of Scope）
- 不调用远程 LLM 或外部 SpamAssassin / DNSBL 接口（保持 100% 本地零延迟、隐私零外发）。
- 不修改现有发送阻断流程 `ComposePreflightGuard`。

## 4. 验收标准
- `ComposeDeliverabilityTests` 覆盖：正常商务邮件不误报（≥ 90 分）、全大写/高频触发词扣分与证据提取、短链/裸 IP/Markdown 伪装链接识别、签名与引用块剔除、主题规范化纯函数（含缩写保留）、以及 100% EN/ZH L10n 键对称。
- `ComposeWindowView.swift`、`ComposeMarkdownToolbarView.swift` 修改后均严格 ≤ 800 行，通过 `check-file-lines.sh` 与 Swift 编译。
