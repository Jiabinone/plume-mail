# Plume Mail 自动进化账本 (Evolution Ledger)

## 持续进化与清零成果总览

- **进化分支**：`auto-evolve/20270102`
- **停止原因**：已完成目标 2 轮进化（共交付 6 项）
- **累计交付**：**6 项**端到端功能，已剥离/黑名单 **0 项**
- **最终 Release 门禁**：✅ 全部通过（cargo fmt + test-all.sh + clippy + build-macos-app.sh --install (Release) 全部通过）

### 1. 全部已交付功能与 Commit 列表
| # | Ticket ID | 功能标题 | Commit | 核心摘要 |
| --- | --- | --- | --- | --- |
| 1 | `triage-sprint-layout-and-keycap-hardening-01` | 修复「收件箱清零冲刺」底栏按钮挤压与共享键帽折行，优化正文滚动裁切观感 | `37ac0b66` | Hardened PlumeKeycapBadge against vertical wrapping, split TriageSprintSheetView (down to 574 lines) into TriageSprintActionBarModel + TriageSprintActionBarView (two-tier footer wi |
| 2 | `tracker-radar-hierarchy-and-row-fit-01` | 重构「追踪器监控雷达」分类图例与域名/厂商两层卡片布局，消除徽章与策略按钮碰撞 | `1ff01648` | 完成单票 tracker-radar-hierarchy-and-row-fit-01：新增纯呈现模型 TrackerRadarRowPresentation（精确/继承策略紧凑胶囊与完整父域 tooltip、排序后分类图例项及策略按钮状态），对称补齐 TrackerRadarL10n EN/ZH-Hans 键，拆分出 TrackerRadarControl |
| 3 | `meetings-agenda-responsive-controls-and-cards-01` | 重构「会议与邀请议程中心」筛选栏与卡片响应式布局，消除双语挤压与按钮截断 | `06c2558f` | Completed ticket meetings-agenda-responsive-controls-and-cards-01 on isolated branch (commit bc634ecbc647982a54ec6ffd944581510333fd98, bundle exported and verified): added pure Mee |
| 4 | `trackers-hub-controls-and-card-layout-01` | Trackers Hub Responsive Controls Bar & Non-Truncating Card Layout | `d1b167cf` | Implemented Trackers Hub Responsive Controls Bar & Non-Truncating Card Layout (`trackers-hub-controls-and-card-layout-01`): added pure `Sendable` presentation models (`TrackersHubC |
| 5 | `schedule-hub-responsive-toolbar-and-cards-01` | Unified Schedule Calendar Hub Responsive Toolbar & Compact Month-Pane Cards | `9f1defd8` | Completed ticket schedule-hub-responsive-toolbar-and-cards-01: extracted UnifiedSchedulePresentationModel (with unit tests), slimmed UnifiedScheduleCalendarSheetView from 796 to 38 |
| 6 | `recurring-studio-responsive-editor-and-footer-01` | Recurring Emails Studio Responsive Editor Cards, Stop Conditions & Action Footer | `54407a1f` | Completed ticket recurring-studio-responsive-editor-and-footer-01: extracted pure presentation helpers (RecurringEmailsPresentationModel, RecurringScheduleStatusKind, RecurringSide |

### 2. 收官集中清零与全量 Release 门禁 / 视觉 QA 实测结果
- 收官第 1 轮修复并验证通过（检出 3 项）
- 收官第 2 轮全仓审计零问题清零通过
- 文档与截图同步完成: 已同步更新 README.md 与 README_zh.md（双语均保持 370 行结构对齐）：1) 补充「极速收件箱清零冲刺模式（Inbox Zero Speed-Triage Deck）」760×580 响应式双层底栏、防折行键帽与渐隐
- 最终 Release 门禁 (PASS): cargo fmt + test-all.sh + clippy + build-macos-app.sh --install (Release) 全部通过

### 3. 因熔断已剥离未合入的单票记录
无。

### 分支提交历史 (`main..HEAD`)
```text
d613ee0 docs(readme): 同步更新中英文 README 新特性与截图
0d723d3 fix(closing): 收官终审第 1 轮全仓清零修复与回归测试
6410f8b docs(ledger): 更新第 2 轮进化汇报
daa1b81 docs(ledger): 记录批量 UI 快检 #2 结果
a49ce7d docs(ledger): 记录交付 recurring-studio-responsive-editor-and-footer-01
54407a1 feat(recurring-studio-responsive-editor-and-footer): Recurring Emails Studio Responsive Editor Cards, Stop Conditions & Action Footer
09d62b1 docs(ledger): 记录交付 schedule-hub-responsive-toolbar-and-cards-01
9f1defd feat(schedule-hub-responsive-toolbar-and-cards): Unified Schedule Calendar Hub Responsive Toolbar & Compact Month-Pane Cards
6c1b8ad docs(ledger): 记录交付 trackers-hub-controls-and-card-layout-01
d1b167c feat(trackers-hub-controls-and-card-layout): Trackers Hub Responsive Controls Bar & Non-Truncating Card Layout
c65ec57 docs(ledger): 更新第 1 轮进化汇报
fc2a65b docs(ledger): 记录批量 UI 快检 #1 结果
dcc421c fix(ui): 批量视觉快检 #1 顺手修复
6282ff3 docs(ledger): 记录交付 meetings-agenda-responsive-controls-and-cards-01
06c2558 feat(meetings-agenda-responsive-controls-and-cards): 重构「会议与邀请议程中心」筛选栏与卡片响应式布局，消除双语挤压与按钮截断
366d185 docs(ledger): 记录交付 tracker-radar-hierarchy-and-row-fit-01
1ff0164 feat(tracker-radar-hierarchy-and-row-fit): 重构「追踪器监控雷达」分类图例与域名/厂商两层卡片布局，消除徽章与策略按钮碰撞
9bdbfaf docs(ledger): 记录交付 triage-sprint-layout-and-keycap-hardening-01
37ac0b6 feat(triage-sprint-layout-and-keycap-hardening): 修复「收件箱清零冲刺」底栏按钮挤压与共享键帽折行，优化正文滚动裁切观感
e3b3e2f docs(sdd): 后台预规划 trackers-hub-controls-and-card-layout-01, schedule-hub-responsive-toolbar-and-cards-01, recurring-studio-responsive-editor-and-footer-01
01c66a7 docs(sdd): 后台预规划 triage-sprint-layout-and-keycap-hardening-01, meetings-agenda-responsive-controls-and-cards-01, tracker-radar-hierarchy-and-row-fit-01
d13165a chore(evolve): 初始化 20270102 进化账本并支持 max_rounds 轮次上限
```

<!-- LEDGER_STATE_START
{
  "branch": "auto-evolve/20270102",
  "base_branch": "main",
  "started_at": "2027-01-02T01:00:00+08:00",
  "last_completed_round": 2,
  "delivered": [
    {
      "id": "triage-sprint-layout-and-keycap-hardening-01",
      "slug": "triage-sprint-layout-and-keycap-hardening",
      "title": "修复「收件箱清零冲刺」底栏按钮挤压与共享键帽折行，优化正文滚动裁切观感",
      "commit_sha": "37ac0b66855ac2313113701b9efb788cf2e51848",
      "gate": "swift-targeted(5)",
      "duration": "731.2s",
      "touches_ui": true,
      "summary": "Hardened PlumeKeycapBadge against vertical wrapping, split TriageSprintSheetView (down to 574 lines) into TriageSprintActionBarModel + TriageSprintActionBarView (two-tier footer with primary triage row and Space/Z/Esc controls row) + TriageSprintDeckCardView (PlumeFlowLayout badges + bottom scroll padding & fade mask), widened the sheet to 760x580, added symmetric EN/ZH localization keys, wired --open-triage-sprint / PLUME_OPEN_TRIAGE_SPRINT launch options, verified all 14 TriageSprint tests and PlumeApp build, and exported the verified git bundle.",
      "ui_qa_views": [
        "--demo --lang zh-Hans --open-triage-sprint",
        "--demo --lang en --open-triage-sprint",
        "--demo --lang zh-Hans --appearance dark --open-triage-sprint",
        "--demo --lang zh-Hans --open-shortcuts"
      ]
    },
    {
      "id": "tracker-radar-hierarchy-and-row-fit-01",
      "slug": "tracker-radar-hierarchy-and-row-fit",
      "title": "重构「追踪器监控雷达」分类图例与域名/厂商两层卡片布局，消除徽章与策略按钮碰撞",
      "commit_sha": "1ff01648e9d48601c14ed95820406ecd87962653",
      "gate": "swift-targeted(1)",
      "duration": "765.1s",
      "touches_ui": true,
      "summary": "完成单票 tracker-radar-hierarchy-and-row-fit-01：新增纯呈现模型 TrackerRadarRowPresentation（精确/继承策略紧凑胶囊与完整父域 tooltip、排序后分类图例项及策略按钮状态），对称补齐 TrackerRadarL10n EN/ZH-Hans 键，拆分出 TrackerRadarControlsView.swift（含 KPI 条、PlumeFlowLayout 换行分类图例及防折行控制栏）与 TrackerRadarRowViews.swift（域名/厂商两层卡片布局与 ViewThatFits 防碰撞策略操作区），将 TrackerRadarSheetView.swift 精简至 375 行并保护头尾按钮与底部滚动留白；已通过 check-file-lines.sh、PlumePrivacyUI 编译及 TrackerRadar 定向单元测试（15/15 通过），并导出且校验隔离 bundle（6534eb8020f03f8b333f893be527fa43a83850b8）。",
      "ui_qa_views": [
        "--demo --lang zh-Hans --open-settings privacy",
        "--demo --lang en --open-settings privacy",
        "--demo --lang zh-Hans --appearance dark --open-settings privacy"
      ]
    },
    {
      "id": "meetings-agenda-responsive-controls-and-cards-01",
      "slug": "meetings-agenda-responsive-controls-and-cards",
      "title": "重构「会议与邀请议程中心」筛选栏与卡片响应式布局，消除双语挤压与按钮截断",
      "commit_sha": "06c2558fb4137554342531462da7da580541937a",
      "gate": "swift-targeted(4)",
      "duration": "1279.8s",
      "touches_ui": true,
      "summary": "Completed ticket meetings-agenda-responsive-controls-and-cards-01 on isolated branch (commit bc634ecbc647982a54ec6ffd944581510333fd98, bundle exported and verified): added pure MeetingsAgendaCardPresentation and MeetingAgendaFilterStateSummary in PlumeProductivityKit/MeetingsAgendaLayoutModel.swift, symmetric EN/ZH-Hans key meetings.badge.conflict_count in MeetingsAgendaL10n.swift, two-row responsive MeetingsAgendaControlsBarView.swift (minWidth 260 search, clearable Conflicts Only chip, non-truncating Show Hidden toggle, and PlumeFlowLayout bucket pills), wrapping MeetingsAgendaCardView.swift (PlumeFlowLayout badges + metadata, fixedSize timestamp & buttons, ViewThatFits responsive action bar), and refactored MeetingsAgendaHubView.swift (435 lines, 780x590 sheet with space4 bottom scroll inset). Verified check-file-lines.sh (1232 files OK), PlumeProductivityUI compilation, and all 14 tests in MeetingsAgendaLayoutTests|MeetingsAgendaTests.",
      "ui_qa_views": [
        "--demo --lang zh-Hans --view unified_inbox",
        "--demo --lang en --view unified_inbox",
        "--demo --lang zh-Hans --appearance dark --view unified_inbox"
      ]
    },
    {
      "id": "trackers-hub-controls-and-card-layout-01",
      "slug": "trackers-hub-controls-and-card-layout",
      "title": "Trackers Hub Responsive Controls Bar & Non-Truncating Card Layout",
      "commit_sha": "d1b167cf7e5968a4c683b815d2f8919b79b7d60f",
      "gate": "swift-targeted(6)",
      "duration": "826.2s",
      "touches_ui": true,
      "summary": "Implemented Trackers Hub Responsive Controls Bar & Non-Truncating Card Layout (`trackers-hub-controls-and-card-layout-01`): added pure `Sendable` presentation models (`TrackersHubCardPresentation`, `TrackersHubControlsPresentation`, badge/copy/source descriptors) in `TrackersHubPresentationModel.swift` and symmetric EN/ZH control keys in `TrackersHubL10n.swift`; extracted two-row `TrackersHubControlsBarView` (full-width search + non-truncating `Show Hidden (N)` toggle, `PlumeFlowLayout` category tabs with inline active filter count and reset pill) and non-colliding `TrackersHubCardView` (`PlumeFlowLayout` wrapping header badges with protected timestamp, protected ETA/departure/amount highlights, and `ViewThatFits(in: .horizontal)` responsive footer keeping buttons untruncated); slimmed `TrackersHubSheetView.swift` to 372 lines and resized sheet to 780x590 with `PlumeMetrics.space4` bottom scroll padding. Verified with `check-file-lines.sh` (1236 files OK), `PlumePrivacyUI` target build, and `PlumePrivacyKitTests` (50 tests passed, including 6 new presentation & L10n tests), then exported and verified isolated git bundle from `9bdbfafaec1ee4f82ecf3f9864ff0038375f4be3..HEAD`.",
      "ui_qa_views": [
        "--view unified_inbox --lang zh-Hans --appearance light",
        "--view unified_inbox --lang en --appearance light",
        "--view unified_inbox --lang zh-Hans --appearance dark"
      ]
    },
    {
      "id": "schedule-hub-responsive-toolbar-and-cards-01",
      "slug": "schedule-hub-responsive-toolbar-and-cards",
      "title": "Unified Schedule Calendar Hub Responsive Toolbar & Compact Month-Pane Cards",
      "commit_sha": "9f1defd8746b370ba479e101090a6c86342b8ae9",
      "gate": "swift-targeted(1)",
      "duration": "481.8s",
      "touches_ui": true,
      "summary": "Completed ticket schedule-hub-responsive-toolbar-and-cards-01: extracted UnifiedSchedulePresentationModel (with unit tests), slimmed UnifiedScheduleCalendarSheetView from 796 to 382 lines, decongested UnifiedScheduleToolbarView with responsive ViewThatFits navigation/search/stats + wrapping PlumeFlowLayout kind filters, and extracted UnifiedScheduleEventCardView supporting .regular and .compactSidePane (340pt Month pane) densities. Verified check-file-lines.sh, PlumeProductivityUI debug build, 11/11 UnifiedSchedule unit tests, commit 232cb2a09898c7ef039a1f8fec664ea6e376898d, and git bundle export.",
      "ui_qa_views": [
        "--view unified_inbox --lang zh-Hans --appearance light",
        "--view unified_inbox --lang en --appearance light",
        "--view unified_inbox --lang en --appearance dark"
      ]
    },
    {
      "id": "recurring-studio-responsive-editor-and-footer-01",
      "slug": "recurring-studio-responsive-editor-and-footer",
      "title": "Recurring Emails Studio Responsive Editor Cards, Stop Conditions & Action Footer",
      "commit_sha": "54407a1f8ca32e0ced60b63f753ef05efdfab42b",
      "gate": "swift-targeted(5)",
      "duration": "383.7s",
      "touches_ui": true,
      "summary": "Completed ticket recurring-studio-responsive-editor-and-footer-01: extracted pure presentation helpers (RecurringEmailsPresentationModel, RecurringScheduleStatusKind, RecurringSidebarSummary, RecurringFooterState, RecurringTimeFormatter) with unit tests, added symmetric EN/ZH localization keys in RecurringEmailL10n, extracted RecurringEmailsSidebarView (256pt width with count badge and protected status capsules) and RecurringEmailsEditorCardsView (separated Cadence/Time rows with full-width automatic scheduling toggle, two stacked Stop Conditions rows for End Date and Max Sends, protected Delivery History pills, and dedicated full-width validation warning strip above footer buttons), slimmed RecurringEmailsStudioSheetView to 319 lines at 820x590, verified file line limits, built PlumeProductivityUI, passed all 9 targeted RecurringEmail/RecurringEmailsPresentation tests, and exported & verified the isolated git bundle.",
      "ui_qa_views": [
        "--view unified_inbox --lang zh-Hans --appearance light",
        "--view unified_inbox --lang en --appearance light",
        "--view unified_inbox --lang zh-Hans --appearance dark"
      ]
    }
  ],
  "blacklist": [],
  "ui_qa_deferred": [],
  "closing_cleanup_queue": [],
  "rounds": [
    {
      "round": 1,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: 6/6 Zero-Hijack sheet screenshots PASSED decision-gate (ui-qa, exit_code=0, fail_reasons=[], warn_reasons=[]): triage_sprint_zh_light=PASS (visual_craft=3.42/4, exit=0); triage_spr",
      "delivered_total": 3,
      "at": "2027-01-02T01:43:20+08:00"
    },
    {
      "round": 2,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 4/4 Zero-Hijack sheet captures PASS (exit_code=0, no crashes/overlap/clipping, all temp processes & PLUME_HOME cleaned): 01_trackers_hub_zh_light.png (zh-Hans/light, Trackers Hub) ",
      "delivered_total": 6,
      "at": "2027-01-02T01:55:38+08:00"
    }
  ],
  "cleanup_batches_done": 0,
  "ui_since_last_qa": 0,
  "pending_round_items": [],
  "recent_ui_tickets": []
}
LEDGER_STATE_END -->

## 当前状态
- **演化分支**：`auto-evolve/20270102`
- **基准分支**：`main`
- **启动时间**：`2027-01-02T01:00:00+08:00`
- **最近完成轮次**：`2`
- **已交付项数**：`6`
- **已剥离黑名单项数**：`0`
- **延迟视觉验收队列数**：`0`
- **待收官清零挂账数**：`0`

## 已交付的功能
| # | ID | 标题 | Commit | 门禁 | 耗时 | 说明 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `triage-sprint-layout-and-keycap-hardening-01` | 修复「收件箱清零冲刺」底栏按钮挤压与共享键帽折行，优化正文滚动裁切观感 | `37ac0b66` | swift-targeted(5) | 731.2s | Hardened PlumeKeycapBadge against vertical wrapping, split TriageSprintSheetView (down to 574 lines) into TriageSprintActionBarModel + TriageSprintActionBarView (two-tier footer with primary triage ro |
| 2 | `tracker-radar-hierarchy-and-row-fit-01` | 重构「追踪器监控雷达」分类图例与域名/厂商两层卡片布局，消除徽章与策略按钮碰撞 | `1ff01648` | swift-targeted(1) | 765.1s | 完成单票 tracker-radar-hierarchy-and-row-fit-01：新增纯呈现模型 TrackerRadarRowPresentation（精确/继承策略紧凑胶囊与完整父域 tooltip、排序后分类图例项及策略按钮状态），对称补齐 TrackerRadarL10n EN/ZH-Hans 键，拆分出 TrackerRadarControlsView.swift（含 KPI 条、 |
| 3 | `meetings-agenda-responsive-controls-and-cards-01` | 重构「会议与邀请议程中心」筛选栏与卡片响应式布局，消除双语挤压与按钮截断 | `06c2558f` | swift-targeted(4) | 1279.8s | Completed ticket meetings-agenda-responsive-controls-and-cards-01 on isolated branch (commit bc634ecbc647982a54ec6ffd944581510333fd98, bundle exported and verified): added pure MeetingsAgendaCardPrese |
| 4 | `trackers-hub-controls-and-card-layout-01` | Trackers Hub Responsive Controls Bar & Non-Truncating Card Layout | `d1b167cf` | swift-targeted(6) | 826.2s | Implemented Trackers Hub Responsive Controls Bar & Non-Truncating Card Layout (`trackers-hub-controls-and-card-layout-01`): added pure `Sendable` presentation models (`TrackersHubCardPresentation`, `T |
| 5 | `schedule-hub-responsive-toolbar-and-cards-01` | Unified Schedule Calendar Hub Responsive Toolbar & Compact Month-Pane Cards | `9f1defd8` | swift-targeted(1) | 481.8s | Completed ticket schedule-hub-responsive-toolbar-and-cards-01: extracted UnifiedSchedulePresentationModel (with unit tests), slimmed UnifiedScheduleCalendarSheetView from 796 to 382 lines, decongested |
| 6 | `recurring-studio-responsive-editor-and-footer-01` | Recurring Emails Studio Responsive Editor Cards, Stop Conditions & Action Footer | `54407a1f` | swift-targeted(5) | 383.7s | Completed ticket recurring-studio-responsive-editor-and-footer-01: extracted pure presentation helpers (RecurringEmailsPresentationModel, RecurringScheduleStatusKind, RecurringSidebarSummary, Recurrin |

## CLOSING_CLEANUP_QUEUE（待整理波/收官清零挂账）
（暂无）

## 已剥离黑名单
（暂无）

## UI_QA_DEFERRED 延迟视觉验收队列
（暂无）

## 轮次验收与视觉评分日志
| 轮次 | 交付数 | 视觉快检 | 累计交付 | 时间 |
| --- | --- | --- | --- | --- |
| R1 | 3 | MINOR: 6/6 Zero-Hijack sheet screenshots PASSED decision-gate (ui-qa, exit_code=0, fail_reasons=[], warn_reasons=[]): triage_sprint_zh_light=PASS (visual_craft= | 3 | `2027-01-02T01:43:20+08:00` |
| R2 | 3 | PASS: 4/4 Zero-Hijack sheet captures PASS (exit_code=0, no crashes/overlap/clipping, all temp processes & PLUME_HOME cleaned): 01_trackers_hub_zh_light.png (zh- | 6 | `2027-01-02T01:55:38+08:00` |
