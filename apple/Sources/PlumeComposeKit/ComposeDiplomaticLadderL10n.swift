import Foundation
import PlumeModels

/// 100% symmetric EN / ZH-Hans localization catalog for the Compose Cross-Cultural Diplomatic Tone Ladder Studio.
public enum ComposeDiplomaticLadderL10n: Sendable {
    public static let enTable: [String: String] = [
        // Toolbar button
        "diplomatic.toolbar.label": "Tone Ladder",
        "diplomatic.toolbar.help": "Cross-Cultural Diplomatic Tone Ladder & Negotiation Bilingual Studio",
        "diplomatic.toolbar.accessibility": "Open Cross-Cultural Diplomatic Tone Ladder Studio",
        "diplomatic.toolbar.risk_badge_fmt": "%lld Risk",

        // Sheet header & badges
        "diplomatic.sheet.title": "Diplomatic Tone Ladder Studio",
        "diplomatic.sheet.subtitle": "Detect cultural landmines and calibrate 4 firmness rungs with native back-translation & Fact-Guard",
        "diplomatic.sheet.done": "Done",
        "diplomatic.badge.live_local_fmt": "Local AI · %@",
        "diplomatic.badge.live_cloud_fmt": "Cloud AI · %@",
        "diplomatic.badge.demo": "Demo Mode",
        "diplomatic.badge.ai_off": "AI Disabled",
        "diplomatic.badge.glossary_locked_fmt": "%lld Terms Locked",
        "diplomatic.badge.glossary_none": "No Glossary Locks",

        // Scenarios
        "diplomatic.scenario.polite_decline.title": "Polite Decline",
        "diplomatic.scenario.polite_decline.subtitle": "Say no graciously while preserving long-term goodwill",
        "diplomatic.scenario.scope_price_pushback.title": "Scope / Price Pushback",
        "diplomatic.scenario.scope_price_pushback.subtitle": "Counter pricing or out-of-scope asks with commercial clarity",
        "diplomatic.scenario.deadline_extension.title": "Deadline Extension",
        "diplomatic.scenario.deadline_extension.subtitle": "Request extra buffer proactively without eroding trust",
        "diplomatic.scenario.overdue_chase.title": "Overdue Follow-Up",
        "diplomatic.scenario.overdue_chase.subtitle": "Nudge overdue deliverables or invoices without sounding hostile",
        "diplomatic.scenario.accountable_apology.title": "Accountable Apology",
        "diplomatic.scenario.accountable_apology.subtitle": "Own an issue cleanly with concrete remediation steps",
        "diplomatic.scenario.firm_boundary.title": "Firm Boundary",
        "diplomatic.scenario.firm_boundary.subtitle": "Enforce contract, compliance, or SLA limits professionally",

        // Cultural profiles
        "diplomatic.profile.en_us.title": "English · US Direct-Warm",
        "diplomatic.profile.en_us.hallmark": "Solution-oriented clarity, upbeat respect, explicit next steps",
        "diplomatic.profile.en_uk.title": "English · UK Diplomatic",
        "diplomatic.profile.en_uk.hallmark": "Understated hedging ('I'm afraid', 'would it be possible'), tactful reserve",
        "diplomatic.profile.ja_keigo.title": "日本語 · Business Keigo",
        "diplomatic.profile.ja_keigo.hallmark": "Cushion phrases (恐れ入りますが), Kenjougo/Sonkeigo & face-saving indirectness",
        "diplomatic.profile.de_sie.title": "Deutsch · Formal Sie",
        "diplomatic.profile.de_sie.hallmark": "Consistent 'Sie' register, factual precision (Sachlichkeit) & clear terms",
        "diplomatic.profile.fr_soutenu.title": "Français · Soutenu",
        "diplomatic.profile.fr_soutenu.hallmark": "Formal 'Vous', conditional politeness & classic epistolary closings",
        "diplomatic.profile.ko_honorific.title": "한국어 · Business Honorific",
        "diplomatic.profile.ko_honorific.hallmark": "Formal 합쇼체 honorifics, respectful deference (죄송하지만/부탁드립니다)",
        "diplomatic.profile.zh_hans.title": "简体中文 · 高情商职场",
        "diplomatic.profile.zh_hans.hallmark": "委婉缓冲敬辞（承蒙/实在抱歉/烦请协调），兼顾面子与底线",

        // 4 Rungs
        "diplomatic.rung.1.title": "Warm & Cushioning",
        "diplomatic.rung.1.subtitle": "Max relationship warmth & face-saving softening",
        "diplomatic.rung.2.title": "Balanced Diplomatic",
        "diplomatic.rung.2.subtitle": "Clear stance with culturally native tact",
        "diplomatic.rung.3.title": "Firm & Principled",
        "diplomatic.rung.3.subtitle": "Unambiguous terms & steady boundary",
        "diplomatic.rung.4.title": "Formal Escalation",
        "diplomatic.rung.4.subtitle": "Contract/SLA record ready for CC'd leadership",
        "diplomatic.rung.recommended_tag": "Recommended",

        // Controls
        "diplomatic.controls.scenario": "Negotiation Scenario",
        "diplomatic.controls.profile": "Cultural Etiquette Profile",
        "diplomatic.controls.intent_label": "Guardrail / Negotiation Constraint (Optional)",
        "diplomatic.controls.intent_placeholder": "e.g. Hold 15% cap, propose Q3 phased rollout, preserve relationship",
        "diplomatic.controls.presets": "Sample Scenarios",
        "diplomatic.controls.generate": "Calibrate 4-Rung Ladder",
        "diplomatic.controls.generating": "Calibrating 4 Rungs...",

        // Landmine banner & cards
        "diplomatic.landmine.heading": "Cultural Landmine Radar",
        "diplomatic.landmine.clear": "No blunt or high-friction phrases detected in your current draft.",
        "diplomatic.landmine.found_fmt": "%lld friction phrase(s) flagged in draft",
        "diplomatic.landmine.severity.high": "High Friction",
        "diplomatic.landmine.severity.medium": "Blunt Tone",
        "diplomatic.landmine.severity.advisory": "Nuance Tip",
        "diplomatic.landmine.softener_fmt": "Safer framing: %@",
        "diplomatic.landmine.source_tag_deterministic": "Offline Scan",
        "diplomatic.landmine.source_tag_ai": "AI Nuance",

        // Workspace panes
        "diplomatic.pane.target_heading_fmt": "Target Draft · %@",
        "diplomatic.pane.subject_label": "Subject",
        "diplomatic.pane.markers_label": "Etiquette Markers",
        "diplomatic.pane.rationale_label": "Cultural Calibration Rationale",
        "diplomatic.pane.backtrans_heading_fmt": "Native Back-Translation (%@)",
        "diplomatic.pane.backtrans_hint": "Verify exact emotional weight before sending.",
        "diplomatic.pane.factguard_heading": "Fact-Guard Parity",
        "diplomatic.pane.factguard_pass_fmt": "All %lld factual token(s) preserved verbatim",
        "diplomatic.pane.factguard_pass_empty": "No numbers, dates, or IDs to verify — clean draft",
        "diplomatic.pane.factguard_warn_fmt": "Missing %lld of %lld token(s): %@",

        // Banners & empty states
        "diplomatic.banner.privacy_title": "Cloud AI Blocked by Privacy Mode",
        "diplomatic.banner.privacy_subtitle": "Local-Only Compose Translation is enabled. Switch to a local AI endpoint or adjust Privacy Settings.",
        "diplomatic.banner.ai_disabled_title": "AI Assistant Is Disabled",
        "diplomatic.banner.ai_disabled_subtitle": "Enable AI in Settings to calibrate custom drafts live, or load a sample scenario in Demo Mode.",
        "diplomatic.banner.open_settings": "Open AI Settings",
        "diplomatic.banner.empty_draft": "Write a brief draft subject or body (or pick a Sample Scenario) before calibrating.",
        "diplomatic.error.prefix_fmt": "Calibration failed: %@",
        "diplomatic.empty.title": "Ready to Calibrate Your Diplomatic Tone Ladder",
        "diplomatic.empty.desc": "Write even a blunt rough draft in the Compose window, pick a negotiation scenario and target culture, and click Calibrate 4-Rung Ladder to compare four precision-tuned levels side by side.",

        // Footer actions
        "diplomatic.footer.copy": "Copy Rung",
        "diplomatic.footer.copied": "Copied",
        "diplomatic.footer.append_bilingual": "Append Bilingual Reference",
        "diplomatic.footer.apply_body": "Apply Body",
        "diplomatic.footer.apply_subject_body": "Apply Subject & Body",
        "diplomatic.footer.demo_note": "Demo synthesis · Configure AI in Settings for live calibration",
        "diplomatic.bilingual_ref.header_target": "Target Version",
        "diplomatic.bilingual_ref.header_back": "Reference Back-Translation",
    ]

    public static let zhHansTable: [String: String] = [
        // Toolbar button
        "diplomatic.toolbar.label": "外交阶梯",
        "diplomatic.toolbar.help": "写信跨文化外交语气阶梯、文化雷区探测与博弈婉拒双语工作室",
        "diplomatic.toolbar.accessibility": "打开跨文化外交语气阶梯工作室",
        "diplomatic.toolbar.risk_badge_fmt": "%lld 雷区",

        // Sheet header & badges
        "diplomatic.sheet.title": "跨文化外交语气阶梯工作室",
        "diplomatic.sheet.subtitle": "探测文化雷区并一次生成 4 档外交坚定度方案，附带母语回译核验与事实守卫",
        "diplomatic.sheet.done": "完成",
        "diplomatic.badge.live_local_fmt": "本地 AI · %@",
        "diplomatic.badge.live_cloud_fmt": "云端 AI · %@",
        "diplomatic.badge.demo": "演示模式",
        "diplomatic.badge.ai_off": "AI 未启用",
        "diplomatic.badge.glossary_locked_fmt": "已锁定 %lld 条术语",
        "diplomatic.badge.glossary_none": "未配置术语表",

        // Scenarios
        "diplomatic.scenario.polite_decline.title": "礼貌婉拒",
        "diplomatic.scenario.polite_decline.subtitle": "体面回绝合作或请求，同时保全长期关系",
        "diplomatic.scenario.scope_price_pushback.title": "价格/范围博弈",
        "diplomatic.scenario.scope_price_pushback.subtitle": "针对砍价或范围蔓延给出有商业依据的回绝",
        "diplomatic.scenario.deadline_extension.title": "延期协商",
        "diplomatic.scenario.deadline_extension.subtitle": "主动争取缓冲期，避免损害对方信任感",
        "diplomatic.scenario.overdue_chase.title": "逾期催办/催款",
        "diplomatic.scenario.overdue_chase.subtitle": "温和而有效推进逾期交付或账款，不显敌意",
        "diplomatic.scenario.accountable_apology.title": "担责致歉",
        "diplomatic.scenario.accountable_apology.subtitle": "坦诚致歉并给出可落地补救方案，重建信心",
        "diplomatic.scenario.firm_boundary.title": "坚定底线",
        "diplomatic.scenario.firm_boundary.subtitle": "专业明确重申合同、合规或 SLA 硬性边界",

        // Cultural profiles
        "diplomatic.profile.en_us.title": "English · 美式直接温和",
        "diplomatic.profile.en_us.hallmark": "结果导向、积极尊重、清晰给出可替代下一步",
        "diplomatic.profile.en_uk.title": "English · 英式委婉外交",
        "diplomatic.profile.en_uk.hallmark": "克制含蓄缓冲（I'm afraid / would it be possible）与体面留余地",
        "diplomatic.profile.ja_keigo.title": "日本語 · 商务敬语",
        "diplomatic.profile.ja_keigo.hallmark": "前置クッション言葉（恐れ入りますが）、谦让/尊敬语与顾全颜面",
        "diplomatic.profile.de_sie.title": "Deutsch · 正式 Sie 敬称",
        "diplomatic.profile.de_sie.hallmark": "全程 Sie 尊称、客观严谨（Sachlichkeit）与条款清晰",
        "diplomatic.profile.fr_soutenu.title": "Français · 正式书面语",
        "diplomatic.profile.fr_soutenu.hallmark": "正式 Vous、条件式礼貌缓冲与典雅书信落款",
        "diplomatic.profile.ko_honorific.title": "한국어 · 商务敬语体",
        "diplomatic.profile.ko_honorific.hallmark": "标准 합쇼체 敬语与诚恳请托句式（죄송하지만 / 부탁드립니다）",
        "diplomatic.profile.zh_hans.title": "简体中文 · 高情商职场",
        "diplomatic.profile.zh_hans.hallmark": "运用商务缓冲敬辞（承蒙/实在抱歉/烦请协调），兼顾体面与底线",

        // 4 Rungs
        "diplomatic.rung.1.title": "柔和缓冲",
        "diplomatic.rung.1.subtitle": "最大化保全关系与对方颜面",
        "diplomatic.rung.2.title": "平衡得体",
        "diplomatic.rung.2.subtitle": "立场清晰且兼具当地文化礼貌缓冲",
        "diplomatic.rung.3.title": "坚定明确",
        "diplomatic.rung.3.subtitle": "条款与边界毫无歧义，专业稳重",
        "diplomatic.rung.4.title": "正式升级",
        "diplomatic.rung.4.subtitle": "锚定合同/SLA 留痕，适合抄送高层",
        "diplomatic.rung.recommended_tag": "推荐",

        // Controls
        "diplomatic.controls.scenario": "博弈/外交场景",
        "diplomatic.controls.profile": "目标文化礼仪",
        "diplomatic.controls.intent_label": "底线约束或补充意图（可选）",
        "diplomatic.controls.intent_placeholder": "例如：守住 15% 折扣上限、提议 Q3 分期上线、保持长期合作",
        "diplomatic.controls.presets": "示例场景",
        "diplomatic.controls.generate": "生成 4 档外交阶梯",
        "diplomatic.controls.generating": "正在校准 4 档语气...",

        // Landmine banner & cards
        "diplomatic.landmine.heading": "文化雷区雷达",
        "diplomatic.landmine.clear": "当前草稿未检测到生硬命令或高冲突表达。",
        "diplomatic.landmine.found_fmt": "草稿中发现 %lld 处高摩擦风险表达",
        "diplomatic.landmine.severity.high": "高摩擦",
        "diplomatic.landmine.severity.medium": "偏生硬",
        "diplomatic.landmine.severity.advisory": "微调建议",
        "diplomatic.landmine.softener_fmt": "更稳妥表达：%@",
        "diplomatic.landmine.source_tag_deterministic": "本地预检",
        "diplomatic.landmine.source_tag_ai": "AI 语感",

        // Workspace panes
        "diplomatic.pane.target_heading_fmt": "目标语草稿 · %@",
        "diplomatic.pane.subject_label": "主题",
        "diplomatic.pane.markers_label": "礼仪标记",
        "diplomatic.pane.rationale_label": "文化礼仪校准说明",
        "diplomatic.pane.backtrans_heading_fmt": "母语回译核验（%@）",
        "diplomatic.pane.backtrans_hint": "发送前用母语核对分寸与情绪重量。",
        "diplomatic.pane.factguard_heading": "事实守卫校验",
        "diplomatic.pane.factguard_pass_fmt": "全部 %lld 项关键事实（金额/日期/单号）已原样保留",
        "diplomatic.pane.factguard_pass_empty": "未检测到数字/日期/单号 — 文本干净",
        "diplomatic.pane.factguard_warn_fmt": "缺失 %lld / %lld 项：%@",

        // Banners & empty states
        "diplomatic.banner.privacy_title": "隐私模式已拦截云端 AI 请求",
        "diplomatic.banner.privacy_subtitle": "当前开启了「仅本地写信翻译」。请切换为本地模型端点或前往设置调整隐私策略。",
        "diplomatic.banner.ai_disabled_title": "AI 助手尚未开启",
        "diplomatic.banner.ai_disabled_subtitle": "请在设置中启用 AI 以实时校准自定义草稿，或在演示模式下加载示例场景。",
        "diplomatic.banner.open_settings": "打开 AI 设置",
        "diplomatic.banner.empty_draft": "请先在写信区输入草稿主题或正文（或点击上方示例场景）。",
        "diplomatic.error.prefix_fmt": "生成失败：%@",
        "diplomatic.empty.title": "准备就绪：校准跨文化外交语气阶梯",
        "diplomatic.empty.desc": "即使写信草稿目前较为直白生硬，选择博弈场景与目标文化礼仪后点击「生成 4 档外交阶梯」，即可同屏对比 4 档分寸并核对母语回译。",

        // Footer actions
        "diplomatic.footer.copy": "复制当前档",
        "diplomatic.footer.copied": "已复制",
        "diplomatic.footer.append_bilingual": "追加双语参考",
        "diplomatic.footer.apply_body": "仅应用正文",
        "diplomatic.footer.apply_subject_body": "应用主题与正文",
        "diplomatic.footer.demo_note": "演示校准预览 · 在设置中配置 AI 即可实时校准自定义草稿",
        "diplomatic.bilingual_ref.header_target": "目标语版本",
        "diplomatic.bilingual_ref.header_back": "母语回译对照",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let table = isZh ? zhHansTable : enTable
        if let hit = table[key] {
            return hit
        }
        if let fallback = enTable[key] {
            return fallback
        }
        return key
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
