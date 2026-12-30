# Plume Mail 自动进化账本 (Evolution Ledger)

<!-- LEDGER_STATE_START
{
  "branch": "auto-evolve/20261230",
  "started_at": "2026-12-30T20:42:52+08:00",
  "last_completed_wave": 3,
  "delivered": [
    {
      "wave": 2,
      "id": "smart-storage-and-sync-health-01",
      "title": "Local Storage, Attachment Cache Manager & Sync Health Diagnostics",
      "commit_sha": "d717748950a77cda75cb2f204397c111b1c5d5af",
      "summary": "Implemented end-to-end Local Storage, Attachment Cache Manager & Sync Health Diagnostics across plume-core (#![forbid(unsafe_code)]), plume-store (storage breakdown, safe metadata-preserving attachment cache pruning, AI cache clearing, WAL checkpoint + SQLite VACUUM), plume-daemon (live per-account sync health telemetry, sync.health / storage.stats / storage.prune_cache / storage.vacuum RPCs, and interactive --demo data), and macOS SwiftUI Settings → Connection UI (StorageAndSyncHealthView) with full EN/ZH localization parity and unit tests."
    },
    {
      "wave": 2,
      "id": "structured-entity-cards-01",
      "title": "Local Structured Entity Extraction Cards (Bills, Parcels & Travel)",
      "commit_sha": "e6f1fbff5bc2e704c546ffae57d5cd784c6a5378",
      "summary": "已完成 Wave 2 Ticket structured-entity-cards-01（严格按 TDD 红-绿节奏与 owned_paths 边界实现）：新增纯 Swift 本地零 Token 确定性结构化实体提取器（账单/发票、快递物流、航班与高铁行程，支持 HTML 回退与防误报门控）、UserDefaults 持久化偏好、中英双语自包含本地化（100% 键与占位符对齐）、Plume Atelier 风格结构化摘要卡片（含一键复制与即时反馈、折叠/隐藏控制）及 MessageDetailView 集成；Swift 142 项单测、Rust workspace 编译检查及 --demo 模式深浅色/中英文 Zero-Hijack 视觉 UI-QA（decision-gate PASS）全部通过，并已提交干净 commit 与生成 git bundle。"
    },
    {
      "wave": 2,
      "id": "mbox-eml-archive-and-backup-01",
      "title": "EML/MBOX Batch Export, Archive Inspector & Vault-Safe Backup/Restore CLI",
      "commit_sha": "1a7b61ff07be04a8f322522be3c862b1e13815ca",
      "summary": "已完成 Ticket mbox-eml-archive-and-backup-01（严格 TDD 闭环、#! [forbid(unsafe_code)]、零 TODO/FIXME），实现 plume export（RFC 4155 MBOX 与带 manifest.json 的批量 RFC 5322 EML 导出，含防路径穿越与 CRLF 注入处理）、离线 plume archive inspect（.mbox/.eml 文件与目录校验及摘要统计）、以及零凭据暴露的 plume backup / plume restore [--dry-run]（SHA-256 完整性校验与幂等 JSON-RPC 恢复），同步更新 skills/plume/SKILL.md 并通过 clippy、Rust 集成测试及 Swift 测试套件验证。"
    }
  ],
  "blacklist": [
    {
      "wave": 3,
      "id": "sqlite-10k-query-and-index-perf-01",
      "title": "10k-Message SQLite Index Optimization, Single-Pass Smart Counts & Store Hardening",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 3,
      "id": "swift-10k-list-pagination-and-cache-01",
      "title": "10k-Message Incremental Pagination, Cached Section Grouping & Zero-Allocation Formatting",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    },
    {
      "wave": 3,
      "id": "motion-accessibility-and-l10n-polish-01",
      "title": "Motion Craft, Reduce-Motion Compliance, Formatter Caching & EN/ZH Localization Hygiene",
      "reason": "零遗留审计连续 3 轮未清零，已整波回滚剥离"
    }
  ],
  "ui_qa_deferred": [],
  "waves": [
    {
      "wave": 1,
      "kind": "功能进化波",
      "screen_locked": false,
      "delivered_count": 0,
      "gate": "Stage 3 timeout rolled back",
      "visual_qa": "跳过",
      "audit": "跳过"
    },
    {
      "wave": 2,
      "kind": "功能进化波",
      "screen_locked": false,
      "delivered_count": 3,
      "gate": "cargo test + clippy + swift test + build-macos-app.sh --install 全部通过",
      "visual_qa": "Wave 2 QA Round 2/3 PASSED (8/8 PASS, exit_code=0, min visual_craft=3.243/4, avg=3.413/4, 0 fail/warn): main_zh_light=3.551/4, main_en_dark=3.479/4, entity_card_zh_light=3.523/4, entity_card_en_dark=3.474/4, settings_connection_zh_light=3.243/4, settings_connection_zh_dark=3.347/4, settings_connection_en_light=3.343/4, settings_connection_en_dark=3.345/4. Both smart-storage-and-sync-health-01 and structured-entity-cards-01 verified across Light/Dark & ZH/EN via Zero-Hijack Peekaboo; temp PLUME_HOME and processes cleaned.",
      "audit": "零遗留清零通过 (R3): Completed wave2 round 3/3 zero-residual-risk final audit of 7634a142054842a4906550886da03947d8773b3e..HEAD (8 commits, 27 files). Verified all 5 audit checklists: (1) boundary conditions, parameter conflict validation (CachePruneRequest::validate, CLI export flags, limit=0, huge HTML bounding, path traversal/symlink guards, disabled-account sync.health override, DiagnosticsStateResolver error/loading/empty states, barWidths water-filling); (2) Unicode/full-width handling (￥/：) and 100% EN/ZH localization parity across Localizable.strings and StructuredEntityL10n; (3) workspace-wide and crate-level #![forbid(unsafe_code)], zero non-test panics/unwraps, proper task cancellation in SwiftUI, and zero third-party Swift dependencies; (4) zero TODO/FIXME/unimplemented!/todo!, no stub buttons, and working --demo data; (5) full validation passed: cargo test --workspace + cargo clippy --workspace --all-targets -- -D warnings (0 warnings) and swift test --package-path apple (154/154 passed). No fixable residual risks remain."
    },
    {
      "wave": 3,
      "kind": "打磨与清零波",
      "screen_locked": false,
      "delivered_count": 0,
      "gate": "cargo test + clippy + swift test + build-macos-app.sh --install 全部通过",
      "visual_qa": "Wave 3 Round 1 Zero-Hijack UI QA passed (5/5 screenshots PASS, all visual_craft >= 3.2/4, avg 3.44/4).\n- 01_main_light_en.png (Unified Inbox, Light, EN): PASS (exit 0) | visual_craft=3.5571, overlap=0.0183, contrast=0.0323, jargon=0.0055, broken_media=0.0060\n- 02_main_dark_zh.png (Unified Inbox, Dark, ZH-Hans): PASS (exit 0) | visual_craft=3.5342, overlap=0.0257, contrast=0.0717, jargon=0.0054, broken_media=0.0077\n- 03_needs_reply_light_zh.png (Needs Reply, Light, ZH-Hans): PASS (exit 0) | visual_craft=3.5611, overlap=0.0147, contrast=0.0249, jargon=0.0045, broken_media=0.0067\n- 04_settings_connection_dark_en.png (Settings Connection, Dark, EN): PASS (exit 0) | visual_craft=3.2972, overlap=0.0297, contrast=0.0711, jargon=0.0473, broken_media=0.0065\n- 05_settings_connection_light_zh.png (Settings Connection, Light, ZH-Hans): PASS (exit 0) | visual_craft=3.2418, overlap=0.0346, contrast=0.0464, jargon=0.2418, broken_media=0.0071\nScreenshots saved to /Users/jiabinfeng/.gemini/antigravity/brain/e545d16c-4b13-4be5-be30-f219197aa02d/scratch/qa_shots/wave3_r1. Isolated TMP_HOME and processes verified fully cleaned up. Note (non-blocking, out-of-scope pre-existing observation): an unrelated pre-warmed Compose (\"New Message\") window observed during window listing wraps its bottom-left \"Follow-up\" checkbox label vertically at 660x520 width.",
      "audit": "连续 3 轮未清零，已完整剥离 ['sqlite-10k-query-and-index-perf-01', 'swift-10k-list-pagination-and-cache-01', 'motion-accessibility-and-l10n-polish-01'] 并通过全量门禁"
    }
  ]
}
LEDGER_STATE_END -->

## 当前状态
- **演化分支**：`auto-evolve/20261230`
- **启动时间**：`2026-12-30T20:42:52+08:00`
- **最近完成 Wave**：`3`
- **已清零交付项数**：`3`
- **已剥离黑名单项数**：`3`
- **延迟视觉验收队列数**：`0`

## 已清零交付的功能
| Wave | ID | 标题 | Commit | 说明 |
| --- | --- | --- | --- | --- |
| 2 | `smart-storage-and-sync-health-01` | Local Storage, Attachment Cache Manager & Sync Health Diagnostics | `d7177489` | Implemented end-to-end Local Storage, Attachment Cache Manager & Sync Health Diagnostics across plume-core (#![forbid(unsafe_code)]), plume-store (storage breakdown, safe metadata-preserving attachment cache pruning, AI cache clearing, WAL checkpoint + SQLite VACUUM), plume-daemon (live per-account sync health telemetry, sync.health / storage.stats / storage.prune_cache / storage.vacuum RPCs, and interactive --demo data), and macOS SwiftUI Settings → Connection UI (StorageAndSyncHealthView) with full EN/ZH localization parity and unit tests. |
| 2 | `structured-entity-cards-01` | Local Structured Entity Extraction Cards (Bills, Parcels & Travel) | `e6f1fbff` | 已完成 Wave 2 Ticket structured-entity-cards-01（严格按 TDD 红-绿节奏与 owned_paths 边界实现）：新增纯 Swift 本地零 Token 确定性结构化实体提取器（账单/发票、快递物流、航班与高铁行程，支持 HTML 回退与防误报门控）、UserDefaults 持久化偏好、中英双语自包含本地化（100% 键与占位符对齐）、Plume Atelier 风格结构化摘要卡片（含一键复制与即时反馈、折叠/隐藏控制）及 MessageDetailView 集成；Swift 142 项单测、Rust workspace 编译检查及 --demo 模式深浅色/中英文 Zero-Hijack 视觉 UI-QA（decision-gate PASS）全部通过，并已提交干净 commit 与生成 git bundle。 |
| 2 | `mbox-eml-archive-and-backup-01` | EML/MBOX Batch Export, Archive Inspector & Vault-Safe Backup/Restore CLI | `1a7b61ff` | 已完成 Ticket mbox-eml-archive-and-backup-01（严格 TDD 闭环、#! [forbid(unsafe_code)]、零 TODO/FIXME），实现 plume export（RFC 4155 MBOX 与带 manifest.json 的批量 RFC 5322 EML 导出，含防路径穿越与 CRLF 注入处理）、离线 plume archive inspect（.mbox/.eml 文件与目录校验及摘要统计）、以及零凭据暴露的 plume backup / plume restore [--dry-run]（SHA-256 完整性校验与幂等 JSON-RPC 恢复），同步更新 skills/plume/SKILL.md 并通过 clippy、Rust 集成测试及 Swift 测试套件验证。 |

## 已剥离黑名单
| Wave | ID | 标题 | 剥离原因 |
| --- | --- | --- | --- |
| 3 | `sqlite-10k-query-and-index-perf-01` | 10k-Message SQLite Index Optimization, Single-Pass Smart Counts & Store Hardening | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 3 | `swift-10k-list-pagination-and-cache-01` | 10k-Message Incremental Pagination, Cached Section Grouping & Zero-Allocation Formatting | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |
| 3 | `motion-accessibility-and-l10n-polish-01` | Motion Craft, Reduce-Motion Compliance, Formatter Caching & EN/ZH Localization Hygiene | 零遗留审计连续 3 轮未清零，已整波回滚剥离 |

## UI_QA_DEFERRED 延迟视觉验收队列
（暂无）

## 波次验收与视觉评分日志
| Wave | 类型 | 锁屏 | 交付数 | 门禁结果 | 视觉 QA | 零遗留审计 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | 功能进化波 | False | 0 | Stage 3 timeout rolled back | 跳过 | 跳过 |
| 2 | 功能进化波 | False | 3 | cargo test + clippy + swift test + build-macos-app.sh --install 全部通过 | Wave 2 QA Round 2/3 PASSED (8/8 PASS, exit_code=0, min visual_craft=3.243/4, avg=3.413/4, 0 fail/warn): main_zh_light=3.551/4, main_en_dark=3.479/4, entity_card_zh_light=3.523/4, entity_card_en_dark=3.474/4, settings_connection_zh_light=3.243/4, settings_connection_zh_dark=3.347/4, settings_connection_en_light=3.343/4, settings_connection_en_dark=3.345/4. Both smart-storage-and-sync-health-01 and structured-entity-cards-01 verified across Light/Dark & ZH/EN via Zero-Hijack Peekaboo; temp PLUME_HOME and processes cleaned. | 零遗留清零通过 (R3): Completed wave2 round 3/3 zero-residual-risk final audit of 7634a142054842a4906550886da03947d8773b3e..HEAD (8 commits, 27 files). Verified all 5 audit checklists: (1) boundary conditions, parameter conflict validation (CachePruneRequest::validate, CLI export flags, limit=0, huge HTML bounding, path traversal/symlink guards, disabled-account sync.health override, DiagnosticsStateResolver error/loading/empty states, barWidths water-filling); (2) Unicode/full-width handling (￥/：) and 100% EN/ZH localization parity across Localizable.strings and StructuredEntityL10n; (3) workspace-wide and crate-level #![forbid(unsafe_code)], zero non-test panics/unwraps, proper task cancellation in SwiftUI, and zero third-party Swift dependencies; (4) zero TODO/FIXME/unimplemented!/todo!, no stub buttons, and working --demo data; (5) full validation passed: cargo test --workspace + cargo clippy --workspace --all-targets -- -D warnings (0 warnings) and swift test --package-path apple (154/154 passed). No fixable residual risks remain. |
| 3 | 打磨与清零波 | False | 0 | cargo test + clippy + swift test + build-macos-app.sh --install 全部通过 | Wave 3 Round 1 Zero-Hijack UI QA passed (5/5 screenshots PASS, all visual_craft >= 3.2/4, avg 3.44/4).
- 01_main_light_en.png (Unified Inbox, Light, EN): PASS (exit 0) / visual_craft=3.5571, overlap=0.0183, contrast=0.0323, jargon=0.0055, broken_media=0.0060
- 02_main_dark_zh.png (Unified Inbox, Dark, ZH-Hans): PASS (exit 0) / visual_craft=3.5342, overlap=0.0257, contrast=0.0717, jargon=0.0054, broken_media=0.0077
- 03_needs_reply_light_zh.png (Needs Reply, Light, ZH-Hans): PASS (exit 0) / visual_craft=3.5611, overlap=0.0147, contrast=0.0249, jargon=0.0045, broken_media=0.0067
- 04_settings_connection_dark_en.png (Settings Connection, Dark, EN): PASS (exit 0) / visual_craft=3.2972, overlap=0.0297, contrast=0.0711, jargon=0.0473, broken_media=0.0065
- 05_settings_connection_light_zh.png (Settings Connection, Light, ZH-Hans): PASS (exit 0) / visual_craft=3.2418, overlap=0.0346, contrast=0.0464, jargon=0.2418, broken_media=0.0071
Screenshots saved to /Users/jiabinfeng/.gemini/antigravity/brain/e545d16c-4b13-4be5-be30-f219197aa02d/scratch/qa_shots/wave3_r1. Isolated TMP_HOME and processes verified fully cleaned up. Note (non-blocking, out-of-scope pre-existing observation): an unrelated pre-warmed Compose ("New Message") window observed during window listing wraps its bottom-left "Follow-up" checkbox label vertically at 660x520 width. | 连续 3 轮未清零，已完整剥离 ['sqlite-10k-query-and-index-perf-01', 'swift-10k-list-pagination-and-cache-01', 'motion-accessibility-and-l10n-polish-01'] 并通过全量门禁 |
