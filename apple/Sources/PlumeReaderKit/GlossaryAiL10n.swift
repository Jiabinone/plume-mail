import Foundation

/// Complete 100%-symmetric EN / zh-Hans localization strings for the AI Translation
/// Glossary Architect, Mailbox Term Miner, Conflict Auditor & Live Fidelity Sandbox Studio.
public enum GlossaryAiL10n: Sendable {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private static let en: [String: String] = [
        // Header & Portability
        "glossary_ai.btn.architect": "AI Architect",
        "glossary_ai.btn.architect.help": "Open AI Term Miner, Domain Pack Generator & Conflict Auditor",
        "glossary_ai.btn.sandbox": "Live Sandbox",
        "glossary_ai.btn.sandbox.help": "Test active glossary rules side-by-side against baseline translation",
        "glossary_ai.btn.json": "JSON",
        "glossary_ai.btn.json.help": "Import or export glossary rules as JSON",
        "glossary_ai.btn.json.copy": "Copy JSON to Clipboard",
        "glossary_ai.btn.json.export": "Export JSON File…",
        "glossary_ai.btn.json.import": "Import JSON File…",

        // Inline Editing
        "glossary_ai.row.edit": "Edit rule",
        "glossary_ai.row.save": "Save",
        "glossary_ai.row.cancel": "Cancel",
        "glossary_ai.row.preserve": "Keep original",
        "glossary_ai.row.source_placeholder": "Source term",
        "glossary_ai.row.target_placeholder": "Target translation",
        "glossary_ai.row.note_placeholder": "Context note (optional)",

        // Drawer Frame & Tabs
        "glossary_ai.drawer.title": "Glossary AI Architect",
        "glossary_ai.drawer.close": "Close AI Architect",
        "glossary_ai.tab.mine": "Mine Terms",
        "glossary_ai.tab.domain_pack": "Domain Pack",
        "glossary_ai.tab.audit": "Conflict Audit",

        // Scopes & Metadata
        "glossary_ai.scope.label": "Source",
        "glossary_ai.scope.current_email": "Current Email",
        "glossary_ai.scope.recent_mailbox": "Recent Mailbox",
        "glossary_ai.target_lang": "Target",

        // Categories
        "glossary_ai.cat.brand": "Brand",
        "glossary_ai.cat.acronym": "Acronym",
        "glossary_ai.cat.technical": "Technical",
        "glossary_ai.cat.legal_finance": "Legal & Finance",
        "glossary_ai.cat.person_org": "Person / Org",

        // Confidence & Modes
        "glossary_ai.conf.high": "High",
        "glossary_ai.conf.medium": "Medium",
        "glossary_ai.mode.ai": "AI Live",
        "glossary_ai.mode.heuristic": "Local Heuristic",
        "glossary_ai.mode.demo": "Demo Fixture",
        "glossary_ai.mode.cached": "Cached",

        // AI Disabled Banner
        "glossary_ai.disabled.banner": "Cloud AI is off — using local mining & deterministic audits.",
        "glossary_ai.disabled.open_settings": "AI Settings",

        // Term Miner Tab
        "glossary_ai.mine.cta_ai": "Mine with AI",
        "glossary_ai.mine.cta_local": "Mine Locally",
        "glossary_ai.mine.refresh_help": "Re-scan ignoring 12h cache",
        "glossary_ai.mine.empty_title": "Discover Glossary Candidates",
        "glossary_ai.mine.empty_subtitle": "Extract brand names, acronyms, and domain terms from the open email or recent mailbox threads.",
        "glossary_ai.mine.no_context": "Open an email or sync messages to mine real mailbox terminology.",

        // Domain Pack Tab
        "glossary_ai.pack.prompt_label": "Describe your domain, project, or translation pair:",
        "glossary_ai.pack.prompt_placeholder": "e.g. Cross-border SaaS legal & cloud infrastructure EN↔ZH",
        "glossary_ai.pack.presets_label": "Quick Briefs:",
        "glossary_ai.pack.cta": "Generate Pack",
        "glossary_ai.pack.empty_title": "Generate a Domain Glossary Pack",
        "glossary_ai.pack.empty_subtitle": "Describe an industry or pick a quick brief above to generate 8–12 tailored bilingual rules.",

        // Candidate List & Import
        "glossary_ai.candidates.select_all": "Select New",
        "glossary_ai.candidates.clear_sel": "Clear",
        "glossary_ai.candidates.already_added": "In Glossary",
        "glossary_ai.candidates.occurrences": "%dx",
        "glossary_ai.candidates.add_one": "Add",
        "glossary_ai.candidates.import_selected": "Import Selected (%d)",
        "glossary_ai.candidates.keep_badge": "Keep Original",
        "glossary_ai.candidates.map_badge": "Map Target",

        // Conflict Audit Tab
        "glossary_ai.audit.health_label": "Health %d/100",
        "glossary_ai.audit.run_cta": "Run Audit",
        "glossary_ai.audit.ai_enrich": "AI Review",
        "glossary_ai.audit.autofix_all": "Auto-Fix All (%d)",
        "glossary_ai.audit.autofix_one": "Auto-Fix",
        "glossary_ai.audit.clean_title": "Glossary Hygiene Looks Clean",
        "glossary_ai.audit.clean_subtitle": "No duplicate sources, substring masking risks, or blank target mappings detected.",
        "glossary_ai.audit.empty_entries": "Add at least one glossary rule to run conflict and hygiene checks.",
        "glossary_ai.sev.critical": "Critical",
        "glossary_ai.sev.warning": "Warning",
        "glossary_ai.sev.info": "Info",
        "glossary_ai.issue.duplicate_source": "Duplicate Source",
        "glossary_ai.issue.substring_masking": "Substring Masking",
        "glossary_ai.issue.empty_target": "Missing Target",
        "glossary_ai.issue.generic_stopword": "Generic Stopword",
        "glossary_ai.issue.inconsistent_case": "Inconsistent Case",
        "glossary_ai.issue.literal_drift": "Literal Drift Risk",

        // Live Fidelity Sandbox Sheet
        "glossary_ai.sandbox.title": "Glossary Live Fidelity Sandbox",
        "glossary_ai.sandbox.subtitle": "Compare live translation with your active glossary against an unconstrained baseline.",
        "glossary_ai.sandbox.active_rules": "%d active rules",
        "glossary_ai.sandbox.sample_label": "Sample Text",
        "glossary_ai.sandbox.sample_placeholder": "Paste an email excerpt containing your glossary terms to test preservation…",
        "glossary_ai.sandbox.load_email": "Load Active Email",
        "glossary_ai.sandbox.run": "Run Side-by-Side Test",
        "glossary_ai.sandbox.running": "Translating…",
        "glossary_ai.sandbox.with_glossary": "With Active Glossary",
        "glossary_ai.sandbox.baseline": "Baseline (No Glossary)",
        "glossary_ai.sandbox.guard_title": "Term Preservation Guard",
        "glossary_ai.sandbox.guard_ratio": "%1$d/%2$d preserved",
        "glossary_ai.sandbox.guard_matched": "Matched",
        "glossary_ai.sandbox.guard_missing": "Missing",
        "glossary_ai.sandbox.guard_none": "No enabled glossary terms appeared in the sample text.",
        "glossary_ai.sandbox.copy_glossary": "Copy Glossary Output",
        "glossary_ai.sandbox.copied": "Copied glossary translation",
        "glossary_ai.sandbox.empty_prompt": "Click Run Side-by-Side Test to verify how the model respects your glossary rules.",
        "glossary_ai.sandbox.ai_off_hint": "Enable AI in Settings to run live side-by-side comparisons (or preview in Demo mode).",
        "glossary_ai.sandbox.close": "Done",

        // Feedback & Errors
        "glossary_ai.feedback.imported_count": "Imported %d glossary rules",
        "glossary_ai.feedback.updated_rule": "Updated rule \"%@\"",
        "glossary_ai.feedback.autofixed": "Applied %d safe glossary fixes",
        "glossary_ai.feedback.json_copied": "Copied %d glossary rules as JSON",
        "glossary_ai.feedback.json_exported": "Exported %d rules to %@",
        "glossary_ai.feedback.json_imported": "Imported %1$d new and updated %2$d rules",
        "glossary_ai.error.json_invalid": "Invalid glossary JSON file or empty rules array.",
        "glossary_ai.error.io_failed": "File operation failed: %@",
        "glossary_ai.error.no_sample": "Enter sample text or load the current email before running the sandbox.",
    ]

    private static let zhHans: [String: String] = [
        // Header & Portability
        "glossary_ai.btn.architect": "AI 词库架构师",
        "glossary_ai.btn.architect.help": "打开 AI 术语挖掘、领域词包生成与冲突体检抽屉",
        "glossary_ai.btn.sandbox": "保真试验台",
        "glossary_ai.btn.sandbox.help": "对比「启用词库」与「无词库基线」的实时翻译保真度",
        "glossary_ai.btn.json": "JSON 导入导出",
        "glossary_ai.btn.json.help": "将术语词库导入或导出为 JSON",
        "glossary_ai.btn.json.copy": "复制 JSON 到剪贴板",
        "glossary_ai.btn.json.export": "导出 JSON 文件…",
        "glossary_ai.btn.json.import": "导入 JSON 文件…",

        // Inline Editing
        "glossary_ai.row.edit": "编辑规则",
        "glossary_ai.row.save": "保存",
        "glossary_ai.row.cancel": "取消",
        "glossary_ai.row.preserve": "保留原文",
        "glossary_ai.row.source_placeholder": "原文术语",
        "glossary_ai.row.target_placeholder": "指定译文",
        "glossary_ai.row.note_placeholder": "语境备注（可选）",

        // Drawer Frame & Tabs
        "glossary_ai.drawer.title": "术语库 AI 架构师",
        "glossary_ai.drawer.close": "关闭 AI 架构师",
        "glossary_ai.tab.mine": "邮件挖词",
        "glossary_ai.tab.domain_pack": "领域词包",
        "glossary_ai.tab.audit": "冲突体检",

        // Scopes & Metadata
        "glossary_ai.scope.label": "范围",
        "glossary_ai.scope.current_email": "当前邮件",
        "glossary_ai.scope.recent_mailbox": "近期邮箱",
        "glossary_ai.target_lang": "目标语",

        // Categories
        "glossary_ai.cat.brand": "品牌产品",
        "glossary_ai.cat.acronym": "专业缩写",
        "glossary_ai.cat.technical": "技术词条",
        "glossary_ai.cat.legal_finance": "法务财务",
        "glossary_ai.cat.person_org": "人名机构",

        // Confidence & Modes
        "glossary_ai.conf.high": "高置信",
        "glossary_ai.conf.medium": "中置信",
        "glossary_ai.mode.ai": "AI 实时",
        "glossary_ai.mode.heuristic": "本地启发式",
        "glossary_ai.mode.demo": "演示数据",
        "glossary_ai.mode.cached": "缓存命中",

        // AI Disabled Banner
        "glossary_ai.disabled.banner": "云端 AI 未开启 — 已自动切换为本地挖词与规则体检。",
        "glossary_ai.disabled.open_settings": "AI 设置",

        // Term Miner Tab
        "glossary_ai.mine.cta_ai": "AI 智能挖词",
        "glossary_ai.mine.cta_local": "本地提取术语",
        "glossary_ai.mine.refresh_help": "忽略 12 小时缓存重新扫描",
        "glossary_ai.mine.empty_title": "从邮箱自动挖掘术语",
        "glossary_ai.mine.empty_subtitle": "从当前邮件或近期往来线程中提取品牌词、缩写与核心行业术语。",
        "glossary_ai.mine.no_context": "请先打开一封邮件或同步收件箱，再提取真实语料术语。",

        // Domain Pack Tab
        "glossary_ai.pack.prompt_label": "描述你的行业场景、项目或双语语对：",
        "glossary_ai.pack.prompt_placeholder": "例如：跨境 SaaS 法务合规与云原生架构 英↔中",
        "glossary_ai.pack.presets_label": "快捷领域：",
        "glossary_ai.pack.cta": "生成词包",
        "glossary_ai.pack.empty_title": "一句话生成领域术语包",
        "glossary_ai.pack.empty_subtitle": "输入行业描述或点击上方快捷场景，即可生成 8–12 条高价值双语术语规则。",

        // Candidate List & Import
        "glossary_ai.candidates.select_all": "全选新词",
        "glossary_ai.candidates.clear_sel": "清空选择",
        "glossary_ai.candidates.already_added": "已在词库",
        "glossary_ai.candidates.occurrences": "%d次",
        "glossary_ai.candidates.add_one": "添加",
        "glossary_ai.candidates.import_selected": "导入所选 (%d)",
        "glossary_ai.candidates.keep_badge": "保留原文",
        "glossary_ai.candidates.map_badge": "强制译法",

        // Conflict Audit Tab
        "glossary_ai.audit.health_label": "健康度 %d/100",
        "glossary_ai.audit.run_cta": "立即体检",
        "glossary_ai.audit.ai_enrich": "AI 深度复核",
        "glossary_ai.audit.autofix_all": "一键修复 (%d)",
        "glossary_ai.audit.autofix_one": "一键修复",
        "glossary_ai.audit.clean_title": "术语库规则健康无冲突",
        "glossary_ai.audit.clean_subtitle": "未发现重复词条、子串遮蔽风险或空译文配置。",
        "glossary_ai.audit.empty_entries": "请先添加至少 1 条术语规则再运行冲突体检。",
        "glossary_ai.sev.critical": "严重",
        "glossary_ai.sev.warning": "警告",
        "glossary_ai.sev.info": "提示",
        "glossary_ai.issue.duplicate_source": "重复原词",
        "glossary_ai.issue.substring_masking": "子串前缀遮蔽",
        "glossary_ai.issue.empty_target": "缺少指定译文",
        "glossary_ai.issue.generic_stopword": "泛化停用词",
        "glossary_ai.issue.inconsistent_case": "大小写不一致",
        "glossary_ai.issue.literal_drift": "生硬直译风险",

        // Live Fidelity Sandbox Sheet
        "glossary_ai.sandbox.title": "双语术语保真试验台",
        "glossary_ai.sandbox.subtitle": "将「启用术语词库」与「无词库基线译文」同屏对比，实时检验术语命中率。",
        "glossary_ai.sandbox.active_rules": "已启用 %d 条规则",
        "glossary_ai.sandbox.sample_label": "测试文本",
        "glossary_ai.sandbox.sample_placeholder": "粘贴包含词库术语的邮件片段，验证翻译保真效果…",
        "glossary_ai.sandbox.load_email": "载入当前邮件",
        "glossary_ai.sandbox.run": "运行同屏对比测试",
        "glossary_ai.sandbox.running": "正在对照翻译…",
        "glossary_ai.sandbox.with_glossary": "启用词库译文",
        "glossary_ai.sandbox.baseline": "无词库基线译文",
        "glossary_ai.sandbox.guard_title": "术语保真守卫",
        "glossary_ai.sandbox.guard_ratio": "命中 %1$d/%2$d",
        "glossary_ai.sandbox.guard_matched": "已遵循",
        "glossary_ai.sandbox.guard_missing": "未命中",
        "glossary_ai.sandbox.guard_none": "测试文本中未出现当前已启用的词库术语。",
        "glossary_ai.sandbox.copy_glossary": "复制词库译文",
        "glossary_ai.sandbox.copied": "已复制词库约束译文",
        "glossary_ai.sandbox.empty_prompt": "点击「运行同屏对比测试」，验证 AI 模型是否正确遵守您的术语规则。",
        "glossary_ai.sandbox.ai_off_hint": "请在「设置 → AI」开启 AI 后运行实测对比（或使用演示模式预览）。",
        "glossary_ai.sandbox.close": "完成",

        // Feedback & Errors
        "glossary_ai.feedback.imported_count": "已导入 %d 条术语规则",
        "glossary_ai.feedback.updated_rule": "已更新术语「%@」",
        "glossary_ai.feedback.autofixed": "已自动修复 %d 项规则问题",
        "glossary_ai.feedback.json_copied": "已复制 %d 条术语规则的 JSON",
        "glossary_ai.feedback.json_exported": "已导出 %d 条规则至 %@",
        "glossary_ai.feedback.json_imported": "已导入 %1$d 条新规则，更新 %2$d 条",
        "glossary_ai.error.json_invalid": "JSON 格式无效或未包含有效术语条目。",
        "glossary_ai.error.io_failed": "文件读写失败：%@",
        "glossary_ai.error.no_sample": "请先输入测试文本或载入当前邮件片段。",
    ]
}
