import Foundation
import PlumeModels

/// Self-contained EN / zh-Hans localization dictionary for the Compose Outbound Link AI Auditor & Studio.
public enum ComposeLinkAiL10n: Sendable {
    public static let enTable: [String: String] = [
        // Verdicts & Severities
        "compose_link_ai.verdict.ready": "Safe to Send",
        "compose_link_ai.verdict.caution": "Review Needed",
        "compose_link_ai.verdict.block": "Leak / Block Risk",
        "compose_link_ai.severity.low": "Low",
        "compose_link_ai.severity.medium": "Medium",
        "compose_link_ai.severity.high": "High",

        // Hazards
        "compose_link_ai.hazard.internal_or_staging": "Internal / Staging",
        "compose_link_ai.hazard.secret_query_param": "Secret Token",
        "compose_link_ai.hazard.external_access_wall": "Access Wall",
        "compose_link_ai.hazard.url_shortener": "Shortener",
        "compose_link_ai.hazard.insecure_http": "Plain HTTP",
        "compose_link_ai.hazard.punycode_host": "Punycode",
        "compose_link_ai.hazard.tracking_noise": "Tracking Params",

        // Tones
        "compose_link_ai.tone.concise": "Concise",
        "compose_link_ai.tone.formal": "Formal",
        "compose_link_ai.tone.client_friendly": "Client-Friendly",

        // Strip Pill & Bar Summaries
        "compose_link_ai.pill.label": "AI Link Audit",
        "compose_link_ai.pill.help": "Open AI bilingual pre-send link risk audit and reference guide studio",
        "compose_link_ai.strip.internal_fmt": "%lld internal/secret",
        "compose_link_ai.strip.access_wall_fmt": "%lld access-wall",
        "compose_link_ai.strip.shortener_fmt": "%lld shortener",

        // Inline Drawer
        "compose_link_ai.drawer.title": "Outbound Link AI Audit",
        "compose_link_ai.drawer.badge_ai": "Live AI",
        "compose_link_ai.drawer.badge_local": "Local Check",
        "compose_link_ai.drawer.badge_demo": "Demo",
        "compose_link_ai.drawer.count_internal_fmt": "Internal / Secret: %lld",
        "compose_link_ai.drawer.count_access_fmt": "Access Wall: %lld",
        "compose_link_ai.drawer.count_hygiene_fmt": "Shortener / Tracking: %lld",
        "compose_link_ai.drawer.apply_clean": "Apply Clean Links",
        "compose_link_ai.drawer.open_studio": "Open Link Studio",
        "compose_link_ai.drawer.dismiss": "Dismiss",
        "compose_link_ai.drawer.no_hazards": "All outbound URLs look safe. You can still generate a multilingual Reference Links card.",
        "compose_link_ai.drawer.more_items_fmt": "+%lld more URLs in Link Studio",

        // Studio Sheet Header & Controls
        "compose_link_ai.sheet.title": "Outbound Link AI Auditor & Guide Studio",
        "compose_link_ai.sheet.subtitle": "Pre-send leak detection, external access checks, and localized reference link cards",
        "compose_link_ai.sheet.done": "Done",
        "compose_link_ai.sheet.refresh": "Refresh AI Audit",
        "compose_link_ai.sheet.auditing": "Auditing…",
        "compose_link_ai.sheet.badge_live_local_fmt": "Local AI · %@",
        "compose_link_ai.sheet.badge_live_cloud_fmt": "Cloud AI · %@",
        "compose_link_ai.sheet.badge_cached": "Cached",
        "compose_link_ai.sheet.badge_demo": "Demo Mode",
        "compose_link_ai.sheet.badge_fallback": "Local Fallback",

        // Banners
        "compose_link_ai.banner.privacy_title": "Cloud AI blocked by Local-Only Privacy mode",
        "compose_link_ai.banner.privacy_subtitle": "Showing deterministic local hazard analysis. Configure a local AI endpoint or relax privacy to run Cloud AI.",
        "compose_link_ai.banner.disabled_title": "AI provider is not configured",
        "compose_link_ai.banner.disabled_subtitle": "Deterministic link hazard audit & templates remain active. Enable an AI provider in Settings for contextual synthesis.",
        "compose_link_ai.banner.open_settings": "AI Settings",
        "compose_link_ai.error_fmt": "AI request fell back to local analysis: %@",

        // Tabs
        "compose_link_ai.tab.audit": "Risk & External Access Audit",
        "compose_link_ai.tab.guide": "Bilingual Reference Guide",

        // Tab 1: Audit List
        "compose_link_ai.audit.audience_external": "External recipients detected — access-wall & leak rules enforced",
        "compose_link_ai.audit.audience_internal": "Internal / unspecified recipients — showing general link hygiene",
        "compose_link_ai.audit.glossary_fmt": "Glossary: %lld terms",
        "compose_link_ai.audit.empty_title": "No outbound URLs detected in this draft",
        "compose_link_ai.audit.empty_subtitle": "Paste links in your email body or load a demo sample to inspect leak hazards and generate a bilingual reference guide.",
        "compose_link_ai.audit.before": "Original",
        "compose_link_ai.audit.after": "Cleaned",
        "compose_link_ai.audit.access_note": "Access Note",
        "compose_link_ai.audit.recommendation": "Action",
        "compose_link_ai.audit.action.clean_url": "Clean URL",
        "compose_link_ai.audit.action.strip_secrets": "Strip Secret Params",
        "compose_link_ai.audit.action.remove_link": "Remove Link",
        "compose_link_ai.audit.action.copy_clean": "Copy Clean",
        "compose_link_ai.audit.action.copied": "Copied",
        "compose_link_ai.audit.load_demo": "Load Demo Draft",

        // Tab 2: Guide Workbench
        "compose_link_ai.guide.target_lang": "Recipient Language",
        "compose_link_ai.guide.tone": "Tone",
        "compose_link_ai.guide.format_markdown": "Markdown",
        "compose_link_ai.guide.format_plain": "Plain Text",
        "compose_link_ai.guide.regenerate": "Regenerate Guide",
        "compose_link_ai.guide.editor_title": "Reference Links & Access Guide",
        "compose_link_ai.guide.char_fmt": "%lld chars",
        "compose_link_ai.guide.back_title": "Native Back-Translation Verification",
        "compose_link_ai.guide.back_refresh": "Re-Verify",
        "compose_link_ai.guide.back_loading": "Verifying meaning in your native language…",
        "compose_link_ai.guide.back_same_lang": "Target language matches your native language; no back-translation needed.",

        // Footer
        "compose_link_ai.footer.copied": "Copied to clipboard",
        "compose_link_ai.footer.copy_clean_links": "Copy Clean Links",
        "compose_link_ai.footer.copy_guide": "Copy Guide",
        "compose_link_ai.footer.clean_only": "Clean Links Only",
        "compose_link_ai.footer.clean_and_insert": "Clean Links & Insert Bilingual Guide",
    ]

    public static let zhHansTable: [String: String] = [
        // Verdicts & Severities
        "compose_link_ai.verdict.ready": "可安全发送",
        "compose_link_ai.verdict.caution": "建议发前核查",
        "compose_link_ai.verdict.block": "存在泄漏 / 阻断风险",
        "compose_link_ai.severity.low": "低风险",
        "compose_link_ai.severity.medium": "中风险",
        "compose_link_ai.severity.high": "高风险",

        // Hazards
        "compose_link_ai.hazard.internal_or_staging": "内网 / 测试域名",
        "compose_link_ai.hazard.secret_query_param": "含敏感鉴权参数",
        "compose_link_ai.hazard.external_access_wall": "外部访问权限墙",
        "compose_link_ai.hazard.url_shortener": "短链接风险",
        "compose_link_ai.hazard.insecure_http": "明文 HTTP",
        "compose_link_ai.hazard.punycode_host": "Punycode 仿冒",
        "compose_link_ai.hazard.tracking_noise": "追踪参数冗余",

        // Tones
        "compose_link_ai.tone.concise": "精简直白",
        "compose_link_ai.tone.formal": "正式商务",
        "compose_link_ai.tone.client_friendly": "客户友好",

        // Strip Pill & Bar Summaries
        "compose_link_ai.pill.label": "AI 外链审计",
        "compose_link_ai.pill.help": "打开外链 AI 双语风险审计与参考链接卡片工作室",
        "compose_link_ai.strip.internal_fmt": "%lld 条内网/密钥链接",
        "compose_link_ai.strip.access_wall_fmt": "%lld 条权限墙提醒",
        "compose_link_ai.strip.shortener_fmt": "%lld 条短链",

        // Inline Drawer
        "compose_link_ai.drawer.title": "外链 AI 发前审计",
        "compose_link_ai.drawer.badge_ai": "实时 AI",
        "compose_link_ai.drawer.badge_local": "本地规则",
        "compose_link_ai.drawer.badge_demo": "演示模式",
        "compose_link_ai.drawer.count_internal_fmt": "内网 / 密钥：%lld",
        "compose_link_ai.drawer.count_access_fmt": "权限墙：%lld",
        "compose_link_ai.drawer.count_hygiene_fmt": "短链 / 追踪：%lld",
        "compose_link_ai.drawer.apply_clean": "一键净化追踪",
        "compose_link_ai.drawer.open_studio": "打开外链工作室",
        "compose_link_ai.drawer.dismiss": "收起",
        "compose_link_ai.drawer.no_hazards": "当前外链均无高危风险，您仍可在工作室中生成多语种参考链接与权限说明卡片。",
        "compose_link_ai.drawer.more_items_fmt": "另有 %lld 条链接请在工作室中查看",

        // Studio Sheet Header & Controls
        "compose_link_ai.sheet.title": "外链 AI 双语审计与参考链接工作室",
        "compose_link_ai.sheet.subtitle": "发前内网/密钥防泄漏、外部访问权限预警与多语种参考链接卡片生成",
        "compose_link_ai.sheet.done": "完成",
        "compose_link_ai.sheet.refresh": "重新 AI 审计",
        "compose_link_ai.sheet.auditing": "审计中…",
        "compose_link_ai.sheet.badge_live_local_fmt": "本地 AI · %@",
        "compose_link_ai.sheet.badge_live_cloud_fmt": "云端 AI · %@",
        "compose_link_ai.sheet.badge_cached": "已缓存",
        "compose_link_ai.sheet.badge_demo": "演示模式",
        "compose_link_ai.sheet.badge_fallback": "本地兜底",

        // Banners
        "compose_link_ai.banner.privacy_title": "仅本地隐私开关已拦截云端 AI 请求",
        "compose_link_ai.banner.privacy_subtitle": "当前展示确定性本地风险审计；如需云端语义审计，请在设置中配置本地端点或放行云端 AI。",
        "compose_link_ai.banner.disabled_title": "尚未配置 AI 模型服务",
        "compose_link_ai.banner.disabled_subtitle": "本地确定性外链审计与多语种模板已就绪；配置 AI 后可生成上下文感知的权限说明与深度核验。",
        "compose_link_ai.banner.open_settings": "AI 设置",
        "compose_link_ai.error_fmt": "AI 调用失败，已自动切换本地审计：%@",

        // Tabs
        "compose_link_ai.tab.audit": "风险与外部访问审计",
        "compose_link_ai.tab.guide": "多语种参考链接卡片",

        // Tab 1: Audit List
        "compose_link_ai.audit.audience_external": "检测到外部收件人 — 已启用权限墙与内网泄漏严审",
        "compose_link_ai.audit.audience_internal": "内部或未填写收件人 — 展示基础外链安全与净化建议",
        "compose_link_ai.audit.glossary_fmt": "术语表：%lld 条",
        "compose_link_ai.audit.empty_title": "草稿正文中暂无外链",
        "compose_link_ai.audit.empty_subtitle": "粘贴邮件链接或载入演示草稿，即可检查泄漏风险并生成收件人母语参考链接卡片。",
        "compose_link_ai.audit.before": "原链接",
        "compose_link_ai.audit.after": "净化后",
        "compose_link_ai.audit.access_note": "权限提示",
        "compose_link_ai.audit.recommendation": "建议操作",
        "compose_link_ai.audit.action.clean_url": "替换净链",
        "compose_link_ai.audit.action.strip_secrets": "剔除密钥参数",
        "compose_link_ai.audit.action.remove_link": "移除此链接",
        "compose_link_ai.audit.action.copy_clean": "复制净链",
        "compose_link_ai.audit.action.copied": "已复制",
        "compose_link_ai.audit.load_demo": "载入演示草稿",

        // Tab 2: Guide Workbench
        "compose_link_ai.guide.target_lang": "收件人语种",
        "compose_link_ai.guide.tone": "卡片语气",
        "compose_link_ai.guide.format_markdown": "Markdown",
        "compose_link_ai.guide.format_plain": "纯文本",
        "compose_link_ai.guide.regenerate": "重新生成卡片",
        "compose_link_ai.guide.editor_title": "参考链接与访问指引卡片",
        "compose_link_ai.guide.char_fmt": "%lld 字",
        "compose_link_ai.guide.back_title": "母语回译核验",
        "compose_link_ai.guide.back_refresh": "重新回译",
        "compose_link_ai.guide.back_loading": "正在使用您的母语回译核对权限描述…",
        "compose_link_ai.guide.back_same_lang": "目标语种与您的当前界面语种一致，无需额外回译。",

        // Footer
        "compose_link_ai.footer.copied": "已复制到剪贴板",
        "compose_link_ai.footer.copy_clean_links": "复制干净链接",
        "compose_link_ai.footer.copy_guide": "复制双语卡片",
        "compose_link_ai.footer.clean_only": "仅净化追踪链接",
        "compose_link_ai.footer.clean_and_insert": "净化链接并插入双语参考卡片",
    ]

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        return enTable[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static func guideHeading(for language: TranslationTargetLanguage) -> String {
        switch language {
        case .zhHans: return "参考链接与访问指引"
        case .ja: return "参照リンク・アクセス案内"
        case .ko: return "참고 링크 및 액세스 안내"
        case .fr: return "Liens de référence et guide d'accès"
        case .de: return "Referenzlinks & Zugriffshinweise"
        case .es: return "Enlaces de referencia y guía de acceso"
        case .en: return "Reference Links & Access Guide"
        }
    }

    public static func guideIntro(for language: TranslationTargetLanguage, tone: ComposeLinkAiGuideTone) -> String {
        switch (language, tone) {
        case (.zhHans, .concise): return "相关参考链接整理如下："
        case (.zhHans, .formal): return "以下为本次沟通涉及的官方参考链接及访问说明，敬请查阅："
        case (.zhHans, .clientFriendly): return "为方便您快速查阅，已将相关资料链接与访问方式整理如下："
        case (.ja, .concise): return "関連リンクは以下の通りです："
        case (.ja, .formal): return "本件に関する参照リンクおよびアクセス権限のご案内は以下の通りです："
        case (.ja, .clientFriendly): return "スムーズにご確認いただけるよう、関連リンクと閲覧方法をまとめました："
        case (.ko, .concise): return "참고 링크를 아래와 같이 정리해 드립니다:"
        case (.ko, .formal): return "본 메일과 관련된 공식 참고 링크 및 접근 권한 안내를 전달드립니다:"
        case (.ko, .clientFriendly): return "편리한 확인을 위해 관련 링크와 열람 가이드를 정리했습니다:"
        case (.fr, .concise): return "Voici les liens de référence :"
        case (.fr, .formal): return "Veuillez trouver ci-dessous les liens de référence ainsi que leurs modalités d'accès :"
        case (.fr, .clientFriendly): return "Pour faciliter votre lecture, voici les liens utiles et conseils d'accès :"
        case (.de, .concise): return "Nachfolgend die Referenzlinks:"
        case (.de, .formal): return "Nachstehend finden Sie die relevanten Referenzlinks einschließlich der Zugriffshinweise:"
        case (.de, .clientFriendly): return "Zur besseren Übersicht finden Sie hier alle wichtigen Links samt Zugriffshinweisen:"
        case (.es, .concise): return "Enlaces de referencia:"
        case (.es, .formal): return "A continuación se detallan los enlaces de referencia junto con las indicaciones de acceso:"
        case (.es, .clientFriendly): return "Para tu comodidad, aquí tienes los enlaces clave y notas de acceso:"
        case (.en, .concise): return "Reference links:"
        case (.en, .formal): return "Please find the reference links and access details summarized below:"
        case (.en, .clientFriendly): return "For your convenience, here are the clean reference links and access notes:"
        }
    }

    public static func guideNoSafeLinksNote(for language: TranslationTargetLanguage) -> String {
        switch language {
        case .zhHans: return "当前无可对外公开的参考链接（内网或含密钥链接已自动过滤）。"
        case .ja: return "外部共有可能な安全リンクはありません（社内・トークン付きリンクは除外済み）。"
        case .ko: return "외부 공유 가능한 안전 링크가 없습니다(내부/토큰 링크 자동 제외)."
        case .fr: return "Aucun lien public sûr à inclure (les liens internes ou sensibles ont été exclus)."
        case .de: return "Keine sicheren öffentlichen Links vorhanden (interne oder Token-Links ausgeschlossen)."
        case .es: return "No hay enlaces públicos seguros para incluir (enlaces internos o con credenciales excluidos)."
        case .en: return "No safe external links to include (internal or secret-bearing links were excluded)."
        }
    }

    public static func guideAccessNote(
        hazards: [ComposeLinkHazardKind],
        platformName: String?,
        language: TranslationTargetLanguage
    ) -> String {
        if hazards.contains(.externalAccessWall) {
            let name = platformName ?? "SaaS"
            switch language {
            case .zhHans: return "\(name) 链接：请确认已开启“知道链接的外部人员可查看”或附带导出副本。"
            case .ja: return "\(name) リンク：外部閲覧権限（リンクを知っている全員が閲覧可）をご確認ください。"
            case .ko: return "\(name) 링크: 외부 수신자가 별도 요청 없이 열람할 수 있는지 확인하세요."
            case .fr: return "Lien \(name) : vérifiez que l'accès en lecture externe est activé sans demande."
            case .de: return "\(name)-Link: Bitte externen Lesezugriff ohne Zugriffsanfrage aktivieren."
            case .es: return "Enlace de \(name): verifica que el acceso de solo lectura externo esté habilitado."
            case .en: return "\(name) link: verify 'Anyone with the link can view' is enabled to avoid access requests."
            }
        }
        if hazards.contains(.urlShortener) {
            switch language {
            case .zhHans: return "短链接（建议替换为完整官方域名链接）"
            case .ja: return "短縮URL（公式ドメインの完全なURLを推奨）"
            case .ko: return "단축 URL (공식 전체 URL 사용 권장)"
            case .fr: return "URL raccourcie (privilégiez le lien complet officiel)"
            case .de: return "Kurz-URL (vollständige offizielle URL empfohlen)"
            case .es: return "URL acortada (se recomienda usar el enlace completo oficial)"
            case .en: return "Shortened URL (consider expanding to full official URL)"
            }
        }
        switch language {
        case .zhHans: return "公开网页链接，无需登录即可直接访问"
        case .ja: return "公開リンク（ログイン不要で閲覧可能）"
        case .ko: return "공개 링크 (별도 로그인 없이 열람 가능)"
        case .fr: return "Lien public, accessible en lecture sans connexion"
        case .de: return "Öffentlicher Link, ohne Anmeldung lesbar"
        case .es: return "Enlace público, accesible sin iniciar sesión"
        case .en: return "Public link — viewable directly without sign-in"
        }
    }

    public static func defaultRecommendation(
        hazards: [ComposeLinkHazardKind],
        secretParams: [String],
        platformName: String?,
        strippedCount: Int,
        isZhUi: Bool
    ) -> String {
        if hazards.contains(.internalOrStaging) {
            return isZhUi
                ? "检测到内网或测试环境地址，发给外部收件人将无法打开且可能暴露内部拓扑，建议移除。"
                : "Internal or staging host cannot be reached externally and may expose internal topology — remove before sending."
        }
        if hazards.contains(.secretQueryParam) {
            let joined = secretParams.joined(separator: ", ")
            return isZhUi
                ? "URL 携带敏感凭据参数（\(joined)），请立即剔除密钥参数或更换公开只读链接。"
                : "Sensitive credential parameter (\(joined)) detected — strip secret params or replace with a clean public URL."
        }
        if hazards.contains(.punycodeHost) {
            return isZhUi
                ? "包含 Punycode 国际化域名，易触发反钓鱼拦截，请核对真实目标域名。"
                : "Punycode host detected — verify domain authenticity to avoid phishing quarantine."
        }
        if hazards.contains(.externalAccessWall) {
            let name = platformName ?? "SaaS"
            return isZhUi
                ? "收件人包含外部域名，建议检查 \(name) 分享权限为“外部可见”并在邮件中附注访问指引。"
                : "External recipients detected — confirm \(name) sharing allows view-only access without sign-in walls."
        }
        if hazards.contains(.urlShortener) {
            return isZhUi
                ? "短链接容易触发企业网关垃圾邮件评分，建议展开为完整可信域名。"
                : "URL shorteners often trigger enterprise spam filters — expand to the canonical destination URL."
        }
        if hazards.contains(.insecureHttp) {
            return isZhUi ? "建议升级为 HTTPS 加密链接以防传输拦截。" : "Upgrade to HTTPS if supported by the destination host."
        }
        if strippedCount > 0 {
            return isZhUi
                ? "建议移除 \(strippedCount) 个追踪参数，保持邮件正文整洁专业。"
                : "Strip \(strippedCount) tracking parameter(s) for cleaner, privacy-safe links."
        }
        return isZhUi ? "链接结构安全，可直接发送。" : "Link looks clean and safe to send."
    }

    public static func auditSummaries(
        verdict: ComposeLinkAiVerdict,
        itemCount: Int,
        blockCount: Int,
        wallCount: Int,
        trackedCount: Int,
        isExternal: Bool,
        subject: String,
        isZhUi: Bool
    ) -> (String, String) {
        if isZhUi {
            let primary: String = switch verdict {
            case .block: "发现 \(blockCount) 条高危外链（含内网/测试域名或敏感鉴权参数），建议发前移除或替换。"
            case .caution: "共扫描 \(itemCount) 条外链（\(wallCount) 条可能存在外部访问权限墙，\(trackedCount) 条含追踪参数）。"
            case .ready: itemCount == 0 ? "草稿暂未包含外链。" : "已扫描 \(itemCount) 条外链，未发现泄漏或权限墙阻断风险。"
            }
            let secondary = isExternal
                ? "已按外部收件人严格策略校验“\(subject.isEmpty ? "当前草稿" : subject)”的访问权限与参数。"
                : "当前未检测到外部收件人域名，建议发送前仍保持链接简洁并移除多余追踪参数。"
            return (primary, secondary)
        }
        let primary: String = switch verdict {
        case .block: "Blocked-level risk on \(blockCount) link(s): internal/staging host or secret query token detected."
        case .caution: "Audited \(itemCount) link(s): \(wallCount) external access-wall notice(s), \(trackedCount) tracked URL(s)."
        case .ready: itemCount == 0 ? "No outbound URLs detected in this draft." : "Audited \(itemCount) outbound link(s) — no leak or access-wall risks found."
        }
        let secondary = isExternal
            ? "External recipient domain detected; access permissions and leak guardrails are enforced."
            : "Internal or unspecified recipients; clean tracking parameters before sending."
        return (primary, secondary)
    }
}
