import Foundation

/// Symmetric EN / ZH-Hans localization dictionary for the Attachments Hub
/// AI Batch Bilingual Translator & Cross-Document Glossary Pack Studio.
package enum AttachmentBilingualPackL10n: Sendable {
    package static func resolvedLocaleCode(from localeCode: String) -> String {
        localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
    }

    package static func string(_ key: String, localeCode: String) -> String {
        let isZh = resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let table = isZh ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    package static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        String(
            format: string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    package static let enTable: [String: String] = [
        // Hub Entry & Sheet Header
        "bpack.hub.open_button": "Batch Bilingual Pack",
        "bpack.hub.open_help": "Translate multiple attachments with cross-document glossary locking, Fact-Guard checks, and unified Markdown/HTML export",
        "bpack.studio.title": "AI Batch Bilingual Pack & Glossary Studio",
        "bpack.studio.subtitle": "Lock recurring terms across foreign attachments, run batch translation with Fact-Guard, and export a parallel dossier.",
        "bpack.studio.close": "Close",
        "bpack.studio.selected_pill": "%lld Selected",
        "bpack.studio.glossary_pill": "%lld Glossary Locks",
        "bpack.studio.glossary_none": "No Glossary Locks",
        "bpack.studio.live_badge": "Live AI",
        "bpack.studio.demo_badge": "Demo Pack",
        "bpack.studio.local_badge": "AI Off",
        "bpack.studio.ai_off_notice": "Live AI is disabled — enable AI in Settings to run real-time batch translation, or switch to Demo mode for offline showcase.",
        "bpack.studio.privacy_local_only_notice": "Local-Only translation privacy guard is enabled while the configured AI endpoint is remote. Switch to a local endpoint or allow cloud AI in Settings.",
        "bpack.studio.demo_notice": "Demo mode active — multilingual contracts, quotes, compliance addenda, and delivery schedules run with deterministic bilingual packs.",
        "bpack.studio.open_settings": "AI Settings…",

        // Controls & Footer Actions
        "bpack.controls.target_language": "Target Language",
        "bpack.controls.tone": "Register",
        "bpack.controls.run_batch": "Translate Selected (%lld)",
        "bpack.controls.running_batch": "Translating…",
        "bpack.controls.stop_batch": "Stop Batch",
        "bpack.controls.rescan_terms": "Rescan Terms",
        "bpack.controls.copy_summary": "Copy Bilingual Brief",
        "bpack.controls.export_md": "Export Markdown…",
        "bpack.controls.export_html": "Export HTML…",
        "bpack.controls.send_to_compose": "Hand Off to Compose",

        // Multi-Select Picker & Presets
        "bpack.picker.heading": "1. Select Attachments for Batch Translation",
        "bpack.picker.subtitle": "Choose foreign quotes, contracts, specs, and annexes to translate together.",
        "bpack.picker.select_all": "Select All",
        "bpack.picker.clear_all": "Clear",
        "bpack.picker.indexed_badge": "Indexed",
        "bpack.picker.metadata_badge": "Metadata",
        "bpack.picker.empty": "No attachments available in the current view.",
        "bpack.picker.load_demo": "Load Multilingual Demo Pack",
        "bpack.preset.all_foreign": "All Foreign",
        "bpack.preset.docs_and_pdfs": "Docs & PDFs",
        "bpack.preset.latest_five": "Latest 5",

        // Cross-Document Shared Term Pre-Scan
        "bpack.glossary.heading": "2. Cross-Document Shared Term Pre-Scan",
        "bpack.glossary.subtitle": "Recurring acronyms and clauses discovered across your selected files. Lock terms to enforce uniform translations.",
        "bpack.glossary.empty": "Select at least 1 attachment (or 2+ for cross-file mining) to inspect recurring terminology.",
        "bpack.glossary.occurrences": "%lld× hits",
        "bpack.glossary.docs_count": "%lld files",
        "bpack.glossary.lock_button": "Lock to Glossary",
        "bpack.glossary.locked_badge": "Locked",
        "bpack.glossary.target_placeholder": "Target translation (blank = keep original)",
        "bpack.glossary.preserve_tag": "Keep Original",
        "bpack.glossary.consistency_score": "Terminology Consistency %lld%%",

        // Batch Progress Strip
        "bpack.progress.translating": "Translating %@…",
        "bpack.progress.completed": "Batch completed — %1$lld / %2$lld attachments translated",
        "bpack.progress.cancelled": "Batch stopped — %1$lld / %2$lld attachments preserved",
        "bpack.progress.counter": "%1$lld / %2$lld",

        // Parallel Translation Viewer
        "bpack.viewer.heading": "3. Parallel Bilingual Dossier & Fact-Guard",
        "bpack.viewer.summary_heading": "Executive Summary",
        "bpack.viewer.original_col": "Original Source",
        "bpack.viewer.translated_col": "Target Translation",
        "bpack.viewer.glossary_hits": "Glossary Applied",
        "bpack.viewer.fact_guard_pass": "Fact-Guard %1$lld/%2$lld OK",
        "bpack.viewer.fact_guard_warn": "Fact-Guard Missing: %@",
        "bpack.viewer.fact_guard_none": "Fact-Guard: No Numeric Tokens",
        "bpack.viewer.jump_to_hub": "Jump to Attachment in Hub",
        "bpack.viewer.latency_ms": "%lld ms",
        "bpack.viewer.demo_tag": "Demo",
        "bpack.viewer.live_tag": "AI",
        "bpack.viewer.segment_label": "Segment %lld",
        "bpack.viewer.empty_state_title": "Ready for Cross-Document Batch Translation",
        "bpack.viewer.empty_state_subtitle": "Review the recurring shared terms above, lock any key translations into your Glossary, and click Translate Selected.",

        // Errors, Toasts & Export
        "bpack.error.prefix": "Batch AI error: %@",
        "bpack.error.batch_partial": "Skipped or failed %lld file(s): %@",
        "bpack.toast.term_locked": "Locked \"%@\" into Translation Glossary.",
        "bpack.toast.summary_copied": "Copied unified bilingual summary pack to clipboard.",
        "bpack.toast.exported_md": "Exported unified bilingual Markdown dossier.",
        "bpack.toast.exported_html": "Exported print-ready parallel HTML dossier.",
        "bpack.toast.selected_in_hub": "Jumped to attachment in Attachments Hub.",
        "bpack.toast.compose_ready": "Opened Compose with unified bilingual summary pack.",
        "bpack.export.title": "Unified Parallel Bilingual Attachment Dossier",
        "bpack.export.generated": "Generated",
        "bpack.export.shared_terms": "Cross-Document Locked Glossary Terms",
        "bpack.export.documents": "Translated Documents",
        "bpack.export.summary": "Executive Summary",
        "bpack.export.original": "Original",
        "bpack.export.translated": "Translation",
        "bpack.export.fact_guard": "Fact-Guard",
        "bpack.export.compose_subject": "Bilingual Review Pack (%lld Attachments)",
    ]

    package static let zhHansTable: [String: String] = [
        // Hub Entry & Sheet Header
        "bpack.hub.open_button": "AI 双语批译包",
        "bpack.hub.open_help": "多附件批量双语翻译：支持跨文档术语预扫描锁词、Fact-Guard 事实核验与 Markdown/HTML 并排导出",
        "bpack.studio.title": "附件中心 · AI 多文件双语批译与统一术语包工作室",
        "bpack.studio.subtitle": "批译前跨文档预扫描并锁定统一术语，逐份校验数字/日期/单号，一键导出双语对照汇编。",
        "bpack.studio.close": "关闭",
        "bpack.studio.selected_pill": "已选 %lld 份",
        "bpack.studio.glossary_pill": "已启用 %lld 条术语锁",
        "bpack.studio.glossary_none": "未启用术语锁",
        "bpack.studio.live_badge": "实时 AI",
        "bpack.studio.demo_badge": "演示包",
        "bpack.studio.local_badge": "AI 未开启",
        "bpack.studio.ai_off_notice": "实时 AI 未开启 —— 请在设置中启用 AI 以执行真实多文件批译，或在演示模式下体验离线双语批译包。",
        "bpack.studio.privacy_local_only_notice": "已开启「仅本地翻译」隐私保护，且当前 AI 接口为远程云端。请切换至本地端点或在设置中放行云端 AI。",
        "bpack.studio.demo_notice": "当前处于演示模式 —— 已载入日文报价、英文主协议、德文合规附录与中文排期表，可直接体验锁词与双语汇编导出。",
        "bpack.studio.open_settings": "前往 AI 设置…",

        // Controls & Footer Actions
        "bpack.controls.target_language": "目标语种",
        "bpack.controls.tone": "译文语体",
        "bpack.controls.run_batch": "批量双语翻译 (%lld)",
        "bpack.controls.running_batch": "批量翻译中…",
        "bpack.controls.stop_batch": "停止批译",
        "bpack.controls.rescan_terms": "重新扫描术语",
        "bpack.controls.copy_summary": "复制双语摘要包",
        "bpack.controls.export_md": "导出 Markdown…",
        "bpack.controls.export_html": "导出 HTML…",
        "bpack.controls.send_to_compose": "转入写信",

        // Multi-Select Picker & Presets
        "bpack.picker.heading": "1. 勾选待批译附件",
        "bpack.picker.subtitle": "支持一键筛选外文附件、文档/PDF 或最近 5 份，组合打包翻译。",
        "bpack.picker.select_all": "全选",
        "bpack.picker.clear_all": "清空",
        "bpack.picker.indexed_badge": "已索引正文",
        "bpack.picker.metadata_badge": "仅元数据",
        "bpack.picker.empty": "当前附件视图暂无可选文件。",
        "bpack.picker.load_demo": "载入多语种演示附件包",
        "bpack.preset.all_foreign": "全部外文",
        "bpack.preset.docs_and_pdfs": "文档与 PDF",
        "bpack.preset.latest_five": "最近 5 份",

        // Cross-Document Shared Term Pre-Scan
        "bpack.glossary.heading": "2. 跨文档共享术语预扫描",
        "bpack.glossary.subtitle": "自动挖掘所选附件中的高频缩写、专有名词与商务条款，点击即可一键锁定至全局术语表。",
        "bpack.glossary.empty": "请至少勾选 1 份附件（勾选 2 份以上可触发跨文件共享术语挖掘）。",
        "bpack.glossary.occurrences": "出现 %lld 次",
        "bpack.glossary.docs_count": "跨 %lld 份文档",
        "bpack.glossary.lock_button": "锁定到术语表",
        "bpack.glossary.locked_badge": "已锁定",
        "bpack.glossary.target_placeholder": "目标译法（留空则保留原文）",
        "bpack.glossary.preserve_tag": "保留原文",
        "bpack.glossary.consistency_score": "跨文档术语一致率 %lld%%",

        // Batch Progress Strip
        "bpack.progress.translating": "正在翻译 %@…",
        "bpack.progress.completed": "批译完成 —— 已输出 %1$lld / %2$lld 份双语文档",
        "bpack.progress.cancelled": "已手动中止 —— 已保留 %1$lld / %2$lld 份译文结果",
        "bpack.progress.counter": "%1$lld / %2$lld",

        // Parallel Translation Viewer
        "bpack.viewer.heading": "3. 双语并排对照与 Fact-Guard 事实核验",
        "bpack.viewer.summary_heading": "执行摘要",
        "bpack.viewer.original_col": "原文段落",
        "bpack.viewer.translated_col": "对照译文",
        "bpack.viewer.glossary_hits": "命中锁定术语",
        "bpack.viewer.fact_guard_pass": "Fact-Guard 事实核验 %1$lld/%2$lld 通过",
        "bpack.viewer.fact_guard_warn": "Fact-Guard 预警缺失：%@",
        "bpack.viewer.fact_guard_none": "Fact-Guard：无数字编号字段",
        "bpack.viewer.jump_to_hub": "在附件中心定位该文件",
        "bpack.viewer.latency_ms": "%lld ms",
        "bpack.viewer.demo_tag": "演示",
        "bpack.viewer.live_tag": "AI",
        "bpack.viewer.segment_label": "第 %lld 段",
        "bpack.viewer.empty_state_title": "准备开始多文件双语批译",
        "bpack.viewer.empty_state_subtitle": "先在上方检查跨文档共享术语并锁定统一译法，随后点击「批量双语翻译」。",

        // Errors, Toasts & Export
        "bpack.error.prefix": "批译 AI 异常：%@",
        "bpack.error.batch_partial": "有 %lld 份附件跳过或失败：%@",
        "bpack.toast.term_locked": "已将术语「%@」锁定至翻译术语表。",
        "bpack.toast.summary_copied": "已复制多文件双语摘要包至剪贴板。",
        "bpack.toast.exported_md": "已导出统一双语对照 Markdown 汇编。",
        "bpack.toast.exported_html": "已导出可打印双语对照 HTML 汇编。",
        "bpack.toast.selected_in_hub": "已在附件中心定位并选中目标附件。",
        "bpack.toast.compose_ready": "已将双语摘要包带入写信窗口。",
        "bpack.export.title": "附件中心 · 统一双语对照汇编档案",
        "bpack.export.generated": "生成时间",
        "bpack.export.shared_terms": "跨文档锁定术语表",
        "bpack.export.documents": "批译文档明细",
        "bpack.export.summary": "执行摘要",
        "bpack.export.original": "原文",
        "bpack.export.translated": "译文",
        "bpack.export.fact_guard": "Fact-Guard 核验",
        "bpack.export.compose_subject": "多附件双语核对简报（共 %lld 份）",
    ]
}
