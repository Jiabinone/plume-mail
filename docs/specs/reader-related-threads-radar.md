# Spec: 阅读器相关会话雷达（Local Related Conversations Radar）

## 1. 背景与产品价值
高频邮件用户在阅读某封报价单、合同、故障通告或合作邮件时，最常见的痛点是：「*这笔发票号 / 项目 / 对方公司在别的标题的邮件里好像聊过？*」目前用户必须离开阅读上下文、手动构思搜索关键词并切换视图。本功能在详情页内提供 **100% 本地、零 Token、可解释** 的相关会话雷达，一键直达关联邮件。

## 2. 核心设计
### 2.1 纯 Swift 本地相似度引擎（`apple/Sources/PlumeModels/RelatedThreadsEngine.swift`）
- 零第三方依赖、纯确定性算法，直接基于内存已加载/缓存的 `MessageSummary` 候选集计算（无需新增 Rust RPC，毫秒级响应且在 `--demo` 与离线模式下开箱即用）：
  1. **严格去重与排除**：排除当前 `message.id` 及同一 `threadId` 下的消息；同一候选 `threadId` 只保留得分最高的一封代表邮件。
  2. **高权重结构化标识符提取**：匹配并归一化单据号/编号/代码标识（如 `INV-2026-0412`、`PO-883`、`#482`、`PR-123`、`Q2`、`SOC2`），命中共享标识符给最高权重并生成 `.sharedReference(token)` 原因徽章。
  3. **中英双语词元化与停用词过滤**：
     - 英文按词切分、转小写、简单词干归并（去复数 `s` 等）并过滤停用词（`re`/`fwd`/`回复`/`转发`/`the`/`and`/`for`/`with` 等）；
     - 中文按连续汉字提取二元组（bigram），过滤常见虚词；
     - 采用加权 Jaccard + 标题权重（subject 权重 2.0×，snippet 权重 1.0×）计算主题重合分，生成 `.sharedTopic(terms)` 原因徽章。
  4. **企业域名与往来联系人加分**：
     - 排除公共邮箱域名（`gmail.com`、`outlook.com`、`icloud.com`、`qq.com`、`163.com`、`126.com`、`foxmail.com`、`yahoo.com`、`hotmail.com` 等）后，若发送方域名一致则加分并生成 `.sameDomain(domain)` 徽章；
     - 若发件人地址完全一致且主题或标识符也有命中，给予轻微协同加分 `.sameSender`。
  5. **阈值与排序**：仅返回总分 ≥ `minScore`（避免噪声乱入）且按得分降序（平局按时间倒序）的前 `limit` 条（默认 `4`），同时归一化强度值 `0.0...1.0`。
  6. **一键展开搜索查询生成**：`buildSearchQuery(for:detail:)` 生成干净的 Search 2.0 查询串（优先共享高信号词或企业域名），方便用户点击「检索全部相关邮件」。

### 2.2 双语本地化（`RelatedThreadsL10n.swift`）
- 独立 `en` 与 `zh-Hans` 完整对齐（标题、折叠计数、匹配原因徽章、相对时间文案、检索全部按钮、无障碍标签）。

### 2.3 SwiftUI 阅读器折叠卡片（`RelatedThreadsCardView.swift`）
- 采用 Plume Atelier 风格紧凑折叠卡片，挂载于 `MessageDetailView.swift` 中 `actionTasksCardSection(detail)` 正下方（仅当检测到 ≥ 1 条相关会话时才显示，零关联时完全隐身不占视觉空间）。
- 默认折叠为一行精致汇总条（显示图标、`相关会话 · N` 与前 1–2 个高信号匹配徽章如 `同域`、`#INV-2026`），点击平滑展开（遵循 `accessibilityReduceMotion`）展示最多 4 条关联邮件：
  - 每行显示发件人头像首字母/名称、主题（单行截断）、相对时间、匹配原因胶囊与细微强度条；
  - 点击任意一行立即通过 `store.selectMessage(item)` 跳转到目标会话；
  - 底部右侧提供「在搜索中查看全部」轻量按钮，调用 `store.searchText = ...` 并触发搜索。
- 在 `MessageDetailView.swift`（627 行）仅新增约 10 行调用与切换邮件折叠重置（绝不触碰在途 `MessageDetailView+Header.swift`）。

## 3. 非目标（Out of Scope）
- 不引入向量数据库或云端 Embedding API。
- 不修改 `MessageDetailView+Header.swift`、`MessageDetailView+Cards.swift` 或 Rust 层接口。

## 4. 验收标准
- `RelatedThreadsTests` 覆盖：排除自身与同线程、共享单据号/PR 号高权命中、英文主题与中文二元组相似度识别、公共邮箱域名不误标「同域」、企业同域加分、噪声过滤（无关邮件返回空数组）、线程去重、Search 2.0 查询生成，以及 100% EN/ZH L10n 键对称。
- `MessageDetailView.swift` 行数严格 ≤ 800 行，通过 `check-file-lines.sh` 与 Swift 编译。
