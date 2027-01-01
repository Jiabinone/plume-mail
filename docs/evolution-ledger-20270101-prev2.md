# Plume Mail 自动进化账本 (Evolution Ledger)

## 持续进化与清零成果总览

- **进化分支**：`auto-evolve/20270101`
- **停止原因**：收到人工优雅停机信号 (/tmp/plume-evolve.stop)
- **累计交付**：**71 项**端到端功能，已剥离/黑名单 **8 项**
- **最终 Release 门禁**：✅ 全部通过（cargo fmt + test-all.sh + clippy + build-macos-app.sh --install (Release) 全部通过）

### 1. 全部已交付功能与 Commit 列表
| # | Ticket ID | 功能标题 | Commit | 核心摘要 |
| --- | --- | --- | --- | --- |
| 1 | `compose-mail-merge-studio-01` | 写信窗个性化群发工坊（CSV/通讯录导入、实时逐人预览与错峰幂等队列） | `cc9e1ac2` | Implemented Personalized Mail Merge Studio (compose-mail-merge-studio-01): pure-Swift RFC 4180 CSV/TSV parser, column auto-detection, deduplication, 100-recipient cap, {{var}} / {{ |
| 2 | `out-of-office-auto-responder-01` | 按账号假期自动回复工坊（RFC 3834 防循环引擎、定时排程、命中预演与设置面板） | `9816c214` | Implemented the Per-Account Out-of-Office (Vacation Auto-Responder) Engine & Studio end-to-end across Rust (plume-core RFC 3834 loop-prevention engine, plume-store SQLite persisten |
| 3 | `meetings-agenda-hub-01` | 跨收件箱会议与日程邀请聚合中心（RSVP、冲突检测与一键入会） | `28ec1741` | 完成单票 meetings-agenda-hub-01：实现跨收件箱会议与日程邀请聚合中心（MeetingsAgendaModels/MeetingsAgendaEngine/MeetingsAgendaL10n/MeetingsAgendaHubView/MeetingsAgendaTests），并在 SidebarView+Sections.swift  |
| 4 | `notification-rules-matrix-01` | 通知规则矩阵与锁屏隐私预览（分类/账号/域名过滤 + 实时横幅模拟器） | `2f75a24d` | 完成通知规则矩阵与锁屏隐私预览（notification-rules-matrix-01）端到端交付：实现确定性规则引擎 NotificationRulesEngine、持久化与 --demo 内存隔离存储 NotificationRulesStore、EN/ZH-Hans 100% 对齐字典 NotificationRulesL10n，接入 Notific |
| 5 | `out-of-office-live-dispatch-01` | 假期自动回复后台实时派发与冷却日志治理（RFC 3834 四协议响应头 + 同步钩子 + 冷却重置） | `d6f7a784` | 已完成单票 `out-of-office-live-dispatch-01`（commit `b781ee0d08a93806dfd774926df64db96e8e835a`，基线 `c4562e067760c35629b227de3bc442a04277c351`），已导出并通过校验隔离 bundle：`/Users/jiabinfeng/.gemini |
| 6 | `compose-draft-version-history-01` | 写信窗草稿版本快照与词级 Diff 对比恢复（自动检查点 + 中英混合 LCS 高亮） | `888ef833` | 完成 compose-draft-version-history-01：实现中英文混合分词与有界 LCS 词级 Diff 引擎（含超长文本前后缀回退）、25条/40组有界快照仓库（连续去重、恢复前自动保存 .beforeRestore 副本、--demo 内存隔离与双语示例）、100% EN/ZH-Hans 键与占位符对齐字典、Atelier 双栏草稿历史与 |
| 7 | `compose-image-privacy-scrubber-01` | 写信附件图片隐私脱敏（EXIF/GPS 抹除）与智能缩放压缩工坊 | `31f4334e` | Implemented compose-image-privacy-scrubber-01 end-to-end using pure Apple ImageIO/CoreGraphics/UniformTypeIdentifiers: metadata inspection and deterministic EXIF/GPS/TIFF/IPTC/XMP  |
| 8 | `attachment-content-search-index-01` | 跨收件箱附件全文内容索引与检索（PDFKit + 文本抽取与高亮片段） | `cb7d9a08` | Implemented cross-inbox attachment full-text content indexing and search (PDFKit + Foundation text/HTML/RTF extraction, thread-safe JSON index store with isolated --demo seeding, E |
| 9 | `contact-groups-compose-expand-01` | 联系人分组与 @group 快捷收件人群组（管理工坊与写信一键展开） | `2d651fdd` | Delivered contact-groups-compose-expand-01 across models, atomic JSON store with demo isolation, 100% EN/ZH-Hans L10n parity, Contacts Directory Groups CRUD workbench, and Compose  |
| 10 | `outbox-failed-delivery-recovery-01` | 发件箱异常与失败投递诊断恢复台（RPC 重试/丢弃/恢复草稿 + 错误分类诊断与 --demo 演示） | `ddd1634c` | Implemented outbox-failed-delivery-recovery-01 across all 14 owned paths: Rust store ops (retry_outbox, discard_outbox, get_outbox_request preserving list_outbox(pending_only) comp |
| 11 | `reader-table-extractor-csv-01` | 邮件表格数据智能提取与导出工坊（HTML/Markdown 表格识别、排序汇总与 CSV/TSV/Markdown/JSON 导出） | `259ed808` | Implemented end-to-end Email Table Extractor & Export Studio (HTML/Markdown table extraction, colspan/rowspan rectangular expansion, layout-table rejection, column type inference,  |
| 12 | `smart-rules-sieve-portability-01` | RFC 5228 Sieve 服务端过滤脚本双向工坊（规则编译导出 + Fastmail/Dovecot 导入预览与转换诊断） | `cd4a2cb7` | Delivered the pure-Swift RFC 5228 Sieve bidirectional filter compiler & importer studio in Settings -> Rules: SieveRulesEngine (minimal require calculation, control-char/quote/glob |
| 13 | `triage-quick-action-macros-01` | 多步邮件分拣快捷宏工坊与一键批处理执行器 | `0fac15e1` | Implemented Quick Action Macros Studio & One-Click Multi-Step Triage Runner (triage-quick-action-macros-01): pure-Swift models/engine/L10n with all 12 step kinds, 4 curated starter |
| 14 | `attachment-vision-ocr-index-01` | 本地 Apple Vision OCR 扫描件 PDF 与图片附件全文索引 | `927cc530` | Implemented on-device Apple Vision OCR for scanned PDFs and raster image attachments (AttachmentVisionOCR, backward-compatible model provenance, AttachmentContentExtractor fallback |
| 15 | `privacy-app-lock-biometric-01` | 原生 Touch ID 生物识别应用锁与闲置隐私遮罩 | `9b19190d` | Completed ticket privacy-app-lock-biometric-01 on isolated branch (commit 8296315b96e8bd158ee123cdd1c4342b3b91f651) and exported verified bundle /Users/jiabinfeng/.gemini/antigravi |
| 16 | `notification-service-center-protocol-01` | 抽象 NotificationService 投递协议并补齐 Mock Center 全链路单测 | `fb4a8c32` | 抽象 NotificationService 通知中心投递协议（DeliveredNotificationSnapshot、NotificationCenterClient、SystemNotificationCenterClient），补充可注入 init(centerClient:isAppBundleProvider:) 并将 dispatchRout |
| 17 | `compose-autocomplete-merged-scroll-01` | 合并写信收件人群组与联系人联想浮层为单卡片限高滚动容器 | `ed7c070b` | Completed compose-autocomplete-merged-scroll-01 via TDD: added ComposeAutocompleteMergedLayout and ComposeAutocompleteMergedPopoverView (single PlumeGlassCard 400pt wide, ScrollVie |
| 18 | `email-table-multi-row-thead-01` | HTML 表格提取器多行 thead 复合表头合并加固 | `46b19264` | Implemented multi-row <thead> super-header merging in EmailTableExtractor (row-level inThead tracking, thead rowspan group clamping, lockstep blank-row filtering, vertical " / " he |
| 19 | `app-lock-shortcut-and-palette-01` | 快捷键速查与命令面板接入应用锁入口（⌃⌘L） | `6fce3462` | 完成 app-lock-shortcut-and-palette-01：在 AppLockL10n 成对补齐命令面板 EN/ZH-Hans 副标题，在 ShortcutsCatalog 的 ai_global 分组末尾接入 shortcuts.item.lock_app（⌃⌘L，保持 4 分组结构），在 CommandPaletteView+Items.sw |
| 20 | `mail-merge-diagnostics-and-html-preview-01` | 写信群发工坊跳过行明细弹层与 HTML 渲染预览切换 | `c9b14533` | Implemented skipped duplicate row tracking (MailMergeDuplicateRow + MailMergeParseResult.duplicateRows), clickable skipped-row diagnostics popovers for duplicates and invalid rows, |
| 21 | `settings-cards-wrap-and-detail-bar-polish-01` | 设置卡片描述防截断与阅读器操作栏窄宽单行优化 | `be15ab30` | 完成 settings-cards-wrap-and-detail-bar-polish-01：1) 将 OutOfOfficeSettingsCard 与 ContactsDirectorySettingsCard 副标题由 .lineLimit(2) 替换为 .fixedSize(horizontal: false, vertical: true) 并为 |
| 22 | `recurring-scheduled-emails-01` | 周期性定时发信引擎与排程工坊（Rust 调度器 + SQLite v13 + 幂等投递 + Studio UI） | `7986ba53` | Completed ticket recurring-scheduled-emails-01 strictly within all 20 owned paths. Implemented zero-dependency Howard Hinnant Gregorian calendar recurring engine in plume-core (all |
| 23 | `compose-deliverability-spam-radar-01` | 写信投递可达性与反垃圾风险雷达（本地启发式评分 + 实时修复建议） | `9809b4e2` | 已完成 compose-deliverability-spam-radar-01（写信投递可达性与反垃圾风险雷达）：新增纯 Swift 零依赖评分引擎 ComposeDeliverabilityEngine（剥离 RFC 3676 签名与 > 引用块及围栏代码块，检测主题全大写/连续符号/中英双语高频触发词、正文去重触发词密度、短链/裸 IP/Markdow |
| 24 | `reader-related-threads-radar-01` | 阅读器相关会话雷达（本地零 Token TF-IDF/词元相似度 + 一键上下文跳转） | `0b21097b` | 已完成单票 reader-related-threads-radar-01（阅读器相关会话雷达）的 TDD 实现、定向单测、文件行数校验、PlumeApp 编译验证，以及隔离 commit（9a4e6c2a7ed36b16979d935fb5bd0832b81dc11e）和 git bundle 导出校验（/Users/jiabinfeng/.gemini/ |
| 25 | `saas-renewal-and-trial-radar-01` | SaaS 订阅续费与免费试用倒计时雷达（Burn Rate + 试用到期与重复订阅预警） | `01ea4fa0` | Implemented saas-renewal-and-trial-radar-01 end-to-end across PlumeModels, PlumeApp, and PlumeModelsTests: deterministic bilingual SaaS renewal/trial/domain detection, 35-day dupli |
| 26 | `local-archive-eml-mbox-viewer-01` | 原生本地 .eml / .mbox 归档浏览器与安全预览工坊（离线检索、追踪拦截与导出） | `af73ab13` | 已完成 local-archive-eml-mbox-viewer-01（原生本地 .eml / .mbox 归档浏览器与安全预览工坊）：新增纯 Swift 零依赖解析与隐私净化引擎（LocalArchiveModels / LocalArchiveParser）、EN/ZH-Hans 100% 键对齐本地化表（LocalArchiveL10n）、Conne |
| 27 | `cross-inbox-action-items-hub-01` | 跨收件箱行动项与承诺追踪中心（逾期/今日/本周分桶 + Reminders 同步） | `0e73ced8` | Implemented Cross-Inbox Action Items & Commitments Hub (cross-inbox-action-items-hub-01): added PersistedMessageTaskRecord and EmailActionTaskStore.allPersistedRecords(), built Act |
| 28 | `mcp-cli-recurring-and-ooo-ops-01` | MCP 3.5 与 CLI 周期定时发信及假期自动回复控制面（13 个 RPC + 权限分级） | `ebe08114` | 已完成单票 mcp-cli-recurring-and-ooo-ops-01：新增 MCP 3.5 周期定时发信与假期自动回复控制面（crates/plume-cli/src/mcp/scheduling_ops.rs，13 个工具严格按 ReadOnly/Triage/Send 三层权限分级 + 2 个只读资源，经由 automation_ops.rs 链 |
| 29 | `subscription-digest-issue-studio-01` | 订阅合刊日报工坊（周期聚合、目录杂志排版、一键归档与无追踪导出） | `78e72796` | 完成单票 subscription-digest-issue-studio-01（订阅合刊日报工坊）：新增 SubscriptionDigestModels、SubscriptionDigestEngine（时间窗聚合与退订过滤、HTML/页脚/追踪参数清洗、中英 320 字/220 词阅读时长、确定性主题归类与关键句提取、Markdown 与严格 XSS  |
| 30 | `compose-recipient-timezone-advisor-01` | 写信窗收件人时区与礼貌发送时段雷达（本地时钟胶囊 + 一键工作时段定时） | `6ca6e802` | 已完成单票 compose-recipient-timezone-advisor-01（写信窗收件人时区与礼貌发送时段雷达）：新增纯 Swift 模型、确定性时区解析与 72h 礼貌定时求解引擎、支持 --demo 纯内存隔离的 UserDefaults 覆盖存储、EN/ZH-Hans 100% 对称本地化词典、360pt Atelier 紧凑胶囊条与顾问浮 |
| 31 | `unified-schedule-calendar-hub-01` | 跨收件箱统一日程与承诺日历驾驶舱（会议 / 定时 / 周期 / 稍后 / 跟进） | `e8187f77` | 按 TDD 端到端交付跨收件箱统一日程与承诺日历驾驶舱（unified-schedule-calendar-hub-01）：完成 UnifiedScheduleCalendarModels、UnifiedScheduleCalendarEngine（5 类事件聚合去重、6 种周期发信安全展开、日密度分级、周/7×6月历网格、议程分组、plume://mess |
| 32 | `attachment-version-diff-studio-01` | 跨邮件附件版本智能配对与对比工坊（PDF / 文本 / CSV 差异高亮） | `9bd7330f` | Implemented Attachment Version Diff Studio (ticket attachment-version-diff-studio-01) end-to-end in pure Swift within owned_paths: added diff models & demo fixtures (MSA_Contract_v |
| 33 | `compose-confidential-watermark-01` | 写信附件机密水印工坊（PDF 矢量与图片防外泄水印 + 实时预览） | `b77db383` | Implemented compose-confidential-watermark-01 end-to-end: pure Apple PDFKit/CoreGraphics/CoreText/ImageIO watermark models, vector PDF & raster image engine with rotation & alpha h |
| 34 | `tracker-surveillance-radar-studio-01` | 追踪像素网络归因透视与隐私监控排行榜工坊 | `1ffb157e` | Implemented Tracker Surveillance Radar Studio (tracker-surveillance-radar-studio-01): pure-Swift deterministic vendor attribution engine (70+ domain suffix rules with strict subdom |
| 35 | `bounce-ndr-recovery-radar-01` | 退信与投递失败（DSN / RFC 3464）诊断与联系人卫生雷达 | `cec42a35` | Implemented bounce-ndr-recovery-radar-01 end-to-end across PlumeModels, PlumeApp views, and PlumeModelsTests: deterministic RFC 3464 & bilingual (EN/ZH-Hans) NDR/bounce parser with |
| 36 | `mcp-cli-hygiene-and-outbox-ops-01` | MCP 3.6 与 CLI 邮箱卫生、重复清理、缓存维护及发件箱恢复控制面 | `9dad7156` | Completed mcp-cli-hygiene-and-outbox-ops-01 across all 9 owned paths: added MCP 3.6 module `crates/plume-cli/src/mcp/hygiene_ops.rs` exposing 10 tiered tools (4 ReadOnly, 5 Triage, |
| 37 | `obsidian-vault-export-studio-01` | 邮件知识库与 Obsidian Markdown 批量导出工坊（YAML 前言、双链 MOC 索引与实时预览） | `e64e36a2` | Implemented obsidian-vault-export-studio-01: pure-Swift Obsidian Markdown Knowledge Vault compiler (YAML frontmatter escaping, [[Wikilinks]], per-thread/per-message grouping, deter |
| 38 | `rule-hit-audit-log-studio-01` | 智能规则执行命中审计日志与活动台（Rust + SQLite v14 + JSON-RPC + SwiftUI） | `aace4571` | Implemented rule-hit-audit-log-studio-01 end-to-end across Rust core/protocol/SQLite v14/daemon JSON-RPC + --demo seed data and native SwiftUI Settings -> Rules activity log studio |
| 39 | `inbox-credential-leak-radar-01` | 跨收件箱明文凭据与敏感密钥泄漏巡检台（零明文脱敏扫描、指纹轮换台账与报告导出） | `fa54de1d` | Completed inbox-credential-leak-radar-01 on isolated branch: implemented zero-plaintext CredentialLeakModels, deterministic 6-category CredentialLeakEngine with SHA-256 fingerprint |
| 40 | `signature-contact-harvester-01` | 邮件签名档智能名片提取与通讯录一键补全工坊 | `ab575cc0` | 已完成单票 `signature-contact-harvester-01`（邮件签名档智能名片提取与通讯录一键补全工坊）：新增纯本地中英双语签名档解析引擎（引用剥离、防误报兜底、电话去重归一化、职位/公司/微信/社交与地点提取、多消息去重聚合、RFC 6350 .vcf 转义导出、RFC 4180 防公式注入 CSV 导出及 5 张双语 Demo 样本）、 |
| 41 | `pdf-metadata-scrubber-and-inspector-01` | PDF 附件元数据、隐藏批注与作者痕迹检测脱敏工坊 | `d43ab1d9` | 已完成单票 pdf-metadata-scrubber-and-inspector-01（PDF 附件元数据、隐藏批注与作者痕迹检测脱敏工坊）的纯本地 PDFKit + CoreGraphics 端到端交付：1) 新建 PdfPrivacyModels.swift 定义风险等级、8 类元数据字段、批注发现、大纲/表单计数、脱敏策略与结果模型；2) 新建 Pd |
| 42 | `service-account-footprint-atlas-01` | 跨收件箱注册服务与邮箱别名资产盘点台 | `0e39cc47` | Implemented cross-inbox Service & Email Alias Footprint Atlas (service-account-footprint-atlas-01) in pure Swift/SwiftUI across 8 owned files, including deterministic signal detect |
| 43 | `thread-decisions-and-qa-brief-01` | 零 Token 长邮件会话决策、待定问题与承诺全景提取器 | `ca656fbb` | Completed ticket thread-decisions-and-qa-brief-01: implemented pure-Swift zero-token ThreadBriefModels, ThreadBriefEngine (quote/signature stripping, bilingual Decisions/Questions/ |
| 44 | `event-webhook-notifier-studio-01` | 实时出站 Webhook 与多通道告警推送工坊（Slack/Discord/Bark/ntfy/HMAC JSON） | `04c0f459` | Implemented ticket event-webhook-notifier-studio-01 (Real-time Outbound Webhook & Multi-Channel Alert Studio for Slack/Discord/Bark/ntfy/HMAC JSON). Built pure Swift models, determ |
| 45 | `mcp-cli-rule-audit-and-category-ops-01` | MCP 3.7 与 CLI 规则执行审计日志、预演、模板与分类控制面 | `940c7a07` | Implemented MCP 3.7 and CLI rule audit log, preview, templates, and category control plane in crates/plume-cli without touching tools.rs or commands.rs. Added 4 ReadOnly MCP tools  |
| 46 | `account-workspace-spaces-01` | 多账户工作空间切换器与情景隔离工坊（Workspace Spaces） | `cebd337f` | 已完成 account-workspace-spaces-01（多账户工作空间切换器与情景隔离工坊）：新增 WorkspaceSpace 模型/纯引擎/双语表/内存隔离 Demo 存储、侧栏切换条 WorkspaceSpaceSwitcherView、设置卡片 WorkspaceSpaceSettingsCardView 与 720×520 工坊弹窗 Wor |
| 47 | `fts5-index-health-studio-01` | 全栈 SQLite FTS5 搜索索引健康诊断与安全重建工坊 | `6eae64bf` | 端到端完成 `fts5-index-health-studio-01`（全栈 SQLite FTS5 搜索索引健康诊断与安全重建工坊），仅改动 17 个归属文件，保持 Rust `#![forbid(unsafe_code)]` 与零新增第三方依赖。Rust 侧新增 `plume-core::search_health`、`plume-protocol::s |
| 48 | `custom-keyboard-shortcuts-studio-01` | 自定义快捷键工坊与键位预设（Plume/Gmail/Superhuman/Vim） | `2f456f12` | Implemented Custom Keyboard Shortcuts Studio (custom-keyboard-shortcuts-studio-01) with 4 conflict-free presets (Plume Default, Gmail Classic, Superhuman Flow, Vim Minimal), duplic |
| 49 | `zip-archive-safe-inspector-01` | ZIP 压缩包安全透视与单文件隔离解压工坊 | `f4f9fb71` | 完成单票 zip-archive-safe-inspector-01：实现纯 Swift 无第三方依赖的 ZIP 中央目录解析器、10 类威胁雷达检测（Zip-Slip/绝对路径/控制符与双向字符/压缩炸弹膨胀比/超大体积/加密条目/危险可执行/双扩展名伪装/嵌套归档/5000 条目截断）、Stored 与 Deflate（Apple Compression |
| 50 | `compose-quote-disclaimer-cleaner-01` | 写信窗智能引用层级裁剪与免责声明净化器 | `7c01fe6d` | Implemented compose-quote-disclaimer-cleaner-01 (boundary-safe Smart Quote Trimmer & Disclaimer Cleaner) across PlumeModels and PlumeApp: models, EN/ZH-Hans L10n table with 100% ke |
| 51 | `mcp-cli-account-sync-and-sender-ops-01` | MCP 3.8 账号同步、规则 CRUD、筛选重置与发件人治理控制面 | `b3b7ac97` | Implemented MCP 3.8 account sync, rules CRUD, screener reset, and sender governance control plane in crates/plume-cli/src/mcp/ops_control.rs (7 tools: 1 ReadOnly, 5 Triage, 1 Send; |
| 52 | `compose-table-studio-01` | 写信窗表格工坊与电子表格粘贴转换（Compose Table Studio） | `2e715e80` | 完成 compose-table-studio-01：实现纯 Swift Compose Table Studio 模型、解析与渲染引擎（TSV / RFC 4180 CSV / GFM pipe-Markdown 自动识别与解析、数值列自动右对齐、数值感知排序、统一币种合计行、管道符与 HTML XSS 严格转义、4 套 EN/ZH-Hans 模板与 -- |
| 53 | `custom-keyboard-shortcuts-routing-01` | 全局自定义快捷键运行时分发接线（Plume/Gmail/Superhuman/Vim 键位预设真生效） | `bd41e32a` | 完成单票 custom-keyboard-shortcuts-routing-01：新增纯事件匹配引擎 KeyboardShortcutMatcher，将 MainSplitView 的本地键盘监控提取至 MainSplitView+KeyboardShortcuts.swift（MainSplitView.swift 由 739 行缩减至 589 行），并 |
| 54 | `email-revision-diff-studio-01` | 阅读器跨邮件正文变更对比工坊（Email Revision Diff Studio） | `32fe91c5` | Implemented Email Revision Diff Studio (ticket email-revision-diff-studio-01) across PlumeModels, PlumeApp, and PlumeModelsTests: added diff models and demo pair data, pure-Swift H |
| 55 | `sync-activity-log-studio-01` | 全栈多协议同步活动日志与脱敏诊断控制台（Sync Activity Log Studio） | `22334106` | 端到端完成 sync-activity-log-studio-01（全栈多协议同步活动日志与脱敏诊断控制台），未修改 DaemonState 字段、SQLite Schema 或 StorageAndSyncHealthView.swift。1) Rust 侧新增 plume-core::sync_activity（模型、limit 钳制、凭据/Bearer |
| 56 | `image-exif-metadata-inspector-01` | 收件图片附件 EXIF / GPS / 设备元数据透视与隐私脱敏工坊 | `0358600a` | Implemented incoming image EXIF / GPS / device metadata inspector and privacy scrubber (image-exif-metadata-inspector-01) using pure Apple ImageIO and CoreGraphics with EN/ZH-Hans  |
| 57 | `ai-custom-prompts-library-01` | 自定义 AI 提示词模板库与一键邮件指令工坊 | `3643c675` | 已完成 ai-custom-prompts-library-01（自定义 AI 提示词模板库与一键邮件指令工坊）：在 PlumeModels 实现 AiCustomPromptModels/Engine/Store/L10n（含 6 个动态多语内置模板、5 个邮件变量单遍安全替换与截断、置顶/使用次数排序、100 模板/512 KiB/schemaVersi |
| 58 | `reader-code-log-inspector-01` | 阅读器代码、JSON、Diff 与报错堆栈智能透视工坊 | `0d637011` | Implemented the pure-Swift, zero-dependency Reader Code, JSON, Diff & Stack-Trace Inspector (`reader-code-log-inspector-01`), including `CodeInspectorModels`, `CodeInspectorEngine` |
| 59 | `compose-outbound-link-sanitizer-01` | 写信窗出站链接追踪净化器 | `f3d222b2` | Implemented compose-outbound-link-sanitizer-01 using TDD: added OutboundLinkSanitizerModels, OutboundLinkSanitizerEngine (reusing MessageLinkInspectorEngine.cleanUrl(_:) directly,  |
| 60 | `mcp-cli-search-health-and-trust-ops-01` | MCP 3.9 FTS5 索引健康诊断、可信发件人与发件人偏好控制面 | `b22377a1` | Implemented MCP 3.9 (`search_trust_ops`) exposing 4 ReadOnly tools (`plume_search_index_health`, `plume_list_trusted_senders`, `plume_list_sender_prefs`, `plume_get_sender_pref`),  |
| 61 | `drag-drop-triage-and-labels-01` | 列表邮件原生拖拽分拣至侧边栏文件夹、智能视图与自定义标签（Native Drag-and-Drop Triage） | `65fed09b` | 完成列表邮件原生拖拽分拣至侧边栏文件夹、智能视图与自定义标签（Native Drag-and-Drop Triage）：新增纯 Swift 模型与校验器（MessageDragDropModels）、EN/ZH-Hans 本地化表（MessageDragDropL10n）、AppStore 拖拽分拣调度（AppStore+DragDropTriage）、胶囊 |
| 62 | `label-manager-and-health-studio-01` | 自定义标签管理与整理工坊（Custom Labels Manager & Consolidation Studio） | `025188a9` | Implemented label-manager-and-health-studio-01 end-to-end across Rust (protocol, SQLite transactional store ops, daemon RPC dispatch, unit tests) and Swift (models/health engine, E |
| 63 | `reply-templates-manager-studio-01` | 回复模板与快捷片段管理工坊（Reply Templates & Snippets Studio） | `6c6b4c4d` | Implemented Reply Templates & Snippets Studio (`reply-templates-manager-studio-01`) across PlumeModels, PlumeApp, and PlumeModelsTests: added `ReplyTemplatesStudioModels` (categori |
| 64 | `attachments-csv-data-explorer-01` | CSV/TSV 附件安全数据透视与公式注入防护工坊 | `e12d35d7` | Implemented CSV / TSV Safe Data Explorer & Formula Shield (`attachments-csv-data-explorer-01`): pure-Swift RFC 4180 parser with UTF-8 BOM/fallback encoding decoding and `,`/`\t`/`; |
| 65 | `compose-calendar-invite-builder-01` | 写信窗 RFC 5545 日历邀请生成器与 .ics 附件直发工坊 | `a7c5a7ad` | 完成 compose-calendar-invite-builder-01：实现纯 Swift/SwiftUI RFC 5545 日历邀请生成器、UTF-8 75 字节安全折行与防注入转义、To/Cc 参会人解析去重、双语邮件摘要格式化、--demo 隔离偏好存储、写信窗工具栏挂载与工坊 Sheet UI，并通过 12 项单元测试、swift build 及 |
| 66 | `dynamic-menu-shortcuts-sync-01` | 全局原生菜单栏快捷键与键位预设动态同步 | `4e4dd1f4` | 完成 dynamic-menu-shortcuts-sync-01：新增纯 Foundation 的 MenuShortcutResolver（覆盖 23 个菜单动作优先级、仅 Command 组合导出原生快捷键、非 Command 键位显示 (Hint) 后缀、防御性冲突去重与空/无效键安全处理），新增 SwiftUI 辅助扩展 MenuShortcutC |
| 67 | `reader-image-gallery-lightbox-01` | 阅读器图片附件画廊与全屏灯箱预览工坊（Reader Image Gallery & Lightbox Viewer） | `19581835` | 完成单票 reader-image-gallery-lightbox-01：新增纯 Swift/AppKit 阅读器图片画廊模型、引擎与 EN/ZH-Hans 双语表（ReaderImageGalleryModels/Engine/L10n），实现带异步缓存与 --demo 高清预览卡片回退的画廊缩略图条（ReaderImageGalleryStripVie |
| 68 | `mcp-sync-and-label-studio-ops-01` | MCP 4.0 同步活动日志与自定义标签整理控制面（Sync Activity & Label Consolidation Control Plane） | `c4f846b1` | 已完成单票 mcp-sync-and-label-studio-ops-01：新增 crates/plume-cli/src/mcp/sync_label_ops.rs 实现 6 个 MCP 4.0 工具（plume_list_sync_activity ReadOnly + plume_clear_sync_activity/plume_upsert_la |
| 69 | `thread-pdf-casefile-export-01` | 整串邮件会话 PDF 案卷导出工坊（Thread PDF Case File Studio） | `82c86dce` | Implemented Thread PDF Case File Studio (thread-pdf-casefile-export-01): pure-Swift models, deterministic archival HTML5 compilation engine with optional MessageRedactionEngine PII |
| 70 | `compose-pdf-encrypt-guard-01` | 写信附件 PDF 密码加密与权限锁定工坊（PDFKit 加密 + 防密码同信外泄护栏） | `e0e47d22` | Completed compose-pdf-encrypt-guard-01 end-to-end across PlumeModels, AppStore, ComposeAttachmentBudgetBarView, ComposeWindowView+Toolbar, and ComposePdfEncryptTests: implemented z |
| 71 | `attachment-nested-eml-viewer-01` | 嵌套 .eml（message/rfc822）附件安全透视与内嵌附件提取工坊 | `d90f65e2` | 已完成单票 attachment-nested-eml-viewer-01：复用 LocalArchiveParser 打造纯本地嵌套 .eml（message/rfc822）安全透视与内嵌附件提取工坊。新增模型与类型化错误（NestedEmlViewerModels.swift）、安全解析/深度护栏/欺骗与 Punycode 检测/Markdown 摘要/ |

### 2. 收官集中清零与全量 Release 门禁 / 视觉 QA 实测结果
- 收官第 1 轮修复并验证通过（检出 5 项）
- 收官第 2 轮修复门禁未过，留待下一轮继续收口
- 收官第 3 轮修复并验证通过（检出 4 项）
- 已完成第 4 轮复验最终定向前向修复收口
- 文档与截图同步完成: 已同步更新 README.md 与 README_zh.md（均为 356 行，双语结构与行号完全对齐），覆盖本周期全部核心新特性、快捷键与 MCP 4.0 / CLI 文档，并基于 --fast --install 构建结果使用 Zero
- 最终 Release 门禁 (PASS): cargo fmt + test-all.sh + clippy + build-macos-app.sh --install (Release) 全部通过

### 3. 因熔断已剥离未合入的单票记录
- `outbox-draft-fidelity-restore-01` — 发件箱失败消息恢复草稿保真度加固（保留 HTML/回复头与附件防丢）：增量门禁 (swift-build) 在顺手修复后仍失败: [file-lines] OK: 781 files checked (src<=800, test<=1000, grandfathered=0)    [with-build-lock] waiting on /tmp/plume-build.lock held by: pid=59423 started=2027-01-01T04:46:11+08:00 cwd=/Users/jiabinfeng/.gemini/antigravity/worktr
- `scheduled-detail-preview-and-card-wrap-01` — 定时发送详情页只读正文预览卡片与账户设置卡片换行修复：Worker status=blocked 或 bundle 缺失/为空: Implemented all 8 owned files for scheduled-detail-preview-and-card-wrap-01 (ScheduledOutboxPreviewFormatter, EN/ZH-Hans Localizable.strings keys, ScheduledOutboxBodyPreviewCardView, MessageDetailView+S
- `graph-ooo-header-fallback-01` — Microsoft Graph 假期自动回复 Auto-Submitted 非 X- 头拒收降级重试加固：BudgetExceeded (1500s): budget of 1500 s exceeded
- `quick-macros-safety-and-locale-01` — 快捷宏 ⌘K 删除二次确认保护与内置宏动态双语切换：Worker status=blocked 或 bundle 缺失/为空: Implemented quick-macros-safety-and-locale-01 across QuickActionMacroEngine, QuickActionMacroL10n, QuickActionMacrosPopoverView, QuickActionMacrosStudioSheetView, CommandPaletteView, CommandPaletteView+
- `contract-clause-risk-radar-01` — 合同与条款风险雷达工坊（本地零 Token 红线条款检测、通知期限提取与谈判回复要点生成）：BudgetExceeded (1500s): budget of 1500 s exceeded
- `email-read-later-queue-01` — 邮件「稍后阅读」书签队列与沉浸阅读工坊（阅读时长预算、进度追踪与 Markdown 合集导出）：BudgetExceeded (1500s): budget of 1500 s exceeded
- `compose-smart-routing-rules-01` — 写信智能路由规则工坊（按收件域/关键词自动切换发件身份、自动抄送/密送与主题标签）：BudgetExceeded (1500s): budget of 1500 s exceeded
- `contacts-duplicate-hygiene-studio-01` — 通讯录重复联系人检测、安全合并与群组重指向工坊：BudgetExceeded (1500s): budget of 1500 s exceeded

### 分支提交历史 (`main..HEAD`)
```text
493df9a fix(release): 修复最终 Release 门禁问题
ab2dcc9 style: 统一全仓 Rust 代码格式
8dc0a52 docs(readme): 同步更新中英文 README 新特性与截图
5c70d37 fix(closing): 第 4 轮复验最终定向前向修复收口
cdb8282 fix(closing): 收官终审第 3 轮全仓清零修复与回归测试
e7af9c7 fix(closing): 收官终审第 1 轮全仓清零修复与回归测试
a748c56 docs(ledger): 补发收官前余量轮次汇报
8e3bb8a docs(ledger): 单票 contacts-duplicate-hygiene-studio-01 失败记入黑名单
4351f35 docs(ledger): 记录批量 UI 快检 #21 结果
8a816c5 fix(ui): 批量视觉快检 #21 顺手修复
4714e11 docs(ledger): 记录交付 attachment-nested-eml-viewer-01
d90f65e feat(attachment-nested-eml-viewer): 嵌套 .eml（message/rfc822）附件安全透视与内嵌附件提取工坊
be583b8 docs(ledger): 记录交付 compose-pdf-encrypt-guard-01
e0e47d2 feat(compose-pdf-encrypt-guard): 写信附件 PDF 密码加密与权限锁定工坊（PDFKit 加密 + 防密码同信外泄护栏）
6a31e80 docs(ledger): 更新第 23 轮进化汇报
9c7e50e docs(ledger): 记录交付 thread-pdf-casefile-export-01
82c86dc feat(thread-pdf-casefile-export): 整串邮件会话 PDF 案卷导出工坊（Thread PDF Case File Studio）
a38d0c1 docs(ledger): 记录交付 mcp-sync-and-label-studio-ops-01
c4f846b feat(mcp-sync-and-label-studio-ops): MCP 4.0 同步活动日志与自定义标签整理控制面（Sync Activity & Label Consolidation Control Plane）
5a9e0a1 docs(ledger): 记录批量 UI 快检 #20 结果
6e9357d docs(ledger): 记录交付 reader-image-gallery-lightbox-01
1958183 feat(reader-image-gallery-lightbox): 阅读器图片附件画廊与全屏灯箱预览工坊（Reader Image Gallery & Lightbox Viewer）
4eaeeb5 docs(ledger): 更新第 22 轮进化汇报
c7c4e87 docs(ledger): 记录交付 dynamic-menu-shortcuts-sync-01
4e4dd1f feat(dynamic-menu-shortcuts-sync): 全局原生菜单栏快捷键与键位预设动态同步
e711efd docs(sdd): 后台预规划 compose-pdf-encrypt-guard-01, attachment-nested-eml-viewer-01, contacts-duplicate-hygiene-studio-01
c6332bb docs(ledger): 记录交付 compose-calendar-invite-builder-01
a7c5a7a feat(compose-calendar-invite-builder): 写信窗 RFC 5545 日历邀请生成器与 .ics 附件直发工坊
df8377f docs(sdd): 后台预规划 reader-image-gallery-lightbox-01, thread-pdf-casefile-export-01, mcp-sync-and-label-studio-ops-01
a4694ad docs(ledger): 记录批量 UI 快检 #19 结果
d45072b docs(ledger): 记录交付 attachments-csv-data-explorer-01
e12d35d feat(attachments-csv-data-explorer): CSV/TSV 附件安全数据透视与公式注入防护工坊
223f659 docs(ledger): 更新第 21 轮进化汇报
3f4e650 docs(ledger): 记录交付 reply-templates-manager-studio-01
6c6b4c4 feat(reply-templates-manager-studio): 回复模板与快捷片段管理工坊（Reply Templates & Snippets Studio）
ddf7039 docs(ledger): 记录交付 label-manager-and-health-studio-01
025188a feat(label-manager-and-health-studio): 自定义标签管理与整理工坊（Custom Labels Manager & Consolidation Studio）
1121228 docs(ledger): 记录批量 UI 快检 #18 结果
006ceb8 docs(ledger): 记录交付 drag-drop-triage-and-labels-01
65fed09 feat(drag-drop-triage-and-labels): 列表邮件原生拖拽分拣至侧边栏文件夹、智能视图与自定义标签（Native Drag-and-Drop Triage）
ca77814 docs(sdd): 后台预规划 attachments-csv-data-explorer-01, compose-calendar-invite-builder-01, dynamic-menu-shortcuts-sync-01
627fd22 docs(ledger): 更新第 20 轮进化汇报
3e21f57 docs(ledger): 记录交付 mcp-cli-search-health-and-trust-ops-01
b22377a feat(mcp-cli-search-health-and-trust-ops): MCP 3.9 FTS5 索引健康诊断、可信发件人与发件人偏好控制面
172e7dc docs(ledger): 记录交付 compose-outbound-link-sanitizer-01
f3d222b feat(compose-outbound-link-sanitizer): 写信窗出站链接追踪净化器
de883a3 docs(ledger): 记录交付 reader-code-log-inspector-01
0d63701 feat(reader-code-log-inspector): 阅读器代码、JSON、Diff 与报错堆栈智能透视工坊
e0322d5 docs(ledger): 更新第 19 轮进化汇报
bc7463f docs(ledger): 记录批量 UI 快检 #17 结果
bbe69d1 docs(ledger): 记录交付 ai-custom-prompts-library-01
3643c67 feat(ai-custom-prompts-library): 自定义 AI 提示词模板库与一键邮件指令工坊
d40f25a docs(sdd): 后台预规划 drag-drop-triage-and-labels-01, reply-templates-manager-studio-01, label-manager-and-health-studio-01
4a67814 docs(ledger): 记录交付 image-exif-metadata-inspector-01
0358600 feat(image-exif-metadata-inspector): 收件图片附件 EXIF / GPS / 设备元数据透视与隐私脱敏工坊
1c570b9 docs(sdd): 后台预规划 reader-code-log-inspector-01, compose-outbound-link-sanitizer-01, mcp-cli-search-health-and-trust-ops-01
a1f129e docs(ledger): 记录交付 sync-activity-log-studio-01
2233410 feat(sync-activity-log-studio): 全栈多协议同步活动日志与脱敏诊断控制台（Sync Activity Log Studio）
fc7c946 docs(ledger): 更新第 18 轮进化汇报
cbc3fad docs(ledger): 记录批量 UI 快检 #16 结果
5ee0834 fix(ui): 批量视觉快检 #16 顺手修复
a7c935a docs(ledger): 记录交付 email-revision-diff-studio-01
32fe91c feat(email-revision-diff-studio): 阅读器跨邮件正文变更对比工坊（Email Revision Diff Studio）
89e5559 docs(ledger): 记录交付 custom-keyboard-shortcuts-routing-01
bd41e32 feat(custom-keyboard-shortcuts-routing): 全局自定义快捷键运行时分发接线（Plume/Gmail/Superhuman/Vim 键位预设真生效）
7e96cac docs(sdd): 后台预规划 custom-keyboard-shortcuts-routing-01, image-exif-metadata-inspector-01, ai-custom-prompts-library-01
1892837 docs(ledger): 记录交付 compose-table-studio-01
2e715e8 feat(compose-table-studio): 写信窗表格工坊与电子表格粘贴转换（Compose Table Studio）
f5d24a3 docs(ledger): 更新第 17 轮进化汇报
fcc4624 docs(ledger): 记录交付 mcp-cli-account-sync-and-sender-ops-01
b3b7ac9 feat(mcp-cli-account-sync-and-sender-ops): MCP 3.8 账号同步、规则 CRUD、筛选重置与发件人治理控制面
818a617 docs(ledger): 记录批量 UI 快检 #15 结果
4c6f13f docs(ledger): 记录交付 compose-quote-disclaimer-cleaner-01
7c01fe6 feat(compose-quote-disclaimer-cleaner): 写信窗智能引用层级裁剪与免责声明净化器
0c8b9b8 docs(sdd): 后台预规划 compose-table-studio-01, email-revision-diff-studio-01, sync-activity-log-studio-01
58ab0a5 docs(ledger): 记录交付 zip-archive-safe-inspector-01
f4f9fb7 feat(zip-archive-safe-inspector): ZIP 压缩包安全透视与单文件隔离解压工坊
de709b4 docs(ledger): 更新第 16 轮进化汇报
2affaa9 docs(ledger): 记录交付 custom-keyboard-shortcuts-studio-01
2f456f1 feat(custom-keyboard-shortcuts-studio): 自定义快捷键工坊与键位预设（Plume/Gmail/Superhuman/Vim）
9fd240d docs(ledger): 记录批量 UI 快检 #14 结果
f913f91 fix(ui): 批量视觉快检 #14 顺手修复
7f8cb76 docs(ledger): 记录交付 fts5-index-health-studio-01
6eae64b feat(fts5-index-health-studio): 全栈 SQLite FTS5 搜索索引健康诊断与安全重建工坊
376b153 docs(ledger): 记录交付 account-workspace-spaces-01
cebd337 feat(account-workspace-spaces): 多账户工作空间切换器与情景隔离工坊（Workspace Spaces）
6004cd4 docs(ledger): 单票 compose-smart-routing-rules-01 失败记入黑名单
fdbab99 docs(sdd): 后台预规划 zip-archive-safe-inspector-01, compose-quote-disclaimer-cleaner-01, mcp-cli-account-sync-and-sender-ops-01
61809c7 docs(ledger): 单票 email-read-later-queue-01 失败记入黑名单
2785fa8 docs(ledger): 单票 contract-clause-risk-radar-01 失败记入黑名单
a18afe4 docs(sdd): 后台预规划 account-workspace-spaces-01, custom-keyboard-shortcuts-studio-01, fts5-index-health-studio-01
da57ce3 docs(ledger): 更新第 15 轮进化汇报
ae6474d docs(ledger): 记录交付 mcp-cli-rule-audit-and-category-ops-01
940c7a0 feat(mcp-cli-rule-audit-and-category-ops): MCP 3.7 与 CLI 规则执行审计日志、预演、模板与分类控制面
33e8b95 docs(ledger): 记录交付 event-webhook-notifier-studio-01
04c0f45 feat(event-webhook-notifier-studio): 实时出站 Webhook 与多通道告警推送工坊（Slack/Discord/Bark/ntfy/HMAC JSON）
687092b docs(ledger): 记录批量 UI 快检 #13 结果
ad8d875 docs(ledger): 记录交付 thread-decisions-and-qa-brief-01
ca656fb feat(thread-decisions-and-qa-brief): 零 Token 长邮件会话决策、待定问题与承诺全景提取器
b1df177 docs(sdd): 后台预规划 contract-clause-risk-radar-01, email-read-later-queue-01, compose-smart-routing-rules-01
efac7e4 docs(ledger): 更新第 14 轮进化汇报
724c6f9 docs(ledger): 记录交付 service-account-footprint-atlas-01
0e39cc4 feat(service-account-footprint-atlas): 跨收件箱注册服务与邮箱别名资产盘点台
e740d38 docs(ledger): 记录交付 pdf-metadata-scrubber-and-inspector-01
d43ab1d feat(pdf-metadata-scrubber-and-inspector): PDF 附件元数据、隐藏批注与作者痕迹检测脱敏工坊
6ed621e docs(ledger): 记录批量 UI 快检 #12 结果
4b70801 fix(ui): 批量视觉快检 #12 顺手修复
518e493 docs(ledger): 记录交付 signature-contact-harvester-01
ab575cc feat(signature-contact-harvester): 邮件签名档智能名片提取与通讯录一键补全工坊
1c7bf5a docs(sdd): 后台预规划 event-webhook-notifier-studio-01, thread-decisions-and-qa-brief-01, mcp-cli-rule-audit-and-category-ops-01
a7a80ce docs(ledger): 更新第 13 轮进化汇报
7e1006b docs(ledger): 记录交付 inbox-credential-leak-radar-01
fa54de1 feat(inbox-credential-leak-radar): 跨收件箱明文凭据与敏感密钥泄漏巡检台（零明文脱敏扫描、指纹轮换台账与报告导出）
51a5819 docs(ledger): 记录交付 rule-hit-audit-log-studio-01
aace457 feat(rule-hit-audit-log-studio): 智能规则执行命中审计日志与活动台（Rust + SQLite v14 + JSON-RPC + SwiftUI）
cd39586 docs(ledger): 记录批量 UI 快检 #11 结果
e1177b5 fix(ui): 批量视觉快检 #11 顺手修复
4f3ee1d docs(ledger): 记录交付 obsidian-vault-export-studio-01
e64e36a feat(obsidian-vault-export-studio): 邮件知识库与 Obsidian Markdown 批量导出工坊（YAML 前言、双链 MOC 索引与实时预览）
1a9202c docs(sdd): 后台预规划 signature-contact-harvester-01, service-account-footprint-atlas-01, pdf-metadata-scrubber-and-inspector-01
da4bb32 docs(ledger): 更新第 12 轮进化汇报
1653ccd docs(ledger): 记录交付 mcp-cli-hygiene-and-outbox-ops-01
9dad715 feat(mcp-cli-hygiene-and-outbox-ops): MCP 3.6 与 CLI 邮箱卫生、重复清理、缓存维护及发件箱恢复控制面
7534432 docs(ledger): 记录交付 bounce-ndr-recovery-radar-01
cec42a3 feat(bounce-ndr-recovery-radar): 退信与投递失败（DSN / RFC 3464）诊断与联系人卫生雷达
0b69f00 docs(ledger): 记录交付 tracker-surveillance-radar-studio-01
1ffb157 feat(tracker-surveillance-radar-studio): 追踪像素网络归因透视与隐私监控排行榜工坊
ad2e7a5 docs(ledger): 更新第 11 轮进化汇报
62a3e0e docs(ledger): 记录批量 UI 快检 #10 结果
84799e3 fix(ui): 批量视觉快检 #10 顺手修复
b3257f8 docs(ledger): 记录交付 compose-confidential-watermark-01
b77db38 feat(compose-confidential-watermark): 写信附件机密水印工坊（PDF 矢量与图片防外泄水印 + 实时预览）
afee6e3 docs(sdd): 后台预规划 inbox-credential-leak-radar-01, obsidian-vault-export-studio-01, rule-hit-audit-log-studio-01
1dffcf5 docs(ledger): 记录交付 attachment-version-diff-studio-01
9bd7330 feat(attachment-version-diff-studio): 跨邮件附件版本智能配对与对比工坊（PDF / 文本 / CSV 差异高亮）
2af556f docs(ledger): 记录交付 unified-schedule-calendar-hub-01
e8187f7 feat(unified-schedule-calendar-hub): 跨收件箱统一日程与承诺日历驾驶舱（会议 / 定时 / 周期 / 稍后 / 跟进）
15af3ea docs(sdd): 后台预规划 bounce-ndr-recovery-radar-01, tracker-surveillance-radar-studio-01, mcp-cli-hygiene-and-outbox-ops-01
28ced83 docs(ledger): 更新第 10 轮进化汇报
060e4c0 docs(ledger): 记录批量 UI 快检 #9 结果
b59b1da fix(ui): 批量视觉快检 #9 顺手修复
abd5e22 docs(ledger): 记录交付 compose-recipient-timezone-advisor-01
6ca6e80 feat(compose-recipient-timezone-advisor): 写信窗收件人时区与礼貌发送时段雷达（本地时钟胶囊 + 一键工作时段定时）
f128b64 docs(ledger): 记录交付 subscription-digest-issue-studio-01
78e7279 feat(subscription-digest-issue-studio): 订阅合刊日报工坊（周期聚合、目录杂志排版、一键归档与无追踪导出）
9ad0131 docs(sdd): 后台预规划 unified-schedule-calendar-hub-01, attachment-version-diff-studio-01, compose-confidential-watermark-01
dc5e544 docs(ledger): 记录交付 mcp-cli-recurring-and-ooo-ops-01
ebe0811 feat(mcp-cli-recurring-and-ooo-ops): MCP 3.5 与 CLI 周期定时发信及假期自动回复控制面（13 个 RPC + 权限分级）
14aee0d docs(ledger): 更新第 9 轮进化汇报
946f120 docs(ledger): 记录交付 cross-inbox-action-items-hub-01
0e73ced feat(cross-inbox-action-items-hub): 跨收件箱行动项与承诺追踪中心（逾期/今日/本周分桶 + Reminders 同步）
c4979a7 docs(ledger): 记录批量 UI 快检 #8 结果
748c45c fix(ui): 批量视觉快检 #8 顺手修复
122c754 docs(ledger): 记录交付 local-archive-eml-mbox-viewer-01
af73ab1 feat(local-archive-eml-mbox-viewer): 原生本地 .eml / .mbox 归档浏览器与安全预览工坊（离线检索、追踪拦截与导出）
2d88b55 docs(ledger): 记录交付 saas-renewal-and-trial-radar-01
01ea4fa feat(saas-renewal-and-trial-radar): SaaS 订阅续费与免费试用倒计时雷达（Burn Rate + 试用到期与重复订阅预警）
51ea8e1 docs(sdd): 后台预规划 mcp-cli-recurring-and-ooo-ops-01, compose-recipient-timezone-advisor-01, subscription-digest-issue-studio-01
7398bed docs(ledger): 更新第 8 轮进化汇报
2c36327 docs(ledger): 记录交付 reader-related-threads-radar-01
0b21097 feat(reader-related-threads-radar): 阅读器相关会话雷达（本地零 Token TF-IDF/词元相似度 + 一键上下文跳转）
5e8430f docs(ledger): 记录批量 UI 快检 #7 结果
aacf166 docs(ledger): 记录交付 compose-deliverability-spam-radar-01
9809b4e feat(compose-deliverability-spam-radar): 写信投递可达性与反垃圾风险雷达（本地启发式评分 + 实时修复建议）
10ee3f9 docs(ledger): 记录交付 recurring-scheduled-emails-01
7986ba5 feat(recurring-scheduled-emails): 周期性定时发信引擎与排程工坊（Rust 调度器 + SQLite v13 + 幂等投递 + Studio UI）
7cafefe docs(sdd): 后台预规划 saas-renewal-and-trial-radar-01, local-archive-eml-mbox-viewer-01, cross-inbox-action-items-hub-01
600f3b6 docs(ledger): 更新第 7 轮进化汇报
7cc8c4c docs(ledger): 记录交付 settings-cards-wrap-and-detail-bar-polish-01
be15ab3 refactor(cleanup): 设置卡片描述防截断与阅读器操作栏窄宽单行优化
55f4a99 docs(ledger): 记录批量 UI 快检 #6 结果
e770a9b docs(ledger): 记录交付 mail-merge-diagnostics-and-html-preview-01
c9b1453 refactor(cleanup): 写信群发工坊跳过行明细弹层与 HTML 渲染预览切换
379c6ce docs(ledger): 记录交付 app-lock-shortcut-and-palette-01
6fce346 refactor(cleanup): 快捷键速查与命令面板接入应用锁入口（⌃⌘L）
60e9741 docs(sdd): 后台预规划 recurring-scheduled-emails-01, compose-deliverability-spam-radar-01, reader-related-threads-radar-01
472c6e9 docs(ledger): 更新第 6 轮进化汇报
026f1a9 docs(ledger): 记录交付 email-table-multi-row-thead-01
46b1926 refactor(cleanup): HTML 表格提取器多行 thead 复合表头合并加固
ae57e60 docs(ledger): 记录交付 compose-autocomplete-merged-scroll-01
ed7c070 refactor(cleanup): 合并写信收件人群组与联系人联想浮层为单卡片限高滚动容器
bd5f5b0 docs(ledger): 记录批量 UI 快检 #5 结果
84c57b7 docs(ledger): 记录交付 notification-service-center-protocol-01
fb4a8c3 refactor(cleanup): 抽象 NotificationService 投递协议并补齐 Mock Center 全链路单测
1ac35a2 docs(sdd): 后台预规划 app-lock-shortcut-and-palette-01, settings-cards-wrap-and-detail-bar-polish-01
b2839a1 docs(sdd): 后台预规划 email-table-multi-row-thead-01, mail-merge-diagnostics-and-html-preview-01
031c761 docs(ledger): 单票 quick-macros-safety-and-locale-01 无有效交付物记入黑名单
ed841b3 docs(ledger): 单票 graph-ooo-header-fallback-01 失败记入黑名单
af280be docs(ledger): 单票 scheduled-detail-preview-and-card-wrap-01 无有效交付物记入黑名单
8d71b50 docs(ledger): 隔离回滚 outbox-draft-fidelity-restore-01 并记入黑名单
7edae37 docs(sdd): 后台预规划 notification-service-center-protocol-01, compose-autocomplete-merged-scroll-01
85aa0a5 docs(sdd): 后台预规划 scheduled-detail-preview-and-card-wrap-01, quick-macros-safety-and-locale-01
4f1457b docs(ledger): 更新第 5 轮进化汇报
ae82fd4 docs(ledger): 记录交付 privacy-app-lock-biometric-01
9b19190 feat(privacy-app-lock-biometric): 原生 Touch ID 生物识别应用锁与闲置隐私遮罩
a44ea10 docs(ledger): 记录交付 attachment-vision-ocr-index-01
927cc53 feat(attachment-vision-ocr-index): 本地 Apple Vision OCR 扫描件 PDF 与图片附件全文索引
380eb4e docs(ledger): 记录批量 UI 快检 #4 结果
b189268 fix(ui): 批量视觉快检 #4 顺手修复
12041b7 docs(ledger): 记录交付 triage-quick-action-macros-01
0fac15e feat(triage-quick-action-macros): 多步邮件分拣快捷宏工坊与一键批处理执行器
bebf356 docs(sdd): 后台预规划 outbox-draft-fidelity-restore-01, graph-ooo-header-fallback-01
aa43713 docs(ledger): 更新第 4 轮进化汇报
20ac441 docs(ledger): 记录交付 smart-rules-sieve-portability-01
cd4a2cb feat(smart-rules-sieve-portability): RFC 5228 Sieve 服务端过滤脚本双向工坊（规则编译导出 + Fastmail/Dovecot 导入预览与转换诊断）
626cb14 docs(ledger): 记录交付 reader-table-extractor-csv-01
259ed80 feat(reader-table-extractor-csv): 邮件表格数据智能提取与导出工坊（HTML/Markdown 表格识别、排序汇总与 CSV/TSV/Markdown/JSON 导出）
320e0f1 docs(ledger): 记录批量 UI 快检 #3 结果
9c3af57 fix(ui): 批量视觉快检 #3 顺手修复
e2739a6 docs(ledger): 记录交付 outbox-failed-delivery-recovery-01
ddd1634 feat(outbox-failed-delivery-recovery): 发件箱异常与失败投递诊断恢复台（RPC 重试/丢弃/恢复草稿 + 错误分类诊断与 --demo 演示）
47fa6ea docs(sdd): 后台预规划 attachment-vision-ocr-index-01, privacy-app-lock-biometric-01, triage-quick-action-macros-01
e27a60a docs(ledger): 更新第 3 轮进化汇报
4e0ae8b docs(ledger): 记录交付 contact-groups-compose-expand-01
2d651fd feat(contact-groups-compose-expand): 联系人分组与 @group 快捷收件人群组（管理工坊与写信一键展开）
c57ce3e docs(ledger): 记录交付 attachment-content-search-index-01
cb7d9a0 feat(attachment-content-search-index): 跨收件箱附件全文内容索引与检索（PDFKit + 文本抽取与高亮片段）
48917a3 docs(ledger): 记录批量 UI 快检 #2 结果
0305684 docs(ledger): 记录交付 compose-image-privacy-scrubber-01
31f4334 feat(compose-image-privacy-scrubber): 写信附件图片隐私脱敏（EXIF/GPS 抹除）与智能缩放压缩工坊
6217c08 docs(sdd): 后台预规划 reader-table-extractor-csv-01, smart-rules-sieve-portability-01, outbox-failed-delivery-recovery-01
eb88ec5 docs(ledger): 更新第 2 轮进化汇报
a078ccd docs(ledger): 记录交付 compose-draft-version-history-01
888ef83 feat(compose-draft-version-history): 写信窗草稿版本快照与词级 Diff 对比恢复（自动检查点 + 中英混合 LCS 高亮）
42243e8 docs(ledger): 记录交付 out-of-office-live-dispatch-01
d6f7a78 feat(out-of-office-live-dispatch): 假期自动回复后台实时派发与冷却日志治理（RFC 3834 四协议响应头 + 同步钩子 + 冷却重置）
1c226c9 docs(ledger): 更新第 1 轮进化汇报
d9a7941 docs(ledger): 记录批量 UI 快检 #1 结果
6c51bd1 docs(ledger): 记录交付 notification-rules-matrix-01
2f75a24 feat(notification-rules-matrix): 通知规则矩阵与锁屏隐私预览（分类/账号/域名过滤 + 实时横幅模拟器）
c526faa docs(sdd): 后台预规划 compose-image-privacy-scrubber-01, contact-groups-compose-expand-01, attachment-content-search-index-01
c4562e0 docs(sdd): 后台预规划 out-of-office-live-dispatch-01, notification-rules-matrix-01, compose-draft-version-history-01
8d3a343 perf(auto-evolve): switch per-ticket merge gate to workspace build + targeted tests
9420cc8 docs(ledger): 记录交付 meetings-agenda-hub-01
28ec174 feat(meetings-agenda-hub): 跨收件箱会议与日程邀请聚合中心（RSVP、冲突检测与一键入会）
3c705b6 docs(ledger): 记录交付 out-of-office-auto-responder-01
9816c21 feat(out-of-office-auto-responder): 按账号假期自动回复工坊（RFC 3834 防循环引擎、定时排程、命中预演与设置面板）
b1f4831 docs(ledger): 记录交付 compose-mail-merge-studio-01
cc9e1ac feat(compose-mail-merge-studio): 写信窗个性化群发工坊（CSV/通讯录导入、实时逐人预览与错峰幂等队列）
7c0f1f2 docs(sdd): 后台预规划 reader-highlights-clippings-01, compose-plus-alias-shield-01, mcp-cli-calendar-and-dossier-ops-01
796d8a5 docs(sdd): 后台预规划 meetings-agenda-hub-01, compose-mail-merge-studio-01, out-of-office-auto-responder-01
14a23fe chore(evolve): archive previous ledger and initialize auto-evolve/20270101
```

<!-- LEDGER_STATE_START
{
  "branch": "auto-evolve/20270101",
  "base_branch": "main",
  "started_at": "2027-01-01T02:57:37+08:00",
  "last_completed_round": 24,
  "delivered": [
    {
      "id": "compose-mail-merge-studio-01",
      "slug": "compose-mail-merge-studio",
      "title": "写信窗个性化群发工坊（CSV/通讯录导入、实时逐人预览与错峰幂等队列）",
      "commit_sha": "cc9e1ac28e939421f58c17f92634268cf694c8ee",
      "gate": "swift-only",
      "duration": "380.4s",
      "touches_ui": true,
      "summary": "Implemented Personalized Mail Merge Studio (compose-mail-merge-studio-01): pure-Swift RFC 4180 CSV/TSV parser, column auto-detection, deduplication, 100-recipient cap, {{var}} / {{var|fallback}} renderer with missing-variable guard, deterministic idempotency keys and staggered pacing in MailMergeEngine; 100% EN/ZH-Hans localization parity in MailMergeL10n; 760x600 Atelier ComposeMailMergeSheetView with CSV import/editor, ContactAutocompleteStore picker, demo sample, live per-recipient preview, and sequential send.enqueue dispatch wired via ComposeMailMergeButton in ComposeWindowView+Toolbar; verified with MailMergeTests (8/8 passed), full Swift target build, check-file-lines.sh (0 violations), and exported verified git bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "out-of-office-auto-responder-01",
      "slug": "out-of-office-auto-responder",
      "title": "按账号假期自动回复工坊（RFC 3834 防循环引擎、定时排程、命中预演与设置面板）",
      "commit_sha": "9816c2141e228e51a817f96653ee9b1c6bab5f62",
      "gate": "full+clippy",
      "duration": "623.3s",
      "touches_ui": true,
      "summary": "Implemented the Per-Account Out-of-Office (Vacation Auto-Responder) Engine & Studio end-to-end across Rust (plume-core RFC 3834 loop-prevention engine, plume-store SQLite persistence & cooldown log, plume-daemon JSON-RPC accounts.list_ooo/get_ooo/set_ooo/preview_ooo) and Swift (OutOfOfficeModels, 100% EN/ZH OutOfOfficeL10n, PlumeClient+OutOfOffice, OutOfOfficeSettingsCard & 760x600 OutOfOfficeStudioSheetView with live dry-run preview). All 10 Rust unit tests, cargo clippy -D warnings, 5 Swift unit tests, PlumeApp build, scripts/check-file-lines.sh, and git bundle verify passed.",
      "ui_qa_views": [
        "--open-settings accounts"
      ]
    },
    {
      "id": "meetings-agenda-hub-01",
      "slug": "meetings-agenda-hub",
      "title": "跨收件箱会议与日程邀请聚合中心（RSVP、冲突检测与一键入会）",
      "commit_sha": "28ec17419ab222c4be917aa627a1182dbd26e030",
      "gate": "swift-only",
      "duration": "752.3s",
      "touches_ui": true,
      "summary": "完成单票 meetings-agenda-hub-01：实现跨收件箱会议与日程邀请聚合中心（MeetingsAgendaModels/MeetingsAgendaEngine/MeetingsAgendaL10n/MeetingsAgendaHubView/MeetingsAgendaTests），并在 SidebarView+Sections.swift 挂载 MeetingsAgendaSidebarRow。支持 RFC 5545 .ics 邀请与正文会议链接/会议号/密码聚合去重、MeetingURLValidator 严格 HTTPS 防钓鱼入会链接校验、跨邀请时间重叠与已授权 EventKit 日程冲突检测、Quick RSVP（含 .ics 回复草稿联动与本地状态持久化/demo 隔离）、.ics 导出及中英文 100% 键值对齐。定向 Swift 测试 MeetingsAgendaTests（10/10）与 PlumeApp 编译全部通过，check-file-lines.sh（705 文件）零违规，并已导出验证隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "notification-rules-matrix-01",
      "slug": "notification-rules-matrix",
      "title": "通知规则矩阵与锁屏隐私预览（分类/账号/域名过滤 + 实时横幅模拟器）",
      "commit_sha": "2f75a24d7db35fa0e00670d8502454ede6898f75",
      "gate": "swift-targeted(6)",
      "duration": "547.5s",
      "touches_ui": true,
      "summary": "完成通知规则矩阵与锁屏隐私预览（notification-rules-matrix-01）端到端交付：实现确定性规则引擎 NotificationRulesEngine、持久化与 --demo 内存隔离存储 NotificationRulesStore、EN/ZH-Hans 100% 对齐字典 NotificationRulesL10n，接入 NotificationService 与 AppStore+Events 通知链路，在 Settings → General 挂载摘要卡片及 680×560 通知规则工坊（分类矩阵、按账号覆盖、锁屏隐私与实时模拟 macOS 横幅、发件人/域名例外、实时规则模拟器）。已通过 check-file-lines.sh（723 文件全部合规）、NotificationRulesTests（7/7 通过）与 AuditRegressionTests（12/12 通过），并提交导出且验证通过隔离 bundle。",
      "ui_qa_views": [
        "--open-settings general"
      ]
    },
    {
      "id": "out-of-office-live-dispatch-01",
      "slug": "out-of-office-live-dispatch",
      "title": "假期自动回复后台实时派发与冷却日志治理（RFC 3834 四协议响应头 + 同步钩子 + 冷却重置）",
      "commit_sha": "d6f7a784efba26e7398c0f329f5c00939d2c9968",
      "gate": "rust-targeted(plume-cli,plume-core,plume-daemon,plume-gmail,plume-graph,plume-jmap,plume-smtp,plume-store)+clippy+swift-targeted(6)",
      "duration": "929.0s",
      "touches_ui": true,
      "summary": "已完成单票 `out-of-office-live-dispatch-01`（commit `b781ee0d08a93806dfd774926df64db96e8e835a`，基线 `c4562e067760c35629b227de3bc442a04277c351`），已导出并通过校验隔离 bundle：`/Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/out-of-office-live-dispatch-01.bundle`。\n\n1. 核心与四协议发送器（RFC 3834）：`SendRequest` 新增 `auto_submitted: Option<String>`（`#[serde(default)]`）；`plume-core/src/ooo.rs` 新增 `OutOfOfficeReplyLogEntry` 与拒绝控制字符/CR/LF 注入的 `sanitize_header_value`；`plume-smtp`、`plume-gmail`、`plume-jmap` 与 `plume-graph` 在清洗通过后输出 `Auto-Submitted`、`X-Auto-Response-Suppress: All`（SMTP/Gmail/JMAP 同时输出 `Precedence: auto_reply`），并在包含 CR/LF 时静默拦截。\n2. 存储与 RPC：`plume-store` 实现 `list_ooo_reply_log`、`clear_ooo_reply_log`（支持单发件人或全账号清空）及 `is_ooo_known_sender`；`plume-daemon/src/rpc/ooo.rs` 与 `rpc/mod.rs` 暴露 `accounts.list_ooo_log` / `accounts.clear_ooo_log`；`demo/mod.rs` 播种 2 条示例冷却记录且清空操作真实持久化。\n3. 后台同步实时派发：新建 `crates/plume-daemon/src/rpc/ooo_dispatch.rs`（`#![forbid(unsafe_code)]`），先锁定冷却时间再以 `ooo:<account>:<msg_id>`、`undo_window_secs = Some(0)`、`auto_submitted = Some(reply.auto_submitted)` 及 `in_reply_to`/`references` 入队 outbox；`sync_folder.rs` 精简至 633 行，严格在 `is_inbox && !is_initial_sync && !existed_before && !is_draft && !effective_is_read && !thread_muted && !demo_mode && otp_code.is_none() && upsert_ok && !suppress_new_message` 下触发且绝不阻断同步。\n4. SwiftUI 冷却记录 UI：`OutOfOfficeModels.swift`、`OutOfOfficeL10n.swift`（100% EN/ZH 键与占位符对齐）、`PlumeClient+OutOfOffice.swift`、`OutOfOfficeStudioSheetView.swift`（674 行，遵循 Reduce Motion，展示相对时间、单条重置冷却与清空全部按钮）及 `OutOfOfficeTests.swift`。\n5. 定向验证：`bash scripts/check-file-lines.sh` 719 个文件全绿；`plume-core`、`plume-smtp`、`plume-gmail`、`plume-jmap`、`plume-graph`、`plume-store`、`plume-daemon` 测试全部通过；8 个相关 crate `cargo clippy --all-targets -- -D warnings` 零警告通过；Swift `OutOfOfficeTests` 6/6 通过。",
      "ui_qa_views": [
        "--open-settings accounts"
      ]
    },
    {
      "id": "compose-draft-version-history-01",
      "slug": "compose-draft-version-history",
      "title": "写信窗草稿版本快照与词级 Diff 对比恢复（自动检查点 + 中英混合 LCS 高亮）",
      "commit_sha": "888ef833b12c14acf135e349333757beed448710",
      "gate": "swift-targeted(10)",
      "duration": "951.8s",
      "touches_ui": true,
      "summary": "完成 compose-draft-version-history-01：实现中英文混合分词与有界 LCS 词级 Diff 引擎（含超长文本前后缀回退）、25条/40组有界快照仓库（连续去重、恢复前自动保存 .beforeRestore 副本、--demo 内存隔离与双语示例）、100% EN/ZH-Hans 键与占位符对齐字典、Atelier 双栏草稿历史与行内 Diff 浮层（540x400，含自动检查点），并轻量挂载至 ComposeWindowView+Toolbar.swift；全部 10 项单元测试与文件行数红线检查均已通过并导出已校验 git bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "compose-image-privacy-scrubber-01",
      "slug": "compose-image-privacy-scrubber",
      "title": "写信附件图片隐私脱敏（EXIF/GPS 抹除）与智能缩放压缩工坊",
      "commit_sha": "31f4334e14390a7639d8aca4e28051d45b9e6620",
      "gate": "swift-targeted(1)",
      "duration": "711.4s",
      "touches_ui": true,
      "summary": "Implemented compose-image-privacy-scrubber-01 end-to-end using pure Apple ImageIO/CoreGraphics/UniformTypeIdentifiers: metadata inspection and deterministic EXIF/GPS/TIFF/IPTC/XMP scrubbing with orientation baking, PNG alpha preservation, max-edge resize presets (original/1600/1024/800) and JPEG quality control, 100% EN/ZH-Hans L10n parity, AppStore+ImagePrivacy re-upload/cleanup extension with sessionId stale-race guard, Atelier popover + budget bar chip UI with --demo GPS photo preview, 10 passing Swift Testing unit tests, file-line compliance, and verified isolated git bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "attachment-content-search-index-01",
      "slug": "attachment-content-search-index",
      "title": "跨收件箱附件全文内容索引与检索（PDFKit + 文本抽取与高亮片段）",
      "commit_sha": "cb7d9a08545516dbc1516c21795a19243d8e000c",
      "gate": "swift-targeted(10)",
      "duration": "696.7s",
      "touches_ui": true,
      "summary": "Implemented cross-inbox attachment full-text content indexing and search (PDFKit + Foundation text/HTML/RTF extraction, thread-safe JSON index store with isolated --demo seeding, EN/ZH-Hans L10n parity, AppStore bounded-concurrency batch indexing, highlighted snippet & detail preview UI) and exported verified bundle from eb88ec5cbd6eb8e18899c700d0a2c6126dfe7eea..8a245a03195c8dd620a03f60e814aa07025950d1.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "contact-groups-compose-expand-01",
      "slug": "contact-groups-compose-expand",
      "title": "联系人分组与 @group 快捷收件人群组（管理工坊与写信一键展开）",
      "commit_sha": "2d651fdde6c23c97d2affcc79853509f7d8a6c39",
      "gate": "swift-targeted(6)",
      "duration": "911.9s",
      "touches_ui": true,
      "summary": "Delivered contact-groups-compose-expand-01 across models, atomic JSON store with demo isolation, 100% EN/ZH-Hans L10n parity, Contacts Directory Groups CRUD workbench, and Compose `@group` inline autocomplete/expansion with BCC privacy routing. Verified with `swift build --package-path apple`, `ContactGroupsTests|ContactsDiscoveryEngineTests` (10/10 passed), `bash scripts/check-file-lines.sh` (730 files OK), and exported verified git bundle.",
      "ui_qa_views": [
        "--open-settings accounts"
      ]
    },
    {
      "id": "outbox-failed-delivery-recovery-01",
      "slug": "outbox-failed-delivery-recovery",
      "title": "发件箱异常与失败投递诊断恢复台（RPC 重试/丢弃/恢复草稿 + 错误分类诊断与 --demo 演示）",
      "commit_sha": "ddd1634c02c9fc80e2f2580e3a9710442c753d4f",
      "gate": "rust-targeted(plume-daemon,plume-store)+clippy+swift-targeted(5)",
      "duration": "443.6s",
      "touches_ui": true,
      "summary": "Implemented outbox-failed-delivery-recovery-01 across all 14 owned paths: Rust store ops (retry_outbox, discard_outbox, get_outbox_request preserving list_outbox(pending_only) compatibility), daemon RPC endpoints (outbox.retry, outbox.discard, outbox.get_request with DaemonEvent::OutboxUpdated and emit_counts), demo seeding of 2 realistic failed sends (535 auth expired and 421 network timeout), Swift 7-category deterministic error classifier + OutboxQueuePartition + 100% EN/ZH-Hans parity L10n, PlumeClient & AppStore recovery actions, OutboxFailedSummaryBar & OutboxRecoveryDetailCard UI, and targeted Rust + Swift tests. Passed check-file-lines.sh (754 files OK; lib.rs=734, MessageListView.swift=768), cargo test -p plume-store -p plume-daemon (82+98 passed), cargo clippy -p plume-store -p plume-daemon --all-targets -- -D warnings, swift test --filter 'outbox' (5/5 passed), and swift build --target PlumeApp. Exported and verified git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/outbox-failed-delivery-recovery-01.bundle.",
      "ui_qa_views": [
        "--view scheduled"
      ]
    },
    {
      "id": "reader-table-extractor-csv-01",
      "slug": "reader-table-extractor-csv",
      "title": "邮件表格数据智能提取与导出工坊（HTML/Markdown 表格识别、排序汇总与 CSV/TSV/Markdown/JSON 导出）",
      "commit_sha": "259ed808164879992160c5ecb06bb82f80a99a4f",
      "gate": "swift-targeted(1)",
      "duration": "1106.4s",
      "touches_ui": true,
      "summary": "Implemented end-to-end Email Table Extractor & Export Studio (HTML/Markdown table extraction, colspan/rowspan rectangular expansion, layout-table rejection, column type inference, numeric Sum/Avg/Min/Max stats, search filtering, numeric-aware sorting, RFC 4180 CSV with formula-injection neutralization, TSV/Markdown/JSON serializers, EN/ZH-Hans localization, --demo fixtures, and 780x560 Atelier sheet UI hooked into MessageDetailView). All 9 tests in EmailTableExtractorTests and scripts/check-file-lines.sh passed; isolated bundle created and verified at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/reader-table-extractor-csv-01.bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "smart-rules-sieve-portability-01",
      "slug": "smart-rules-sieve-portability",
      "title": "RFC 5228 Sieve 服务端过滤脚本双向工坊（规则编译导出 + Fastmail/Dovecot 导入预览与转换诊断）",
      "commit_sha": "cd4a2cb7d5a04631ad66b54d658c9b97e0f8c35b",
      "gate": "swift-targeted(7)",
      "duration": "1072.3s",
      "touches_ui": true,
      "summary": "Delivered the pure-Swift RFC 5228 Sieve bidirectional filter compiler & importer studio in Settings -> Rules: SieveRulesEngine (minimal require calculation, control-char/quote/glob escaping, lossy diagnostics, demo sample script), SieveRulesParser (bounded lexer/parser, comment-derived rule naming, duplicate detection, exact/partial/skipped fidelity classification, safe skipping of destructive actions), SieveRulesL10n (100% EN/ZH-Hans parity), SieveStudioSheetView (760x580 two-tab Atelier studio sheet mounted via SettingsView+Rules.swift), and 7 passing SieveRulesTests unit tests. Exported and verified isolated git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/smart-rules-sieve-portability-01.bundle.",
      "ui_qa_views": [
        "--open-settings rules"
      ]
    },
    {
      "id": "triage-quick-action-macros-01",
      "slug": "triage-quick-action-macros",
      "title": "多步邮件分拣快捷宏工坊与一键批处理执行器",
      "commit_sha": "0fac15e1ba731f58b374dde41c8a677422dd03e1",
      "gate": "swift-targeted(1)",
      "duration": "343.7s",
      "touches_ui": true,
      "summary": "Implemented Quick Action Macros Studio & One-Click Multi-Step Triage Runner (triage-quick-action-macros-01): pure-Swift models/engine/L10n with all 12 step kinds, 4 curated starter macros, deterministic metadata-first execution ordering, conflict/bounds validation, UserDefaults persistence with --demo in-memory isolation, NSMapTable-backed idempotent AppStore runner, Atelier toolbar Popover with destructive confirmation guard, 680x520 Studio Sheet, and ⌘K Command Palette entries. Passed check-file-lines.sh and all 8 tests in QuickActionMacrosTests; committed and verified isolated bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/triage-quick-action-macros-01.bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "attachment-vision-ocr-index-01",
      "slug": "attachment-vision-ocr-index",
      "title": "本地 Apple Vision OCR 扫描件 PDF 与图片附件全文索引",
      "commit_sha": "927cc530b988c6443b5b4c683a6f44b078d3e83e",
      "gate": "swift-targeted(17)",
      "duration": "925.4s",
      "touches_ui": true,
      "summary": "Implemented on-device Apple Vision OCR for scanned PDFs and raster image attachments (AttachmentVisionOCR, backward-compatible model provenance, AttachmentContentExtractor fallback & toggle, EN/ZH-Hans L10n parity, AppStore demo provenance & UserDefaults-isolated toggle, and AttachmentContentSnippetView OCR badge/toggle UI). Verified check-file-lines.sh (756 files OK, max 574 src / 379 test lines), swift build --package-path apple, and all 17 targeted tests across AttachmentVisionOCRTests and AttachmentContentIndexTests passing. Exported and verified git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/attachment-vision-ocr-index-01.bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "privacy-app-lock-biometric-01",
      "slug": "privacy-app-lock-biometric",
      "title": "原生 Touch ID 生物识别应用锁与闲置隐私遮罩",
      "commit_sha": "9b19190de5f596f791474112f00b41f4034942e2",
      "gate": "swift-targeted(1)",
      "duration": "449.0s",
      "touches_ui": true,
      "summary": "Completed ticket privacy-app-lock-biometric-01 on isolated branch (commit 8296315b96e8bd158ee123cdd1c4342b3b91f651) and exported verified bundle /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/privacy-app-lock-biometric-01.bundle. Implemented pure-Swift AppLockModels/AppLockL10n (100% EN/ZH-Hans parity, --demo UserDefaults isolation, timeout/sleep/inactive-veil/retry policy engine), native LocalAuthentication AppLockService, NSMapTable-backed AppStore+AppLock lifecycle & idle monitor, Atelier AppLockOverlayView + AppLockInactiveVeilView + AppLockSettingsCardView, minimal wiring in SettingsView+ConnectionPrivacy.swift and PlumeApp.swift (⌃⌘L command + overlay modifier + locked-state shortcut guard), and 6 unit tests in AppLockTests.swift. Verified with check-file-lines.sh and swift test --filter AppLockTests (6/6 passed).",
      "ui_qa_views": [
        "--open-settings privacy"
      ]
    },
    {
      "id": "notification-service-center-protocol-01",
      "slug": "notification-service-center-protocol",
      "title": "抽象 NotificationService 投递协议并补齐 Mock Center 全链路单测",
      "commit_sha": "fb4a8c329d7e50f61e284713f5a4000bfee7e485",
      "gate": "swift-targeted(1)",
      "duration": "487.7s",
      "touches_ui": true,
      "summary": "抽象 NotificationService 通知中心投递协议（DeliveredNotificationSnapshot、NotificationCenterClient、SystemNotificationCenterClient），补充可注入 init(centerClient:isAppBundleProvider:) 并将 dispatchRoute 调整为 internal；同时在 NotificationServiceTests 中构建线程安全的 MockNotificationCenterClient，完成配置、非 bundle 短路、授权、测试通知、OTP/新邮件/提醒投递、Focus Mode 拦截、规则矩阵与隐私脱敏、OTP 清理及路由动作全链路单元测试。",
      "ui_qa_views": []
    },
    {
      "id": "compose-autocomplete-merged-scroll-01",
      "slug": "compose-autocomplete-merged-scroll",
      "title": "合并写信收件人群组与联系人联想浮层为单卡片限高滚动容器",
      "commit_sha": "ed7c070b0776873617c84a20951199205366ff52",
      "gate": "swift-targeted(1)",
      "duration": "511.3s",
      "touches_ui": true,
      "summary": "Completed compose-autocomplete-merged-scroll-01 via TDD: added ComposeAutocompleteMergedLayout and ComposeAutocompleteMergedPopoverView (single PlumeGlassCard 400pt wide, ScrollViewReader + vertical ScrollView capped at 320pt with .fixedSize(horizontal: false, vertical: true), hairline palette.borderSubtle divider, 0ms PlumeMotion.keyboard scroll tracking, and shared ComposeProductivityL10n footer hint row), added showsChrome: Bool = true and row IDs to ComposeGroupAutocompletePopoverView and ContactAutocompletePopoverView, wired ComposeWindowView+Header to render the merged popover when both lists are non-empty while preserving standalone single-list popovers, and verified file line limits (783 files OK) plus 5/5 passing tests in ComposeAutocompleteMergedLayoutTests. Exported and verified git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/compose-autocomplete-merged-scroll-01.bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "email-table-multi-row-thead-01",
      "slug": "email-table-multi-row-thead",
      "title": "HTML 表格提取器多行 thead 复合表头合并加固",
      "commit_sha": "46b19264a7375ee0e8cba071024dc48c07633474",
      "gate": "swift-targeted(1)",
      "duration": "437.2s",
      "touches_ui": false,
      "summary": "Implemented multi-row <thead> super-header merging in EmailTableExtractor (row-level inThead tracking, thead rowspan group clamping, lockstep blank-row filtering, vertical \" / \" header merging with consecutive duplicate removal, and all-<thead> fallback), added 5 Swift Testing unit tests covering all spec scenarios, verified check-file-lines.sh and EmailTableExtractorTests (14/14 passing), committed at ece8ec007fe08cbd1e7be8865016576e0475dbec, and exported verified git bundle email-table-multi-row-thead-01.bundle.",
      "ui_qa_views": []
    },
    {
      "id": "app-lock-shortcut-and-palette-01",
      "slug": "app-lock-shortcut-and-palette",
      "title": "快捷键速查与命令面板接入应用锁入口（⌃⌘L）",
      "commit_sha": "6fce3462f33008a777539181d2879992b23f95ab",
      "gate": "swift-targeted(1)",
      "duration": "454.7s",
      "touches_ui": true,
      "summary": "完成 app-lock-shortcut-and-palette-01：在 AppLockL10n 成对补齐命令面板 EN/ZH-Hans 副标题，在 ShortcutsCatalog 的 ai_global 分组末尾接入 shortcuts.item.lock_app（⌃⌘L，保持 4 分组结构），在 CommandPaletteView+Items.swift 接入 lock-app-now 动作（--demo 触发 enterLockPreview()、常规模式触发 lockAppNow(reason: .manual)、已锁定时跳过），并按 TDD 红→绿新增 AppLockDiscoveryTests.swift。文件行数检查与定向 Swift 测试均通过，已提交并导出验证隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--open-settings privacy"
      ]
    },
    {
      "id": "mail-merge-diagnostics-and-html-preview-01",
      "slug": "mail-merge-diagnostics-and-html-preview",
      "title": "写信群发工坊跳过行明细弹层与 HTML 渲染预览切换",
      "commit_sha": "c9b14533a96522ae4d736b7ac1cc5c2b71bf444c",
      "gate": "swift-targeted(10)",
      "duration": "581.3s",
      "touches_ui": true,
      "summary": "Implemented skipped duplicate row tracking (MailMergeDuplicateRow + MailMergeParseResult.duplicateRows), clickable skipped-row diagnostics popovers for duplicates and invalid rows, Markdown Source/Rendered segmented HTML preview toggle reusing ComposeMarkdownPreviewView, 12 EN/ZH-Hans MailMergeL10n keys with 100% parity, and unit tests. Verified with swift build, 10/10 MailMergeTests passing, check-file-lines.sh passing (783 files, ComposeMailMergeSheetView.swift at 782 lines), and git bundle verification.",
      "ui_qa_views": [
        "--view drafts"
      ]
    },
    {
      "id": "settings-cards-wrap-and-detail-bar-polish-01",
      "slug": "settings-cards-wrap-and-detail-bar-polish",
      "title": "设置卡片描述防截断与阅读器操作栏窄宽单行优化",
      "commit_sha": "be15ab30eb80da3d2b5fee5a6b639b2a21faee00",
      "gate": "swift-targeted(1)",
      "duration": "594.1s",
      "touches_ui": true,
      "summary": "完成 settings-cards-wrap-and-detail-bar-polish-01：1) 将 OutOfOfficeSettingsCard 与 ContactsDirectorySettingsCard 副标题由 .lineLimit(2) 替换为 .fixedSize(horizontal: false, vertical: true) 并为标题副标题 VStack 添加 .layoutPriority(1)；2) 在 MessageDetailView+Header.swift 的 detailActionBar 与 singleLineDetailActionBar 中将 .padding(.horizontal, PlumeMetrics.space5) 移入 ViewThatFits 各分支，并在纯图标单行与 2 行折叠分支间插入 compact: true 单行档位（spacing: 1、Spacer(minLength: PlumeMetrics.space1)、horizontal padding space3），文件保持 791 行（<=800 红线）；3) 新增 SettingsCardsAndDetailBarLayoutTests（5/5 通过），验证通过 check-file-lines.sh，提交 ad63d647b4e3978515ab13094cc2cdb17ce8209a 并导出校验隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--open-settings accounts"
      ]
    },
    {
      "id": "recurring-scheduled-emails-01",
      "slug": "recurring-scheduled-emails",
      "title": "周期性定时发信引擎与排程工坊（Rust 调度器 + SQLite v13 + 幂等投递 + Studio UI）",
      "commit_sha": "7986ba53d456127c4770627713162fc486d17b35",
      "gate": "rust-targeted(plume-core,plume-daemon,plume-store)+clippy+swift-targeted(4)",
      "duration": "431.8s",
      "touches_ui": true,
      "summary": "Completed ticket recurring-scheduled-emails-01 strictly within all 20 owned paths. Implemented zero-dependency Howard Hinnant Gregorian calendar recurring engine in plume-core (all 6 cadences, leap-year/month-end clamping, UTC offset shifts, end_at_ts/max_runs, preview cap, deterministic idempotency keys), SQLite schema v13 with recurring_schedules and recurring_runs plus atomic IMMEDIATE-transaction claiming in plume-store, 7 recurring.* RPCs, 15s maintenance scheduler hook (skipped in demo mode), and 3 demo schedules + 2 run history entries in plume-daemon, plus SwiftUI RecurringEmailsStudioSheetView (780x560), RecurringEmailsSidebarRow mounted under MeetingsAgendaSidebarRow, 100% EN/ZH-Hans aligned RecurringEmailL10n, PlumeClient+Recurring, and unit tests. Verified: check-file-lines.sh OK (796 files), cargo clippy -D warnings OK, 13 Rust recurring tests passed (8 core, 3 store, 2 daemon), 4 Swift recurring tests passed, PlumeApp product build succeeded. Committed ed35591c33b83f3744fb903243d5979dea6cb754 and exported verified isolated bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "compose-deliverability-spam-radar-01",
      "slug": "compose-deliverability-spam-radar",
      "title": "写信投递可达性与反垃圾风险雷达（本地启发式评分 + 实时修复建议）",
      "commit_sha": "9809b4e264732c71632494cd9ce27b6fbfa6213d",
      "gate": "swift-targeted(10)",
      "duration": "825.0s",
      "touches_ui": true,
      "summary": "已完成 compose-deliverability-spam-radar-01（写信投递可达性与反垃圾风险雷达）：新增纯 Swift 零依赖评分引擎 ComposeDeliverabilityEngine（剥离 RFC 3676 签名与 > 引用块及围栏代码块，检测主题全大写/连续符号/中英双语高频触发词、正文去重触发词密度、短链/裸 IP/Markdown 伪装链接/高危 TLD/链接密度过高及纯链接正文/符号堆积，提供 0–100 分级与安全句首大写+缩略词保留的 normalizeSubject 纯函数及 --demo 样例）、100% EN/ZH-Hans 键对齐本地化 ComposeDeliverabilityL10n、340pt Atelier 雷达胶囊与诊断浮层 ComposeDeliverabilityPopoverView，并在 ComposeMarkdownToolbarView 与 ComposeWindowView 完成轻量挂载与撤销回调；全部改动严格限定在 owned_paths 内，已通过 check-file-lines.sh、ComposeDeliverabilityTests（10/10 通过）与 PlumeApp 编译，并导出且校验隔离 bundle（08b7170e36580c005859f1f256fe2d5120836e24）。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "reader-related-threads-radar-01",
      "slug": "reader-related-threads-radar",
      "title": "阅读器相关会话雷达（本地零 Token TF-IDF/词元相似度 + 一键上下文跳转）",
      "commit_sha": "0b21097be7c6670b0d8064cf04b35b265c2ae186",
      "gate": "swift-targeted(9)",
      "duration": "1220.7s",
      "touches_ui": true,
      "summary": "已完成单票 reader-related-threads-radar-01（阅读器相关会话雷达）的 TDD 实现、定向单测、文件行数校验、PlumeApp 编译验证，以及隔离 commit（9a4e6c2a7ed36b16979d935fb5bd0832b81dc11e）和 git bundle 导出校验（/Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/reader-related-threads-radar-01.bundle）。核心改动包括纯 Swift 零 Token 本地相似度引擎 RelatedThreadsEngine（结构化标识符提取、中英双语分词/词干与 bigram、TF-IDF + Subject 2.0×/Snippet 1.0× 加权 Jaccard、企业域与同发件人协同加分、公共邮箱过滤、线程去重与 Search 2.0 查询串生成）、100% EN/ZH-Hans 对齐的 RelatedThreadsL10n、折叠式 Plume Atelier 卡片 RelatedThreadsCardView（点击直达 openMessageById 与一键在搜索中查看全部）、MessageDetailView 最小挂载（+25 行且切换邮件自动重置折叠态），以及 9 项全绿的 RelatedThreadsTests 单元测试。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "saas-renewal-and-trial-radar-01",
      "slug": "saas-renewal-and-trial-radar",
      "title": "SaaS 订阅续费与免费试用倒计时雷达（Burn Rate + 试用到期与重复订阅预警）",
      "commit_sha": "01ea4fa0258cc32fbb079a1acfc77298df146ed3",
      "gate": "swift-targeted(1)",
      "duration": "703.6s",
      "touches_ui": true,
      "summary": "Implemented saas-renewal-and-trial-radar-01 end-to-end across PlumeModels, PlumeApp, and PlumeModelsTests: deterministic bilingual SaaS renewal/trial/domain detection, 35-day duplicate subscription flagging, strict multi-currency Burn Rate calculation (excluding cancelled and trial items), PLUME_HOME/--demo-isolated atomic JSON override store, EN/ZH-Hans L10n dictionary, Atelier 880x600 RenewalRadarSheetView wired minimally into ReceiptExpenseLedgerSheetView (+13 lines, 728 total), RFC 4180 formula-safe CSV & Markdown export, 6 --demo sample scenarios, and 5 unit tests in RenewalRadarTests (all passing). Exported and verified git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/saas-renewal-and-trial-radar-01.bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "local-archive-eml-mbox-viewer-01",
      "slug": "local-archive-eml-mbox-viewer",
      "title": "原生本地 .eml / .mbox 归档浏览器与安全预览工坊（离线检索、追踪拦截与导出）",
      "commit_sha": "af73ab13ec0c400c086dc5c7bf96ec0dc26d1d03",
      "gate": "swift-targeted(1)",
      "duration": "782.8s",
      "touches_ui": true,
      "summary": "已完成 local-archive-eml-mbox-viewer-01（原生本地 .eml / .mbox 归档浏览器与安全预览工坊）：新增纯 Swift 零依赖解析与隐私净化引擎（LocalArchiveModels / LocalArchiveParser）、EN/ZH-Hans 100% 键对齐本地化表（LocalArchiveL10n）、Connection 设置入口卡片与 920x620 双栏归档浏览工坊（支持拖拽与 NSOpenPanel 打开、离线搜索/附件筛选/排序、追踪像素与脚本拦截统计、安全纯文本/源码切换、Markdown/EML/MBOX 导出及安全附件保存，并内置 --demo 五封示例归档）。所有 7 个 owned_paths 均满足行数红线（check-file-lines.sh 通过），swift build 与 LocalArchiveParserTests（11/11）全部通过，并已提交导出至 local-archive-eml-mbox-viewer-01.bundle。",
      "ui_qa_views": [
        "--open-settings connection"
      ]
    },
    {
      "id": "cross-inbox-action-items-hub-01",
      "slug": "cross-inbox-action-items-hub",
      "title": "跨收件箱行动项与承诺追踪中心（逾期/今日/本周分桶 + Reminders 同步）",
      "commit_sha": "0e73ced8048a2d6d34d53ebb4c65f770054880be",
      "gate": "swift-targeted(6)",
      "duration": "856.8s",
      "touches_ui": true,
      "summary": "Implemented Cross-Inbox Action Items & Commitments Hub (cross-inbox-action-items-hub-01): added PersistedMessageTaskRecord and EmailActionTaskStore.allPersistedRecords(), built ActionItemsHubEngine (calendar-day bucketing for overdue/dueToday/dueThisWeek/noDueDate/completed, merged extraction + persisted records + dismissals + orphan retention, search/filter/sort, KPI summary, plume:// Markdown export, and 6-item bilingual demo fallback), added 100%-aligned EN/ZH-Hans ActionItemsHubL10n, wired the 24x22 checklist toolbar button and 820x580 ActionItemsHubSheetView (with quick-add, KPI filter cards, open-email jump, Markdown copy, and AppleRemindersBridge export with --demo safe simulation), verified file-size redlines (810 files OK), swift build, ActionItemsHubTests (6/6 passed), and EmailActionTaskTests (10/10 passed), committed ca6e3ebca43c26ee0deb01a859760e2559ba12d5, and exported verified git bundle to /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/cross-inbox-action-items-hub-01.bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "mcp-cli-recurring-and-ooo-ops-01",
      "slug": "mcp-cli-recurring-and-ooo-ops",
      "title": "MCP 3.5 与 CLI 周期定时发信及假期自动回复控制面（13 个 RPC + 权限分级）",
      "commit_sha": "ebe08114ef379db714dbaca14ddc7168cc7ce61d",
      "gate": "rust-targeted(plume-cli)+clippy",
      "duration": "591.2s",
      "touches_ui": false,
      "summary": "已完成单票 mcp-cli-recurring-and-ooo-ops-01：新增 MCP 3.5 周期定时发信与假期自动回复控制面（crates/plume-cli/src/mcp/scheduling_ops.rs，13 个工具严格按 ReadOnly/Triage/Send 三层权限分级 + 2 个只读资源，经由 automation_ops.rs 链式转发且零改动 tools.rs）与 CLI 子命令（crates/plume-cli/src/scheduling_cmd.rs，覆盖 plume recurring / plume ooo 全部 14 个动作、--yes 安全确认守卫、--file JSON 对象校验、--json 与人类可读表格输出），并同步补齐单元测试及隔离 git bundle 导出验证。",
      "ui_qa_views": []
    },
    {
      "id": "subscription-digest-issue-studio-01",
      "slug": "subscription-digest-issue-studio",
      "title": "订阅合刊日报工坊（周期聚合、目录杂志排版、一键归档与无追踪导出）",
      "commit_sha": "78e72796ed7f3e3bad5198c4cf4377e99c3ec528",
      "gate": "swift-targeted(7)",
      "duration": "725.0s",
      "touches_ui": true,
      "summary": "完成单票 subscription-digest-issue-studio-01（订阅合刊日报工坊）：新增 SubscriptionDigestModels、SubscriptionDigestEngine（时间窗聚合与退订过滤、HTML/页脚/追踪参数清洗、中英 320 字/220 词阅读时长、确定性主题归类与关键句提取、Markdown 与严格 XSS 转义浅色纸面 HTML 无追踪导出及双语 --demo 样本）、SubscriptionDigestL10n（EN/ZH-Hans 100% 键对齐）、820×600 Atelier 杂志风 SubscriptionDigestIssueSheetView（可折叠目录 ScrollViewReader 定位、一键已读归档、复制 Markdown 与导出 HTML），并在 SubscriptionHubView 顶栏完成 +20 行最小挂载。已通过 check-file-lines.sh（827 文件全绿）、SubscriptionDigestTests（7/7 通过）、swift build --package-path apple 编译及隔离 git bundle 导出校验。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "compose-recipient-timezone-advisor-01",
      "slug": "compose-recipient-timezone-advisor",
      "title": "写信窗收件人时区与礼貌发送时段雷达（本地时钟胶囊 + 一键工作时段定时）",
      "commit_sha": "6ca6e8024140b71f0f21923e7d240a51a82b2d0d",
      "gate": "swift-targeted(1)",
      "duration": "1116.7s",
      "touches_ui": true,
      "summary": "已完成单票 compose-recipient-timezone-advisor-01（写信窗收件人时区与礼貌发送时段雷达）：新增纯 Swift 模型、确定性时区解析与 72h 礼貌定时求解引擎、支持 --demo 纯内存隔离的 UserDefaults 覆盖存储、EN/ZH-Hans 100% 对称本地化词典、360pt Atelier 紧凑胶囊条与顾问浮层，以及 ComposeWindowView+Header 最小接线（+18 行）。通过定向 Swift 测试（8/8 用例全部通过）与文件行数红线检查，并导出校验隔离 git bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "unified-schedule-calendar-hub-01",
      "slug": "unified-schedule-calendar-hub",
      "title": "跨收件箱统一日程与承诺日历驾驶舱（会议 / 定时 / 周期 / 稍后 / 跟进）",
      "commit_sha": "e8187f77420b13ebf280282120d47e8437aae0fb",
      "gate": "swift-targeted(5)",
      "duration": "1161.2s",
      "touches_ui": true,
      "summary": "按 TDD 端到端交付跨收件箱统一日程与承诺日历驾驶舱（unified-schedule-calendar-hub-01）：完成 UnifiedScheduleCalendarModels、UnifiedScheduleCalendarEngine（5 类事件聚合去重、6 种周期发信安全展开、日密度分级、周/7×6月历网格、议程分组、plume://message/<id> Markdown 导出与 14 条双语 Demo 数据）、UnifiedScheduleCalendarL10n（EN/ZH-Hans 100% 键与占位符对齐）、UnifiedScheduleCalendarSheetView 及 SidebarView+Sections 1 行挂载；bash scripts/check-file-lines.sh 通过，swift build --package-path apple 与 UnifiedScheduleCalendarTests（5/5）全绿，并导出验证隔离 git bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "attachment-version-diff-studio-01",
      "slug": "attachment-version-diff-studio",
      "title": "跨邮件附件版本智能配对与对比工坊（PDF / 文本 / CSV 差异高亮）",
      "commit_sha": "9bd7330f81aa0cdab435d8b480b453096cea71b3",
      "gate": "swift-targeted(1)",
      "duration": "482.1s",
      "touches_ui": true,
      "summary": "Implemented Attachment Version Diff Studio (ticket attachment-version-diff-studio-01) end-to-end in pure Swift within owned_paths: added diff models & demo fixtures (MSA_Contract_v1.pdf -> MSA_Contract_v2_final.pdf and Q4_Budget_v1.csv -> Q4_Budget_Revised.csv), smart version filename normalization & cross-email pairing, bounded line-level LCS diff with >800-line/>1200-word windowed fast fallback, mixed CJK/Latin inline token highlighting, RFC 4180 CSV/TSV cell-level semantic diff, Markdown report export with plume://message/<id> deep links, 100%-symmetrical EN/ZH-Hans L10n, the 940x640 AttachmentVersionDiffSheetView wired into AttachmentsHubView, and 10 unit tests in AttachmentVersionDiffTests. Verified file-size redlines (836 files checked, 0 violations), full Swift package compilation + 10/10 AttachmentVersionDiffTests passing, committed as c3623fdae8a777c370e0bc7522f5b3ded032e2db, and exported/verified git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/attachment-version-diff-studio-01.bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "compose-confidential-watermark-01",
      "slug": "compose-confidential-watermark",
      "title": "写信附件机密水印工坊（PDF 矢量与图片防外泄水印 + 实时预览）",
      "commit_sha": "b77db38379b8bd99fe379b43e6e08abab9d67788",
      "gate": "swift-targeted(1)",
      "duration": "507.3s",
      "touches_ui": true,
      "summary": "Implemented compose-confidential-watermark-01 end-to-end: pure Apple PDFKit/CoreGraphics/CoreText/ImageIO watermark models, vector PDF & raster image engine with rotation & alpha handling, 2-page demo Term Sheet PDF, EN/ZH-Hans 100%-parity L10n, session-safe AppStore integration with non-destructive source snapshot caching, live-preview Atelier popover & ComposeAttachmentBudgetBarView chip wiring, and 9 passing ComposeWatermarkTests unit tests. Exported and verified isolated bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/compose-confidential-watermark-01.bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "tracker-surveillance-radar-studio-01",
      "slug": "tracker-surveillance-radar-studio",
      "title": "追踪像素网络归因透视与隐私监控排行榜工坊",
      "commit_sha": "1ffb157ec9c814038f3ea48283e49c13026f5bcd",
      "gate": "swift-targeted(1)",
      "duration": "667.9s",
      "touches_ui": true,
      "summary": "Implemented Tracker Surveillance Radar Studio (tracker-surveillance-radar-studio-01): pure-Swift deterministic vendor attribution engine (70+ domain suffix rules with strict subdomain boundary anti-spoofing), A-F exposure grading, domain trust policy precedence backfill, RFC 4180 CSV & Markdown export, 100% EN/ZH-Hans L10n parity, 780x580 TrackerRadarSheetView Atelier sheet, minimal PrivacyPolicyDashboardView wiring with inline vendor badges and --demo showcase fallback, and unit test suite TrackerRadarTests (9/9 passing). Exported and verified isolated git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/tracker-surveillance-radar-studio-01.bundle.",
      "ui_qa_views": [
        "--open-settings privacy"
      ]
    },
    {
      "id": "bounce-ndr-recovery-radar-01",
      "slug": "bounce-ndr-recovery-radar",
      "title": "退信与投递失败（DSN / RFC 3464）诊断与联系人卫生雷达",
      "commit_sha": "cec42a350e74c3ecd50503c802cc79013c06561d",
      "gate": "swift-targeted(1)",
      "duration": "808.9s",
      "touches_ui": true,
      "summary": "Implemented bounce-ndr-recovery-radar-01 end-to-end across PlumeModels, PlumeApp views, and PlumeModelsTests: deterministic RFC 3464 & bilingual (EN/ZH-Hans) NDR/bounce parser with strict anti-false-positive guardrails, 5-kind SMTP/enhanced status classification, UserDefaults-backed & --demo-isolated hygiene store, RFC 4180 CSV (formula-injection safe) & Markdown audit export, inline BounceDiagnosticCardView in MessageDetailView, 780x560 BounceRecoverySheetView with 4 bilingual --demo showcase samples wired from SentReplyRadarBarView, and 9 passing BounceRecoveryTests unit tests. Exported and verified isolated git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/bounce-ndr-recovery-radar-01.bundle.",
      "ui_qa_views": [
        "--view sent",
        "--view unified_inbox"
      ]
    },
    {
      "id": "mcp-cli-hygiene-and-outbox-ops-01",
      "slug": "mcp-cli-hygiene-and-outbox-ops",
      "title": "MCP 3.6 与 CLI 邮箱卫生、重复清理、缓存维护及发件箱恢复控制面",
      "commit_sha": "9dad71560b4f7c80ea449aa58732f968299ca8d5",
      "gate": "rust-targeted(plume-cli)+clippy",
      "duration": "285.1s",
      "touches_ui": false,
      "summary": "Completed mcp-cli-hygiene-and-outbox-ops-01 across all 9 owned paths: added MCP 3.6 module `crates/plume-cli/src/mcp/hygiene_ops.rs` exposing 10 tiered tools (4 ReadOnly, 5 Triage, and `plume_retry_outbox` strictly gated at `ToolTier::Send`) and 2 read-only resources (`plume://storage/duplicates`, `plume://threads/muted`) wired through `automation_ops.rs` without modifying `mcp/tools.rs`; added CLI subcommands in `crates/plume-cli/src/hygiene_cmd.rs` (`plume storage hogs|evict|duplicates scan|duplicates cleanup|prune|vacuum`, backward-compatible `plume outbox [--pending-only]|list|inspect|retry|discard`, and `plume muted`) with `--json`, `--dry-run`, and `--yes` safeguards; wired `commands.rs` (777 lines <= 800) and `lib.rs`; updated `mcp/tests.rs` tool counts (ReadOnly 40, Triage 66, Full 70) and resources list; and added comprehensive unit + mock Unix-socket RPC tests in `hygiene_ops_tests.rs` and `hygiene_cmd_tests.rs`. Verified with `bash scripts/check-file-lines.sh` (857 files OK), `cargo clippy -p plume-cli --all-targets -- -D warnings` (0 warnings), `cargo test -p plume-cli` (180 lib + 15 integration tests passed), and exported/verified git bundle `mcp-cli-hygiene-and-outbox-ops-01.bundle` (`ad2e7a5547750571204eb1161d02b79814b74529..a6f90752e374fd153cd092025b4f574d7caf3c31`).",
      "ui_qa_views": []
    },
    {
      "id": "obsidian-vault-export-studio-01",
      "slug": "obsidian-vault-export-studio",
      "title": "邮件知识库与 Obsidian Markdown 批量导出工坊（YAML 前言、双链 MOC 索引与实时预览）",
      "commit_sha": "e64e36a2cacc3209ef2be5be018de7f0e5e417e3",
      "gate": "swift-targeted(1)",
      "duration": "413.7s",
      "touches_ui": true,
      "summary": "Implemented obsidian-vault-export-studio-01: pure-Swift Obsidian Markdown Knowledge Vault compiler (YAML frontmatter escaping, [[Wikilinks]], per-thread/per-message grouping, deterministic safe filenames with 6-hex collision guard, English/Chinese quoted-reply stripping, sanitized HTML-to-Markdown fallback, attachments table, plume:// deep links, index.md MOC overview, optional MessageRedactionEngine PII/secret masking, bilingual demo dataset, and path-traversal-safe writeVault), 100% EN/ZH-Hans L10n parity, 820x580 dual-pane KnowledgeVaultExportSheetView with live preview and Finder reveal, minimal entry wiring in LocalArchiveSettingsCardView and MultiSelectBatchWorkbenchView, and 9 passing unit tests in KnowledgeVaultTests. Verified with check-file-lines.sh, swift build, swift test --filter KnowledgeVaultTests, and git bundle verify.",
      "ui_qa_views": [
        "--open-settings connection",
        "--view unified_inbox"
      ]
    },
    {
      "id": "rule-hit-audit-log-studio-01",
      "slug": "rule-hit-audit-log-studio",
      "title": "智能规则执行命中审计日志与活动台（Rust + SQLite v14 + JSON-RPC + SwiftUI）",
      "commit_sha": "aace4571916a6e2aac6fe51f45a386cefc7f7b1e",
      "gate": "rust-targeted(plume-core,plume-daemon,plume-protocol,plume-store)+clippy+swift-targeted(6)",
      "duration": "575.7s",
      "touches_ui": true,
      "summary": "Implemented rule-hit-audit-log-studio-01 end-to-end across Rust core/protocol/SQLite v14/daemon JSON-RPC + --demo seed data and native SwiftUI Settings -> Rules activity log studio. All 22 owned files comply with #![forbid(unsafe_code)], file-line redlines (881 files OK), targeted clippy (-D warnings), Rust rule_audit_tests (4/4 passed), Swift RuleExecutionLogTests (6/6 passed), and PlumeApp debug build. Exported and verified isolated git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/rule-hit-audit-log-studio-01.bundle (range da4bb32454d1c76b9ce7cc3a568638015dfd02c6..HEAD).",
      "ui_qa_views": [
        "--open-settings rules"
      ]
    },
    {
      "id": "inbox-credential-leak-radar-01",
      "slug": "inbox-credential-leak-radar",
      "title": "跨收件箱明文凭据与敏感密钥泄漏巡检台（零明文脱敏扫描、指纹轮换台账与报告导出）",
      "commit_sha": "fa54de1d36316e9d9047ffadb074acdb7bf137fc",
      "gate": "swift-targeted(8)",
      "duration": "761.0s",
      "touches_ui": true,
      "summary": "Completed inbox-credential-leak-radar-01 on isolated branch: implemented zero-plaintext CredentialLeakModels, deterministic 6-category CredentialLeakEngine with SHA-256 fingerprinting and false-positive guardrails, UserDefaults-backed & demo-isolated CredentialLeakStore, 100%-aligned EN/ZH-Hans CredentialLeakL10n, 780x560 Atelier CredentialLeakRadarSheetView with Deep Scan and Markdown/CSV exports, minimal +18-line SecurityAuditCardView header wiring, and 8 passing unit tests in CredentialLeakTests. Verified file-size redlines (871 files OK), Swift debug build + CredentialLeakTests (8/8 passed), and exported/verified git bundle 753443251e66d80f63d19e51b01105de3969ca6f..742e376e49bac45656044c84e52289e3e51a0365.",
      "ui_qa_views": [
        "--open-settings privacy"
      ]
    },
    {
      "id": "signature-contact-harvester-01",
      "slug": "signature-contact-harvester",
      "title": "邮件签名档智能名片提取与通讯录一键补全工坊",
      "commit_sha": "ab575cc0830ab464460168e377d4a398355ca1ab",
      "gate": "swift-targeted(11)",
      "duration": "1080.3s",
      "touches_ui": true,
      "summary": "已完成单票 `signature-contact-harvester-01`（邮件签名档智能名片提取与通讯录一键补全工坊）：新增纯本地中英双语签名档解析引擎（引用剥离、防误报兜底、电话去重归一化、职位/公司/微信/社交与地点提取、多消息去重聚合、RFC 6350 .vcf 转义导出、RFC 4180 防公式注入 CSV 导出及 5 张双语 Demo 样本）、线程安全 UserDefaults/`--demo` 隔离存储、100% EN/ZH-Hans 对齐本地化表、780×560 Atelier 提取工坊弹窗与发件人速览内联名片卡片，并在 `ContactsDirectorySheetView`（+15 行）与 `SenderDossierPopover`（+6 行）完成最小接线。`bash scripts/check-file-lines.sh`（881 files OK）、`swift build --package-path apple --disable-index-store` 与 `swift test --package-path apple --disable-xctest --disable-index-store --filter SignatureHarvesterTests`（11/11 通过）均已验证通过，已提交并导出验证隔离 bundle。",
      "ui_qa_views": [
        "--open-settings accounts",
        "--view unified_inbox"
      ]
    },
    {
      "id": "pdf-metadata-scrubber-and-inspector-01",
      "slug": "pdf-metadata-scrubber-and-inspector",
      "title": "PDF 附件元数据、隐藏批注与作者痕迹检测脱敏工坊",
      "commit_sha": "d43ab1d9d804c20af9dcda28cc6d7c678ba6f419",
      "gate": "swift-targeted(1)",
      "duration": "1084.8s",
      "touches_ui": true,
      "summary": "已完成单票 pdf-metadata-scrubber-and-inspector-01（PDF 附件元数据、隐藏批注与作者痕迹检测脱敏工坊）的纯本地 PDFKit + CoreGraphics 端到端交付：1) 新建 PdfPrivacyModels.swift 定义风险等级、8 类元数据字段、批注发现、大纲/表单计数、脱敏策略与结果模型；2) 新建 PdfPrivacyEngine.swift 实现 inspect(data:filename:)、scrub(data:filename:options:)（含矢量重绘剥离大纲书签、保留正文可选文字与二次真实复检）、suggestedCleanFilename、exportMarkdownReport 及内置 2 页含敏感作者/软件/时间戳/书签/2 条 Text 便签的 makeDemoSensitivePDF()；3) 新建 PdfPrivacyL10n.swift 实现 EN / ZH-Hans 100% 键对齐双语表；4) 新建 PdfPrivacyInspectorSheetView.swift（760×560 Atelier 工坊弹窗，含风险评级、发现清单、6 项策略开关、Before→After 对比横幅、Markdown 审计报告复制及 NSSavePanel 另存为 -clean.pdf）；5) 最小接线 AttachmentsHubView+Detail.swift（+20/-3 行，共 661 行）为 PDF 附件提供「PDF 隐私 / PDF Privacy」入口并在 --demo 下载不可用时回退演示样本；6) 新增 PdfPrivacyTests.swift（8 个测试全部通过），check-file-lines.sh 897 文件全绿，已提交 632e2b48 并导出验证隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "service-account-footprint-atlas-01",
      "slug": "service-account-footprint-atlas",
      "title": "跨收件箱注册服务与邮箱别名资产盘点台",
      "commit_sha": "0e39cc4791f1e98a205974fd646517a07df3473a",
      "gate": "swift-targeted(7)",
      "duration": "723.5s",
      "touches_ui": true,
      "summary": "Implemented cross-inbox Service & Email Alias Footprint Atlas (service-account-footprint-atlas-01) in pure Swift/SwiftUI across 8 owned files, including deterministic signal detection & marketing false-positive filtering, subdomain/two-part TLD normalization, +tag alias grouping, UserDefaults persistence with --demo isolation, EN/ZH-Hans 100% L10n parity, Markdown & formula-safe RFC 4180 CSV export, 8 bilingual demo showcase records, Settings > Accounts card wiring, and 7 unit tests. Verified with check-file-lines.sh (899 files OK), swift build, ServiceFootprintTests (7/7 passed), and verified git bundle export.",
      "ui_qa_views": [
        "--open-settings accounts"
      ]
    },
    {
      "id": "thread-decisions-and-qa-brief-01",
      "slug": "thread-decisions-and-qa-brief",
      "title": "零 Token 长邮件会话决策、待定问题与承诺全景提取器",
      "commit_sha": "ca656fbb7215b65c7547ae10d9119d84f8b4649a",
      "gate": "swift-targeted(7)",
      "duration": "535.5s",
      "touches_ui": true,
      "summary": "Completed ticket thread-decisions-and-qa-brief-01: implemented pure-Swift zero-token ThreadBriefModels, ThreadBriefEngine (quote/signature stripping, bilingual Decisions/Questions/Deadlines/Amounts extraction, .open vs .likelyAnswered inference, Participant Pulse, Markdown export with plume://message/ deep links, and --demo showcase synthesis), 100% EN/ZH-Hans aligned ThreadBriefL10n, 760x560 Atelier ThreadBriefSheetView, minimal wiring in ThreadTimelineFilterBarView and ThreadTimelineView, and ThreadBriefTests (7/7 passing). Exported and verified git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/thread-decisions-and-qa-brief-01.bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "event-webhook-notifier-studio-01",
      "slug": "event-webhook-notifier-studio",
      "title": "实时出站 Webhook 与多通道告警推送工坊（Slack/Discord/Bark/ntfy/HMAC JSON）",
      "commit_sha": "04c0f459bf4654cc01fb85f20832f1a13d252eec",
      "gate": "swift-targeted(7)",
      "duration": "1109.6s",
      "touches_ui": true,
      "summary": "Implemented ticket event-webhook-notifier-studio-01 (Real-time Outbound Webhook & Multi-Channel Alert Studio for Slack/Discord/Bark/ntfy/HMAC JSON). Built pure Swift models, deterministic SSRF-safe URL validator, host masker, rule/cooldown matcher, CryptoKit HMAC-SHA256 signer, 5-channel payload builder, UserDefaults store with 100-entry bounded logs and strict --demo isolation, EN/ZH-Hans 100% parity L10n, rate-limited URLSession dispatch service, non-blocking AppStore+Events hooks, SettingsView+General summary card, and 780x580 double-pane Atelier Studio sheet. Verified with bash scripts/check-file-lines.sh (907 files OK), swift build --package-path apple --disable-index-store (succeeded), swift test --filter WebhookNotifierTests (7/7 passed), and exported/verified git bundle at /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/event-webhook-notifier-studio-01.bundle.",
      "ui_qa_views": [
        "--open-settings general"
      ]
    },
    {
      "id": "mcp-cli-rule-audit-and-category-ops-01",
      "slug": "mcp-cli-rule-audit-and-category-ops",
      "title": "MCP 3.7 与 CLI 规则执行审计日志、预演、模板与分类控制面",
      "commit_sha": "940c7a0717fc8514c9804b0202866580988bea8e",
      "gate": "rust-targeted(plume-cli)+clippy",
      "duration": "790.8s",
      "touches_ui": false,
      "summary": "Implemented MCP 3.7 and CLI rule audit log, preview, templates, and category control plane in crates/plume-cli without touching tools.rs or commands.rs. Added 4 ReadOnly MCP tools (plume_list_rule_audit_log, plume_list_rule_hit_stats, plume_list_templates, plume_preview_rule), 2 Triage MCP tools (plume_clear_rule_audit_log, plume_set_message_category), and 3 read-only MCP resources (plume://rules/audit-log, plume://rules/hit-stats, plume://templates) in rule_audit_ops.rs delegated from automation_ops.rs. Added 4 `plume rules` subcommands (audit-log, stats, clear-log, preview) in workflow_cmds/rule_audit.rs attached to RulesAction with limit clamping, strict category validation, missing rule_id error handling, `--yes` guard on clear-log, and human/--json rendering. Verified with cargo test -p plume-cli (205 passed), cargo clippy -p plume-cli --all-targets -- -D warnings, and bash scripts/check-file-lines.sh (915 files OK), and exported/verified the isolated git bundle.",
      "ui_qa_views": []
    },
    {
      "id": "account-workspace-spaces-01",
      "slug": "account-workspace-spaces",
      "title": "多账户工作空间切换器与情景隔离工坊（Workspace Spaces）",
      "commit_sha": "cebd337f59e064a5cbcc854cadb919819053f32e",
      "gate": "swift-targeted(8)",
      "duration": "761.5s",
      "touches_ui": true,
      "summary": "已完成 account-workspace-spaces-01（多账户工作空间切换器与情景隔离工坊）：新增 WorkspaceSpace 模型/纯引擎/双语表/内存隔离 Demo 存储、侧栏切换条 WorkspaceSpaceSwitcherView、设置卡片 WorkspaceSpaceSettingsCardView 与 720×520 工坊弹窗 WorkspaceSpaceStudioSheetView，完成 SidebarView 与 SettingsView+Accounts 最小接线并补充 8 项单元测试；check-file-lines.sh（935 文件）、WorkspaceSpaceTests（8/8 通过）与 PlumeApp 构建全绿，并已导出校验隔离 git bundle（a468e72f198f09a4106b7f730173963ad0373c8e）。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--open-settings accounts"
      ]
    },
    {
      "id": "fts5-index-health-studio-01",
      "slug": "fts5-index-health-studio",
      "title": "全栈 SQLite FTS5 搜索索引健康诊断与安全重建工坊",
      "commit_sha": "6eae64bfbd339a05ba4fc59a668e453b90dcdf30",
      "gate": "rust-targeted(plume-core,plume-daemon,plume-protocol,plume-store)+clippy+swift-targeted(4)",
      "duration": "755.5s",
      "touches_ui": true,
      "summary": "端到端完成 `fts5-index-health-studio-01`（全栈 SQLite FTS5 搜索索引健康诊断与安全重建工坊），仅改动 17 个归属文件，保持 Rust `#![forbid(unsafe_code)]` 与零新增第三方依赖。Rust 侧新增 `plume-core::search_health`、`plume-protocol::search_health`、`plume-store::ops::search_health`（含 `dbstat` 安全降级、按账户覆盖率、完整性检查、优化分段，以及面向独立 contentful `messages_fts` 表的事务内原子 `DELETE + INSERT ... SELECT FROM messages LEFT JOIN message_bodies` 重建）、`Store` 薄封装方法与 `plume-daemon` `search.index_health` / `search.maintain_index` RPC 路由；Swift 侧新增 `PlumeClient+SearchHealth.swift`、`SearchIndexHealthModels.swift`（含隐私安全的 Markdown 诊断报告导出与 demo sample）、`SearchIndexHealthL10n.swift`（EN/ZH-Hans 100% 键对齐）、`SearchIndexHealthSheetView.swift`（紧凑入口卡片 + 720×540 Atelier 工坊弹窗，Rebuild 带二次确认）并在 `StorageAndSyncHealthView.swift` 完成最小接线。定向验证全部一次通过：`bash scripts/check-file-lines.sh`（937 文件 OK）、`cargo clippy -p plume-core -p plume-protocol -p plume-store -p plume-daemon --all-targets -- -D warnings`（0 警告）、`cargo test -p plume-core search_health`（2/2 通过）、`cargo test -p plume-store search_health`（4/4 通过）、`swift test --package-path apple --disable-xctest --disable-index-store --filter SearchIndexHealthTests`（4/4 通过）、`swift build --package-path apple --disable-index-store`（通过）。已提交 `df65dfbb44a58572a5cc9a8fabaf6ac9bc1b6ff8` 并导出且校验通过 bundle：`/Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/fts5-index-health-studio-01.bundle`。",
      "ui_qa_views": [
        "--open-settings connection"
      ]
    },
    {
      "id": "custom-keyboard-shortcuts-studio-01",
      "slug": "custom-keyboard-shortcuts-studio",
      "title": "自定义快捷键工坊与键位预设（Plume/Gmail/Superhuman/Vim）",
      "commit_sha": "2f456f12cd4c259a63b2b604100ef7250983915d",
      "gate": "swift-targeted(1)",
      "duration": "1153.1s",
      "touches_ui": true,
      "summary": "Implemented Custom Keyboard Shortcuts Studio (custom-keyboard-shortcuts-studio-01) with 4 conflict-free presets (Plume Default, Gmail Classic, Superhuman Flow, Vim Minimal), duplicate and macOS system-reserved conflict detection, safe NSEvent local monitor key recording, JSON export/import with schema validation, --demo memory isolation, 100% EN/ZH-Hans localization parity, dynamic ShortcutsCatalog projection, Settings → General card, and ShortcutsCheatSheetView integration. Verified with 16 passing Swift tests, swift build, check-file-lines.sh, and verified git bundle export.",
      "ui_qa_views": [
        "--open-settings general",
        "--view unified_inbox"
      ]
    },
    {
      "id": "zip-archive-safe-inspector-01",
      "slug": "zip-archive-safe-inspector",
      "title": "ZIP 压缩包安全透视与单文件隔离解压工坊",
      "commit_sha": "f4f9fb71b1b0692f84fe7c933e2e15c5861e5fc7",
      "gate": "swift-targeted(1)",
      "duration": "546.9s",
      "touches_ui": true,
      "summary": "完成单票 zip-archive-safe-inspector-01：实现纯 Swift 无第三方依赖的 ZIP 中央目录解析器、10 类威胁雷达检测（Zip-Slip/绝对路径/控制符与双向字符/压缩炸弹膨胀比/超大体积/加密条目/危险可执行/双扩展名伪装/嵌套归档/5000 条目截断）、Stored 与 Deflate（Apple Compression 框架流式解压+50MB 上限+CRC-32 校验）单文件隔离提取、EN/ZH-Hans 100% 键与占位符对齐的本地化表、Markdown 安全审计报告导出、760×540 Atelier 审查 Sheet，以及 AttachmentsHubView+Detail.swift 最小接线与 9 项单元测试；已提交 commit c1ca0657a17a35a4a37502fe1b2379007b9a5037 并验证导出隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "compose-quote-disclaimer-cleaner-01",
      "slug": "compose-quote-disclaimer-cleaner",
      "title": "写信窗智能引用层级裁剪与免责声明净化器",
      "commit_sha": "7c01fe6d31707b8194e9a64026823fce1c0312d5",
      "gate": "swift-targeted(11)",
      "duration": "581.2s",
      "touches_ui": true,
      "summary": "Implemented compose-quote-disclaimer-cleaner-01 (boundary-safe Smart Quote Trimmer & Disclaimer Cleaner) across PlumeModels and PlumeApp: models, EN/ZH-Hans L10n table with 100% key/placeholder parity, deterministic quote boundary + depth + EN/ZH legal disclaimer + mobile footer + excess blank-line engine with --demo sample generator, 380pt interactive popover with 1-step snapshot Undo and toolbar pill wiring, plus 11 passing unit tests and verified isolated git bundle export.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "mcp-cli-account-sync-and-sender-ops-01",
      "slug": "mcp-cli-account-sync-and-sender-ops",
      "title": "MCP 3.8 账号同步、规则 CRUD、筛选重置与发件人治理控制面",
      "commit_sha": "b3b7ac97f365c213ac199d02d9a3f8230f75aaab",
      "gate": "rust-targeted(plume-cli)+clippy",
      "duration": "352.9s",
      "touches_ui": false,
      "summary": "Implemented MCP 3.8 account sync, rules CRUD, screener reset, and sender governance control plane in crates/plume-cli/src/mcp/ops_control.rs (7 tools: 1 ReadOnly, 5 Triage, 1 Send; 1 ReadOnly resource plume://screener/decisions) delegated from automation_ops.rs, with strict confirm: true safety guards, MailRule normalization/validation, MockRpcBackend unit tests in ops_control_tests.rs, updated tool/resource counts in tests.rs (45/78/83), clean clippy (-D warnings), passing plume-cli test suite, and verified git bundle export.",
      "ui_qa_views": []
    },
    {
      "id": "compose-table-studio-01",
      "slug": "compose-table-studio",
      "title": "写信窗表格工坊与电子表格粘贴转换（Compose Table Studio）",
      "commit_sha": "2e715e80c6957e4783f369dd58a0a6eded1ba7ac",
      "gate": "swift-targeted(1)",
      "duration": "536.9s",
      "touches_ui": true,
      "summary": "完成 compose-table-studio-01：实现纯 Swift Compose Table Studio 模型、解析与渲染引擎（TSV / RFC 4180 CSV / GFM pipe-Markdown 自动识别与解析、数值列自动右对齐、数值感知排序、统一币种合计行、管道符与 HTML XSS 严格转义、4 套 EN/ZH-Hans 模板与 --demo 样例）、完整 EN/ZH-Hans 本地化字典、Atelier 模态工作坊视图、ComposeMarkdownToolbarView 入口按钮及 ComposeWindowView 接线（自动切换 Markdown 并保留签名），13 项单元测试与文件行数红线全部通过，已提交并导出验证隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "custom-keyboard-shortcuts-routing-01",
      "slug": "custom-keyboard-shortcuts-routing",
      "title": "全局自定义快捷键运行时分发接线（Plume/Gmail/Superhuman/Vim 键位预设真生效）",
      "commit_sha": "bd41e32aa10e2763f51adce16bf3dea6c9b3ec7b",
      "gate": "swift-targeted(1)",
      "duration": "463.3s",
      "touches_ui": true,
      "summary": "完成单票 custom-keyboard-shortcuts-routing-01：新增纯事件匹配引擎 KeyboardShortcutMatcher，将 MainSplitView 的本地键盘监控提取至 MainSplitView+KeyboardShortcuts.swift（MainSplitView.swift 由 739 行缩减至 589 行），并全量接线 KeyboardShortcutStore.shared.resolvedBindings 的 22 个主窗口动作、--demo 内存隔离、冲突 Toast 提示、GoTo 组合键与输入焦点/弹窗防护；新增 7 项 KeyboardShortcutMatcherTests 单元测试并全部通过。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "email-revision-diff-studio-01",
      "slug": "email-revision-diff-studio",
      "title": "阅读器跨邮件正文变更对比工坊（Email Revision Diff Studio）",
      "commit_sha": "32fe91c5ee24616185c07cf9267b339d044baadb",
      "gate": "swift-targeted(9)",
      "duration": "1083.8s",
      "touches_ui": true,
      "summary": "Implemented Email Revision Diff Studio (ticket email-revision-diff-studio-01) across PlumeModels, PlumeApp, and PlumeModelsTests: added diff models and demo pair data, pure-Swift HTML fallback + EN/ZH quote/signature stripper + mixed CJK/Latin word-level LCS diff engine + Markdown report exporter, 100% EN/ZH-Hans L10n parity, Atelier modal diff sheet with Unified/Side-by-Side/Changes Only modes, hunk navigation, async body hydration via store.client.readMessage(id:) with snippet fallback, and compact Diff trigger integration in ThreadTimelineView.swift. Verified scripts/check-file-lines.sh (966 files OK), swift build --build-tests, 9/9 EmailRevisionDiffTests passing, and exported verified git bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "sync-activity-log-studio-01",
      "slug": "sync-activity-log-studio",
      "title": "全栈多协议同步活动日志与脱敏诊断控制台（Sync Activity Log Studio）",
      "commit_sha": "2233410635038388c224f6687064e52794b53b16",
      "gate": "rust-targeted(plume-core,plume-daemon,plume-protocol)+clippy+swift-targeted(3)",
      "duration": "774.9s",
      "touches_ui": true,
      "summary": "端到端完成 sync-activity-log-studio-01（全栈多协议同步活动日志与脱敏诊断控制台），未修改 DaemonState 字段、SQLite Schema 或 StorageAndSyncHealthView.swift。1) Rust 侧新增 plume-core::sync_activity（模型、limit 钳制、凭据/Bearer/key=value/URL user:pass@ 脱敏与 280 字符截断）、plume-protocol::sync_activity（RPC 参数与结果类型）、plume-daemon::sync_activity（每账户 60 条有界环形缓冲、AtomicU64 序号、持续耗时计算与排序过滤），挂载至 AccountSyncHealthTelemetry 并在 5 个 record_sync_* 钩子自动采集；新增 demo/sync_activity.rs 多协议 --demo 夹具并支持清空防幽灵重现；在 rpc/mod.rs 与 rpc/sync_account.rs 注册 sync.activity_log 与 sync.clear_activity_log。2) Swift 侧新增 SyncActivityModels（Codable 镜像、客户端二次脱敏器、Markdown 诊断导出与格式化工具）、SyncActivityL10n（EN/ZH-Hans 100% 键对齐）、PlumeClient+SyncActivity、SyncActivityLogEntryCardView（挂载于 SettingsView+ConnectionPrivacy）与 SyncActivityLogSheetView（KPI 条、账户与严重级别筛选、时间线行、清空确认、复制脱敏 Markdown）。3) 验证全部通过：check-file-lines.sh（979 文件 OK）、plume-core sync_activity 单测（3/3）、plume-daemon sync_activity 单测（2/2）、3 个 Rust crate clippy -D warnings（0 警告）、swift build --build-tests（0 错误）以及 SyncActivityTests（3/3）。4) 已提交 commit 2a89aeb2aeb76c66d1cd99e44829f95f25367286 并导出验证 bundle 至 /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/sync-activity-log-studio-01.bundle。",
      "ui_qa_views": [
        "--open-settings connection"
      ]
    },
    {
      "id": "image-exif-metadata-inspector-01",
      "slug": "image-exif-metadata-inspector",
      "title": "收件图片附件 EXIF / GPS / 设备元数据透视与隐私脱敏工坊",
      "commit_sha": "0358600a2d5c542e02cf1af0570186659a9474b2",
      "gate": "swift-targeted(1)",
      "duration": "845.7s",
      "touches_ui": true,
      "summary": "Implemented incoming image EXIF / GPS / device metadata inspector and privacy scrubber (image-exif-metadata-inspector-01) using pure Apple ImageIO and CoreGraphics with EN/ZH-Hans localization, --demo GPS sample toggle, Atelier 760x560 inspector sheet wired into AttachmentsHubView+Detail.swift, 10 passing Swift tests, and verified git bundle export.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "ai-custom-prompts-library-01",
      "slug": "ai-custom-prompts-library",
      "title": "自定义 AI 提示词模板库与一键邮件指令工坊",
      "commit_sha": "3643c675cccaf74a4929153f74d57afce49af709",
      "gate": "swift-targeted(1)",
      "duration": "894.6s",
      "touches_ui": true,
      "summary": "已完成 ai-custom-prompts-library-01（自定义 AI 提示词模板库与一键邮件指令工坊）：在 PlumeModels 实现 AiCustomPromptModels/Engine/Store/L10n（含 6 个动态多语内置模板、5 个邮件变量单遍安全替换与截断、置顶/使用次数排序、100 模板/512 KiB/schemaVersion=1 JSON 导入导出校验及 --demo 严格内存隔离），在 PlumeApp 实现 AiCustomPromptsStudioSheetView（760×560 工坊弹窗、实时邮件预览、内联删除确认、JSON 导入导出与恢复内置）和 AiCustomPromptsSettingsCardView，并接入 SettingsView+AI.swift 与 MessageDetailView+AI.swift 胶囊指令菜单。全部 994 文件通过行数红线检查，AiCustomPromptsTests 8/8 用例与 PlumeApp 编译全部通过，已提交并导出验证隔离 bundle。",
      "ui_qa_views": [
        "--open-settings ai",
        "--view unified_inbox"
      ]
    },
    {
      "id": "reader-code-log-inspector-01",
      "slug": "reader-code-log-inspector",
      "title": "阅读器代码、JSON、Diff 与报错堆栈智能透视工坊",
      "commit_sha": "0d637011f0265d9fe3f9ce4e609e5e7aab66e685",
      "gate": "swift-targeted(1)",
      "duration": "910.8s",
      "touches_ui": true,
      "summary": "Implemented the pure-Swift, zero-dependency Reader Code, JSON, Diff & Stack-Trace Inspector (`reader-code-log-inspector-01`), including `CodeInspectorModels`, `CodeInspectorEngine`, `CodeInspectorL10n`, `CodeInspectorSheetView`, minimal `MessageDetailView` wiring (+7 lines), `--demo` CI/webhook/stack-trace fixtures, and 9 unit tests in `CodeInspectorTests.swift`. Verified `scripts/check-file-lines.sh`, `swift test --filter CodeInspectorTests` (9/9 passed), `swift build`, commit `7c09d57e841a226bc492fb713afc4b185aba217c`, and verified isolated bundle at `/Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/reader-code-log-inspector-01.bundle`.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "compose-outbound-link-sanitizer-01",
      "slug": "compose-outbound-link-sanitizer",
      "title": "写信窗出站链接追踪净化器",
      "commit_sha": "f3d222b28db68072b6204539f709f77e6284f058",
      "gate": "swift-targeted(8)",
      "duration": "1297.1s",
      "touches_ui": true,
      "summary": "Implemented compose-outbound-link-sanitizer-01 using TDD: added OutboundLinkSanitizerModels, OutboundLinkSanitizerEngine (reusing MessageLinkInspectorEngine.cleanUrl(_:) directly, handling trailing punctuation/balanced parens/Markdown links/Punycode via encodedHost/prefix-safe replacement/convertToMarkdownLink/demoSample), OutboundLinkSanitizerL10n (100% EN/zh-Hans parity), ComposeLinkSanitizerBarView (conditional zero-height-when-clean bar with Clean All, Undo, Inspect popover, per-link actions, and demo-isolated auto-clean toggle), minimal wiring in ComposeWindowView (+19 lines) and ComposeWindowView+EditorAndActions (+7 lines), and 8 unit tests in OutboundLinkSanitizerTests. Verified file-size limits, swift build, OutboundLinkSanitizerTests (8/8 passed), and exported/verified the git bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "mcp-cli-search-health-and-trust-ops-01",
      "slug": "mcp-cli-search-health-and-trust-ops",
      "title": "MCP 3.9 FTS5 索引健康诊断、可信发件人与发件人偏好控制面",
      "commit_sha": "b22377a1b982fafa1a746a78bae5962286a6b128",
      "gate": "rust-targeted(plume-cli)+clippy",
      "duration": "400.5s",
      "touches_ui": false,
      "summary": "Implemented MCP 3.9 (`search_trust_ops`) exposing 4 ReadOnly tools (`plume_search_index_health`, `plume_list_trusted_senders`, `plume_list_sender_prefs`, `plume_get_sender_pref`), 4 Triage tools (`plume_maintain_search_index` with `confirm: true` guard on `rebuild`, `plume_trust_sender`, `plume_untrust_sender`, `plume_upsert_sender_pref` preserving partial JSON object passthrough), and 2 read-only MCP resources (`plume://search/index-health`, `plume://privacy/trusted-senders`), chained from `automation_ops.rs` without modifying `tools.rs`, `commands.rs`, `plume-core`, `plume-protocol`, or `plume-daemon`. Verified with `check-file-lines.sh`, `cargo test -p plume-cli` (202 unit + 15 integration tests passed), `cargo clippy -p plume-cli --all-targets -- -D warnings`, and exported/verified git bundle `mcp-cli-search-health-and-trust-ops-01.bundle` from `e0322d5a6ec6628304d96b6a1c74f2719c919908..HEAD`.",
      "ui_qa_views": []
    },
    {
      "id": "drag-drop-triage-and-labels-01",
      "slug": "drag-drop-triage-and-labels",
      "title": "列表邮件原生拖拽分拣至侧边栏文件夹、智能视图与自定义标签（Native Drag-and-Drop Triage）",
      "commit_sha": "65fed09b35c400538a9d3fad43e56291fc1a1057",
      "gate": "swift-targeted(1)",
      "duration": "560.0s",
      "touches_ui": true,
      "summary": "完成列表邮件原生拖拽分拣至侧边栏文件夹、智能视图与自定义标签（Native Drag-and-Drop Triage）：新增纯 Swift 模型与校验器（MessageDragDropModels）、EN/ZH-Hans 本地化表（MessageDragDropL10n）、AppStore 拖拽分拣调度（AppStore+DragDropTriage）、胶囊拖拽预览与侧边栏高亮落点修饰器（SidebarDragDropModifier），完成 MessageListView+Actions（+1 行）与 SidebarView+Sections（+6 行）最小接线，并通过 8 项 MessageDragDropTests、全仓 Swift 目标编译及脚本行数红线校验，已提交并导出隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "label-manager-and-health-studio-01",
      "slug": "label-manager-and-health-studio",
      "title": "自定义标签管理与整理工坊（Custom Labels Manager & Consolidation Studio）",
      "commit_sha": "025188a944ce378bb4b966722e486e1f591c62c4",
      "gate": "rust-targeted(plume-daemon,plume-protocol,plume-store)+clippy+swift-targeted(4)",
      "duration": "636.2s",
      "touches_ui": true,
      "summary": "Implemented label-manager-and-health-studio-01 end-to-end across Rust (protocol, SQLite transactional store ops, daemon RPC dispatch, unit tests) and Swift (models/health engine, EN/ZH-Hans L10n, RPC client, AppStore extension, Atelier 780x560 Studio sheet & dialogs, Settings card, LabelPickerPopover entry, unit tests). Verified with check-file-lines.sh (1019 files OK), cargo test -p plume-store ops::tests::labels_and_threads (5/5 passed), cargo clippy -p plume-protocol -p plume-store -p plume-daemon --all-targets -- -D warnings (clean), swift build --package-path apple --disable-index-store (clean), and swift test --package-path apple --disable-xctest --disable-index-store --filter LabelManagerTests (4/4 passed). Committed as 11d97a0f72ecae4b2005aea8a611316715ff660b and exported verified git bundle to /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/label-manager-and-health-studio-01.bundle.",
      "ui_qa_views": [
        "--open-settings rules",
        "--view unified_inbox"
      ]
    },
    {
      "id": "reply-templates-manager-studio-01",
      "slug": "reply-templates-manager-studio",
      "title": "回复模板与快捷片段管理工坊（Reply Templates & Snippets Studio）",
      "commit_sha": "6c6b4c4dbe3ac4419b72d4c7f1f84fc132df4449",
      "gate": "swift-targeted(6)",
      "duration": "835.4s",
      "touches_ui": true,
      "summary": "Implemented Reply Templates & Snippets Studio (`reply-templates-manager-studio-01`) across PlumeModels, PlumeApp, and PlumeModelsTests: added `ReplyTemplatesStudioModels` (categories, sort orders, shortcut sanitization & conflict detection, filtering/sorting, live variable interpolation preview, bilingual 6-template starter packs, JSON export/import plan, and duplicate naming), `ReplyTemplatesStudioStore` (atomic JSON sidecar with strict `--demo` isolation and offline demo fallback), 100%-aligned EN/ZH-Hans `ReplyTemplatesStudioL10n`, the 820x580 `ReplyTemplatesStudioSheetView` two-pane studio, `ReplyTemplatesStudioSettingsCardView` mounted in `SettingsView+General.swift`, and a compact Manage entry in `ReplyTemplatesPopover.swift`. Verified all 6 tests in `ReplyTemplatesStudioTests`, Swift build of `PlumeModels`/`PlumeApp`/`PlumeModelsTests`, `scripts/check-file-lines.sh` (1016 files OK), and exported verified git bundle to `/Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91fd-4946-bb12-e3dd607be617/scratch/bundles/reply-templates-manager-studio-01.bundle`.",
      "ui_qa_views": [
        "--open-settings general"
      ]
    },
    {
      "id": "attachments-csv-data-explorer-01",
      "slug": "attachments-csv-data-explorer",
      "title": "CSV/TSV 附件安全数据透视与公式注入防护工坊",
      "commit_sha": "e12d35d7104ab3f4ae27c024913fe4c4468f36de",
      "gate": "swift-targeted(1)",
      "duration": "639.2s",
      "touches_ui": true,
      "summary": "Implemented CSV / TSV Safe Data Explorer & Formula Shield (`attachments-csv-data-explorer-01`): pure-Swift RFC 4180 parser with UTF-8 BOM/fallback encoding decoding and `,`/`\\t`/`;` auto-detection, OWASP spreadsheet formula-injection scanner with numeric/currency literal allowlist and A1 cell coordinates, column type & numeric profiler, bilingual EN/ZH-Hans L10n, 840x580 Plume Atelier SwiftUI sheet with Data Grid / Column Profile / Formula Audit tabs and Safe CSV / TSV / JSON / Markdown export, and 11 unit tests. Verified `check-file-lines.sh`, `swift build`, `swift test --filter CsvDataExplorerTests` (11/11 passed), committed (`d7213dd30691e87a8a19557b936e29f22553e054`), and exported & verified isolated git bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "compose-calendar-invite-builder-01",
      "slug": "compose-calendar-invite-builder",
      "title": "写信窗 RFC 5545 日历邀请生成器与 .ics 附件直发工坊",
      "commit_sha": "a7c5a7ad6280b51f62c4bc2089b9c2d53cf3a09d",
      "gate": "swift-targeted(1)",
      "duration": "722.5s",
      "touches_ui": true,
      "summary": "完成 compose-calendar-invite-builder-01：实现纯 Swift/SwiftUI RFC 5545 日历邀请生成器、UTF-8 75 字节安全折行与防注入转义、To/Cc 参会人解析去重、双语邮件摘要格式化、--demo 隔离偏好存储、写信窗工具栏挂载与工坊 Sheet UI，并通过 12 项单元测试、swift build 及文件行数检查，已提交并导出验证通过的隔离 git bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "dynamic-menu-shortcuts-sync-01",
      "slug": "dynamic-menu-shortcuts-sync",
      "title": "全局原生菜单栏快捷键与键位预设动态同步",
      "commit_sha": "4e4dd1f4194a5a8b1fef68c463ce91bf0ec9e267",
      "gate": "swift-targeted(1)",
      "duration": "1236.9s",
      "touches_ui": true,
      "summary": "完成 dynamic-menu-shortcuts-sync-01：新增纯 Foundation 的 MenuShortcutResolver（覆盖 23 个菜单动作优先级、仅 Command 组合导出原生快捷键、非 Command 键位显示 (Hint) 后缀、防御性冲突去重与空/无效键安全处理），新增 SwiftUI 辅助扩展 MenuShortcutCommandHelpers.swift，在 PlumeApp.swift 中响应式读取 KeyboardShortcutStore.shared.resolvedBindings 替换全部 23 项可自定义菜单命令并调用 configureDemoModeIfNeeded，编写并全部通过 7 项 MenuShortcutResolverTests 单元测试（PlumeApp/PlumeModels 全靶标编译通过，文件行数检查 1038 个文件均达标），提交并导出校验通过隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox",
        "--open-settings general"
      ]
    },
    {
      "id": "reader-image-gallery-lightbox-01",
      "slug": "reader-image-gallery-lightbox",
      "title": "阅读器图片附件画廊与全屏灯箱预览工坊（Reader Image Gallery & Lightbox Viewer）",
      "commit_sha": "19581835108e4867b9042bd7f6d71af74309a2db",
      "gate": "swift-targeted(5)",
      "duration": "1271.2s",
      "touches_ui": true,
      "summary": "完成单票 reader-image-gallery-lightbox-01：新增纯 Swift/AppKit 阅读器图片画廊模型、引擎与 EN/ZH-Hans 双语表（ReaderImageGalleryModels/Engine/L10n），实现带异步缓存与 --demo 高清预览卡片回退的画廊缩略图条（ReaderImageGalleryStripView）与 920×640 全功能灯箱预览工坊（ReaderImageLightboxSheetView，支持 ←/→ 翻页、+/-/0 缩放、放大拖拽、R 顺时针旋转 90°、⌘C 复制、单张/批量防重名导出与安全确认门禁），并在 MessageDetailView+Controls.swift 完成最小接线；新增 5 组单元测试（ReaderImageGalleryTests）与文件行数红线检查全绿，已提交并导出验证通过隔离 bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "mcp-sync-and-label-studio-ops-01",
      "slug": "mcp-sync-and-label-studio-ops",
      "title": "MCP 4.0 同步活动日志与自定义标签整理控制面（Sync Activity & Label Consolidation Control Plane）",
      "commit_sha": "c4f846b160a3796bed81cf2bedc6e23147cb1bca",
      "gate": "rust-targeted(plume-cli)+clippy",
      "duration": "259.7s",
      "touches_ui": false,
      "summary": "已完成单票 mcp-sync-and-label-studio-ops-01：新增 crates/plume-cli/src/mcp/sync_label_ops.rs 实现 6 个 MCP 4.0 工具（plume_list_sync_activity ReadOnly + plume_clear_sync_activity/plume_upsert_label/plume_delete_label/plume_merge_labels/plume_reorder_labels Triage）与 1 个只读资源（plume://sync/activity），经由 search_trust_ops.rs 最小链式委托接入并更新 mod.rs 与 tests.rs 计数（50/92/97）。已通过 check-file-lines.sh、cargo test -p plume-cli（208 项单元测试及 15 项集成测试全绿）与 cargo clippy -p plume-cli --all-targets -- -D warnings，并导出及验证隔离 git bundle。",
      "ui_qa_views": []
    },
    {
      "id": "thread-pdf-casefile-export-01",
      "slug": "thread-pdf-casefile-export",
      "title": "整串邮件会话 PDF 案卷导出工坊（Thread PDF Case File Studio）",
      "commit_sha": "82c86dce1228bc468d1406a5fb976d2825f69946",
      "gate": "swift-targeted(8)",
      "duration": "942.2s",
      "touches_ui": true,
      "summary": "Implemented Thread PDF Case File Studio (thread-pdf-casefile-export-01): pure-Swift models, deterministic archival HTML5 compilation engine with optional MessageRedactionEngine PII redaction and XSS escaping, 100%-aligned EN/ZH-Hans L10n, 820x580 sandboxed WKWebView Studio sheet with NSSavePanel PDF export and NSPrintOperation printing, minimal timeline filter bar wiring, and 8 passing unit tests. Verified check-file-lines.sh, ThreadCaseFileTests, and exported/verified the isolated git bundle.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "compose-pdf-encrypt-guard-01",
      "slug": "compose-pdf-encrypt-guard",
      "title": "写信附件 PDF 密码加密与权限锁定工坊（PDFKit 加密 + 防密码同信外泄护栏）",
      "commit_sha": "e0e47d22c9ebac5114c574110183a05de0ff94ad",
      "gate": "swift-targeted(1)",
      "duration": "712.9s",
      "touches_ui": true,
      "summary": "Completed compose-pdf-encrypt-guard-01 end-to-end across PlumeModels, AppStore, ComposeAttachmentBudgetBarView, ComposeWindowView+Toolbar, and ComposePdfEncryptTests: implemented zero-dependency PDFKit + SecRandomCopyBytes encryption with mandatory post-write lock/permission verification, cryptographic passphrase/token generation, 0-100 strength scoring, ephemeral in-memory session tracking, case-sensitive password leak detection banners (without echoing plaintext passwords), 100% EN/ZH-Hans L10n parity, and --demo support. Verified with check-file-lines.sh (1055 files OK), 9/9 ComposePdfEncryptTests passing, PlumeApp build passing, and git bundle verified.",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    },
    {
      "id": "attachment-nested-eml-viewer-01",
      "slug": "attachment-nested-eml-viewer",
      "title": "嵌套 .eml（message/rfc822）附件安全透视与内嵌附件提取工坊",
      "commit_sha": "d90f65e2ff3beda06f97a1da1ccfaf0c68b8ad41",
      "gate": "swift-targeted(1)",
      "duration": "1115.5s",
      "touches_ui": true,
      "summary": "已完成单票 attachment-nested-eml-viewer-01：复用 LocalArchiveParser 打造纯本地嵌套 .eml（message/rfc822）安全透视与内嵌附件提取工坊。新增模型与类型化错误（NestedEmlViewerModels.swift）、安全解析/深度护栏/欺骗与 Punycode 检测/Markdown 摘要/Demo 样本引擎（NestedEmlViewerEngine.swift）、100% 键与占位符对齐的 EN/ZH-Hans 本地化表（NestedEmlViewerL10n.swift）、820×580 四页签交互弹窗（NestedEmlViewerSheetView.swift），并在 AttachmentsHubView+Detail.swift 最小接线入口按钮与 sheet。check-file-lines.sh（1061 文件）、NestedEmlViewerTests（6 项测试全绿）及 PlumeApp 目标编译均通过，并已提交导出至 verified bundle。",
      "ui_qa_views": [
        "--view unified_inbox"
      ]
    }
  ],
  "blacklist": [
    {
      "id": "outbox-draft-fidelity-restore-01",
      "title": "发件箱失败消息恢复草稿保真度加固（保留 HTML/回复头与附件防丢）",
      "reason": "增量门禁 (swift-build) 在顺手修复后仍失败:\n[file-lines] OK: 781 files checked (src<=800, test<=1000, grandfathered=0)\n\n\n\n[with-build-lock] waiting on /tmp/plume-build.lock held by: pid=59423 started=2027-01-01T04:46:11+08:00 cwd=/Users/jiabinfeng/.gemini/antigravity/worktr",
      "at": "2027-01-01T04:56:15+08:00"
    },
    {
      "id": "scheduled-detail-preview-and-card-wrap-01",
      "title": "定时发送详情页只读正文预览卡片与账户设置卡片换行修复",
      "reason": "Worker status=blocked 或 bundle 缺失/为空: Implemented all 8 owned files for scheduled-detail-preview-and-card-wrap-01 (ScheduledOutboxPreviewFormatter, EN/ZH-Hans Localizable.strings keys, ScheduledOutboxBodyPreviewCardView, MessageDetailView+S",
      "at": "2027-01-01T05:07:13+08:00"
    },
    {
      "id": "graph-ooo-header-fallback-01",
      "title": "Microsoft Graph 假期自动回复 Auto-Submitted 非 X- 头拒收降级重试加固",
      "reason": "BudgetExceeded (1500s): budget of 1500 s exceeded",
      "at": "2027-01-01T05:07:56+08:00"
    },
    {
      "id": "quick-macros-safety-and-locale-01",
      "title": "快捷宏 ⌘K 删除二次确认保护与内置宏动态双语切换",
      "reason": "Worker status=blocked 或 bundle 缺失/为空: Implemented quick-macros-safety-and-locale-01 across QuickActionMacroEngine, QuickActionMacroL10n, QuickActionMacrosPopoverView, QuickActionMacrosStudioSheetView, CommandPaletteView, CommandPaletteView+",
      "at": "2027-01-01T05:08:07+08:00"
    },
    {
      "id": "contract-clause-risk-radar-01",
      "title": "合同与条款风险雷达工坊（本地零 Token 红线条款检测、通知期限提取与谈判回复要点生成）",
      "reason": "BudgetExceeded (1500s): budget of 1500 s exceeded",
      "at": "2027-01-01T08:42:48+08:00"
    },
    {
      "id": "email-read-later-queue-01",
      "title": "邮件「稍后阅读」书签队列与沉浸阅读工坊（阅读时长预算、进度追踪与 Markdown 合集导出）",
      "reason": "BudgetExceeded (1500s): budget of 1500 s exceeded",
      "at": "2027-01-01T08:44:53+08:00"
    },
    {
      "id": "compose-smart-routing-rules-01",
      "title": "写信智能路由规则工坊（按收件域/关键词自动切换发件身份、自动抄送/密送与主题标签）",
      "reason": "BudgetExceeded (1500s): budget of 1500 s exceeded",
      "at": "2027-01-01T08:47:27+08:00"
    },
    {
      "id": "contacts-duplicate-hygiene-studio-01",
      "title": "通讯录重复联系人检测、安全合并与群组重指向工坊",
      "reason": "BudgetExceeded (1500s): budget of 1500 s exceeded",
      "at": "2027-01-01T11:59:43+08:00"
    }
  ],
  "ui_qa_deferred": [],
  "closing_cleanup_queue": [],
  "rounds": [
    {
      "round": 1,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Zero-Hijack Batch #1 quick QA completed (4/4 screenshots PASS, exit_code=0, stray processes clean, temp PLUME_HOME removed): 01_unified_inbox_zh_light.png PASS (exit=0, visual_craf",
      "delivered_total": 4,
      "at": "2027-01-01T03:37:04+08:00"
    },
    {
      "round": 2,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Zero-Hijack Batch #1 quick QA completed (4/4 screenshots PASS, exit_code=0, stray processes clean, temp PLUME_HOME removed): 01_unified_inbox_zh_light.png PASS (exit=0, visual_craf",
      "delivered_total": 6,
      "at": "2027-01-01T03:42:20+08:00"
    },
    {
      "round": 3,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Batch #2 Zero-Hijack 快检全部 4 张截图均通过 `decision-gate --preset ui-qa`（exit_code=0，无 fail/warn，无崩溃/白屏/严重遮挡/错位），且已确认无残留隔离 `PlumeApp` / `plume-daemon` 进程与临时 `PLUME_HOME`：\n- `settings_acco",
      "delivered_total": 9,
      "at": "2027-01-01T04:00:41+08:00"
    },
    {
      "round": 4,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: Batch #3 Zero-Hijack 抽检（4 张代表性截图，全部已通过临时 PLUME_HOME + --demo 隔离抓取并完成进程与目录清理）：1) 01_unified_inbox_zh_light.png (zh-Hans, light, --view unified_inbox): verdict=PASS, exit_code=0, vis",
      "delivered_total": 12,
      "at": "2027-01-01T04:22:50+08:00"
    },
    {
      "round": 5,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: 4/4 截图 decision-gate (ui-qa, gemini-decision-2) 全部 PASS (exit_code=0)，无崩溃/白屏/严重遮挡/文字不可读裁切：\n1) inbox_zh_light.png (--lang zh-Hans --appearance light --view unified_inbox): verdict=P",
      "delivered_total": 15,
      "at": "2027-01-01T04:42:53+08:00"
    },
    {
      "round": 6,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 4/4 截图全部通过 decision-gate ui-qa（exit_code=0，无 fail/warn 项，无崩溃/白屏/严重遮挡），且已确认后台无残留 PlumeApp/plume-daemon 进程与临时目录。明细：1) unified_inbox_zh_light.png: PASS, exit_code=0, visual_craft=3.51",
      "delivered_total": 18,
      "at": "2027-01-01T05:19:13+08:00"
    },
    {
      "round": 7,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 4/4 截图 decision-gate (ui-qa, gemini-decision-2) 全部 PASS（exit_code=0）：1) unified_inbox_zh_light.png: PASS, visual_craft=3.48/4 (3.4776), exit_code=0; 2) privacy_settings_en_dark.png",
      "delivered_total": 21,
      "at": "2027-01-01T05:33:01+08:00"
    },
    {
      "round": 8,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 4/4 screenshots PASSED decision-gate (preset ui-qa, model gemini-decision-2, exit_code=0 on all):\n- zh_light_inbox.png: PASS | visual_craft=3.54 | layout_overlap_or_clip=0.025 | co",
      "delivered_total": 24,
      "at": "2027-01-01T05:56:08+08:00"
    },
    {
      "round": 9,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: Batch #8 Zero-Hijack 视觉快检共抓取 4 张隔离截图（已彻底清理进程与临时 PLUME_HOME），decision-gate (ui-qa) 全部 PASS（exit_code=0）：1) unified_inbox_zh_light.png: PASS, visual_craft=3.49/4, overlap=0.029, cont",
      "delivered_total": 27,
      "at": "2027-01-01T06:14:23+08:00"
    },
    {
      "round": 10,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: 顺手修后复检: 4/4 张 Zero-Hijack 隔离截图全部 PASS（exit_code=0，fail_reasons=[]，warn_reasons=[]）：unified_inbox_zh_light.png (PASS, visual_craft=3.53, exit_code=0)；subscriptions_en_dark.png (PASS",
      "delivered_total": 30,
      "at": "2027-01-01T06:43:40+08:00"
    },
    {
      "round": 11,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: 顺手修后复检: Batch #10 Zero-Hijack ui-qa (gemini-decision-2) — 5/5 PASS (exit_code=0), 0 severe issues, all temp PLUME_HOME/processes cleaned: (1) unified_inbox_zh_light.png: PASS, exit",
      "delivered_total": 33,
      "at": "2027-01-01T07:06:40+08:00"
    },
    {
      "round": 12,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: 顺手修后复检: Batch #10 Zero-Hijack ui-qa (gemini-decision-2) — 5/5 PASS (exit_code=0), 0 severe issues, all temp PLUME_HOME/processes cleaned: (1) unified_inbox_zh_light.png: PASS, exit",
      "delivered_total": 36,
      "at": "2027-01-01T07:11:53+08:00"
    },
    {
      "round": 13,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: 顺手修后复检: Batch #11 Zero-Hijack visual QA (4 isolated --demo captures, all leftover demo processes and temp PLUME_HOME cleaned up):\n1. privacy_zh_light.png (--lang zh-Hans --appearan",
      "delivered_total": 39,
      "at": "2027-01-01T07:38:20+08:00"
    },
    {
      "round": 14,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: All 4 Zero-Hijack background captures passed decision-gate (preset: ui-qa, model: gemini-decision-2, exit_code=0, 0 severe defects, zero leftover PlumeApp/plume-daemon/temp PLUME_H",
      "delivered_total": 42,
      "at": "2027-01-01T08:04:50+08:00"
    },
    {
      "round": 15,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Batch #13 Zero-Hijack 视觉快检（4 张截图，全部后台抓取并已清理临时进程与 PLUME_HOME；ps 检查无残留 PlumeApp/plume-daemon）：1) unified_inbox_zh_light.png — verdict=PASS, exit_code=0, visual_craft=3.48/4 (3.477), ",
      "delivered_total": 45,
      "at": "2027-01-01T08:22:27+08:00"
    },
    {
      "round": 16,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: Batch #14 Zero-Hijack 视觉快检共抓取 4 张隔离截图（已覆盖 zh-Hans/en、light/dark 及 unified_inbox / settings general / accounts / connection），全部通过 decision-gate ui-qa（exit_code=0），无崩溃/白屏/严重遮挡；平均 vis",
      "delivered_total": 48,
      "at": "2027-01-01T09:19:17+08:00"
    },
    {
      "round": 17,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Batch #15 Zero-Hijack QA (4/4 PASS, exit_code=0, no leftover PlumeApp/plume-daemon processes, temp PLUME_HOME cleaned). settings_general_zh_light.png: PASS, exit_code=0, visual_cra",
      "delivered_total": 51,
      "at": "2027-01-01T09:31:48+08:00"
    },
    {
      "round": 18,
      "kind": "round",
      "count": 3,
      "visual_qa": "MINOR: Batch #16 Zero-Hijack 后台视觉快检完成（4 张截图，全部清理隔离进程与临时 PLUME_HOME）：01_unified_inbox_zh_light.png → PASS (exit_code=0, visual_craft=3.54/4.0, 邮件时间线“对比”入口清晰对齐); 02_unified_inbox_en_dark.pn",
      "delivered_total": 54,
      "at": "2027-01-01T09:57:27+08:00"
    },
    {
      "round": 19,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Batch #17 Zero-Hijack QA (4/4 PASS, exit_code=0, zero leftover daemons/temp dirs):\n1. settings_connection_zh_light.png (--lang zh-Hans --appearance light --open-settings connection",
      "delivered_total": 57,
      "at": "2027-01-01T10:21:38+08:00"
    },
    {
      "round": 20,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Batch #17 Zero-Hijack QA (4/4 PASS, exit_code=0, zero leftover daemons/temp dirs):\n1. settings_connection_zh_light.png (--lang zh-Hans --appearance light --open-settings connection",
      "delivered_total": 60,
      "at": "2027-01-01T10:32:46+08:00"
    },
    {
      "round": 21,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Batch #18 Zero-Hijack 4/4 PASS (exit_code=0): 01_zh_light_unified_inbox.png PASS (visual_craft=3.44/4, layout_overlap=0.031, contrast=0.058, dev_jargon=0.007, broken_media=0.008); ",
      "delivered_total": 63,
      "at": "2027-01-01T10:54:57+08:00"
    },
    {
      "round": 22,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: All 4 Zero-Hijack screenshots captured cleanly from /Applications/Plume Mail.app (with isolated temp PLUME_HOME, fully killed & cleaned up; zero leftover QA processes) and scored P",
      "delivered_total": 66,
      "at": "2027-01-01T11:24:08+08:00"
    },
    {
      "round": 23,
      "kind": "round",
      "count": 3,
      "visual_qa": "PASS: Batch #20 Zero-Hijack 快检 4/4 PASS (decision-gate ui-qa, exit_code=0)：inbox_zh_light.png = PASS (exit 0, visual_craft=3.428, layout_overlap_or_clip=0.037, contrast=0.070, broken_med",
      "delivered_total": 69,
      "at": "2027-01-01T11:32:04+08:00"
    },
    {
      "round": 24,
      "kind": "partial",
      "count": 2,
      "visual_qa": "收官前余量补发",
      "delivered_total": 71,
      "at": "2027-01-01T11:59:43+08:00"
    }
  ],
  "cleanup_batches_done": 6,
  "ui_since_last_qa": 0,
  "pending_round_items": [],
  "recent_ui_tickets": []
}
LEDGER_STATE_END -->

## 当前状态
- **演化分支**：`auto-evolve/20270101`
- **基准分支**：`main`
- **启动时间**：`2027-01-01T02:57:37+08:00`
- **最近完成轮次**：`24`
- **已交付项数**：`71`
- **已剥离黑名单项数**：`8`
- **延迟视觉验收队列数**：`0`
- **待收官清零挂账数**：`0`

## 已交付的功能
| # | ID | 标题 | Commit | 门禁 | 耗时 | 说明 |
| --- | --- | --- | --- | --- | --- | --- |
| 1 | `compose-mail-merge-studio-01` | 写信窗个性化群发工坊（CSV/通讯录导入、实时逐人预览与错峰幂等队列） | `cc9e1ac2` | swift-only | 380.4s | Implemented Personalized Mail Merge Studio (compose-mail-merge-studio-01): pure-Swift RFC 4180 CSV/TSV parser, column auto-detection, deduplication, 100-recipient cap, {{var}} / {{var/fallback}} rende |
| 2 | `out-of-office-auto-responder-01` | 按账号假期自动回复工坊（RFC 3834 防循环引擎、定时排程、命中预演与设置面板） | `9816c214` | full+clippy | 623.3s | Implemented the Per-Account Out-of-Office (Vacation Auto-Responder) Engine & Studio end-to-end across Rust (plume-core RFC 3834 loop-prevention engine, plume-store SQLite persistence & cooldown log, p |
| 3 | `meetings-agenda-hub-01` | 跨收件箱会议与日程邀请聚合中心（RSVP、冲突检测与一键入会） | `28ec1741` | swift-only | 752.3s | 完成单票 meetings-agenda-hub-01：实现跨收件箱会议与日程邀请聚合中心（MeetingsAgendaModels/MeetingsAgendaEngine/MeetingsAgendaL10n/MeetingsAgendaHubView/MeetingsAgendaTests），并在 SidebarView+Sections.swift 挂载 MeetingsAgendaSid |
| 4 | `notification-rules-matrix-01` | 通知规则矩阵与锁屏隐私预览（分类/账号/域名过滤 + 实时横幅模拟器） | `2f75a24d` | swift-targeted(6) | 547.5s | 完成通知规则矩阵与锁屏隐私预览（notification-rules-matrix-01）端到端交付：实现确定性规则引擎 NotificationRulesEngine、持久化与 --demo 内存隔离存储 NotificationRulesStore、EN/ZH-Hans 100% 对齐字典 NotificationRulesL10n，接入 NotificationService 与 AppSt |
| 5 | `out-of-office-live-dispatch-01` | 假期自动回复后台实时派发与冷却日志治理（RFC 3834 四协议响应头 + 同步钩子 + 冷却重置） | `d6f7a784` | rust-targeted(plume-cli,plume-core,plume-daemon,plume-gmail,plume-graph,plume-jmap,plume-smtp,plume-store)+clippy+swift-targeted(6) | 929.0s | 已完成单票 `out-of-office-live-dispatch-01`（commit `b781ee0d08a93806dfd774926df64db96e8e835a`，基线 `c4562e067760c35629b227de3bc442a04277c351`），已导出并通过校验隔离 bundle：`/Users/jiabinfeng/.gemini/antigravity/brain/3 |
| 6 | `compose-draft-version-history-01` | 写信窗草稿版本快照与词级 Diff 对比恢复（自动检查点 + 中英混合 LCS 高亮） | `888ef833` | swift-targeted(10) | 951.8s | 完成 compose-draft-version-history-01：实现中英文混合分词与有界 LCS 词级 Diff 引擎（含超长文本前后缀回退）、25条/40组有界快照仓库（连续去重、恢复前自动保存 .beforeRestore 副本、--demo 内存隔离与双语示例）、100% EN/ZH-Hans 键与占位符对齐字典、Atelier 双栏草稿历史与行内 Diff 浮层（540x400，含 |
| 7 | `compose-image-privacy-scrubber-01` | 写信附件图片隐私脱敏（EXIF/GPS 抹除）与智能缩放压缩工坊 | `31f4334e` | swift-targeted(1) | 711.4s | Implemented compose-image-privacy-scrubber-01 end-to-end using pure Apple ImageIO/CoreGraphics/UniformTypeIdentifiers: metadata inspection and deterministic EXIF/GPS/TIFF/IPTC/XMP scrubbing with orien |
| 8 | `attachment-content-search-index-01` | 跨收件箱附件全文内容索引与检索（PDFKit + 文本抽取与高亮片段） | `cb7d9a08` | swift-targeted(10) | 696.7s | Implemented cross-inbox attachment full-text content indexing and search (PDFKit + Foundation text/HTML/RTF extraction, thread-safe JSON index store with isolated --demo seeding, EN/ZH-Hans L10n parit |
| 9 | `contact-groups-compose-expand-01` | 联系人分组与 @group 快捷收件人群组（管理工坊与写信一键展开） | `2d651fdd` | swift-targeted(6) | 911.9s | Delivered contact-groups-compose-expand-01 across models, atomic JSON store with demo isolation, 100% EN/ZH-Hans L10n parity, Contacts Directory Groups CRUD workbench, and Compose `@group` inline auto |
| 10 | `outbox-failed-delivery-recovery-01` | 发件箱异常与失败投递诊断恢复台（RPC 重试/丢弃/恢复草稿 + 错误分类诊断与 --demo 演示） | `ddd1634c` | rust-targeted(plume-daemon,plume-store)+clippy+swift-targeted(5) | 443.6s | Implemented outbox-failed-delivery-recovery-01 across all 14 owned paths: Rust store ops (retry_outbox, discard_outbox, get_outbox_request preserving list_outbox(pending_only) compatibility), daemon R |
| 11 | `reader-table-extractor-csv-01` | 邮件表格数据智能提取与导出工坊（HTML/Markdown 表格识别、排序汇总与 CSV/TSV/Markdown/JSON 导出） | `259ed808` | swift-targeted(1) | 1106.4s | Implemented end-to-end Email Table Extractor & Export Studio (HTML/Markdown table extraction, colspan/rowspan rectangular expansion, layout-table rejection, column type inference, numeric Sum/Avg/Min/ |
| 12 | `smart-rules-sieve-portability-01` | RFC 5228 Sieve 服务端过滤脚本双向工坊（规则编译导出 + Fastmail/Dovecot 导入预览与转换诊断） | `cd4a2cb7` | swift-targeted(7) | 1072.3s | Delivered the pure-Swift RFC 5228 Sieve bidirectional filter compiler & importer studio in Settings -> Rules: SieveRulesEngine (minimal require calculation, control-char/quote/glob escaping, lossy dia |
| 13 | `triage-quick-action-macros-01` | 多步邮件分拣快捷宏工坊与一键批处理执行器 | `0fac15e1` | swift-targeted(1) | 343.7s | Implemented Quick Action Macros Studio & One-Click Multi-Step Triage Runner (triage-quick-action-macros-01): pure-Swift models/engine/L10n with all 12 step kinds, 4 curated starter macros, determinist |
| 14 | `attachment-vision-ocr-index-01` | 本地 Apple Vision OCR 扫描件 PDF 与图片附件全文索引 | `927cc530` | swift-targeted(17) | 925.4s | Implemented on-device Apple Vision OCR for scanned PDFs and raster image attachments (AttachmentVisionOCR, backward-compatible model provenance, AttachmentContentExtractor fallback & toggle, EN/ZH-Han |
| 15 | `privacy-app-lock-biometric-01` | 原生 Touch ID 生物识别应用锁与闲置隐私遮罩 | `9b19190d` | swift-targeted(1) | 449.0s | Completed ticket privacy-app-lock-biometric-01 on isolated branch (commit 8296315b96e8bd158ee123cdd1c4342b3b91f651) and exported verified bundle /Users/jiabinfeng/.gemini/antigravity/brain/34d884af-91 |
| 16 | `notification-service-center-protocol-01` | 抽象 NotificationService 投递协议并补齐 Mock Center 全链路单测 | `fb4a8c32` | swift-targeted(1) | 487.7s | 抽象 NotificationService 通知中心投递协议（DeliveredNotificationSnapshot、NotificationCenterClient、SystemNotificationCenterClient），补充可注入 init(centerClient:isAppBundleProvider:) 并将 dispatchRoute 调整为 internal；同时在 N |
| 17 | `compose-autocomplete-merged-scroll-01` | 合并写信收件人群组与联系人联想浮层为单卡片限高滚动容器 | `ed7c070b` | swift-targeted(1) | 511.3s | Completed compose-autocomplete-merged-scroll-01 via TDD: added ComposeAutocompleteMergedLayout and ComposeAutocompleteMergedPopoverView (single PlumeGlassCard 400pt wide, ScrollViewReader + vertical S |
| 18 | `email-table-multi-row-thead-01` | HTML 表格提取器多行 thead 复合表头合并加固 | `46b19264` | swift-targeted(1) | 437.2s | Implemented multi-row <thead> super-header merging in EmailTableExtractor (row-level inThead tracking, thead rowspan group clamping, lockstep blank-row filtering, vertical " / " header merging with co |
| 19 | `app-lock-shortcut-and-palette-01` | 快捷键速查与命令面板接入应用锁入口（⌃⌘L） | `6fce3462` | swift-targeted(1) | 454.7s | 完成 app-lock-shortcut-and-palette-01：在 AppLockL10n 成对补齐命令面板 EN/ZH-Hans 副标题，在 ShortcutsCatalog 的 ai_global 分组末尾接入 shortcuts.item.lock_app（⌃⌘L，保持 4 分组结构），在 CommandPaletteView+Items.swift 接入 lock-app-now  |
| 20 | `mail-merge-diagnostics-and-html-preview-01` | 写信群发工坊跳过行明细弹层与 HTML 渲染预览切换 | `c9b14533` | swift-targeted(10) | 581.3s | Implemented skipped duplicate row tracking (MailMergeDuplicateRow + MailMergeParseResult.duplicateRows), clickable skipped-row diagnostics popovers for duplicates and invalid rows, Markdown Source/Ren |
| 21 | `settings-cards-wrap-and-detail-bar-polish-01` | 设置卡片描述防截断与阅读器操作栏窄宽单行优化 | `be15ab30` | swift-targeted(1) | 594.1s | 完成 settings-cards-wrap-and-detail-bar-polish-01：1) 将 OutOfOfficeSettingsCard 与 ContactsDirectorySettingsCard 副标题由 .lineLimit(2) 替换为 .fixedSize(horizontal: false, vertical: true) 并为标题副标题 VStack 添加 .lay |
| 22 | `recurring-scheduled-emails-01` | 周期性定时发信引擎与排程工坊（Rust 调度器 + SQLite v13 + 幂等投递 + Studio UI） | `7986ba53` | rust-targeted(plume-core,plume-daemon,plume-store)+clippy+swift-targeted(4) | 431.8s | Completed ticket recurring-scheduled-emails-01 strictly within all 20 owned paths. Implemented zero-dependency Howard Hinnant Gregorian calendar recurring engine in plume-core (all 6 cadences, leap-ye |
| 23 | `compose-deliverability-spam-radar-01` | 写信投递可达性与反垃圾风险雷达（本地启发式评分 + 实时修复建议） | `9809b4e2` | swift-targeted(10) | 825.0s | 已完成 compose-deliverability-spam-radar-01（写信投递可达性与反垃圾风险雷达）：新增纯 Swift 零依赖评分引擎 ComposeDeliverabilityEngine（剥离 RFC 3676 签名与 > 引用块及围栏代码块，检测主题全大写/连续符号/中英双语高频触发词、正文去重触发词密度、短链/裸 IP/Markdown 伪装链接/高危 TLD/链接密度过高 |
| 24 | `reader-related-threads-radar-01` | 阅读器相关会话雷达（本地零 Token TF-IDF/词元相似度 + 一键上下文跳转） | `0b21097b` | swift-targeted(9) | 1220.7s | 已完成单票 reader-related-threads-radar-01（阅读器相关会话雷达）的 TDD 实现、定向单测、文件行数校验、PlumeApp 编译验证，以及隔离 commit（9a4e6c2a7ed36b16979d935fb5bd0832b81dc11e）和 git bundle 导出校验（/Users/jiabinfeng/.gemini/antigravity/brain/34 |
| 25 | `saas-renewal-and-trial-radar-01` | SaaS 订阅续费与免费试用倒计时雷达（Burn Rate + 试用到期与重复订阅预警） | `01ea4fa0` | swift-targeted(1) | 703.6s | Implemented saas-renewal-and-trial-radar-01 end-to-end across PlumeModels, PlumeApp, and PlumeModelsTests: deterministic bilingual SaaS renewal/trial/domain detection, 35-day duplicate subscription fl |
| 26 | `local-archive-eml-mbox-viewer-01` | 原生本地 .eml / .mbox 归档浏览器与安全预览工坊（离线检索、追踪拦截与导出） | `af73ab13` | swift-targeted(1) | 782.8s | 已完成 local-archive-eml-mbox-viewer-01（原生本地 .eml / .mbox 归档浏览器与安全预览工坊）：新增纯 Swift 零依赖解析与隐私净化引擎（LocalArchiveModels / LocalArchiveParser）、EN/ZH-Hans 100% 键对齐本地化表（LocalArchiveL10n）、Connection 设置入口卡片与 920x62 |
| 27 | `cross-inbox-action-items-hub-01` | 跨收件箱行动项与承诺追踪中心（逾期/今日/本周分桶 + Reminders 同步） | `0e73ced8` | swift-targeted(6) | 856.8s | Implemented Cross-Inbox Action Items & Commitments Hub (cross-inbox-action-items-hub-01): added PersistedMessageTaskRecord and EmailActionTaskStore.allPersistedRecords(), built ActionItemsHubEngine (c |
| 28 | `mcp-cli-recurring-and-ooo-ops-01` | MCP 3.5 与 CLI 周期定时发信及假期自动回复控制面（13 个 RPC + 权限分级） | `ebe08114` | rust-targeted(plume-cli)+clippy | 591.2s | 已完成单票 mcp-cli-recurring-and-ooo-ops-01：新增 MCP 3.5 周期定时发信与假期自动回复控制面（crates/plume-cli/src/mcp/scheduling_ops.rs，13 个工具严格按 ReadOnly/Triage/Send 三层权限分级 + 2 个只读资源，经由 automation_ops.rs 链式转发且零改动 tools.rs）与 C |
| 29 | `subscription-digest-issue-studio-01` | 订阅合刊日报工坊（周期聚合、目录杂志排版、一键归档与无追踪导出） | `78e72796` | swift-targeted(7) | 725.0s | 完成单票 subscription-digest-issue-studio-01（订阅合刊日报工坊）：新增 SubscriptionDigestModels、SubscriptionDigestEngine（时间窗聚合与退订过滤、HTML/页脚/追踪参数清洗、中英 320 字/220 词阅读时长、确定性主题归类与关键句提取、Markdown 与严格 XSS 转义浅色纸面 HTML 无追踪导出及双语 |
| 30 | `compose-recipient-timezone-advisor-01` | 写信窗收件人时区与礼貌发送时段雷达（本地时钟胶囊 + 一键工作时段定时） | `6ca6e802` | swift-targeted(1) | 1116.7s | 已完成单票 compose-recipient-timezone-advisor-01（写信窗收件人时区与礼貌发送时段雷达）：新增纯 Swift 模型、确定性时区解析与 72h 礼貌定时求解引擎、支持 --demo 纯内存隔离的 UserDefaults 覆盖存储、EN/ZH-Hans 100% 对称本地化词典、360pt Atelier 紧凑胶囊条与顾问浮层，以及 ComposeWindowVi |
| 31 | `unified-schedule-calendar-hub-01` | 跨收件箱统一日程与承诺日历驾驶舱（会议 / 定时 / 周期 / 稍后 / 跟进） | `e8187f77` | swift-targeted(5) | 1161.2s | 按 TDD 端到端交付跨收件箱统一日程与承诺日历驾驶舱（unified-schedule-calendar-hub-01）：完成 UnifiedScheduleCalendarModels、UnifiedScheduleCalendarEngine（5 类事件聚合去重、6 种周期发信安全展开、日密度分级、周/7×6月历网格、议程分组、plume://message/<id> Markdown 导出 |
| 32 | `attachment-version-diff-studio-01` | 跨邮件附件版本智能配对与对比工坊（PDF / 文本 / CSV 差异高亮） | `9bd7330f` | swift-targeted(1) | 482.1s | Implemented Attachment Version Diff Studio (ticket attachment-version-diff-studio-01) end-to-end in pure Swift within owned_paths: added diff models & demo fixtures (MSA_Contract_v1.pdf -> MSA_Contrac |
| 33 | `compose-confidential-watermark-01` | 写信附件机密水印工坊（PDF 矢量与图片防外泄水印 + 实时预览） | `b77db383` | swift-targeted(1) | 507.3s | Implemented compose-confidential-watermark-01 end-to-end: pure Apple PDFKit/CoreGraphics/CoreText/ImageIO watermark models, vector PDF & raster image engine with rotation & alpha handling, 2-page demo |
| 34 | `tracker-surveillance-radar-studio-01` | 追踪像素网络归因透视与隐私监控排行榜工坊 | `1ffb157e` | swift-targeted(1) | 667.9s | Implemented Tracker Surveillance Radar Studio (tracker-surveillance-radar-studio-01): pure-Swift deterministic vendor attribution engine (70+ domain suffix rules with strict subdomain boundary anti-sp |
| 35 | `bounce-ndr-recovery-radar-01` | 退信与投递失败（DSN / RFC 3464）诊断与联系人卫生雷达 | `cec42a35` | swift-targeted(1) | 808.9s | Implemented bounce-ndr-recovery-radar-01 end-to-end across PlumeModels, PlumeApp views, and PlumeModelsTests: deterministic RFC 3464 & bilingual (EN/ZH-Hans) NDR/bounce parser with strict anti-false-p |
| 36 | `mcp-cli-hygiene-and-outbox-ops-01` | MCP 3.6 与 CLI 邮箱卫生、重复清理、缓存维护及发件箱恢复控制面 | `9dad7156` | rust-targeted(plume-cli)+clippy | 285.1s | Completed mcp-cli-hygiene-and-outbox-ops-01 across all 9 owned paths: added MCP 3.6 module `crates/plume-cli/src/mcp/hygiene_ops.rs` exposing 10 tiered tools (4 ReadOnly, 5 Triage, and `plume_retry_ou |
| 37 | `obsidian-vault-export-studio-01` | 邮件知识库与 Obsidian Markdown 批量导出工坊（YAML 前言、双链 MOC 索引与实时预览） | `e64e36a2` | swift-targeted(1) | 413.7s | Implemented obsidian-vault-export-studio-01: pure-Swift Obsidian Markdown Knowledge Vault compiler (YAML frontmatter escaping, [[Wikilinks]], per-thread/per-message grouping, deterministic safe filena |
| 38 | `rule-hit-audit-log-studio-01` | 智能规则执行命中审计日志与活动台（Rust + SQLite v14 + JSON-RPC + SwiftUI） | `aace4571` | rust-targeted(plume-core,plume-daemon,plume-protocol,plume-store)+clippy+swift-targeted(6) | 575.7s | Implemented rule-hit-audit-log-studio-01 end-to-end across Rust core/protocol/SQLite v14/daemon JSON-RPC + --demo seed data and native SwiftUI Settings -> Rules activity log studio. All 22 owned files |
| 39 | `inbox-credential-leak-radar-01` | 跨收件箱明文凭据与敏感密钥泄漏巡检台（零明文脱敏扫描、指纹轮换台账与报告导出） | `fa54de1d` | swift-targeted(8) | 761.0s | Completed inbox-credential-leak-radar-01 on isolated branch: implemented zero-plaintext CredentialLeakModels, deterministic 6-category CredentialLeakEngine with SHA-256 fingerprinting and false-positi |
| 40 | `signature-contact-harvester-01` | 邮件签名档智能名片提取与通讯录一键补全工坊 | `ab575cc0` | swift-targeted(11) | 1080.3s | 已完成单票 `signature-contact-harvester-01`（邮件签名档智能名片提取与通讯录一键补全工坊）：新增纯本地中英双语签名档解析引擎（引用剥离、防误报兜底、电话去重归一化、职位/公司/微信/社交与地点提取、多消息去重聚合、RFC 6350 .vcf 转义导出、RFC 4180 防公式注入 CSV 导出及 5 张双语 Demo 样本）、线程安全 UserDefaults/`- |
| 41 | `pdf-metadata-scrubber-and-inspector-01` | PDF 附件元数据、隐藏批注与作者痕迹检测脱敏工坊 | `d43ab1d9` | swift-targeted(1) | 1084.8s | 已完成单票 pdf-metadata-scrubber-and-inspector-01（PDF 附件元数据、隐藏批注与作者痕迹检测脱敏工坊）的纯本地 PDFKit + CoreGraphics 端到端交付：1) 新建 PdfPrivacyModels.swift 定义风险等级、8 类元数据字段、批注发现、大纲/表单计数、脱敏策略与结果模型；2) 新建 PdfPrivacyEngine.swift |
| 42 | `service-account-footprint-atlas-01` | 跨收件箱注册服务与邮箱别名资产盘点台 | `0e39cc47` | swift-targeted(7) | 723.5s | Implemented cross-inbox Service & Email Alias Footprint Atlas (service-account-footprint-atlas-01) in pure Swift/SwiftUI across 8 owned files, including deterministic signal detection & marketing fals |
| 43 | `thread-decisions-and-qa-brief-01` | 零 Token 长邮件会话决策、待定问题与承诺全景提取器 | `ca656fbb` | swift-targeted(7) | 535.5s | Completed ticket thread-decisions-and-qa-brief-01: implemented pure-Swift zero-token ThreadBriefModels, ThreadBriefEngine (quote/signature stripping, bilingual Decisions/Questions/Deadlines/Amounts ex |
| 44 | `event-webhook-notifier-studio-01` | 实时出站 Webhook 与多通道告警推送工坊（Slack/Discord/Bark/ntfy/HMAC JSON） | `04c0f459` | swift-targeted(7) | 1109.6s | Implemented ticket event-webhook-notifier-studio-01 (Real-time Outbound Webhook & Multi-Channel Alert Studio for Slack/Discord/Bark/ntfy/HMAC JSON). Built pure Swift models, deterministic SSRF-safe UR |
| 45 | `mcp-cli-rule-audit-and-category-ops-01` | MCP 3.7 与 CLI 规则执行审计日志、预演、模板与分类控制面 | `940c7a07` | rust-targeted(plume-cli)+clippy | 790.8s | Implemented MCP 3.7 and CLI rule audit log, preview, templates, and category control plane in crates/plume-cli without touching tools.rs or commands.rs. Added 4 ReadOnly MCP tools (plume_list_rule_aud |
| 46 | `account-workspace-spaces-01` | 多账户工作空间切换器与情景隔离工坊（Workspace Spaces） | `cebd337f` | swift-targeted(8) | 761.5s | 已完成 account-workspace-spaces-01（多账户工作空间切换器与情景隔离工坊）：新增 WorkspaceSpace 模型/纯引擎/双语表/内存隔离 Demo 存储、侧栏切换条 WorkspaceSpaceSwitcherView、设置卡片 WorkspaceSpaceSettingsCardView 与 720×520 工坊弹窗 WorkspaceSpaceStudioShe |
| 47 | `fts5-index-health-studio-01` | 全栈 SQLite FTS5 搜索索引健康诊断与安全重建工坊 | `6eae64bf` | rust-targeted(plume-core,plume-daemon,plume-protocol,plume-store)+clippy+swift-targeted(4) | 755.5s | 端到端完成 `fts5-index-health-studio-01`（全栈 SQLite FTS5 搜索索引健康诊断与安全重建工坊），仅改动 17 个归属文件，保持 Rust `#![forbid(unsafe_code)]` 与零新增第三方依赖。Rust 侧新增 `plume-core::search_health`、`plume-protocol::search_health`、`plume |
| 48 | `custom-keyboard-shortcuts-studio-01` | 自定义快捷键工坊与键位预设（Plume/Gmail/Superhuman/Vim） | `2f456f12` | swift-targeted(1) | 1153.1s | Implemented Custom Keyboard Shortcuts Studio (custom-keyboard-shortcuts-studio-01) with 4 conflict-free presets (Plume Default, Gmail Classic, Superhuman Flow, Vim Minimal), duplicate and macOS system |
| 49 | `zip-archive-safe-inspector-01` | ZIP 压缩包安全透视与单文件隔离解压工坊 | `f4f9fb71` | swift-targeted(1) | 546.9s | 完成单票 zip-archive-safe-inspector-01：实现纯 Swift 无第三方依赖的 ZIP 中央目录解析器、10 类威胁雷达检测（Zip-Slip/绝对路径/控制符与双向字符/压缩炸弹膨胀比/超大体积/加密条目/危险可执行/双扩展名伪装/嵌套归档/5000 条目截断）、Stored 与 Deflate（Apple Compression 框架流式解压+50MB 上限+CRC- |
| 50 | `compose-quote-disclaimer-cleaner-01` | 写信窗智能引用层级裁剪与免责声明净化器 | `7c01fe6d` | swift-targeted(11) | 581.2s | Implemented compose-quote-disclaimer-cleaner-01 (boundary-safe Smart Quote Trimmer & Disclaimer Cleaner) across PlumeModels and PlumeApp: models, EN/ZH-Hans L10n table with 100% key/placeholder parity |
| 51 | `mcp-cli-account-sync-and-sender-ops-01` | MCP 3.8 账号同步、规则 CRUD、筛选重置与发件人治理控制面 | `b3b7ac97` | rust-targeted(plume-cli)+clippy | 352.9s | Implemented MCP 3.8 account sync, rules CRUD, screener reset, and sender governance control plane in crates/plume-cli/src/mcp/ops_control.rs (7 tools: 1 ReadOnly, 5 Triage, 1 Send; 1 ReadOnly resource |
| 52 | `compose-table-studio-01` | 写信窗表格工坊与电子表格粘贴转换（Compose Table Studio） | `2e715e80` | swift-targeted(1) | 536.9s | 完成 compose-table-studio-01：实现纯 Swift Compose Table Studio 模型、解析与渲染引擎（TSV / RFC 4180 CSV / GFM pipe-Markdown 自动识别与解析、数值列自动右对齐、数值感知排序、统一币种合计行、管道符与 HTML XSS 严格转义、4 套 EN/ZH-Hans 模板与 --demo 样例）、完整 EN/ZH-Ha |
| 53 | `custom-keyboard-shortcuts-routing-01` | 全局自定义快捷键运行时分发接线（Plume/Gmail/Superhuman/Vim 键位预设真生效） | `bd41e32a` | swift-targeted(1) | 463.3s | 完成单票 custom-keyboard-shortcuts-routing-01：新增纯事件匹配引擎 KeyboardShortcutMatcher，将 MainSplitView 的本地键盘监控提取至 MainSplitView+KeyboardShortcuts.swift（MainSplitView.swift 由 739 行缩减至 589 行），并全量接线 KeyboardShortcu |
| 54 | `email-revision-diff-studio-01` | 阅读器跨邮件正文变更对比工坊（Email Revision Diff Studio） | `32fe91c5` | swift-targeted(9) | 1083.8s | Implemented Email Revision Diff Studio (ticket email-revision-diff-studio-01) across PlumeModels, PlumeApp, and PlumeModelsTests: added diff models and demo pair data, pure-Swift HTML fallback + EN/ZH |
| 55 | `sync-activity-log-studio-01` | 全栈多协议同步活动日志与脱敏诊断控制台（Sync Activity Log Studio） | `22334106` | rust-targeted(plume-core,plume-daemon,plume-protocol)+clippy+swift-targeted(3) | 774.9s | 端到端完成 sync-activity-log-studio-01（全栈多协议同步活动日志与脱敏诊断控制台），未修改 DaemonState 字段、SQLite Schema 或 StorageAndSyncHealthView.swift。1) Rust 侧新增 plume-core::sync_activity（模型、limit 钳制、凭据/Bearer/key=value/URL user: |
| 56 | `image-exif-metadata-inspector-01` | 收件图片附件 EXIF / GPS / 设备元数据透视与隐私脱敏工坊 | `0358600a` | swift-targeted(1) | 845.7s | Implemented incoming image EXIF / GPS / device metadata inspector and privacy scrubber (image-exif-metadata-inspector-01) using pure Apple ImageIO and CoreGraphics with EN/ZH-Hans localization, --demo |
| 57 | `ai-custom-prompts-library-01` | 自定义 AI 提示词模板库与一键邮件指令工坊 | `3643c675` | swift-targeted(1) | 894.6s | 已完成 ai-custom-prompts-library-01（自定义 AI 提示词模板库与一键邮件指令工坊）：在 PlumeModels 实现 AiCustomPromptModels/Engine/Store/L10n（含 6 个动态多语内置模板、5 个邮件变量单遍安全替换与截断、置顶/使用次数排序、100 模板/512 KiB/schemaVersion=1 JSON 导入导出校验及 -- |
| 58 | `reader-code-log-inspector-01` | 阅读器代码、JSON、Diff 与报错堆栈智能透视工坊 | `0d637011` | swift-targeted(1) | 910.8s | Implemented the pure-Swift, zero-dependency Reader Code, JSON, Diff & Stack-Trace Inspector (`reader-code-log-inspector-01`), including `CodeInspectorModels`, `CodeInspectorEngine`, `CodeInspectorL10n |
| 59 | `compose-outbound-link-sanitizer-01` | 写信窗出站链接追踪净化器 | `f3d222b2` | swift-targeted(8) | 1297.1s | Implemented compose-outbound-link-sanitizer-01 using TDD: added OutboundLinkSanitizerModels, OutboundLinkSanitizerEngine (reusing MessageLinkInspectorEngine.cleanUrl(_:) directly, handling trailing pu |
| 60 | `mcp-cli-search-health-and-trust-ops-01` | MCP 3.9 FTS5 索引健康诊断、可信发件人与发件人偏好控制面 | `b22377a1` | rust-targeted(plume-cli)+clippy | 400.5s | Implemented MCP 3.9 (`search_trust_ops`) exposing 4 ReadOnly tools (`plume_search_index_health`, `plume_list_trusted_senders`, `plume_list_sender_prefs`, `plume_get_sender_pref`), 4 Triage tools (`plu |
| 61 | `drag-drop-triage-and-labels-01` | 列表邮件原生拖拽分拣至侧边栏文件夹、智能视图与自定义标签（Native Drag-and-Drop Triage） | `65fed09b` | swift-targeted(1) | 560.0s | 完成列表邮件原生拖拽分拣至侧边栏文件夹、智能视图与自定义标签（Native Drag-and-Drop Triage）：新增纯 Swift 模型与校验器（MessageDragDropModels）、EN/ZH-Hans 本地化表（MessageDragDropL10n）、AppStore 拖拽分拣调度（AppStore+DragDropTriage）、胶囊拖拽预览与侧边栏高亮落点修饰器（Side |
| 62 | `label-manager-and-health-studio-01` | 自定义标签管理与整理工坊（Custom Labels Manager & Consolidation Studio） | `025188a9` | rust-targeted(plume-daemon,plume-protocol,plume-store)+clippy+swift-targeted(4) | 636.2s | Implemented label-manager-and-health-studio-01 end-to-end across Rust (protocol, SQLite transactional store ops, daemon RPC dispatch, unit tests) and Swift (models/health engine, EN/ZH-Hans L10n, RPC  |
| 63 | `reply-templates-manager-studio-01` | 回复模板与快捷片段管理工坊（Reply Templates & Snippets Studio） | `6c6b4c4d` | swift-targeted(6) | 835.4s | Implemented Reply Templates & Snippets Studio (`reply-templates-manager-studio-01`) across PlumeModels, PlumeApp, and PlumeModelsTests: added `ReplyTemplatesStudioModels` (categories, sort orders, sho |
| 64 | `attachments-csv-data-explorer-01` | CSV/TSV 附件安全数据透视与公式注入防护工坊 | `e12d35d7` | swift-targeted(1) | 639.2s | Implemented CSV / TSV Safe Data Explorer & Formula Shield (`attachments-csv-data-explorer-01`): pure-Swift RFC 4180 parser with UTF-8 BOM/fallback encoding decoding and `,`/`\t`/`;` auto-detection, OW |
| 65 | `compose-calendar-invite-builder-01` | 写信窗 RFC 5545 日历邀请生成器与 .ics 附件直发工坊 | `a7c5a7ad` | swift-targeted(1) | 722.5s | 完成 compose-calendar-invite-builder-01：实现纯 Swift/SwiftUI RFC 5545 日历邀请生成器、UTF-8 75 字节安全折行与防注入转义、To/Cc 参会人解析去重、双语邮件摘要格式化、--demo 隔离偏好存储、写信窗工具栏挂载与工坊 Sheet UI，并通过 12 项单元测试、swift build 及文件行数检查，已提交并导出验证通过的隔离 |
| 66 | `dynamic-menu-shortcuts-sync-01` | 全局原生菜单栏快捷键与键位预设动态同步 | `4e4dd1f4` | swift-targeted(1) | 1236.9s | 完成 dynamic-menu-shortcuts-sync-01：新增纯 Foundation 的 MenuShortcutResolver（覆盖 23 个菜单动作优先级、仅 Command 组合导出原生快捷键、非 Command 键位显示 (Hint) 后缀、防御性冲突去重与空/无效键安全处理），新增 SwiftUI 辅助扩展 MenuShortcutCommandHelpers.swift， |
| 67 | `reader-image-gallery-lightbox-01` | 阅读器图片附件画廊与全屏灯箱预览工坊（Reader Image Gallery & Lightbox Viewer） | `19581835` | swift-targeted(5) | 1271.2s | 完成单票 reader-image-gallery-lightbox-01：新增纯 Swift/AppKit 阅读器图片画廊模型、引擎与 EN/ZH-Hans 双语表（ReaderImageGalleryModels/Engine/L10n），实现带异步缓存与 --demo 高清预览卡片回退的画廊缩略图条（ReaderImageGalleryStripView）与 920×640 全功能灯箱预览工 |
| 68 | `mcp-sync-and-label-studio-ops-01` | MCP 4.0 同步活动日志与自定义标签整理控制面（Sync Activity & Label Consolidation Control Plane） | `c4f846b1` | rust-targeted(plume-cli)+clippy | 259.7s | 已完成单票 mcp-sync-and-label-studio-ops-01：新增 crates/plume-cli/src/mcp/sync_label_ops.rs 实现 6 个 MCP 4.0 工具（plume_list_sync_activity ReadOnly + plume_clear_sync_activity/plume_upsert_label/plume_delete_lab |
| 69 | `thread-pdf-casefile-export-01` | 整串邮件会话 PDF 案卷导出工坊（Thread PDF Case File Studio） | `82c86dce` | swift-targeted(8) | 942.2s | Implemented Thread PDF Case File Studio (thread-pdf-casefile-export-01): pure-Swift models, deterministic archival HTML5 compilation engine with optional MessageRedactionEngine PII redaction and XSS e |
| 70 | `compose-pdf-encrypt-guard-01` | 写信附件 PDF 密码加密与权限锁定工坊（PDFKit 加密 + 防密码同信外泄护栏） | `e0e47d22` | swift-targeted(1) | 712.9s | Completed compose-pdf-encrypt-guard-01 end-to-end across PlumeModels, AppStore, ComposeAttachmentBudgetBarView, ComposeWindowView+Toolbar, and ComposePdfEncryptTests: implemented zero-dependency PDFKi |
| 71 | `attachment-nested-eml-viewer-01` | 嵌套 .eml（message/rfc822）附件安全透视与内嵌附件提取工坊 | `d90f65e2` | swift-targeted(1) | 1115.5s | 已完成单票 attachment-nested-eml-viewer-01：复用 LocalArchiveParser 打造纯本地嵌套 .eml（message/rfc822）安全透视与内嵌附件提取工坊。新增模型与类型化错误（NestedEmlViewerModels.swift）、安全解析/深度护栏/欺骗与 Punycode 检测/Markdown 摘要/Demo 样本引擎（NestedEmlV |

## CLOSING_CLEANUP_QUEUE（待整理波/收官清零挂账）
（暂无）

## 已剥离黑名单
| ID | 标题 | 原因 | 时间 |
| --- | --- | --- | --- |
| `outbox-draft-fidelity-restore-01` | 发件箱失败消息恢复草稿保真度加固（保留 HTML/回复头与附件防丢） | 增量门禁 (swift-build) 在顺手修复后仍失败: [file-lines] OK: 781 files checked (src<=800, test<=1000, grandfathered=0)    [with-build-lock] waiting on /tmp/plume-build.lock held by: pid=59423 started=2027-01-01T04:46:11+08:00 cwd=/Use | `2027-01-01T04:56:15+08:00` |
| `scheduled-detail-preview-and-card-wrap-01` | 定时发送详情页只读正文预览卡片与账户设置卡片换行修复 | Worker status=blocked 或 bundle 缺失/为空: Implemented all 8 owned files for scheduled-detail-preview-and-card-wrap-01 (ScheduledOutboxPreviewFormatter, EN/ZH-Hans Localizable.strings keys, ScheduledOutboxBodyPreviewCardView, | `2027-01-01T05:07:13+08:00` |
| `graph-ooo-header-fallback-01` | Microsoft Graph 假期自动回复 Auto-Submitted 非 X- 头拒收降级重试加固 | BudgetExceeded (1500s): budget of 1500 s exceeded | `2027-01-01T05:07:56+08:00` |
| `quick-macros-safety-and-locale-01` | 快捷宏 ⌘K 删除二次确认保护与内置宏动态双语切换 | Worker status=blocked 或 bundle 缺失/为空: Implemented quick-macros-safety-and-locale-01 across QuickActionMacroEngine, QuickActionMacroL10n, QuickActionMacrosPopoverView, QuickActionMacrosStudioSheetView, CommandPaletteView, | `2027-01-01T05:08:07+08:00` |
| `contract-clause-risk-radar-01` | 合同与条款风险雷达工坊（本地零 Token 红线条款检测、通知期限提取与谈判回复要点生成） | BudgetExceeded (1500s): budget of 1500 s exceeded | `2027-01-01T08:42:48+08:00` |
| `email-read-later-queue-01` | 邮件「稍后阅读」书签队列与沉浸阅读工坊（阅读时长预算、进度追踪与 Markdown 合集导出） | BudgetExceeded (1500s): budget of 1500 s exceeded | `2027-01-01T08:44:53+08:00` |
| `compose-smart-routing-rules-01` | 写信智能路由规则工坊（按收件域/关键词自动切换发件身份、自动抄送/密送与主题标签） | BudgetExceeded (1500s): budget of 1500 s exceeded | `2027-01-01T08:47:27+08:00` |
| `contacts-duplicate-hygiene-studio-01` | 通讯录重复联系人检测、安全合并与群组重指向工坊 | BudgetExceeded (1500s): budget of 1500 s exceeded | `2027-01-01T11:59:43+08:00` |

## UI_QA_DEFERRED 延迟视觉验收队列
（暂无）

## 轮次验收与视觉评分日志
| 轮次 | 交付数 | 视觉快检 | 累计交付 | 时间 |
| --- | --- | --- | --- | --- |
| R1 | 3 | PASS: Zero-Hijack Batch #1 quick QA completed (4/4 screenshots PASS, exit_code=0, stray processes clean, temp PLUME_HOME removed): 01_unified_inbox_zh_light.png | 4 | `2027-01-01T03:37:04+08:00` |
| R2 | 3 | PASS: Zero-Hijack Batch #1 quick QA completed (4/4 screenshots PASS, exit_code=0, stray processes clean, temp PLUME_HOME removed): 01_unified_inbox_zh_light.png | 6 | `2027-01-01T03:42:20+08:00` |
| R3 | 3 | PASS: Batch #2 Zero-Hijack 快检全部 4 张截图均通过 `decision-gate --preset ui-qa`（exit_code=0，无 fail/warn，无崩溃/白屏/严重遮挡/错位），且已确认无残留隔离 `PlumeApp` / `plume-daemon` 进程与临时 `PLU | 9 | `2027-01-01T04:00:41+08:00` |
| R4 | 3 | MINOR: Batch #3 Zero-Hijack 抽检（4 张代表性截图，全部已通过临时 PLUME_HOME + --demo 隔离抓取并完成进程与目录清理）：1) 01_unified_inbox_zh_light.png (zh-Hans, light, --view unified_inbox): ver | 12 | `2027-01-01T04:22:50+08:00` |
| R5 | 3 | MINOR: 4/4 截图 decision-gate (ui-qa, gemini-decision-2) 全部 PASS (exit_code=0)，无崩溃/白屏/严重遮挡/文字不可读裁切： 1) inbox_zh_light.png (--lang zh-Hans --appearance light --vie | 15 | `2027-01-01T04:42:53+08:00` |
| R6 | 3 | PASS: 4/4 截图全部通过 decision-gate ui-qa（exit_code=0，无 fail/warn 项，无崩溃/白屏/严重遮挡），且已确认后台无残留 PlumeApp/plume-daemon 进程与临时目录。明细：1) unified_inbox_zh_light.png: PASS, exit | 18 | `2027-01-01T05:19:13+08:00` |
| R7 | 3 | PASS: 4/4 截图 decision-gate (ui-qa, gemini-decision-2) 全部 PASS（exit_code=0）：1) unified_inbox_zh_light.png: PASS, visual_craft=3.48/4 (3.4776), exit_code=0; 2) pr | 21 | `2027-01-01T05:33:01+08:00` |
| R8 | 3 | PASS: 4/4 screenshots PASSED decision-gate (preset ui-qa, model gemini-decision-2, exit_code=0 on all): - zh_light_inbox.png: PASS / visual_craft=3.54 / layout_ | 24 | `2027-01-01T05:56:08+08:00` |
| R9 | 3 | MINOR: Batch #8 Zero-Hijack 视觉快检共抓取 4 张隔离截图（已彻底清理进程与临时 PLUME_HOME），decision-gate (ui-qa) 全部 PASS（exit_code=0）：1) unified_inbox_zh_light.png: PASS, visual_craft= | 27 | `2027-01-01T06:14:23+08:00` |
| R10 | 3 | PASS: 顺手修后复检: 4/4 张 Zero-Hijack 隔离截图全部 PASS（exit_code=0，fail_reasons=[]，warn_reasons=[]）：unified_inbox_zh_light.png (PASS, visual_craft=3.53, exit_code=0)；subsc | 30 | `2027-01-01T06:43:40+08:00` |
| R11 | 3 | MINOR: 顺手修后复检: Batch #10 Zero-Hijack ui-qa (gemini-decision-2) — 5/5 PASS (exit_code=0), 0 severe issues, all temp PLUME_HOME/processes cleaned: (1) unified_inb | 33 | `2027-01-01T07:06:40+08:00` |
| R12 | 3 | MINOR: 顺手修后复检: Batch #10 Zero-Hijack ui-qa (gemini-decision-2) — 5/5 PASS (exit_code=0), 0 severe issues, all temp PLUME_HOME/processes cleaned: (1) unified_inb | 36 | `2027-01-01T07:11:53+08:00` |
| R13 | 3 | MINOR: 顺手修后复检: Batch #11 Zero-Hijack visual QA (4 isolated --demo captures, all leftover demo processes and temp PLUME_HOME cleaned up): 1. privacy_zh_light.png | 39 | `2027-01-01T07:38:20+08:00` |
| R14 | 3 | MINOR: All 4 Zero-Hijack background captures passed decision-gate (preset: ui-qa, model: gemini-decision-2, exit_code=0, 0 severe defects, zero leftover PlumeAp | 42 | `2027-01-01T08:04:50+08:00` |
| R15 | 3 | PASS: Batch #13 Zero-Hijack 视觉快检（4 张截图，全部后台抓取并已清理临时进程与 PLUME_HOME；ps 检查无残留 PlumeApp/plume-daemon）：1) unified_inbox_zh_light.png — verdict=PASS, exit_code=0, vis | 45 | `2027-01-01T08:22:27+08:00` |
| R16 | 3 | MINOR: Batch #14 Zero-Hijack 视觉快检共抓取 4 张隔离截图（已覆盖 zh-Hans/en、light/dark 及 unified_inbox / settings general / accounts / connection），全部通过 decision-gate ui-qa（exit | 48 | `2027-01-01T09:19:17+08:00` |
| R17 | 3 | PASS: Batch #15 Zero-Hijack QA (4/4 PASS, exit_code=0, no leftover PlumeApp/plume-daemon processes, temp PLUME_HOME cleaned). settings_general_zh_light.png: PAS | 51 | `2027-01-01T09:31:48+08:00` |
| R18 | 3 | MINOR: Batch #16 Zero-Hijack 后台视觉快检完成（4 张截图，全部清理隔离进程与临时 PLUME_HOME）：01_unified_inbox_zh_light.png → PASS (exit_code=0, visual_craft=3.54/4.0, 邮件时间线“对比”入口清晰对齐);  | 54 | `2027-01-01T09:57:27+08:00` |
| R19 | 3 | PASS: Batch #17 Zero-Hijack QA (4/4 PASS, exit_code=0, zero leftover daemons/temp dirs): 1. settings_connection_zh_light.png (--lang zh-Hans --appearance light  | 57 | `2027-01-01T10:21:38+08:00` |
| R20 | 3 | PASS: Batch #17 Zero-Hijack QA (4/4 PASS, exit_code=0, zero leftover daemons/temp dirs): 1. settings_connection_zh_light.png (--lang zh-Hans --appearance light  | 60 | `2027-01-01T10:32:46+08:00` |
| R21 | 3 | PASS: Batch #18 Zero-Hijack 4/4 PASS (exit_code=0): 01_zh_light_unified_inbox.png PASS (visual_craft=3.44/4, layout_overlap=0.031, contrast=0.058, dev_jargon=0. | 63 | `2027-01-01T10:54:57+08:00` |
| R22 | 3 | PASS: All 4 Zero-Hijack screenshots captured cleanly from /Applications/Plume Mail.app (with isolated temp PLUME_HOME, fully killed & cleaned up; zero leftover  | 66 | `2027-01-01T11:24:08+08:00` |
| R23 | 3 | PASS: Batch #20 Zero-Hijack 快检 4/4 PASS (decision-gate ui-qa, exit_code=0)：inbox_zh_light.png = PASS (exit 0, visual_craft=3.428, layout_overlap_or_clip=0.037,  | 69 | `2027-01-01T11:32:04+08:00` |
| R24 | 2 | 收官前余量补发 | 71 | `2027-01-01T11:59:43+08:00` |
