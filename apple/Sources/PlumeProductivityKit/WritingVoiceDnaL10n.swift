import Foundation

/// Symmetric English and Simplified Chinese localization table for the
/// Personal Bilingual Writing Voice & Style DNA Studio.
package enum WritingVoiceDnaL10n: Sendable {
    package static let enTable: [String: String] = [
        // Settings Card
        "card.title": "Personal Bilingual Writing Voice & Style DNA",
        "card.footer": "Shapes AI replies and drafts using your authentic tone, anti-cliché rules, and per-language personas. Stored locally in Application Support; --demo stays in memory.",
        "card.description": "Extract your real writing voice from Sent emails, block robotic AI clichés, and verify cross-language drafts with live back-translation.",
        "card.toggle": "Apply My Writing Voice DNA to AI Drafts",
        "card.badge.active": "Active",
        "card.badge.paused": "Paused",
        "card.badge.demo": "Demo Voice",
        "card.pill.direct": "Direct %1$lld%%",
        "card.pill.concise": "Concise %1$lld%%",
        "card.pill.warmth": "Warmth %1$lld%%",
        "card.pill.cliches": "%1$lld Clichés Blocked",
        "card.pill.personas": "%1$lld Language Personas",
        "card.action.open_studio": "Open Style DNA Studio",
        "card.action.copy_directive": "Copy Style Directive",
        "card.toast.copied_directive": "Copied reusable Writing Voice directive",

        // Studio Sheet Header & Tabs
        "studio.title": "Writing Voice & Style DNA Studio",
        "studio.subtitle": "Codify your bilingual writing habits, block AI slop, and test cross-language calibration",
        "studio.done": "Done",
        "studio.tab.dna": "Voice DNA",
        "studio.tab.personas": "Language Personas",
        "studio.tab.sandbox": "Live Voice Sandbox",
        "studio.footer.directive_copied": "Copied Style Directive to clipboard",
        "studio.footer.demo_hint": "Demo mode active — edits remain in memory",
        "studio.footer.saved_hint": "Saved locally in Application Support",
        "studio.footer.samples_count": "Learned from %1$lld sent messages",

        // Tab 1: Voice DNA & Sent-Mail Miner
        "dna.miner.title": "Sent-Mail Voice Miner",
        "dna.miner.subtitle": "Analyze up to 12 recent Sent emails to distill your real sentence cadence, greetings, and anti-cliché habits.",
        "dna.miner.extract_btn": "Extract My Voice from Sent Mail",
        "dna.miner.extracting": "Extracting Voice DNA…",
        "dna.miner.reset_btn": "Reset Default",
        "dna.miner.extracted_ok": "Updated voice DNA from %1$lld sent email samples",
        "dna.miner.reset_ok": "Restored default bilingual executive voice profile",

        "dna.identity.section": "Voice Identity",
        "dna.identity.name": "Profile Name",
        "dna.identity.name_placeholder": "e.g., Executive Bilingual Architect",
        "dna.identity.summary": "Voice Summary",
        "dna.identity.summary_placeholder": "Concise description of how you sound across languages…",

        "dna.traits.section": "4-Axis Tone DNA",
        "dna.trait.directness": "Directness",
        "dna.trait.directness_hint": "Bottom-line first vs. diplomatic buildup",
        "dna.trait.warmth": "Warmth",
        "dna.trait.warmth_hint": "Conversational empathy vs. strictly transactional",
        "dna.trait.conciseness": "Conciseness",
        "dna.trait.conciseness_hint": "Tight word budget vs. detailed elaboration",
        "dna.trait.formality": "Formality",
        "dna.trait.formality_hint": "Executive/honorific register vs. relaxed peer",

        "dna.habits.section": "Openings, Closings & Structural Habits",
        "dna.habits.openings": "Preferred Openings",
        "dna.habits.closings": "Preferred Closings",
        "dna.habits.structural": "Structural Habits",
        "dna.habits.add_opening_ph": "Add opening (e.g., Quick update:)",
        "dna.habits.add_closing_ph": "Add closing (e.g., Best,)",
        "dna.habits.add_habit_ph": "Add structural rule…",
        "dna.habits.add_btn": "Add",

        "dna.cliches.section": "Banned AI Clichés & Anti-Slop Blocklist",
        "dna.cliches.subtitle": "Phrases the AI must never emit, paired with your preferred natural replacement.",
        "dna.cliches.phrase_ph": "Banned phrase (e.g., delve, kindly revert)",
        "dna.cliches.replace_ph": "Preferred alternative…",
        "dna.cliches.lang_all": "All",
        "dna.cliches.add_btn": "Block Phrase",
        "dna.cliches.instead_of": "Use instead:",

        // Tab 2: Cross-Language Personas
        "personas.banner.title": "Per-Language Cultural & Register Matrix",
        "personas.banner.subtitle": "Keep your core voice consistent while adapting honorifics, greetings, and cultural norms per language.",
        "personas.field.register": "Target Register",
        "personas.field.register_ph": "e.g., Crisp executive peer",
        "personas.field.greeting": "Preferred Greeting",
        "personas.field.greeting_ph": "e.g., Hi <Name>,",
        "personas.field.closing": "Preferred Sign-Off",
        "personas.field.closing_ph": "e.g., Best,",
        "personas.field.cultural_rule": "Cultural Calibration Rule",
        "personas.field.cultural_rule_ph": "Describe etiquette, hedging, or structural shifts for this language…",
        "personas.preview.title": "Compiled Prompt Snippet for This Language",

        // Tab 3: Live Voice Sandbox
        "sandbox.presets.label": "Quick Presets:",
        "sandbox.target_lang": "Target Language",
        "sandbox.input.label": "Draft or Robotic AI Email to Calibrate",
        "sandbox.input.placeholder": "Paste rough notes or a stiff AI-generated draft to rewrite in your personal voice…",
        "sandbox.run_btn": "Calibrate in My Voice",
        "sandbox.running": "Calibrating Voice…",
        "sandbox.result.match_score": "%1$lld%% Voice Match",
        "sandbox.result.badge_demo": "Demo Synthesis",
        "sandbox.result.badge_ai": "Live AI",
        "sandbox.result.copy_output": "Copy Output",
        "sandbox.result.copied_output": "Copied calibrated draft",
        "sandbox.result.open_compose": "Open in Compose",
        "sandbox.result.opened_compose": "Opened calibrated draft in Compose",
        "sandbox.result.cliches_stripped": "Clichés Eliminated",
        "sandbox.result.no_cliches_found": "No banned clichés detected in source",
        "sandbox.result.signals_applied": "Style Signals Applied",
        "sandbox.result.output_pane": "Voice-Matched Email",
        "sandbox.result.back_pane": "Back-Translation Verification",
        "sandbox.result.subject_label": "Subject:",
        "sandbox.empty.title": "Test your Writing Voice DNA live",
        "sandbox.empty.subtitle": "Choose a preset or paste any rough draft above, pick a target language, and verify tone + back-translation side by side.",

        // Errors
        "error.empty_draft": "Enter a draft or choose a preset before calibrating.",
        "error.no_samples": "No Sent emails available. Connect an account or use Demo mode.",
        "error.ai_disabled": "AI Assistant is disabled. Enable AI in Settings -> AI or run in Demo mode.",
        "error.malformed_payload": "AI returned an unexpected format. Try calibrating again.",
    ]

    package static let zhHansTable: [String: String] = [
        // Settings Card
        "card.title": "个人双语写作声纹与风格基因",
        "card.footer": "基于您的真实用词习惯、AI 套话黑名单与多语种人格校准 AI 回复和草稿。本地保存于 Application Support；--demo 模式仅保留在内存中。",
        "card.description": "从已发邮件自动提炼您的真实写作声纹，屏蔽“AI 味”陈词滥调，并在多语种沙盒中通过实时回译验证零语义漂移。",
        "card.toggle": "在 AI 草稿与回复中应用我的写作声纹",
        "card.badge.active": "已启用",
        "card.badge.paused": "已暂停",
        "card.badge.demo": "演示声纹",
        "card.pill.direct": "直截了当 %1$lld%%",
        "card.pill.concise": "精炼度 %1$lld%%",
        "card.pill.warmth": "亲和度 %1$lld%%",
        "card.pill.cliches": "已屏蔽 %1$lld 条套话",
        "card.pill.personas": "%1$lld 套语种人格",
        "card.action.open_studio": "打开风格基因工作室",
        "card.action.copy_directive": "复制风格指令",
        "card.toast.copied_directive": "已复制可复用的写作声纹指令",

        // Studio Sheet Header & Tabs
        "studio.title": "写作声纹与风格基因工作室",
        "studio.subtitle": "沉淀双语写作习惯、屏蔽 AI 陈词滥调，并实时验证跨文化语气校准",
        "studio.done": "完成",
        "studio.tab.dna": "声纹基因",
        "studio.tab.personas": "跨语种人格",
        "studio.tab.sandbox": "实时校准沙盒",
        "studio.footer.directive_copied": "已复制风格指令到剪贴板",
        "studio.footer.demo_hint": "当前为演示模式 — 修改仅保留在内存中",
        "studio.footer.saved_hint": "已本地保存至 Application Support",
        "studio.footer.samples_count": "已基于 %1$lld 封已发邮件提炼",

        // Tab 1: Voice DNA & Sent-Mail Miner
        "dna.miner.title": "已发邮件声纹挖掘器",
        "dna.miner.subtitle": "分析最近最多 12 封已发邮件，自动提炼您的真实句式节奏、开场收尾与反套话习惯。",
        "dna.miner.extract_btn": "从已发邮件提炼我的声纹",
        "dna.miner.extracting": "正在提炼声纹基因…",
        "dna.miner.reset_btn": "恢复默认",
        "dna.miner.extracted_ok": "已基于 %1$lld 封已发邮件更新声纹基因",
        "dna.miner.reset_ok": "已恢复默认双语高管声纹档案",

        "dna.identity.section": "声纹身份档案",
        "dna.identity.name": "档案名称",
        "dna.identity.name_placeholder": "例如：双语高管精炼风格",
        "dna.identity.summary": "风格摘要",
        "dna.identity.summary_placeholder": "简述您在跨语种邮件中的表达气质…",

        "dna.traits.section": "四维语气基因",
        "dna.trait.directness": "直接程度",
        "dna.trait.directness_hint": "结论先行 vs. 委婉铺垫",
        "dna.trait.warmth": "亲和温度",
        "dna.trait.warmth_hint": "共情克制 vs. 纯事务客观",
        "dna.trait.conciseness": "精炼程度",
        "dna.trait.conciseness_hint": "严格控字 vs. 详尽展开",
        "dna.trait.formality": "正式程度",
        "dna.trait.formality_hint": "商务敬语 vs. 同侪松弛感",

        "dna.habits.section": "高频开场、落款与结构习惯",
        "dna.habits.openings": "常用开场白",
        "dna.habits.closings": "常用落款",
        "dna.habits.structural": "结构与排版习惯",
        "dna.habits.add_opening_ph": "添加开场白（如：您好 <Name>：）",
        "dna.habits.add_closing_ph": "添加落款（如：顺祝商祺，）",
        "dna.habits.add_habit_ph": "添加结构习惯规则…",
        "dna.habits.add_btn": "添加",

        "dna.cliches.section": "禁用 AI 套话与陈词黑名单",
        "dna.cliches.subtitle": "强制 AI 绝不输出的模板化套话，并附上您的自然替代表达。",
        "dna.cliches.phrase_ph": "输入禁用词句（如：敬启者、delve）",
        "dna.cliches.replace_ph": "建议替代表达…",
        "dna.cliches.lang_all": "通用",
        "dna.cliches.add_btn": "加入黑名单",
        "dna.cliches.instead_of": "替换为：",

        // Tab 2: Cross-Language Personas
        "personas.banner.title": "多语种文化与语域校准矩阵",
        "personas.banner.subtitle": "保持核心写作声纹一致的同时，按目标语种自动适配敬语、寒暄与商务礼仪。",
        "personas.field.register": "目标语域定位",
        "personas.field.register_ph": "例如：专业对等的商务高管",
        "personas.field.greeting": "首选开场称呼",
        "personas.field.greeting_ph": "例如：Hi <Name>,",
        "personas.field.closing": "首选落款署名",
        "personas.field.closing_ph": "例如：Best,",
        "personas.field.cultural_rule": "跨文化礼仪与表达规则",
        "personas.field.cultural_rule_ph": "描述该语种的敬语边界、缓冲句式或结构习惯…",
        "personas.preview.title": "该语种编译后的风格指令片段",

        // Tab 3: Live Voice Sandbox
        "sandbox.presets.label": "快速示例：",
        "sandbox.target_lang": "目标输出语言",
        "sandbox.input.label": "待校准的草稿或僵硬 AI 邮件",
        "sandbox.input.placeholder": "粘贴随手草稿或充满套话的 AI 邮件，一键改写为您的真实声纹…",
        "sandbox.run_btn": "按我的声纹校准",
        "sandbox.running": "正在校准声纹…",
        "sandbox.result.match_score": "声纹契合度 %1$lld%%",
        "sandbox.result.badge_demo": "演示合成",
        "sandbox.result.badge_ai": "实时 AI",
        "sandbox.result.copy_output": "复制译文草稿",
        "sandbox.result.copied_output": "已复制校准后的邮件草稿",
        "sandbox.result.open_compose": "发送到写信窗口",
        "sandbox.result.opened_compose": "已将校准草稿填入写信窗口",
        "sandbox.result.cliches_stripped": "已剔除的 AI 套话",
        "sandbox.result.no_cliches_found": "原文未命中禁用套话",
        "sandbox.result.signals_applied": "已应用声纹特征",
        "sandbox.result.output_pane": "声纹校准输出",
        "sandbox.result.back_pane": "母语回译零漂移核验",
        "sandbox.result.subject_label": "主题：",
        "sandbox.empty.title": "实时测试您的双语写作声纹",
        "sandbox.empty.subtitle": "选择上方预设示例或粘贴草稿，选定目标语言后即可并排查看声纹输出与母语回译。",

        // Errors
        "error.empty_draft": "请先输入草稿或选择一个预设示例。",
        "error.no_samples": "未找到可用已发邮件样本，请连接邮箱或使用演示模式。",
        "error.ai_disabled": "AI 助手当前未启用，请在设置 -> AI 中开启，或切换演示模式。",
        "error.malformed_payload": "AI 返回格式异常，请重新点击校准。",
    ]

    package static func resolvedLocaleCode(from localeCode: String) -> String {
        let normalized = localeCode
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
            .lowercased()
        if normalized == "zh"
            || normalized.hasPrefix("zh-hans")
            || normalized.hasPrefix("zh-cn")
            || normalized.hasPrefix("zh-sg")
        {
            return "zh-Hans"
        }
        return "en"
    }

    package static func string(_ key: String, localeCode: String) -> String {
        let resolved = resolvedLocaleCode(from: localeCode)
        let table = resolved == "zh-Hans" ? zhHansTable : enTable
        return table[key] ?? enTable[key] ?? key
    }

    package static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: resolvedLocaleCode(from: localeCode)), arguments: arguments)
    }
}
