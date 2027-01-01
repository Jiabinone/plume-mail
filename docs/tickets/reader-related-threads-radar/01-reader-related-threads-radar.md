# Ticket 01: 阅读器相关会话雷达（本地零 Token 相似度）

## 目标
交付 `reader-related-threads-radar-01`：让用户在阅读任意邮件时无需离开当前上下文，即可看到本地毫秒级算出的相关历史会话（跨线程/不同标题但同单据号、同主题或同企业域名），支持点击直达与一键转入 Search 2.0。

## Owned Paths（严禁越界）
- `apple/Sources/PlumeModels/RelatedThreadsEngine.swift`（新建）
- `apple/Sources/PlumeModels/RelatedThreadsL10n.swift`（新建）
- `apple/Sources/PlumeApp/Views/RelatedThreadsCardView.swift`（新建）
- `apple/Sources/PlumeApp/Views/MessageDetailView.swift`（在 `actionTasksCardSection` 下挂载 `RelatedThreadsCardView` 并重置展开态，增量 ≤ 15 行）
- `apple/Tests/PlumeModelsTests/RelatedThreadsTests.swift`（新建）

## 实现要点
1. 严禁修改 `MessageDetailView+Header.swift`（在途冲突隔离）或 `MessageDetailView+Cards.swift`。
2. 候选集来源优先复用 `store.messages` 与 `store.recentUnreadMessages`（按 `id` 去重），确保 `--demo` 模式与离线场景立即可见，无额外 RPC 开销。
3. 公共邮箱域名集合（`gmail.com`、`outlook.com`、`qq.com`、`163.com`、`icloud.com` 等）严禁触发 `.sameDomain` 徽章。
4. 零相关会话时组件不渲染任何占位容器，保持阅读画布极致克制；默认折叠为紧凑汇总条，展开动画遵循 `accessibilityReduceMotion`。
5. `RelatedThreadsL10n` 保证 `en` 与 `zh-Hans` 键值及占位符 100% 对齐，全面适配 Light/Dark 调色板。

## 验证命令
- `swift test --package-path apple --disable-xctest --filter RelatedThreadsTests`
- `swift build --package-path apple --target PlumeApp`
- `bash scripts/check-file-lines.sh`
