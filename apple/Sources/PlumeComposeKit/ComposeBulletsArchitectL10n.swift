import Foundation
import PlumeModels

/// 100% symmetric EN / ZH-Hans localization table (`bullets_arch.*`) for the
/// Compose Native-Notes to Idiomatic Foreign Email Architect & Bilingual Studio.
public enum ComposeBulletsArchitectL10n: Sendable {
    public static let enTable: [String: String] = [
        // Audience Relationships
        "bullets_arch.rel.executive.title": "Executive / Investor",
        "bullets_arch.rel.executive.sub": "BLUF · Concise & decision-ready",
        "bullets_arch.rel.client.title": "Client / Partner",
        "bullets_arch.rel.client.sub": "Attentive · Clear mutual next steps",
        "bullets_arch.rel.peer.title": "Cross-Border Peer",
        "bullets_arch.rel.peer.sub": "Collaborative · Direct & warm",
        "bullets_arch.rel.vendor.title": "Vendor / Negotiation",
        "bullets_arch.rel.vendor.sub": "Polite yet firm boundaries",
        "bullets_arch.rel.cold_outreach.title": "Cold Outreach",
        "bullets_arch.rel.cold_outreach.sub": "Crisp hook · Low-friction CTA",

        // Cultural Styles
        "bullets_arch.culture.us_direct.title": "US Direct",
        "bullets_arch.culture.us_direct.sub": "Action-first & crisp",
        "bullets_arch.culture.uk_diplomatic.title": "UK Diplomatic",
        "bullets_arch.culture.uk_diplomatic.sub": "Tactful hedging & courtesy",
        "bullets_arch.culture.japanese_keigo.title": "Japanese Keigo",
        "bullets_arch.culture.japanese_keigo.sub": "敬語 · Humble & formal etiquette",
        "bullets_arch.culture.german_formal_sie.title": "German Formal (Sie)",
        "bullets_arch.culture.german_formal_sie.sub": "Structured & precise Sie",
        "bullets_arch.culture.chinese_formal.title": "Chinese Formal",
        "bullets_arch.culture.chinese_formal.sub": "正式商务公函敬辞",
        "bullets_arch.culture.neutral_global.title": "Global Neutral",
        "bullets_arch.culture.neutral_global.sub": "Clear international prose",

        // Brevity & Boundary Styles
        "bullets_arch.brevity.crisp_executive.title": "Crisp Executive",
        "bullets_arch.brevity.crisp_executive.sub": "Ultra-short · High signal",
        "bullets_arch.brevity.warm_consultative.title": "Warm Consultative",
        "bullets_arch.brevity.warm_consultative.sub": "Empathetic · Collaborative",
        "bullets_arch.brevity.firm_boundary.title": "Firm Boundary",
        "bullets_arch.brevity.firm_boundary.sub": "Clear cap · Graceful exit",

        // Inline Trigger Bar
        "bullets_arch.trigger.cta": "Notes → Foreign Email",
        "bullets_arch.trigger.cta_help": "Turn rough native bullet notes into an idiomatic foreign email with cultural etiquette & back-translation",
        "bullets_arch.trigger.subtitle_idle": "Turn rough native notes into idiomatic foreign prose + back-translation",
        "bullets_arch.trigger.detected_fmt": "Detected %lld draft notes",
        "bullets_arch.trigger.import_btn": "Architect from Draft",
        "bullets_arch.trigger.presets_label": "Quick:",

        // Studio Sheet Header & Badges
        "bullets_arch.sheet.title": "Native Notes → Idiomatic Foreign Email Architect",
        "bullets_arch.sheet.subtitle": "Structure rough native bullets into culturally calibrated foreign emails with paragraph back-translation & fact guard.",
        "bullets_arch.sheet.close": "Close",
        "bullets_arch.badge.glossary_locked_fmt": "Glossary Locked (%lld)",
        "bullets_arch.badge.glossary_none": "0 Glossary Terms",
        "bullets_arch.badge.demo": "Demo Studio",
        "bullets_arch.badge.local_ai_fmt": "Local AI · %@",
        "bullets_arch.badge.cloud_ai_fmt": "Cloud AI · %@",
        "bullets_arch.badge.local_fallback": "Offline Architect",
        "bullets_arch.badge.latency_fmt": "%lld ms",

        // Status Banners
        "bullets_arch.banner.privacy_title": "Cloud AI Blocked by Local-Only Privacy",
        "bullets_arch.banner.privacy_subtitle": "Showing deterministic offline preview. Switch to a local endpoint or allow cloud AI in Settings → AI.",
        "bullets_arch.banner.disabled_title": "AI Provider Not Enabled",
        "bullets_arch.banner.disabled_subtitle": "Enable an AI provider in Settings → AI for live Responses API generation; deterministic architect preview remains available.",
        "bullets_arch.banner.open_settings": "AI Settings",
        "bullets_arch.banner.error_fmt": "Architect failed: %@",

        // Left Pane: Input & Controls
        "bullets_arch.input.title": "Native Bullet Notes",
        "bullets_arch.input.count_fmt": "%lld bullets",
        "bullets_arch.input.empty_count": "0 bullets",
        "bullets_arch.input.import_draft": "Import Draft",
        "bullets_arch.input.clear": "Clear",
        "bullets_arch.input.placeholder": "Jot down rough points in your native language, one per line:\n1. Thank them for last week's demo\n2. Q3 budget cap must stay under $45,000\n3. Ask if next Wed 14:00 JST works for signing\n4. Polite yet firm, keep a graceful exit",
        "bullets_arch.presets.title": "Quick Scenarios",
        "bullets_arch.controls.target_lang": "Target Language",
        "bullets_arch.controls.relationship": "Recipient Role",
        "bullets_arch.controls.cultural_style": "Cultural Etiquette",
        "bullets_arch.controls.brevity": "Tone & Brevity",
        "bullets_arch.controls.glossary_hint_fmt": "%lld glossary rule(s) auto-injected into prompt",
        "bullets_arch.action.architect": "Architect Foreign Email",
        "bullets_arch.action.architecting": "Architecting…",

        // Right Pane: Verification Output
        "bullets_arch.output.empty_title": "Ready to Architect Your Foreign Email",
        "bullets_arch.output.empty_subtitle": "Enter 2–5 rough native points on the left or pick a scenario preset to generate an idiomatic email with paragraph back-translation.",
        "bullets_arch.output.loading": "Structuring cultural etiquette, glossary terms, and bilingual back-translation…",
        "bullets_arch.subject.title": "Generated Subject",
        "bullets_arch.subject.apply_toggle": "Apply Subject",
        "bullets_arch.subject.back_prefix": "Back-translation:",
        "bullets_arch.etiquette.title": "Cultural Etiquette Strategy",
        "bullets_arch.etiquette.glossary_applied_fmt": "Glossary Applied: %@",
        "bullets_arch.paragraphs.title": "Bilingual Paragraph Alignment",
        "bullets_arch.paragraphs.target_col": "Idiomatic Foreign Email",
        "bullets_arch.paragraphs.back_col": "Native Back-Translation",
        "bullets_arch.paragraphs.badge_fmt": "¶%lld",
        "bullets_arch.paragraphs.copy": "Copy",
        "bullets_arch.paragraphs.copied": "Copied",
        "bullets_arch.coverage.title": "Bullet Coverage Checklist",
        "bullets_arch.coverage.summary_fmt": "%lld/%lld covered",
        "bullets_arch.coverage.covered_para_fmt": "Covered · ¶%lld",
        "bullets_arch.coverage.covered": "Covered",
        "bullets_arch.coverage.needs_review": "Review",
        "bullets_arch.facts.title": "Numeric & Date Fact Guard",
        "bullets_arch.facts.clean_all_fmt": "All %lld numbers/dates verified",
        "bullets_arch.facts.clean_none": "No numeric tokens detected",
        "bullets_arch.facts.warning_fmt": "%lld fact check alert(s)",
        "bullets_arch.facts.missing_badge": "Missing in output",
        "bullets_arch.facts.hallucinated_badge": "New number — verify",
        "bullets_arch.facts.preserved_badge": "Verified",

        // Footer
        "bullets_arch.footer.retry_style": "Quick Style:",
        "bullets_arch.footer.signature_hint": "Preserves your active signature automatically.",
        "bullets_arch.footer.copy_all": "Copy Email",
        "bullets_arch.footer.copied_all": "Copied",
        "bullets_arch.footer.insert_body": "Insert Body (Keep Signature)",
    ]

    public static let zhHansTable: [String: String] = [
        // Audience Relationships
        "bullets_arch.rel.executive.title": "高管 / 投资人",
        "bullets_arch.rel.executive.sub": "结论前置 · 精炼可决策",
        "bullets_arch.rel.client.title": "客户 / 合作伙伴",
        "bullets_arch.rel.client.sub": "礼貌周全 · 明确共赢节点",
        "bullets_arch.rel.peer.title": "跨国同事",
        "bullets_arch.rel.peer.sub": "坦诚协作 · 节奏清晰",
        "bullets_arch.rel.vendor.title": "供应商 / 谈判方",
        "bullets_arch.rel.vendor.sub": "礼貌但守住商业底线",
        "bullets_arch.rel.cold_outreach.title": "初次陌生破冰",
        "bullets_arch.rel.cold_outreach.sub": "高价值钩子 · 低门槛邀约",

        // Cultural Styles
        "bullets_arch.culture.us_direct.title": "美式直截了当",
        "bullets_arch.culture.us_direct.sub": "开门见山 · 行动导向",
        "bullets_arch.culture.uk_diplomatic.title": "英式委婉外交",
        "bullets_arch.culture.uk_diplomatic.sub": "留有余地 · 绅士礼貌",
        "bullets_arch.culture.japanese_keigo.title": "日语商务敬语",
        "bullets_arch.culture.japanese_keigo.sub": "尊敬/谦让语 · 缓冲式请求",
        "bullets_arch.culture.german_formal_sie.title": "德语正式 Sie 体",
        "bullets_arch.culture.german_formal_sie.sub": "严谨结构 · 精准数字日期",
        "bullets_arch.culture.chinese_formal.title": "中文正式公函",
        "bullets_arch.culture.chinese_formal.sub": "商务敬辞 · 条理分明",
        "bullets_arch.culture.neutral_global.title": "国际通用商务",
        "bullets_arch.culture.neutral_global.sub": "无地域俚语 · 跨母语秒懂",

        // Brevity & Boundary Styles
        "bullets_arch.brevity.crisp_executive.title": "极简高管版",
        "bullets_arch.brevity.crisp_executive.sub": "零废话 · 15 秒扫读",
        "bullets_arch.brevity.warm_consultative.title": "温和协商版",
        "bullets_arch.brevity.warm_consultative.sub": "兼顾体面 · 留足退路",
        "bullets_arch.brevity.firm_boundary.title": "坚定底线版",
        "bullets_arch.brevity.firm_boundary.sub": "卡死红线 · 不卑不亢",

        // Inline Trigger Bar
        "bullets_arch.trigger.cta": "要点生成外语邮件",
        "bullets_arch.trigger.cta_help": "将零散母语要点一键架构为符合文化礼仪的地道外语邮件，并附逐段回译与数字守卫",
        "bullets_arch.trigger.subtitle_idle": "母语零散要点 → 地道外语邮件 + 逐段回译核验",
        "bullets_arch.trigger.detected_fmt": "检测到 %lld 条草稿要点",
        "bullets_arch.trigger.import_btn": "导入草稿并架构",
        "bullets_arch.trigger.presets_label": "示例：",

        // Studio Sheet Header & Badges
        "bullets_arch.sheet.title": "母语要点直出地道外语邮件 · AI 架构工作室",
        "bullets_arch.sheet.subtitle": "把零散母语笔记直接架构为符合收件人文化礼仪的地道外语邮件，逐段回译核验并守卫数字事实。",
        "bullets_arch.sheet.close": "关闭",
        "bullets_arch.badge.glossary_locked_fmt": "已锁定 %lld 条术语",
        "bullets_arch.badge.glossary_none": "未启用术语表",
        "bullets_arch.badge.demo": "演示工作台",
        "bullets_arch.badge.local_ai_fmt": "本地 AI · %@",
        "bullets_arch.badge.cloud_ai_fmt": "云端 AI · %@",
        "bullets_arch.badge.local_fallback": "离线架构预览",
        "bullets_arch.badge.latency_fmt": "%lld ms",

        // Status Banners
        "bullets_arch.banner.privacy_title": "仅本地隐私策略已拦截云端 AI",
        "bullets_arch.banner.privacy_subtitle": "当前展示离线结构化预览；如需真实模型生成，请在「设置 → AI」切换本地端点或关闭仅本地限制。",
        "bullets_arch.banner.disabled_title": "尚未启用 AI 引擎",
        "bullets_arch.banner.disabled_subtitle": "请在「设置 → AI」配置模型接口以启用 Responses API 实时生成；当前仍可预览确定性离线架构效果。",
        "bullets_arch.banner.open_settings": "AI 设置",
        "bullets_arch.banner.error_fmt": "架构生成失败：%@",

        // Left Pane: Input & Controls
        "bullets_arch.input.title": "母语要点笔记",
        "bullets_arch.input.count_fmt": "已识别 %lld 条要点",
        "bullets_arch.input.empty_count": "0 条要点",
        "bullets_arch.input.import_draft": "导入当前草稿",
        "bullets_arch.input.clear": "清空",
        "bullets_arch.input.placeholder": "直接用母语写下零散要点（每行一条）：\n1. 感谢上周产品演示\n2. Q3 预算需压到 4.5 万美元（$45,000）以内\n3. 询问下周三东京时间 14:00 JST 能否签约\n4. 语气礼貌但坚定，保留退路",
        "bullets_arch.presets.title": "快捷场景模板",
        "bullets_arch.controls.target_lang": "目标语言",
        "bullets_arch.controls.relationship": "收件人关系",
        "bullets_arch.controls.cultural_style": "文化礼仪",
        "bullets_arch.controls.brevity": "篇幅与边界",
        "bullets_arch.controls.glossary_hint_fmt": "已自动注入 %lld 条启用中的专业术语规则",
        "bullets_arch.action.architect": "AI 架构外语邮件",
        "bullets_arch.action.architecting": "正在架构…",

        // Right Pane: Verification Output
        "bullets_arch.output.empty_title": "准备就绪，等待母语要点",
        "bullets_arch.output.empty_subtitle": "在左侧输入 2–5 条零散母语要点，或点击上方快捷场景模板，立即生成地道外语邮件与逐段母语回译。",
        "bullets_arch.output.loading": "正在匹配文化礼仪、锁定专业术语并生成逐段回译…",
        "bullets_arch.subject.title": "生成邮件主题",
        "bullets_arch.subject.apply_toggle": "同步应用主题",
        "bullets_arch.subject.back_prefix": "主题回译：",
        "bullets_arch.etiquette.title": "文化礼仪与沟通策略",
        "bullets_arch.etiquette.glossary_applied_fmt": "命中锁定术语：%@",
        "bullets_arch.paragraphs.title": "逐段目标语与母语回译对照",
        "bullets_arch.paragraphs.target_col": "地道外语正文",
        "bullets_arch.paragraphs.back_col": "母语逐段回译（核对原意）",
        "bullets_arch.paragraphs.badge_fmt": "第 %lld 段",
        "bullets_arch.paragraphs.copy": "复制",
        "bullets_arch.paragraphs.copied": "已复制",
        "bullets_arch.coverage.title": "要点覆盖核验清单",
        "bullets_arch.coverage.summary_fmt": "已覆盖 %lld/%lld 条",
        "bullets_arch.coverage.covered_para_fmt": "已覆盖 · 第 %lld 段",
        "bullets_arch.coverage.covered": "已覆盖",
        "bullets_arch.coverage.needs_review": "需补充",
        "bullets_arch.facts.title": "数字 / 金额 / 日期事实守卫",
        "bullets_arch.facts.clean_all_fmt": "全部 %lld 项数字与日期核验一致",
        "bullets_arch.facts.clean_none": "未检测到数字或日期",
        "bullets_arch.facts.warning_fmt": "发现 %lld 项数字核验提示",
        "bullets_arch.facts.missing_badge": "正文中缺失",
        "bullets_arch.facts.hallucinated_badge": "新增数字·请核对",
        "bullets_arch.facts.preserved_badge": "一致",

        // Footer
        "bullets_arch.footer.retry_style": "一键换风格：",
        "bullets_arch.footer.signature_hint": "将无损保留当前账号邮件签名。",
        "bullets_arch.footer.copy_all": "复制全文",
        "bullets_arch.footer.copied_all": "已复制",
        "bullets_arch.footer.insert_body": "插入正文（保留签名）",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        if let en = enTable[key] {
            return en
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        formatArgs(key, localeCode: localeCode, arguments: args)
    }

    public static func formatArgs(_ key: String, localeCode: String, arguments: [CVarArg]) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
