# Ticket: label-manager-and-health-studio-01

## 范围与拥有路径（严格限制）
### Rust
- 修改 `crates/plume-protocol/src/params.rs`（当前 549 行）
- 修改 `crates/plume-protocol/src/results.rs`（当前 181 行）
- 修改 `crates/plume-store/src/ops/labels_and_threads.rs`（当前 504 行）
- 修改 `crates/plume-store/src/store_productivity.rs`（当前 519 行）
- 修改 `crates/plume-daemon/src/rpc/mod.rs`（当前 397 行）
- 修改 `crates/plume-daemon/src/rpc/organization.rs`（当前 586 行）
- 修改 `crates/plume-store/src/ops/tests/labels_and_threads.rs`（当前 612 行）

### Swift
- 新建 `apple/Sources/PlumeClient/PlumeClient+LabelStudio.swift`
- 新建 `apple/Sources/PlumeModels/LabelManagerModels.swift`
- 新建 `apple/Sources/PlumeModels/LabelManagerL10n.swift`
- 新建 `apple/Sources/PlumeApp/State/AppStore+LabelManager.swift`
- 新建 `apple/Sources/PlumeApp/Views/LabelManagerStudioSheetView.swift`
- 新建 `apple/Sources/PlumeApp/Views/LabelManagerSettingsCardView.swift`
- 修改 `apple/Sources/PlumeApp/Views/LabelPickerPopover.swift`（≤ 25 行增量，当前 561 行）
- 修改 `apple/Sources/PlumeApp/Views/SettingsView+Rules.swift`（≤ 25 行增量，当前 431 行）
- 新建 `apple/Tests/PlumeModelsTests/LabelManagerTests.swift`

## 实现步骤
1. 在 `plume-protocol` 新增 `LabelMergeParams`、`LabelReorderParams`、`LabelMergeResult`。
2. 在 `plume-store/src/ops/labels_and_threads.rs` 实现单一事务内的 `merge_labels`（`INSERT OR IGNORE` + 可选 `delete_sources` + 防 self-merge）与 `reorder_labels`（未包含 ID 顺延排末尾），并在 `store_productivity.rs` 暴露 async 方法。
3. 在 `plume-daemon/src/rpc/mod.rs` 与 `organization.rs` 注册并分发 `labels.merge`、`labels.reorder`。
4. 在 `crates/plume-store/src/ops/tests/labels_and_threads.rs` 添加完整事务与边界测试。
5. 新增 `PlumeClient+LabelStudio.swift`、`LabelManagerModels.swift`、`LabelManagerL10n.swift`、`AppStore+LabelManager.swift`（支持在本地同步 `messages`/`threadMessages`/`selectedDetail` 的标签数组并更新 `selection` 若当前正在查看被合并删掉的源标签）。
6. 构建 `LabelManagerStudioSheetView.swift`（780×560）与 `LabelManagerSettingsCardView.swift`，在 `SettingsView+Rules.swift` 与 `LabelPickerPopover.swift` 挂载入口。
7. 编写 `LabelManagerTests.swift` 覆盖健康分析引擎、导出导入预演及 EN/ZH-Hans 本地化键对齐。

## 约束与验证
- 严格遵守 `#![forbid(unsafe_code)]`，禁止引入第三方依赖，禁止修改 `SidebarView*`、`MessageListView*`、`Localizable.strings` 或 MCP 文件。
- 所有生产文件严守 ≤ 800 行，测试文件严守 ≤ 1,000 行。
- 验证：`bash scripts/check-file-lines.sh`、`cargo clippy -p plume-protocol -p plume-store -p plume-daemon --all-targets -- -D warnings`、`cargo test -p plume-store ops::tests::labels_and_threads`、`swift build --package-path apple --build-tests`、`swift test --package-path apple --disable-xctest --filter LabelManagerTests`。
- UI QA 视图：`--open-settings rules`、`--view unified_inbox`（`touches_ui: true`）。
