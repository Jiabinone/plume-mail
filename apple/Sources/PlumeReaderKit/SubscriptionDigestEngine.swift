import Foundation
import PlumeModels

/// Pure-Swift deterministic compiler, sanitizer, and tracking-free exporter
/// for the Subscription Digest Issue Studio.
public enum SubscriptionDigestEngine: Sendable {
    public static let defaultExcerptMaxLength: Int = 280
    public static let cjkCharsPerMinute: Double = 320.0
    public static let latinWordsPerMinute: Double = 220.0

    private static let htmlTagProbeRegex = try! NSRegularExpression(
        pattern: #"</?(?:p|div|br|span|a|table|tr|td|th|html|body|head|style|script|h[1-6]|ul|ol|li|strong|em|b|i|blockquote|img|hr)\b[^>]*>"#,
        options: [.caseInsensitive]
    )
    private static let urlInTextRegex = try! NSRegularExpression(
        pattern: #"https?://[^\s<>\"'\)\]]+"#,
        options: [.caseInsensitive]
    )
    private static let trackingParamNames: Set<String> = [
        "mc_eid", "mc_cid", "ref", "ref_src", "fbclid", "gclid", "yclid",
        "igshid", "mkt_tok", "vero_id", "hsenc", "hsmi", "_hsenc", "_hsmi",
        "oly_enc_id", "oly_anon_id", "s_kwcid", "ck_subscriber_id", "trk",
    ]
    private static let extraBoilerplateSubstrings: [String] = [
        "privacy policy", "terms of service", "update your profile",
        "email preferences", "隐私政策", "服务条款", "更新订阅偏好",
    ]
    private static let signalKeywords: [String] = [
        "launch", "launched", "release", "released", "announce", "announced",
        "raised", "funding", "billion", "million", "benchmark", "ship", "shipped",
        "update", "support", "reduce", "improve", "faster", "latency", "revenue",
        "growth", "open-source", "open source", "model", "api", "yield", "rate",
        "发布", "上线", "推出", "融资", "亿", "万", "提升", "降低", "支持",
        "开源", "模型", "增长", "同比", "环比", "突破", "重构", "要点", "总结",
    ]
    private static let topicKeywords: [(bucket: DigestTopicBucket, terms: [String])] = [
        (.techEngineering, [
            "swift", "rust", "code", "dev", "engineering", "software", "github",
            "ai", "llm", "ml", "infra", "cloud", "system", "database", "sqlite",
            "api", "compiler", "kubernetes", "k8s", "linux", "apple", "macos",
            "pragmatic", "bytebytego", "hacker", "async", "concurrency",
            "技术", "工程", "开发", "架构", "代码", "大模型", "开源", "系统", "算法", "前端", "后端",
        ]),
        (.productDesign, [
            "design", "product", "ux", "ui", "figma", "typography", "craft",
            "interface", "atelier", "prototype", "brand", "editorial", "pixel",
            "font", "variable fonts", "layout", "usability",
            "产品", "设计", "交互", "体验", "排版", "界面", "视觉", "审美",
        ]),
        (.businessVenture, [
            "startup", "venture", "vc", "founder", "saas", "growth", "strategy",
            "business", "acquisition", "ipo", "stratechery", "a16z", "sequoia",
            "series a", "series b", "series c", "funding", "memo",
            "商业", "创投", "创业", "融资", "战略", "增长", "公司", "并购", "独角兽",
        ]),
        (.financeMacro, [
            "finance", "macro", "market", "fed", "rate", "inflation", "bond",
            "equity", "stock", "etf", "earnings", "treasury", "gdp", "economy",
            "bloomberg", "ft.com", "wsj", "yield", "central bank",
            "金融", "宏观", "市场", "利率", "通胀", "财报", "股市", "投资", "经济", "汇率", "降息",
        ]),
    ]

    // MARK: - Compilation

    /// Compiles a deterministic digest issue from real messages and subscription sender summaries.
    public static func compileIssue(
        messages: [MessageSummary],
        subscriptions: [SubscriptionSenderSummary],
        bodyTextById: [String: String] = [:],
        window: DigestIssueWindow = .week,
        groupBy: DigestIssueGroupBy = .topic,
        unreadOnly: Bool = false,
        now: Date = Date(),
        localeCode: String = "en"
    ) -> SubscriptionDigestIssue {
        let subByAddr = buildSubscriptionIndex(subscriptions)
        let candidates = mergeCandidates(messages: messages, subscriptions: subscriptions)
        let cutoffTs = Int64(now.timeIntervalSince1970) - window.durationSeconds

        var seenIds: Set<String> = []
        var articles: [DigestArticleItem] = []

        for msg in candidates {
            guard !msg.id.isEmpty, seenIds.insert(msg.id).inserted else { continue }
            guard !msg.isDraft, !msg.isMuted else { continue }
            let lowerFolder = msg.folderPath.lowercased()
            if lowerFolder == "trash" || lowerFolder == "spam" || lowerFolder == "junk" { continue }

            let normAddr = SubscriptionFeedEngine.normalizeAddress(msg.from.address)
            let matchedSub = subByAddr[normAddr]
            if let matchedSub, matchedSub.isUnsubscribed { continue }
            guard msg.dateTs >= cutoffTs else { continue }

            let isUnread = !msg.isRead
            if unreadOnly && !isUnread { continue }

            let senderName = resolveSenderName(msg: msg, matchedSub: matchedSub)
            let rawContent = resolveRawBody(msg: msg, bodyTextById: bodyTextById)
            let cleaned = sanitizeText(rawContent)
            let excerpt = SubscriptionFeedEngine.cleanExcerpt(
                cleaned.isEmpty ? sanitizeText(msg.subject) : cleaned,
                maxLength: defaultExcerptMaxLength
            )
            let takeaways = extractTakeaways(from: cleaned, subject: msg.subject, maxCount: 2)
            let readingBasis = [msg.subject, cleaned.isEmpty ? excerpt : cleaned]
                .filter { !$0.isEmpty }.joined(separator: " ")

            articles.append(
                DigestArticleItem(
                    id: msg.id,
                    messageId: msg.id,
                    senderName: senderName,
                    senderAddr: normAddr.isEmpty ? msg.from.address : normAddr,
                    subject: msg.subject,
                    publishedTs: msg.dateTs,
                    isUnread: isUnread,
                    readingMinutes: estimateReadingMinutes(for: readingBasis),
                    excerpt: excerpt,
                    takeaways: takeaways,
                    topicBucket: classifyTopic(
                        senderAddr: normAddr.isEmpty ? msg.from.address : normAddr,
                        senderName: senderName,
                        subject: msg.subject,
                        body: cleaned
                    ),
                    accountId: msg.accountId,
                    sourceSummary: msg
                )
            )
        }

        let sections = buildSections(from: articles, groupBy: groupBy, localeCode: localeCode)
        return SubscriptionDigestIssue(
            issueTitle: window.localizedIssueTitle(localeCode: localeCode),
            generatedAt: now,
            window: window,
            groupBy: groupBy,
            unreadOnly: unreadOnly,
            totalArticles: sections.reduce(0) { $0 + $1.articles.count },
            totalUnread: sections.reduce(0) { $0 + $1.unreadCount },
            totalReadingMinutes: sections.reduce(0) { $0 + $1.totalMinutes },
            sections: sections
        )
    }

    // MARK: - Cleaning, Reading Time, Takeaways & Classification

    /// Strips HTML markup, newsletter boilerplate, and URL tracking query parameters.
    public static func sanitizeText(_ raw: String) -> String {
        guard !raw.isEmpty else { return "" }
        let range = NSRange(raw.startIndex..<raw.endIndex, in: raw)
        let decoded = htmlTagProbeRegex.firstMatch(in: raw, options: [], range: range) != nil
            ? SubscriptionFeedEngine.plainTextFromHtml(raw)
            : SubscriptionFeedEngine.cleanBodyText(raw)

        let entityFixed = decoded
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&#x27;", with: "'")
            .replacingOccurrences(of: "&hellip;", with: "…")
            .replacingOccurrences(of: "&rsquo;", with: "’")
            .replacingOccurrences(of: "&lsquo;", with: "‘")
            .replacingOccurrences(of: "&rdquo;", with: "”")
            .replacingOccurrences(of: "&ldquo;", with: "“")

        let filteredLines = entityFixed
            .components(separatedBy: "\n")
            .filter { line in
                let lower = line.lowercased()
                return !(extraBoilerplateSubstrings.contains(where: { lower.contains($0) }) && line.count <= 140)
            }
            .joined(separator: "\n")

        return cleanTrackingUrls(in: filteredLines).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Removes known tracking query parameters (`utm_*`, `mc_eid`, `ref`, etc.) from a URL string.
    public static func stripTrackingParameters(from urlString: String) -> String {
        guard var components = URLComponents(string: urlString),
              let items = components.queryItems, !items.isEmpty else {
            return urlString
        }
        let kept = items.filter { item in
            let name = item.name.lowercased()
            return !name.hasPrefix("utm_") && !trackingParamNames.contains(name)
        }
        components.queryItems = kept.isEmpty ? nil : kept
        return components.string ?? urlString
    }

    /// Computes mixed Chinese (320 chars/min) and English (220 words/min) reading time (>= 1 min).
    public static func estimateReadingMinutes(for text: String) -> Int {
        let counts = ReaderOutlineExtractor.countWordsAndCjkChars(in: text)
        let rawMinutes = (Double(counts.cjkCharCount) / cjkCharsPerMinute)
            + (Double(counts.wordCount) / latinWordsPerMinute)
        return max(1, Int(rawMinutes.rounded()))
    }

    /// Extracts 1–2 high-information-density takeaway sentences from cleaned body text.
    public static func extractTakeaways(from text: String, subject: String = "", maxCount: Int = 2) -> [String] {
        guard maxCount > 0 else { return [] }
        let cleanSubject = subject.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let candidates = splitCandidateSentences(from: text)
        guard !candidates.isEmpty else { return [] }

        var scored: [(index: Int, score: Int, text: String)] = []
        for (idx, rawSentence) in candidates.enumerated() {
            let trimmed = rawSentence.trimmingCharacters(in: .whitespacesAndNewlines)
            let lower = trimmed.lowercased()
            guard !trimmed.isEmpty, lower != cleanSubject,
                  !lower.hasPrefix("http://"), !lower.hasPrefix("https://") else { continue }
            let counts = ReaderOutlineExtractor.countWordsAndCjkChars(in: trimmed)
            guard counts.cjkCharCount >= 8 || trimmed.count >= 18 else { continue }

            var score = trimmed.range(of: #"\d|%|\$|¥|€"#, options: .regularExpression) != nil ? 3 : 0
            var keywordHits = 0
            for kw in signalKeywords where lower.contains(kw) {
                keywordHits += 1
                if keywordHits >= 3 { break }
            }
            score += keywordHits * 2
            if (24...180).contains(trimmed.count) { score += 2 } else if trimmed.count > 240 { score -= 1 }
            scored.append((index: idx, score: score, text: trimmed))
        }

        let top = scored
            .sorted { $0.score != $1.score ? $0.score > $1.score : $0.index < $1.index }
            .prefix(maxCount)
            .sorted { $0.index < $1.index }

        var seen: Set<String> = []
        return top.compactMap { entry in
            let compact = SubscriptionFeedEngine.cleanExcerpt(entry.text, maxLength: 180)
            guard !compact.isEmpty, seen.insert(compact.lowercased()).inserted else { return nil }
            return compact
        }
    }

    /// Deterministically maps a dispatch into one of 5 bilingual topic buckets.
    public static func classifyTopic(senderAddr: String, senderName: String, subject: String, body: String = "") -> DigestTopicBucket {
        let headerBlob = "\(senderAddr) \(senderName) \(subject)".lowercased()
        let bodyBlob = body.lowercased()
        var bestBucket: DigestTopicBucket = .generalBrief
        var bestScore = 0
        for entry in topicKeywords {
            var score = 0
            for term in entry.terms {
                if headerBlob.contains(term) { score += 2 } else if bodyBlob.contains(term) { score += 1 }
            }
            if score > bestScore { bestScore = score; bestBucket = entry.bucket }
        }
        return bestBucket
    }

    // MARK: - Tracking-Free Exporters

    /// Renders a tracking-free Markdown digest with TOC anchors and `plume://message/<id>` deep links.
    public static func renderMarkdown(issue: SubscriptionDigestIssue, localeCode: String = "en") -> String {
        var lines: [String] = ["# \(issue.issueTitle)", ""]
        let generatedLabel = formattedTimestamp(issue.generatedAt, localeCode: localeCode)
        lines.append("- \(SubscriptionDigestL10n.formatted("subs_digest.doc.generated_at", localeCode: localeCode, generatedLabel))")
        lines.append("- \(SubscriptionDigestL10n.formatted("subs_digest.stats.articles", localeCode: localeCode, Int64(issue.totalArticles))) · \(SubscriptionDigestL10n.formatted("subs_digest.stats.unread", localeCode: localeCode, Int64(issue.totalUnread))) · \(SubscriptionDigestL10n.formatted("subs_digest.stats.minutes", localeCode: localeCode, Int64(issue.totalReadingMinutes)))")
        lines.append("")
        lines.append("## \(SubscriptionDigestL10n.string("subs_digest.doc.toc_heading", localeCode: localeCode))")
        lines.append("")

        for section in issue.sections {
            let meta = SubscriptionDigestL10n.formatted("subs_digest.toc.section_meta", localeCode: localeCode, Int64(section.articles.count), Int64(section.totalMinutes))
            lines.append("- [\(section.title)](#\(markdownAnchor(for: section.title))) — \(meta)")
        }

        for section in issue.sections {
            lines.append("")
            lines.append("## \(section.title)")
            if !section.subtitle.isEmpty { lines.append("*\(section.subtitle)*") }
            for article in section.articles {
                let dateText = formattedTimestamp(article.publishedDate, localeCode: localeCode)
                let minText = SubscriptionDigestL10n.formatted("subs_digest.article.reading_minutes", localeCode: localeCode, Int64(article.readingMinutes))
                let deepLink = PlumeDeepLinkBuilder.messageURLString(id: article.messageId, accountId: article.accountId)
                lines.append("")
                lines.append("### \(article.subject)")
                lines.append("**\(article.senderName)** (`\(article.senderAddr)`) · \(dateText) · \(minText)")
                if !article.takeaways.isEmpty {
                    lines.append("")
                    for takeaway in article.takeaways { lines.append("> \(takeaway)") }
                }
                if !article.excerpt.isEmpty { lines.append(""); lines.append(article.excerpt) }
                lines.append("")
                lines.append("[\(SubscriptionDigestL10n.string("subs_digest.doc.open_in_plume", localeCode: localeCode))](\(deepLink))")
            }
        }

        lines.append("")
        lines.append("---")
        lines.append("*\(SubscriptionDigestL10n.string("subs_digest.doc.tracking_free_footer", localeCode: localeCode))*")
        return lines.joined(separator: "\n")
    }

    /// Renders a self-contained, strict-XSS-escaped, paper-toned magazine HTML document with zero external requests.
    public static func renderPrintableHTML(issue: SubscriptionDigestIssue, localeCode: String = "en") -> String {
        let esc = MarkdownEmailRenderer.escapeHTMLText
        let escAttr = MarkdownEmailRenderer.escapeHTMLAttribute
        let lang = localeCode.lowercased().hasPrefix("zh") ? "zh-Hans" : "en"
        let generatedLabel = formattedTimestamp(issue.generatedAt, localeCode: localeCode)

        var html: [String] = [
            "<!DOCTYPE html>", "<html lang=\"\(escAttr(lang))\">", "<head>",
            "<meta charset=\"utf-8\" />", "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\" />",
            "<title>\(esc(issue.issueTitle))</title>", printableCssBlock(), "</head>", "<body>", "<main class=\"page\">",
            "<header class=\"masthead\">", "<h1>\(esc(issue.issueTitle))</h1>",
            "<p class=\"meta\">\(esc(SubscriptionDigestL10n.formatted("subs_digest.doc.generated_at", localeCode: localeCode, generatedLabel))) · \(esc(SubscriptionDigestL10n.formatted("subs_digest.stats.articles", localeCode: localeCode, Int64(issue.totalArticles)))) · \(esc(SubscriptionDigestL10n.formatted("subs_digest.stats.minutes", localeCode: localeCode, Int64(issue.totalReadingMinutes))))</p>",
            "</header>",
            "<nav class=\"toc\"><h2>\(esc(SubscriptionDigestL10n.string("subs_digest.doc.toc_heading", localeCode: localeCode)))</h2><ul>",
        ]
        for section in issue.sections {
            let sid = escAttr("sec-" + markdownAnchor(for: section.id))
            let meta = SubscriptionDigestL10n.formatted("subs_digest.toc.section_meta", localeCode: localeCode, Int64(section.articles.count), Int64(section.totalMinutes))
            html.append("<li><a href=\"#\(sid)\">\(esc(section.title))</a> <span>\(esc(meta))</span></li>")
        }
        html.append("</ul></nav>")

        for section in issue.sections {
            let sid = escAttr("sec-" + markdownAnchor(for: section.id))
            html.append("<section id=\"\(sid)\" class=\"issue-section\">")
            html.append("<div class=\"section-head\"><h2>\(esc(section.title))</h2><span class=\"section-sub\">\(esc(section.subtitle))</span></div>")
            for article in section.articles {
                let dateText = formattedTimestamp(article.publishedDate, localeCode: localeCode)
                let minText = SubscriptionDigestL10n.formatted("subs_digest.article.reading_minutes", localeCode: localeCode, Int64(article.readingMinutes))
                let deepLink = PlumeDeepLinkBuilder.messageURLString(id: article.messageId, accountId: article.accountId)
                html.append("<article class=\"card\">")
                html.append("<div class=\"card-meta\"><strong>\(esc(article.senderName))</strong> · <span>\(esc(dateText))</span> · <span>\(esc(minText))</span></div>")
                html.append("<h3>\(esc(article.subject))</h3>")
                if !article.takeaways.isEmpty {
                    html.append("<blockquote class=\"takeaways\">")
                    for takeaway in article.takeaways { html.append("<p>\(esc(takeaway))</p>") }
                    html.append("</blockquote>")
                }
                if !article.excerpt.isEmpty { html.append("<p class=\"excerpt\">\(esc(article.excerpt))</p>") }
                html.append("<p class=\"card-link\"><a href=\"\(escAttr(deepLink))\">\(esc(SubscriptionDigestL10n.string("subs_digest.doc.open_in_plume", localeCode: localeCode)))</a></p>")
                html.append("</article>")
            }
            html.append("</section>")
        }

        html.append("<footer class=\"colophon\">\(esc(SubscriptionDigestL10n.string("subs_digest.doc.tracking_free_footer", localeCode: localeCode)))</footer>")
        html.append("</main></body></html>")
        return html.joined(separator: "\n")
    }

    // MARK: - Demo Fixtures

    /// High-quality bilingual demo fixtures for `--demo` mode (7 dispatches across 24h / 7d / 30d).
    public static func demoIssueFixtures(
        now: Date = Date(),
        localeCode: String = "en"
    ) -> (messages: [MessageSummary], subscriptions: [SubscriptionSenderSummary], bodyTextById: [String: String]) {
        let nowTs = Int64(now.timeIntervalSince1970)
        let isZh = localeCode.lowercased().hasPrefix("zh")

        let specs: [(id: String, name: String, addr: String, subject: String, age: Int64, read: Bool, body: String)] = [
            (
                "demo-digest-1", "Pragmatic Engineering", "issue@pragmatic.dev",
                isZh ? "Swift 6.2 并发模型与本地 SQLite 零延迟架构" : "Swift 6.2 Concurrency & Local-First SQLite Checkpoints",
                4 * 3_600, false,
                isZh
                    ? "View in browser\n苹果本周发布 Swift 6.2 工具链更新，增量编译速度提升 38%，并显著降低跨 Actor 调度开销。团队实测显示，在 WAL 模式下将读事务延迟控制在 1.4ms 以内可让桌面邮件检索保持 120fps 响应。\n点击此处退订 · https://pragmatic.dev/swift62?utm_source=email&id=12"
                    : "View in browser\nApple shipped Swift 6.2 toolchain improvements with 38% faster incremental builds and lower actor hop overhead. Benchmarks show keeping WAL read transactions under 1.4ms preserves 120fps scrolling in local-first mail clients.\nRead more at https://pragmatic.dev/swift62?utm_source=digest&mc_eid=demo1\nUnsubscribe anytime."
            ),
            (
                "demo-digest-2", "Atelier Typography", "notes@atelierdesign.io",
                isZh ? "杂志级暗黑界面与可变字体排版细节" : "Editorial Dark Mode & Optical Variable Typography",
                11 * 3_600, false,
                isZh
                    ? "新一代桌面阅读器正减少纯黑背景的使用，转而采用 3 级暖石板灰提升 24% 长文可读性。通过微调中文标点挤压与数字等宽对齐，目录栏与正文之间能形成自然的出版物节奏。"
                    : "Modern desktop reading studios are replacing pure black backgrounds with 3-tier warm slate surfaces, improving long-form legibility by 24%. Pairing optical tracking with tabular numerals gives tables of contents magazine-grade rhythm."
            ),
            (
                "demo-digest-3", "Venture Memo", "dispatch@venturememo.co",
                isZh ? "AI 原生生产力工具获 4,200 万美元 B 轮融资" : "Local AI Workspace Tools Raise $42M Series B",
                2 * 86_400, false,
                isZh
                    ? "本周多家专注隐私与端侧推理的办公软件完成 4,200 万美元融资，年化留存率达 94%。投资人普遍认为，将高频自动化与离线可用性结合的产品正在替代传统云端 SaaS。"
                    : "Privacy-first desktop workspaces closed $42M in Series B funding this week after posting 94% annual net retention. Investors highlighted offline reliability and zero-token deterministic triage as core moats."
            ),
            (
                "demo-digest-4", "Macro Wire", "brief@macrowire.fm",
                isZh ? "美联储利率路径与十年期美债收益率复盘" : "Treasury Yields, Rate Cuts & Q3 Liquidity Outlook",
                3 * 86_400, true,
                isZh
                    ? "十年期美债收益率本周回落 14 个基点至 4.08%，市场对年内降息 50bps 的定价升至 72%。科技板块自由现金流估值弹性因此扩大。"
                    : "10-year Treasury yields eased 14 bps to 4.08% this week as futures priced in a 72% probability of 50 bps easing. Lower discount rates continue to support high-margin software cash flows."
            ),
            (
                "demo-digest-5", "Rust Systems Weekly", "weekly@rustsys.org",
                isZh ? "零拷贝 IMAP 解析器与内存安全实践" : "Zero-Copy IMAP Parsers & Memory-Safe Mail Engines",
                5 * 86_400, false,
                isZh
                    ? "新版流式 MIME 解析器通过零拷贝切片将内存峰值降低 62%，在 10 万封本地归档同步场景下保持 0 unsafe 代码。"
                    : "A streaming MIME parser redesign cut peak RSS memory by 62% across 100k-message local archive syncs while keeping zero unsafe blocks."
            ),
            (
                "demo-digest-6", "Weekend Reading Club", "editors@weekendclub.press",
                isZh ? "周末长读：慢阅读与信息节食指南" : "Weekend Essay: Slow Reading & Information Hygiene",
                6 * 86_400, true,
                isZh
                    ? "每周将零散通讯合并为单一合刊阅读，能减少 65% 上下文切换疲劳，让深度思考回归清晨咖啡时光。"
                    : "Bundling scattered dispatches into one calm weekend edition cuts context-switching fatigue by 65% and restores deliberate morning reading."
            ),
            (
                "demo-digest-7", "Global Cloud Radar", "radar@cloudarch.net",
                isZh ? "多区域边缘缓存冷启动优化实测" : "Edge Cache Cold-Start Latency Benchmark Report",
                14 * 86_400, false,
                isZh
                    ? "最新跨区域基准测试显示，预热快照可将冷启动延迟从 480ms 降至 95ms，节省 31% 计算开销。"
                    : "Cross-region benchmarks show pre-warmed snapshots cut cold-start latency from 480ms to 95ms while reducing compute spend by 31%."
            ),
        ]

        var messages: [MessageSummary] = []
        var subscriptions: [SubscriptionSenderSummary] = []
        var bodyTextById: [String: String] = [:]

        for spec in specs {
            let ts = nowTs - spec.age
            let cleanSnippet = SubscriptionFeedEngine.cleanExcerpt(sanitizeText(spec.body), maxLength: 180)
            messages.append(
                MessageSummary(
                    id: spec.id, accountId: "demo-account", folderPath: "INBOX", uid: 100,
                    threadId: "thread-\(spec.id)", subject: spec.subject,
                    from: EmailAddress(name: spec.name, address: spec.addr),
                    to: [EmailAddress(name: "Reader", address: "demo@plume.local")],
                    dateTs: ts, snippet: cleanSnippet, isRead: spec.read, isStarred: false,
                    isDraft: false, hasAttachments: false, needsReply: false,
                    category: .newsletters, unsubscribeUrl: "https://example.com/unsub", unsubscribeOneClick: true
                )
            )
            subscriptions.append(
                SubscriptionSenderSummary(
                    senderAddr: spec.addr, senderName: spec.name, accountId: "demo-account",
                    category: .newsletters, totalCount: 12, recent30dCount: 4,
                    unreadCount: spec.read ? 0 : 1, readRatePct: spec.read ? 85 : 55, isInactive: false,
                    latestMessageId: spec.id, latestSubject: spec.subject, latestDateTs: ts,
                    unsubscribeUrl: "https://example.com/unsub", unsubscribeOneClick: true
                )
            )
            bodyTextById[spec.id] = spec.body
        }
        return (messages, subscriptions, bodyTextById)
    }

    // MARK: - Private Helpers

    private static func buildSubscriptionIndex(_ subscriptions: [SubscriptionSenderSummary]) -> [String: SubscriptionSenderSummary] {
        var dict: [String: SubscriptionSenderSummary] = [:]
        for sub in subscriptions {
            let norm = SubscriptionFeedEngine.normalizeAddress(sub.senderAddr)
            if !norm.isEmpty { dict[norm] = sub }
        }
        return dict
    }

    private static func mergeCandidates(messages: [MessageSummary], subscriptions: [SubscriptionSenderSummary]) -> [MessageSummary] {
        var combined = messages
        var existingIds = Set(messages.map(\.id))
        for sub in subscriptions where !sub.isUnsubscribed && !sub.latestMessageId.isEmpty {
            guard existingIds.insert(sub.latestMessageId).inserted else { continue }
            combined.append(
                MessageSummary(
                    id: sub.latestMessageId, accountId: sub.accountId, folderPath: "INBOX", uid: 0,
                    threadId: "sub-\(sub.latestMessageId)", subject: sub.latestSubject,
                    from: EmailAddress(name: sub.senderName, address: sub.senderAddr), to: [],
                    dateTs: sub.latestDateTs, snippet: sub.latestSubject, isRead: sub.unreadCount == 0,
                    isStarred: false, isDraft: false, hasAttachments: false, needsReply: false,
                    category: sub.category, unsubscribeUrl: sub.unsubscribeUrl,
                    unsubscribeMailto: sub.unsubscribeMailto, unsubscribeOneClick: sub.unsubscribeOneClick
                )
            )
        }
        return combined
    }

    private static func resolveSenderName(msg: MessageSummary, matchedSub: SubscriptionSenderSummary?) -> String {
        let raw = msg.from.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !raw.isEmpty { return raw }
        return matchedSub?.displayName ?? msg.from.address
    }

    private static func resolveRawBody(msg: MessageSummary, bodyTextById: [String: String]) -> String {
        if let full = bodyTextById[msg.id]?.trimmingCharacters(in: .whitespacesAndNewlines), !full.isEmpty { return full }
        let snippet = msg.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
        return snippet.isEmpty ? msg.subject : snippet
    }

    private static func cleanTrackingUrls(in text: String) -> String {
        let nsText = text as NSString
        let matches = urlInTextRegex.matches(in: text, options: [], range: NSRange(location: 0, length: nsText.length))
        guard !matches.isEmpty else { return text }
        var result = text
        for match in matches.reversed() {
            guard let swiftRange = Range(match.range, in: result) else { continue }
            var rawUrl = String(result[swiftRange])
            var trailing = ""
            while let last = rawUrl.last, [".", ",", ";", ":"].contains(last) {
                trailing.insert(last, at: trailing.startIndex)
                rawUrl.removeLast()
            }
            result.replaceSubrange(swiftRange, with: stripTrackingParameters(from: rawUrl) + trailing)
        }
        return result
    }

    private static func splitCandidateSentences(from text: String) -> [String] {
        var sentences: [String] = []
        for paragraph in text.components(separatedBy: "\n") {
            let trimmed = paragraph.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            trimmed.enumerateSubstrings(in: trimmed.startIndex..<trimmed.endIndex, options: [.bySentences]) { sub, _, _, _ in
                if let s = sub?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty { sentences.append(s) }
            }
        }
        return sentences
    }

    private static func buildSections(
        from articles: [DigestArticleItem],
        groupBy: DigestIssueGroupBy,
        localeCode: String
    ) -> [DigestIssueSection] {
        let sorted = articles.sorted { $0.publishedTs != $1.publishedTs ? $0.publishedTs > $1.publishedTs : $0.messageId < $1.messageId }
        switch groupBy {
        case .topic:
            var grouped: [DigestTopicBucket: [DigestArticleItem]] = [:]
            for article in sorted { grouped[article.topicBucket, default: []].append(article) }
            return DigestTopicBucket.allCases.compactMap { bucket in
                guard let list = grouped[bucket], !list.isEmpty else { return nil }
                let totalMin = list.reduce(0) { $0 + $1.readingMinutes }
                let subtitle = SubscriptionDigestL10n.formatted("subs_digest.section.subtitle_topic", localeCode: localeCode, Int64(list.count), Int64(totalMin))
                return DigestIssueSection(
                    id: "topic-\(bucket.rawValue)", title: bucket.localizedTitle(localeCode: localeCode),
                    subtitle: subtitle, articles: list, totalMinutes: totalMin, unreadCount: list.filter(\.isUnread).count
                )
            }
        case .sender:
            var grouped: [String: [DigestArticleItem]] = [:]
            for article in sorted { grouped[article.senderAddr.isEmpty ? article.senderName : article.senderAddr, default: []].append(article) }
            return grouped.map { key, list in
                DigestIssueSection(
                    id: "sender-\(key)", title: list.first?.senderName ?? key, subtitle: key,
                    articles: list, totalMinutes: list.reduce(0) { $0 + $1.readingMinutes }, unreadCount: list.filter(\.isUnread).count
                )
            }.sorted { lhs, rhs in
                let lt = lhs.articles.first?.publishedTs ?? 0
                let rt = rhs.articles.first?.publishedTs ?? 0
                return lt != rt ? lt > rt : lhs.title.localizedStandardCompare(rhs.title) == .orderedAscending
            }
        }
    }

    private static func markdownAnchor(for title: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        var out = ""
        var prevDash = false
        for scalar in title.lowercased().unicodeScalars {
            if allowed.contains(scalar) { out.append(Character(scalar)); prevDash = false }
            else if !prevDash && !out.isEmpty { out.append("-"); prevDash = true }
        }
        return out.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
    }

    private static func formattedTimestamp(_ date: Date, localeCode: String) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: localeCode.lowercased().hasPrefix("zh") ? "zh_Hans" : "en_US")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter.string(from: date)
    }

    private static func printableCssBlock() -> String {
        """
        <style>
        :root { color-scheme: light dark; --bg: #faf8f4; --card: #ffffff; --ink: #1e222b; --muted: #5a6270; --border: #e5e2da; --accent: #3657d6; --quote: #f2f4fa; }
        @media (prefers-color-scheme: dark) { :root { --bg: #16181e; --card: #20232b; --ink: #f0f2f7; --muted: #9da4b4; --border: #2f3442; --accent: #7a96ff; --quote: #262b38; } }
        @media print { :root { --bg: #ffffff; --card: #ffffff; --ink: #111111; --muted: #555555; --border: #dddddd; --accent: #1d3fa8; --quote: #f5f7fb; } body { padding: 0; } }
        * { box-sizing: border-box; }
        body { margin: 0; padding: 32px 20px; background: var(--bg); color: var(--ink); font-family: -apple-system, BlinkMacSystemFont, "PingFang SC", "Helvetica Neue", sans-serif; line-height: 1.65; }
        .page { max-width: 760px; margin: 0 auto; }
        .masthead { border-bottom: 2px solid var(--ink); padding-bottom: 16px; margin-bottom: 24px; }
        .masthead h1 { margin: 0 0 6px; font-size: 28px; letter-spacing: -0.02em; font-family: Georgia, "Songti SC", serif; }
        .meta { margin: 0; color: var(--muted); font-size: 13px; }
        .toc { background: var(--card); border: 1px solid var(--border); border-radius: 10px; padding: 14px 18px; margin-bottom: 28px; }
        .toc h2 { margin: 0 0 8px; font-size: 13px; text-transform: uppercase; letter-spacing: 0.06em; color: var(--muted); }
        .toc ul { margin: 0; padding-left: 18px; }
        .toc li { margin: 4px 0; font-size: 14px; }
        .toc a { color: var(--accent); text-decoration: none; font-weight: 600; }
        .toc span { color: var(--muted); font-size: 12px; margin-left: 6px; }
        .issue-section { margin-bottom: 32px; }
        .section-head { display: flex; align-items: baseline; justify-content: space-between; border-bottom: 1px solid var(--border); padding-bottom: 6px; margin-bottom: 14px; }
        .section-head h2 { margin: 0; font-size: 18px; }
        .section-sub { color: var(--muted); font-size: 12px; }
        .card { background: var(--card); border: 1px solid var(--border); border-radius: 10px; padding: 16px 18px; margin-bottom: 14px; page-break-inside: avoid; }
        .card-meta { font-size: 12px; color: var(--muted); margin-bottom: 4px; }
        .card h3 { margin: 0 0 10px; font-size: 16px; line-height: 1.35; }
        .takeaways { margin: 0 0 10px; padding: 8px 12px; border-left: 3px solid var(--accent); background: var(--quote); border-radius: 0 6px 6px 0; font-size: 13.5px; }
        .takeaways p { margin: 2px 0; }
        .excerpt { margin: 0 0 10px; font-size: 14px; }
        .card-link { margin: 0; font-size: 12.5px; }
        .card-link a { color: var(--accent); text-decoration: none; font-weight: 600; }
        .colophon { margin-top: 36px; padding-top: 12px; border-top: 1px solid var(--border); font-size: 12px; color: var(--muted); text-align: center; }
        </style>
        """
    }
}
