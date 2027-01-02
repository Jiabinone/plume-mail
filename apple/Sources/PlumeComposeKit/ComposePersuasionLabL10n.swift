import Foundation
import PlumeModels

/// 100% symmetric EN / ZH-Hans localization table (`persuasion.*`) for the
/// Compose AI Cross-Language Persuasion, Reader-Persona Simulator & Objection-Preemption Lab.
package enum ComposePersuasionLabL10n: Sendable {
    package static let enTable: [String: String] = [
        // Personas
        "persuasion.persona.busy_executive.title": "Busy VP / Exec",
        "persuasion.persona.busy_executive.sub": "10s mobile skim · BLUF & ROI",
        "persuasion.persona.procurement_legal.title": "Procurement / Legal",
        "persuasion.persona.procurement_legal.sub": "SLA, caps & compliance",
        "persuasion.persona.east_asian_enterprise.title": "JP / KR Enterprise",
        "persuasion.persona.east_asian_enterprise.sub": "Ringi consensus & keigo",
        "persuasion.persona.dach_direct_buyer.title": "DACH / EU Buyer",
        "persuasion.persona.dach_direct_buyer.sub": "Factual precision & Sie",
        "persuasion.persona.engineering_lead.title": "Engineering Lead",
        "persuasion.persona.engineering_lead.sub": "Architecture, SLA & rollback",

        // Target Language
        "persuasion.lang.auto": "Auto (Match Draft)",
        "persuasion.lang.picker_label": "Target:",

        // Severity & Likelihood
        "persuasion.severity.high": "High Risk",
        "persuasion.severity.medium": "Medium",
        "persuasion.severity.low": "Low",
        "persuasion.likelihood.high": "High Reply Likelihood",
        "persuasion.likelihood.medium": "Medium Reply Likelihood",
        "persuasion.likelihood.low": "Low Reply Likelihood",

        // Local Pre-Scan Labels
        "persuasion.local.ask.empty": "Empty Draft",
        "persuasion.local.ask.upfront": "Upfront (Top 35%)",
        "persuasion.local.ask.buried": "Buried Late",
        "persuasion.local.ask.missing": "No Clear Ask",
        "persuasion.local.metric.skim_fmt": "~%llds skim",
        "persuasion.local.metric.words_fmt": "%lld words",
        "persuasion.local.metric.ask_fmt": "Ask: %@",
        "persuasion.local.metric.evidence_fmt": "%lld proof signals",
        "persuasion.local.metric.hedge_clean": "Crisp tone (0 hedges)",
        "persuasion.local.metric.hedge_fmt": "%lld weak hedges",
        "persuasion.local.metric.lang_fmt": "Draft: %@",

        // Trigger Button
        "persuasion.trigger.cta": "Persuasion Lab",
        "persuasion.trigger.cta_warn": "Persuasion Lab · Ask!",
        "persuasion.trigger.help": "Simulate how an overseas recipient will react in 10 seconds and preempt objections",

        // Sheet Header & Badges
        "persuasion.sheet.title": "Cross-Language Persuasion & Objection Lab",
        "persuasion.sheet.subtitle": "Simulate your recipient's 10-second cultural reaction, preempt hidden objections, and verify back-translation before sending.",
        "persuasion.sheet.close": "Close",
        "persuasion.badge.demo": "Demo Simulator",
        "persuasion.badge.local_ai_fmt": "Local AI · %@",
        "persuasion.badge.cloud_ai_fmt": "Cloud AI · %@",
        "persuasion.badge.offline": "Offline Simulator",
        "persuasion.badge.glossary_fmt": "Glossary (%lld)",
        "persuasion.badge.latency_fmt": "%lld ms",

        // Status Banners
        "persuasion.banner.privacy_title": "Cloud AI Blocked by Local-Only Privacy",
        "persuasion.banner.privacy_subtitle": "Running deterministic cultural simulator locally. Switch to a local endpoint or allow cloud AI in Settings → AI.",
        "persuasion.banner.disabled_title": "AI Provider Not Enabled",
        "persuasion.banner.disabled_subtitle": "Enable an AI provider in Settings → AI for live persona simulation; deterministic cultural simulator preview remains available.",
        "persuasion.banner.open_settings": "AI Settings",
        "persuasion.banner.error_fmt": "Simulation failed: %@",
        "persuasion.banner.applied_clauses": "Inserted selected preemption clauses (signature preserved). Undo available below.",
        "persuasion.banner.applied_full": "Applied strengthened draft & subject (signature preserved). Undo available below.",
        "persuasion.banner.undone": "Restored exact pre-apply subject and draft body.",

        // Controls & Empty / Loading States
        "persuasion.controls.persona_label": "Simulate Recipient Persona & Cultural Lens",
        "persuasion.controls.simulate": "Simulate Reader",
        "persuasion.controls.simulating": "Simulating…",
        "persuasion.controls.load_sample": "Load Sample Pitch",
        "persuasion.empty.title": "Test How Your Email Lands Across Cultures",
        "persuasion.empty.subtitle": "Write a draft in the compose editor (or load a realistic sample pitch), pick your recipient's role, and uncover hidden objections before you hit Send.",
        "persuasion.empty.cta_simulate": "Run Persona Simulation",
        "persuasion.loading.title": "Simulating recipient's 10-second skim & cultural objections…",

        // Verdict Card
        "persuasion.verdict.title": "Simulated 10-Second First Impression",
        "persuasion.verdict.score_fmt": "%lld/100",
        "persuasion.verdict.score_label": "Persuasion Readiness",
        "persuasion.verdict.monologue_label": "Recipient's Inner Monologue",
        "persuasion.verdict.ask_label": "Ask Clarity Diagnosis",

        // Objections Section
        "persuasion.objections.title": "Top Predicted Objections & Preemption Clauses",
        "persuasion.objections.selected_fmt": "%lld/%lld selected",
        "persuasion.objections.select_all": "Select All",
        "persuasion.objections.clear_all": "Clear",
        "persuasion.objections.thought_label": "Silent Pushback:",
        "persuasion.objections.cause_label": "Cultural / Role Root Cause:",
        "persuasion.objections.clause_target_label": "Preemption Clause (Target Language)",
        "persuasion.objections.clause_back_label": "Native Back-Translation",
        "persuasion.objections.include_toggle": "Include Clause",
        "persuasion.objections.copy_clause": "Copy Clause",
        "persuasion.objections.copied": "Copied",

        // Strengthened Draft Card
        "persuasion.upgraded.title": "Strengthened Draft + Back-Translation Verification",
        "persuasion.upgraded.layout_side": "Side-by-Side",
        "persuasion.upgraded.layout_stacked": "Stacked",
        "persuasion.upgraded.subject_label": "Upgraded Subject:",
        "persuasion.upgraded.target_col": "Strengthened Target-Language Draft",
        "persuasion.upgraded.back_col": "Native Back-Translation (Verify Intent)",
        "persuasion.upgraded.copy_draft": "Copy Draft",

        // Footer Actions
        "persuasion.footer.signature_hint": "Preserves trailing signature automatically.",
        "persuasion.footer.undo": "Undo Last Apply",
        "persuasion.footer.insert_clauses_fmt": "Insert Selected Clauses (%lld)",
        "persuasion.footer.apply_full": "Apply Strengthened Draft",
    ]

    package static let zhHansTable: [String: String] = [
        // Personas
        "persuasion.persona.busy_executive.title": "忙碌高管 / VP",
        "persuasion.persona.busy_executive.sub": "10秒移动端扫读 · BLUF与ROI",
        "persuasion.persona.procurement_legal.title": "采购 / 法务审批",
        "persuasion.persona.procurement_legal.sub": "SLA、责任上限与合规",
        "persuasion.persona.east_asian_enterprise.title": "日韩大企业干系人",
        "persuasion.persona.east_asian_enterprise.sub": "禀议共识、敬语与颜面顾全",
        "persuasion.persona.dach_direct_buyer.title": "德语区 / 欧洲买方",
        "persuasion.persona.dach_direct_buyer.sub": "事实精度、Sie敬称与TCO",
        "persuasion.persona.engineering_lead.title": "技术 / 研发负责人",
        "persuasion.persona.engineering_lead.sub": "架构、SLA与回滚预案",

        // Target Language
        "persuasion.lang.auto": "自动（匹配草稿）",
        "persuasion.lang.picker_label": "目标语：",

        // Severity & Likelihood
        "persuasion.severity.high": "高风险异议",
        "persuasion.severity.medium": "中风险",
        "persuasion.severity.low": "低风险",
        "persuasion.likelihood.high": "高回复意愿",
        "persuasion.likelihood.medium": "中等回复意愿",
        "persuasion.likelihood.low": "低回复意愿",

        // Local Pre-Scan Labels
        "persuasion.local.ask.empty": "空草稿",
        "persuasion.local.ask.upfront": "前置清晰（前35%）",
        "persuasion.local.ask.buried": "诉求埋藏偏后",
        "persuasion.local.ask.missing": "缺少明确诉求",
        "persuasion.local.metric.skim_fmt": "约 %lld 秒扫读",
        "persuasion.local.metric.words_fmt": "%lld 词",
        "persuasion.local.metric.ask_fmt": "诉求：%@",
        "persuasion.local.metric.evidence_fmt": "%lld 处硬核证据",
        "persuasion.local.metric.hedge_clean": "表达干练（0 弱化词）",
        "persuasion.local.metric.hedge_fmt": "%lld 处弱化/客套词",
        "persuasion.local.metric.lang_fmt": "草稿语种：%@",

        // Trigger Button
        "persuasion.trigger.cta": "说服力预演",
        "persuasion.trigger.cta_warn": "说服力预演 · 诉求靠后",
        "persuasion.trigger.help": "模拟海外收件人前10秒心理反应，提前预判并化解跨文化异议",

        // Sheet Header & Badges
        "persuasion.sheet.title": "写信跨文化说服力与异议预判实验室",
        "persuasion.sheet.subtitle": "模拟收件人前 10 秒真实心理反应，前置插入反异议条款，并用母语回译逐字核验后再发送。",
        "persuasion.sheet.close": "关闭",
        "persuasion.badge.demo": "演示模拟模式",
        "persuasion.badge.local_ai_fmt": "本地 AI · %@",
        "persuasion.badge.cloud_ai_fmt": "云端 AI · %@",
        "persuasion.badge.offline": "离线预演",
        "persuasion.badge.glossary_fmt": "术语锁定 (%lld)",
        "persuasion.badge.latency_fmt": "%lld ms",

        // Status Banners
        "persuasion.banner.privacy_title": "仅本地隐私策略已拦截云端 AI",
        "persuasion.banner.privacy_subtitle": "当前使用本地确定性跨文化预演引擎。可在「设置 → AI」切换本地端点或允许云端 AI。",
        "persuasion.banner.disabled_title": "尚未启用 AI 提供方",
        "persuasion.banner.disabled_subtitle": "在「设置 → AI」配置模型即可启用实时 Responses API 模拟；当前仍可使用确定性跨文化预演。",
        "persuasion.banner.open_settings": "AI 设置",
        "persuasion.banner.error_fmt": "模拟失败：%@",
        "persuasion.banner.applied_clauses": "已将勾选的反异议条款并入正文（签名已无损保留），可随时点击下方撤销。",
        "persuasion.banner.applied_full": "已应用强化版主题与正文（签名已无损保留），可随时点击下方撤销。",
        "persuasion.banner.undone": "已无损还原至应用前的主题与正文内容。",

        // Controls & Empty / Loading States
        "persuasion.controls.persona_label": "选择模拟收件人画像与文化视角",
        "persuasion.controls.simulate": "开始角色预演",
        "persuasion.controls.simulating": "预演推敲中…",
        "persuasion.controls.load_sample": "载入演示草稿",
        "persuasion.empty.title": "在发送前预演收件人的跨文化第一反应",
        "persuasion.empty.subtitle": "在写信窗口输入草稿（或一键载入演示邮件），选择对方角色，提前发现容易被拒或被冷处理的隐性异议。",
        "persuasion.empty.cta_simulate": "立即运行角色预演",
        "persuasion.loading.title": "正在推演收件人前 10 秒心理活动与跨文化异议…",

        // Verdict Card
        "persuasion.verdict.title": "收件人前 10 秒模拟第一印象",
        "persuasion.verdict.score_fmt": "%lld/100",
        "persuasion.verdict.score_label": "跨文化说服力就绪度",
        "persuasion.verdict.monologue_label": "收件人内心独白",
        "persuasion.verdict.ask_label": "核心诉求清晰度诊断",

        // Objections Section
        "persuasion.objections.title": "Top 3 预判异议与前置化解条款",
        "persuasion.objections.selected_fmt": "已勾选 %lld/%lld 条",
        "persuasion.objections.select_all": "全选",
        "persuasion.objections.clear_all": "清空",
        "persuasion.objections.thought_label": "对方潜在质疑：",
        "persuasion.objections.cause_label": "文化与角色根因：",
        "persuasion.objections.clause_target_label": "前置化解条款（目标外语）",
        "persuasion.objections.clause_back_label": "母语回译核验",
        "persuasion.objections.include_toggle": "勾选并入",
        "persuasion.objections.copy_clause": "复制条款",
        "persuasion.objections.copied": "已复制",

        // Strengthened Draft Card
        "persuasion.upgraded.title": "强化版全文 + 母语回译核验",
        "persuasion.upgraded.layout_side": "双栏对照",
        "persuasion.upgraded.layout_stacked": "上下对比",
        "persuasion.upgraded.subject_label": "优化后主题：",
        "persuasion.upgraded.target_col": "强化版目标语言正文",
        "persuasion.upgraded.back_col": "母语回译核验（确认语义精准）",
        "persuasion.upgraded.copy_draft": "复制强化全文",

        // Footer Actions
        "persuasion.footer.signature_hint": "将自动无损保留末尾签名。",
        "persuasion.footer.undo": "撤销上次应用",
        "persuasion.footer.insert_clauses_fmt": "插入勾选条款 (%lld)",
        "persuasion.footer.apply_full": "应用强化版全文",
    ]

    package static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        if let en = enTable[key] {
            return en
        }
        return key
    }

    package static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
