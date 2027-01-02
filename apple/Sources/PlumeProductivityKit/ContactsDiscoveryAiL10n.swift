import Foundation

/// 100% key-symmetric English and Simplified Chinese localization table
/// for the AI Contacts Discovery & Domain Clusters Bilingual Qualifier Studio.
public enum ContactsDiscoveryAiL10n: Sendable {
    public static let en: [String: String] = [
        // Banner trigger
        "disc_ai.trigger.button": "AI Qualifier",
        "disc_ai.trigger.help": "Open AI Bilingual Contact Qualifier & Domain Intelligence",

        // Tiers
        "disc_ai.tier.promote_vip": "Promote VIP",
        "disc_ai.tier.save_contact": "Save Contact",
        "disc_ai.tier.needs_review": "Needs Review",
        "disc_ai.tier.automated_noise": "Auto / Noise",

        // Tones
        "disc_ai.tone.formal": "Formal",
        "disc_ai.tone.warm": "Warm",
        "disc_ai.tone.concise": "Concise",

        // Intents
        "disc_ai.intent.warm_check_in": "Warm Check-In",
        "disc_ai.intent.relationship_intro": "Cross-Border Intro",
        "disc_ai.intent.vendor_sync": "Partner / Vendor Sync",
        "disc_ai.intent.executive_briefing": "Executive Briefing",

        // Filters
        "disc_ai.filter.all": "All",
        "disc_ai.filter.vip": "VIP",
        "disc_ai.filter.save": "Save",
        "disc_ai.filter.noise": "Noise",

        // Drawer
        "disc_ai.drawer.title": "AI Bilingual Qualifier",
        "disc_ai.drawer.subtitle": "Qualify unsaved correspondents, map domain etiquette & launch warm intros",
        "disc_ai.drawer.badge.demo": "Demo",
        "disc_ai.drawer.badge.cached": "Cached",
        "disc_ai.drawer.badge.heuristic": "Local",
        "disc_ai.drawer.badge.live": "Live AI",
        "disc_ai.drawer.refresh": "Refresh qualification",
        "disc_ai.drawer.collapse": "Collapse drawer",
        "disc_ai.drawer.loading": "Qualifying senders & domain clusters...",
        "disc_ai.drawer.stat.vip": "%lld VIP",
        "disc_ai.drawer.stat.save": "%lld Save",
        "disc_ai.drawer.stat.noise": "%lld Noise",
        "disc_ai.drawer.stat.domains": "%lld Org Domains",
        "disc_ai.drawer.fact_guard.clean": "Fact Guard: %lld verified",
        "disc_ai.drawer.fact_guard.filtered": "Fact Guard: filtered %lld unverified",
        "disc_ai.drawer.highlights_title": "Top Qualified Highlights",
        "disc_ai.drawer.domains_title": "Domain Organization Signals",
        "disc_ai.drawer.action.save_all": "Save All Recommended",
        "disc_ai.drawer.action.promote_vips": "Promote VIPs",
        "disc_ai.drawer.action.open_studio": "Open Qualifier Studio",
        "disc_ai.drawer.action.draft_intro": "Warm Intro",
        "disc_ai.drawer.empty": "Run AI Qualifier to classify unsaved senders and external domains.",
        "disc_ai.drawer.ai_disabled": "Remote AI is disabled — showing local deterministic qualification.",

        // Studio Sheet
        "disc_ai.studio.title": "AI Contacts Qualifier & Warm-Intro Studio",
        "disc_ai.studio.subtitle": "Bilingual sender qualification, organization etiquette briefs & back-translated outreach",
        "disc_ai.studio.close": "Done",
        "disc_ai.studio.tab.candidates": "Candidates Qualifier",
        "disc_ai.studio.tab.domains": "Domain Org Profiles",
        "disc_ai.studio.tab.warm_intro": "Warm-Intro Composer",

        // Studio Candidates Tab
        "disc_ai.candidates.apply_all": "Apply Recommended (%lld)",
        "disc_ai.candidates.promote_vips_only": "Promote VIPs (%lld)",
        "disc_ai.candidates.confidence": "%lld%% match",
        "disc_ai.candidates.action.save": "Save",
        "disc_ai.candidates.action.save_vip": "Save + VIP",
        "disc_ai.candidates.action.saved_done": "Saved",
        "disc_ai.candidates.action.intro": "Draft Intro",
        "disc_ai.candidates.empty": "No candidates match the selected qualification tier.",

        // Studio Domains Tab
        "disc_ai.domains.member_vip": "%1$lld members · %2$lld VIP",
        "disc_ai.domains.etiquette_label": "Cultural Etiquette",
        "disc_ai.domains.action_label": "Recommended Next Step",
        "disc_ai.domains.promote_domain": "Promote Domain VIP",
        "disc_ai.domains.all_vip": "All VIP",
        "disc_ai.domains.draft_intro": "Draft Intro",
        "disc_ai.domains.empty": "No external enterprise domains detected yet.",

        // Studio Warm Intro Tab
        "disc_ai.intro.recipient_label": "Recipient",
        "disc_ai.intro.intent_label": "Intent",
        "disc_ai.intro.tone_label": "Tone",
        "disc_ai.intro.lang_label": "Language",
        "disc_ai.intro.note_label": "Context Note (Optional)",
        "disc_ai.intro.note_placeholder": "e.g. Follow up on Q2 optical spec & schedule a 15-min review",
        "disc_ai.intro.generate": "Generate Draft",
        "disc_ai.intro.regenerate": "Regenerate",
        "disc_ai.intro.generating": "Composing target-language intro & back-translation...",
        "disc_ai.intro.target_pane": "Target Draft (%@)",
        "disc_ai.intro.back_pane": "Back-Translation (%@)",
        "disc_ai.intro.subject_label": "Subject",
        "disc_ai.intro.body_label": "Body",
        "disc_ai.intro.etiquette_title": "Cultural Register Note",
        "disc_ai.intro.copy_draft": "Copy Draft",
        "disc_ai.intro.copy_bilingual": "Copy Bilingual",
        "disc_ai.intro.open_compose": "Open in Compose",
        "disc_ai.intro.select_hint": "Select any candidate or domain contact to compose a bilingual warm intro.",
        "disc_ai.intro.glossary_active": "%lld glossary terms active",
        "disc_ai.intro.fact_clean": "Fact Guard clean — all facts preserved",
        "disc_ai.intro.fact_missing": "Fact Guard: missing %lld token(s)",
        "disc_ai.intro.fact_reinsert": "Reinsert",

        // Feedback & Errors
        "disc_ai.feedback.saved_batch": "Saved %1$lld recommended contact(s) (%2$lld promoted to VIP).",
        "disc_ai.feedback.vips_batch": "Saved & promoted %lld VIP contact(s).",
        "disc_ai.feedback.nothing_to_apply": "All recommended contacts are already saved.",
        "disc_ai.feedback.draft_copied": "Warm-intro draft copied to clipboard.",
        "disc_ai.feedback.bilingual_copied": "Bilingual warm-intro & back-translation copied.",
        "disc_ai.feedback.opened_compose": "Opened warm-intro draft in Compose.",
        "disc_ai.error.qualify_failed": "AI qualification fallback active: %@",
        "disc_ai.error.intro_failed": "Warm-intro generation failed: %@",
    ]

    public static let zhHans: [String: String] = [
        // Banner trigger
        "disc_ai.trigger.button": "AI 双语甄别",
        "disc_ai.trigger.help": "打开 AI 双语人脉甄别官与域名组织画像",

        // Tiers
        "disc_ai.tier.promote_vip": "建议 VIP",
        "disc_ai.tier.save_contact": "建议收录",
        "disc_ai.tier.needs_review": "待人工确认",
        "disc_ai.tier.automated_noise": "自动/营销噪声",

        // Tones
        "disc_ai.tone.formal": "正式敬语",
        "disc_ai.tone.warm": "温暖商务",
        "disc_ai.tone.concise": "简洁直达",

        // Intents
        "disc_ai.intent.warm_check_in": "温和复联",
        "disc_ai.intent.relationship_intro": "跨国破冰",
        "disc_ai.intent.vendor_sync": "合作方对齐",
        "disc_ai.intent.executive_briefing": "高管简报",

        // Filters
        "disc_ai.filter.all": "全部",
        "disc_ai.filter.vip": "VIP",
        "disc_ai.filter.save": "收录",
        "disc_ai.filter.noise": "噪声",

        // Drawer
        "disc_ai.drawer.title": "AI 双语人脉甄别",
        "disc_ai.drawer.subtitle": "甄别未保存发件人、洞察组织礼仪并一键发起跨语种破冰",
        "disc_ai.drawer.badge.demo": "演示",
        "disc_ai.drawer.badge.cached": "已缓存",
        "disc_ai.drawer.badge.heuristic": "本地",
        "disc_ai.drawer.badge.live": "实时 AI",
        "disc_ai.drawer.refresh": "重新甄别",
        "disc_ai.drawer.collapse": "收起抽屉",
        "disc_ai.drawer.loading": "正在双语甄别发件人与域名集群...",
        "disc_ai.drawer.stat.vip": "%lld 建议 VIP",
        "disc_ai.drawer.stat.save": "%lld 建议收录",
        "disc_ai.drawer.stat.noise": "%lld 自动噪声",
        "disc_ai.drawer.stat.domains": "%lld 组织域",
        "disc_ai.drawer.fact_guard.clean": "事实守卫：已核验 %lld 项",
        "disc_ai.drawer.fact_guard.filtered": "事实守卫：已拦截 %lld 项虚构",
        "disc_ai.drawer.highlights_title": "优先甄别亮点",
        "disc_ai.drawer.domains_title": "域名组织画像信号",
        "disc_ai.drawer.action.save_all": "一键收录推荐",
        "disc_ai.drawer.action.promote_vips": "批量设为 VIP",
        "disc_ai.drawer.action.open_studio": "打开甄别与破冰工作室",
        "disc_ai.drawer.action.draft_intro": "跨语破冰",
        "disc_ai.drawer.empty": "点击运行 AI 双语甄别，自动区分重要人脉与自动化噪声。",
        "disc_ai.drawer.ai_disabled": "远端 AI 未开启，当前展示本地确定性甄别结果。",

        // Studio Sheet
        "disc_ai.studio.title": "AI 人脉甄别与跨语种破冰工作室",
        "disc_ai.studio.subtitle": "双语资格评级、外部域名组织礼仪画像与回译破冰邮件工坊",
        "disc_ai.studio.close": "完成",
        "disc_ai.studio.tab.candidates": "高频发件人甄别",
        "disc_ai.studio.tab.domains": "域名组织画像",
        "disc_ai.studio.tab.warm_intro": "跨语破冰工坊",

        // Studio Candidates Tab
        "disc_ai.candidates.apply_all": "一键采纳推荐 (%lld)",
        "disc_ai.candidates.promote_vips_only": "仅晋升 VIP (%lld)",
        "disc_ai.candidates.confidence": "%lld%% 置信",
        "disc_ai.candidates.action.save": "收录",
        "disc_ai.candidates.action.save_vip": "收录并 VIP",
        "disc_ai.candidates.action.saved_done": "已收录",
        "disc_ai.candidates.action.intro": "起草破冰",
        "disc_ai.candidates.empty": "当前筛选层级下暂无候选发件人。",

        // Studio Domains Tab
        "disc_ai.domains.member_vip": "%1$lld 位成员 · %2$lld 位 VIP",
        "disc_ai.domains.etiquette_label": "跨文化沟通礼仪",
        "disc_ai.domains.action_label": "建议跟进动作",
        "disc_ai.domains.promote_domain": "全员设为 VIP",
        "disc_ai.domains.all_vip": "已全员 VIP",
        "disc_ai.domains.draft_intro": "起草破冰",
        "disc_ai.domains.empty": "暂未检测到外部企业域名集群。",

        // Studio Warm Intro Tab
        "disc_ai.intro.recipient_label": "收件人",
        "disc_ai.intro.intent_label": "破冰场景",
        "disc_ai.intro.tone_label": "礼仪语气",
        "disc_ai.intro.lang_label": "目标语种",
        "disc_ai.intro.note_label": "补充意图（可选）",
        "disc_ai.intro.note_placeholder": "例如：跟进 Q2 光学模组规格并约 15 分钟对齐",
        "disc_ai.intro.generate": "生成破冰邮件",
        "disc_ai.intro.regenerate": "重新生成",
        "disc_ai.intro.generating": "正在生成目标语种破冰邮件与中文回译...",
        "disc_ai.intro.target_pane": "目标语种正文 (%@)",
        "disc_ai.intro.back_pane": "回译核验 (%@)",
        "disc_ai.intro.subject_label": "主题",
        "disc_ai.intro.body_label": "正文",
        "disc_ai.intro.etiquette_title": "语域与礼仪提示",
        "disc_ai.intro.copy_draft": "复制目标语草稿",
        "disc_ai.intro.copy_bilingual": "复制双语对照",
        "disc_ai.intro.open_compose": "在写信窗口打开",
        "disc_ai.intro.select_hint": "选择任意候选发件人或域名联系人即可生成跨语种破冰邮件。",
        "disc_ai.intro.glossary_active": "已启用 %lld 条术语",
        "disc_ai.intro.fact_clean": "事实守卫通过 — 关键事实完整保留",
        "disc_ai.intro.fact_missing": "事实守卫：缺少 %lld 项关键信息",
        "disc_ai.intro.fact_reinsert": "一键补全",

        // Feedback & Errors
        "disc_ai.feedback.saved_batch": "已采纳并收录 %1$lld 位推荐联系人（其中 %2$lld 位已设为 VIP）。",
        "disc_ai.feedback.vips_batch": "已收录并晋升 %lld 位 VIP 联系人。",
        "disc_ai.feedback.nothing_to_apply": "所有高置信推荐联系人均已收录。",
        "disc_ai.feedback.draft_copied": "已复制目标语破冰邮件到剪贴板。",
        "disc_ai.feedback.bilingual_copied": "已复制双语破冰邮件与回译到剪贴板。",
        "disc_ai.feedback.opened_compose": "已在写信窗口填入破冰邮件草稿。",
        "disc_ai.error.qualify_failed": "已回退本地甄别：%@",
        "disc_ai.error.intro_failed": "破冰邮件生成失败：%@",
    ]

    public static var allKeys: Set<String> {
        Set(en.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ arguments: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
