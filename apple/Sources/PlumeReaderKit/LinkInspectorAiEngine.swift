import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Foundation + NaturalLanguage zero-network forensic engine for outbound email links.
/// Never opens, fetches, or pings any inspected URL.
public enum LinkInspectorAiEngine: Sendable {
    public static let maxAuditedLinks = 25
    public static let maxGlossaryEntries = 14

    private static let redirectParamKeys: Set<String> = [
        "redirect", "redirect_uri", "redirect_url", "url", "next", "continue",
        "return_to", "returnto", "target", "dest", "destination", "goto", "to", "u", "r", "callback",
    ]
    private static let authTokenKeys: Set<String> = [
        "token", "auth", "session", "sid", "jwt", "code", "ticket",
        "key", "sig", "signature", "access_token", "id_token", "sso", "nonce",
    ]
    private static let emailIdentityKeys: Set<String> = [
        "email", "e", "recipient", "sub", "subscriber", "mc_eid", "mkt_tok", "h", "hash", "em", "lead_id",
    ]
    private static let userIdentifierKeys: Set<String> = [
        "uid", "user_id", "userid", "account_id", "member_id", "customer_id", "cid", "eid", "pid", "rid", "contact_id",
    ]
    private static let campaignTrackerExactKeys: Set<String> = [
        "fbclid", "gclid", "dclid", "msclkid", "mc_cid", "igshid", "vero_id", "vero_conv",
        "_hsenc", "_hsmi", "hsctatracking", "spm", "si", "ref_src", "ref_url", "yclid",
        "wickedid", "oly_anon_id", "oly_enc_id", "campaign",
    ]
    private static let sensitiveActionSegments: [String] = [
        "/login", "/signin", "/sign-in", "/oauth", "/sso", "/verify", "/reset",
        "/password", "/billing", "/invoice", "/payment", "/checkout", "/download", "/unsubscribe",
    ]
    private static let multiLabelTlds: Set<String> = [
        "co.uk", "org.uk", "ac.uk", "com.cn", "net.cn", "org.cn", "co.jp", "ne.jp",
        "or.jp", "com.au", "net.au", "co.kr", "com.tw", "com.hk", "com.sg", "com.br", "co.in",
    ]

    private static let rawHttpRegex = try! NSRegularExpression(pattern: #"https?://[^\s<>"'\)\]]+"#, options: [.caseInsensitive])
    private static let referenceTokenRegex = try! NSRegularExpression(pattern: #"(?:INV|ORD|CASE|REF|TICKET|PO)[-#]?[A-Z0-9]{3,16}|\b\d{4,10}\b"#, options: [.caseInsensitive])
    private static let currencyAmountRegex = try! NSRegularExpression(pattern: #"(?:US\$|HK\$|USD|EUR|GBP|JPY|RMB|CNY|[$€£¥￥])\s?\d[\d,]*(?:\.\d{1,2})?"#, options: [.caseInsensitive])

    // MARK: - Hashing & SQLite KV Cache

    public static func fnv1a64(_ input: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in input.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
        return String(format: "%016llx", hash)
    }

    public static func cacheKey(
        summary: MessageLinkAuditSummary, subject: String, senderAddress: String,
        targetLanguage: TranslationTargetLanguage, glossaryFingerprint: String
    ) -> String {
        let linkPayload = summary.links.prefix(maxAuditedLinks).map { "\($0.anchorText)|\($0.rawUrl)|\($0.riskLevel.rawValue)" }.joined(separator: "\n")
        let fp = fnv1a64("\(senderAddress.lowercased())|\(subject)|\(linkPayload)")
        return "link_audit_ai_v1:\(fp):\(targetLanguage.rawValue):\(glossaryFingerprint.isEmpty ? "none" : glossaryFingerprint)"
    }

    public static func encodeCache(_ envelope: LinkInspectorAiCacheEnvelope) -> String? {
        guard !envelope.report.isDemoFallback, !envelope.report.isHeuristicFallback,
              let data = try? JSONEncoder().encode(envelope) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache(_ json: String, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> LinkAuditBilingualReport? {
        guard let data = json.data(using: .utf8),
              let env = try? JSONDecoder().decode(LinkInspectorAiCacheEnvelope.self, from: data),
              env.isValid(nowTs: nowTs), !env.report.isDemoFallback, !env.report.isHeuristicFallback else { return nil }
        var report = env.report
        report.isFromCache = true
        return report
    }

    // MARK: - Glossary & Language Helpers

    @MainActor
    public static func activeGlossaryEntries(
        matching corpusText: String, isDemo: Bool, localeCode: String, limit: Int = maxGlossaryEntries
    ) -> (entries: [TranslationGlossaryEntry], fingerprint: String) {
        let store = TranslationGlossaryStore.shared
        store.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
        let lowerCorpus = corpusText.lowercased()
        var matched: [TranslationGlossaryEntry] = []
        var seen = Set<String>()
        for entry in store.enabledEntries {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, seen.insert(src.lowercased()).inserted, lowerCorpus.contains(src.lowercased()) else { continue }
            matched.append(entry)
            if matched.count >= limit { break }
        }
        return (matched, store.glossaryFingerprint)
    }

    public static func buildGlossaryConstraintBlock(entries: [TranslationGlossaryEntry]) -> String {
        let rules = entries.prefix(maxGlossaryEntries).compactMap { entry -> String? in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { return nil }
            if entry.preserveOriginal { return "- Keep \"\(src)\" verbatim." }
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            return tgt.isEmpty ? nil : "- Translate \"\(src)\" as \"\(tgt)\"."
        }
        return rules.isEmpty ? "" : "Terminology constraints:\n" + rules.joined(separator: "\n")
    }

    public static func detectLanguage(subject: String, bodyExcerpt: String) -> TranslationTargetLanguage {
        let sample = "\(subject)\n\(bodyExcerpt)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return .en }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(String(sample.prefix(1200)))
        switch recognizer.dominantLanguage {
        case .simplifiedChinese, .traditionalChinese: return .zhHans
        case .english: return .en; case .japanese: return .ja; case .korean: return .ko
        case .french: return .fr; case .german: return .de; case .spanish: return .es
        default: return .en
        }
    }

    // MARK: - Defanging & Domain Parsing

    public static func defangHost(_ host: String) -> String {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? trimmed : trimmed.replacingOccurrences(of: ".", with: "[.]")
    }

    public static func defangUrl(_ rawUrl: String) -> String {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return trimmed }
        guard let comps = URLComponents(string: trimmed),
              let scheme = comps.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            return trimmed
                .replacingOccurrences(of: "https://", with: "hxxps://", options: [.caseInsensitive])
                .replacingOccurrences(of: "http://", with: "hxxp://", options: [.caseInsensitive])
        }
        var rebuilt = "\(scheme == "https" ? "hxxps" : "hxxp")://\(comps.host.map { defangHost($0) } ?? "")"
        if let port = comps.port { rebuilt += ":\(port)" }
        if !comps.percentEncodedPath.isEmpty { rebuilt += comps.percentEncodedPath }
        if let query = comps.percentEncodedQuery, !query.isEmpty { rebuilt += "?\(query)" }
        if let fragment = comps.percentEncodedFragment, !fragment.isEmpty { rebuilt += "#\(fragment)" }
        return rebuilt
    }

    /// Replaces any raw clickable `http://` or `https://` URLs inside text with defanged `hxxp(s)://host[.]tld`.
    public static func redactRawUrls(in text: String) -> (sanitized: String, replacedUrls: [String]) {
        guard !text.isEmpty else { return (text, []) }
        let ns = text as NSString
        let matches = rawHttpRegex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return (text, []) }

        var result = text
        var replaced: [String] = []
        for match in matches.reversed() {
            guard let range = Range(match.range, in: result) else { continue }
            let raw = String(result[range])
            replaced.append(raw)
            result.replaceSubrange(range, with: defangUrl(raw))
        }
        return (result, replaced.reversed())
    }

    public static func extractSenderDomain(from senderAddress: String) -> String? {
        let trimmed = senderAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let token = (trimmed.lastIndex(of: "<").flatMap { lt in
            trimmed.lastIndex(of: ">").flatMap { gt in lt < gt ? String(trimmed[trimmed.index(after: lt)..<gt]) : nil }
        }) ?? trimmed
        guard let atIdx = token.lastIndex(of: "@") else { return nil }
        let domain = String(token[token.index(after: atIdx)...])
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ">")))
            .lowercased()
        return domain.isEmpty ? nil : domain
    }

    public static func registrableDomain(for host: String) -> String {
        let cleaned = host.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "."))
        let labels = cleaned.split(separator: ".").map(String.init)
        guard labels.count >= 2 else { return cleaned }
        let lastTwo = "\(labels[labels.count - 2]).\(labels[labels.count - 1])"
        if labels.count >= 3 && multiLabelTlds.contains(lastTwo) {
            return "\(labels[labels.count - 3]).\(lastTwo)"
        }
        return lastTwo
    }

    // MARK: - Zero-Network Local Forensics

    public static func extractLocalForensicSignals(
        summary: MessageLinkAuditSummary,
        subject: String,
        senderAddress: String,
        bodyExcerpt: String,
        localeCode: String = "en"
    ) -> [LinkLocalForensicSignal] {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let senderDomain = extractSenderDomain(from: senderAddress)
        let senderRoot = senderDomain.map { registrableDomain(for: $0) }

        let prioritized = summary.links.sorted { lhs, rhs in
            lhs.riskLevel.severityRank != rhs.riskLevel.severityRank
                ? lhs.riskLevel.severityRank > rhs.riskLevel.severityRank
                : lhs.strippedParams.count > rhs.strippedParams.count
        }.prefix(maxAuditedLinks)

        return prioritized.map { link in
            let comps = URLComponents(string: link.rawUrl)
            let pathLower = (comps?.path ?? "").lowercased()
            let sensitivePaths = sensitiveActionSegments.filter { pathLower.contains($0) }

            var paramFindings: [LinkQueryParamFinding] = []
            var nestedUrls: [String] = []
            var nestedHosts: [String] = []
            var exposureOrder: [LinkPiiExposureKind] = []

            for item in comps?.queryItems ?? [] {
                let val = item.value ?? ""
                guard let finding = classifyQueryParam(name: item.name, keyLower: item.name.lowercased(), value: val, isZh: isZh) else { continue }
                paramFindings.append(finding)
                if !exposureOrder.contains(finding.exposureKind) { exposureOrder.append(finding.exposureKind) }
                if finding.exposureKind == .nestedRedirect, let nested = extractNestedUrl(from: val) {
                    nestedUrls.append(nested)
                    if let nestedHost = URLComponents(string: nested)?.host?.lowercased(),
                       !nestedHost.isEmpty, !nestedHosts.contains(nestedHost) {
                        nestedHosts.append(nestedHost)
                    }
                }
            }

            let targetRoot = registrableDomain(for: link.targetHost)
            let senderMismatch = senderRoot != nil && !targetRoot.isEmpty && senderRoot != targetRoot
            let hasMismatchedDisplay = link.riskReasons.contains(.mismatchedDisplayHost)
            let isPunycode = link.riskReasons.contains(.punycodeHost)
            let isShortener = link.riskReasons.contains(.urlShortener)
            let isInsecureHttp = link.riskReasons.contains(.insecureHttp)
            let hasCrossHostRedirect = nestedHosts.contains { registrableDomain(for: $0) != targetRoot }
            let hasAuthLeak = exposureOrder.contains(.sessionOrAuthToken) || exposureOrder.contains(.emailHashOrLiteral)

            let verdict: LinkClearanceVerdict
            if hasMismatchedDisplay || isPunycode || (senderMismatch && !sensitivePaths.isEmpty && hasCrossHostRedirect) {
                verdict = .doNotClick
            } else if (isShortener && !sensitivePaths.isEmpty) || (isInsecureHttp && !sensitivePaths.isEmpty)
                || (senderMismatch && !sensitivePaths.isEmpty) || hasCrossHostRedirect {
                verdict = .suspicious
            } else if isShortener || isInsecureHttp || senderMismatch || !sensitivePaths.isEmpty || hasAuthLeak || !nestedHosts.isEmpty {
                verdict = .verifyFirst
            } else {
                verdict = .safe
            }

            return LinkLocalForensicSignal(
                linkId: link.id, anchorText: link.anchorText, rawUrl: link.rawUrl,
                cleanUrl: link.cleanUrl, defangedUrl: defangUrl(link.cleanUrl), targetHost: link.targetHost,
                displayHost: link.displayHost, senderDomain: senderDomain, senderDomainMismatch: senderMismatch,
                nestedRedirectUrls: nestedUrls, nestedRedirectHosts: nestedHosts, paramFindings: paramFindings,
                exposureKinds: exposureOrder, sensitiveActionPaths: sensitivePaths, isPunycode: isPunycode,
                isShortener: isShortener, isInsecureHttp: isInsecureHttp,
                hasMismatchedDisplayHost: hasMismatchedDisplay, baselineVerdict: verdict, occurrenceCount: link.occurrenceCount
            )
        }
    }

    private static func classifyQueryParam(name: String, keyLower: String, value: String, isZh: Bool) -> LinkQueryParamFinding? {
        let decoded = value.removingPercentEncoding ?? value
        let masked = maskSensitiveValue(decoded)
        let lowerVal = decoded.lowercased()

        if redirectParamKeys.contains(keyLower) || lowerVal.hasPrefix("http://") || lowerVal.hasPrefix("https://") {
            let nestedHost = extractNestedUrl(from: decoded).flatMap { URLComponents(string: $0)?.host?.lowercased() }
            let msg = isZh
                ? "在查询参数中携带嵌套跳转地址\(nestedHost.map { "（目标：\($0)）" } ?? "")，点击后可能二次重定向。"
                : "Carries a nested redirect destination\(nestedHost.map { " (target: \($0))" } ?? "") that can forward your browser elsewhere."
            return LinkQueryParamFinding(paramName: name, maskedValuePreview: masked, exposureKind: .nestedRedirect, nestedTargetHost: nestedHost, explanation: msg)
        }
        if authTokenKeys.contains(keyLower) || keyLower.contains("token") || keyLower.contains("session") {
            let msg = isZh
                ? "疑似携带鉴权或会话令牌，转发或泄露链接可能导致越权访问。"
                : "Carries a session or auth token; forwarding this URL could expose access."
            return LinkQueryParamFinding(paramName: name, maskedValuePreview: masked, exposureKind: .sessionOrAuthToken, explanation: msg)
        }
        if emailIdentityKeys.contains(keyLower) || decoded.contains("@") || (decoded.count >= 24 && isHexOrBase64Token(decoded)) {
            let msg = isZh
                ? "包含邮箱或订阅者身份哈希（如 mc_eid / mkt_tok），打开即回传阅读者身份。"
                : "Exposes your email or subscriber identity hash (e.g. mc_eid / mkt_tok) to the target server."
            return LinkQueryParamFinding(paramName: name, maskedValuePreview: masked, exposureKind: .emailHashOrLiteral, explanation: msg)
        }
        if userIdentifierKeys.contains(keyLower) {
            let msg = isZh
                ? "包含持久用户或账户编号，用于跨页面关联个人档案。"
                : "Contains a persistent user or account ID used to correlate your profile."
            return LinkQueryParamFinding(paramName: name, maskedValuePreview: masked, exposureKind: .userIdentifier, explanation: msg)
        }
        if keyLower.hasPrefix("utm_") || campaignTrackerExactKeys.contains(keyLower) {
            let msg = isZh
                ? "营销归因追踪参数，复制净化链接时会自动剥离。"
                : "Marketing campaign tracker; stripped automatically by Copy Clean URL."
            return LinkQueryParamFinding(paramName: name, maskedValuePreview: masked, exposureKind: .campaignTracker, explanation: msg)
        }
        return nil
    }

    private static func extractNestedUrl(from value: String) -> String? {
        let trimmed = (value.removingPercentEncoding ?? value).trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        return (lower.hasPrefix("http://") || lower.hasPrefix("https://")) ? trimmed : nil
    }

    private static func isHexOrBase64Token(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 16 else { return false }
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_=+"))
        return trimmed.unicodeScalars.allSatisfy { allowed.contains($0) }
    }

    public static func maskSensitiveValue(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "(empty)" }
        if let atIdx = trimmed.firstIndex(of: "@") {
            return "\(trimmed[..<atIdx].prefix(2))***@\(trimmed[trimmed.index(after: atIdx)...])"
        }
        if let comps = URLComponents(string: trimmed), let host = comps.host, !host.isEmpty {
            return "\(comps.scheme ?? "https")://\(defangHost(host))/…"
        }
        return trimmed.count > 14 ? "\(trimmed.prefix(5))…\(trimmed.suffix(4)) (\(trimmed.count)ch)" : trimmed
    }

    // MARK: - Baseline & Demo Report Builder

    public static func buildLocalBaselineReport(
        summary: MessageLinkAuditSummary, subject: String, senderAddress: String,
        bodyExcerpt: String, localeCode: String, targetLanguage: TranslationTargetLanguage? = nil, isDemo: Bool = false
    ) -> LinkAuditBilingualReport {
        let chosenLang = targetLanguage ?? TranslationTargetLanguage.from(code: localeCode)
        let isZh = chosenLang == .zhHans || (chosenLang != .en && localeCode.lowercased().hasPrefix("zh"))
        let detectedSenderLang = detectLanguage(subject: subject, bodyExcerpt: bodyExcerpt).aiLanguageCode
        let signals = extractLocalForensicSignals(
            summary: summary, subject: subject, senderAddress: senderAddress,
            bodyExcerpt: bodyExcerpt, localeCode: isZh ? "zh-Hans" : "en"
        )
        let items = signals.map { buildBaselineItemAudit(from: $0, isZh: isZh) }
        let overall = items.map(\.verdict).max(by: { $0.severityRank < $1.severityRank }) ?? .safe
        let riskyCount = items.filter { $0.verdict.severityRank >= LinkClearanceVerdict.verifyFirst.severityRank }.count
        let exposureCount = items.reduce(0) { $0 + $1.paramFindings.count }
        let topFlag = firstTopRedFlag(from: items, isZh: isZh)
        let (headline, execSummary, counterpartSummary) = summaryCopy(
            overall: overall, total: items.count, risky: riskyCount, exposures: exposureCount, isZh: isZh
        )
        return LinkAuditBilingualReport(
            overallVerdict: overall, headline: headline, executiveSummary: execSummary,
            bilingualCounterpartSummary: counterpartSummary,
            bilingualCounterpartLanguageCode: isZh ? "en" : "zh-Hans",
            topRedFlag: topFlag, privacyExposureCount: exposureCount, riskyLinkCount: riskyCount,
            totalAuditedCount: items.count, detectedSenderLanguageCode: detectedSenderLang,
            items: items, targetLanguage: chosenLang, isFromCache: false, isDemoFallback: isDemo, isHeuristicFallback: !isDemo
        )
    }

    private static func summaryCopy(overall: LinkClearanceVerdict, total: Int, risky: Int, exposures: Int, isZh: Bool) -> (String, String, String) {
        switch overall {
        case .doNotClick:
            return (
                isZh ? "拦截高危外链：发现伪装域名或同形异义风险" : "High-Risk Links Flagged: Spoofed Anchor or Homograph Host",
                isZh ? "共取证 \(total) 条外链，\(risky) 条存在高危/可疑特征，检测到 \(exposures) 处参数暴露。请勿直接点击，先通过带外核验确认。"
                     : "Audited \(total) links locally with \(risky) flagged and \(exposures) param exposures. Avoid clicking directly; verify out-of-band.",
                isZh ? "Local audit flagged \(risky)/\(total) links (\(exposures) param exposures). High-risk spoofing detected; do not click."
                     : "本地取证已审计 \(total) 条外链，其中 \(risky) 条存在异常（\(exposures) 处参数暴露），请勿直接点击。"
            )
        case .suspicious:
            return (
                isZh ? "发现可疑外链：发件域名不一致或明文敏感路径" : "Suspicious Links: Sender Mismatch or Sensitive Path",
                isZh ? "已扫描 \(total) 条外链，\(risky) 条建议核验后再访问，共解码 \(exposures) 处追踪或身份参数。"
                     : "Scanned \(total) links (\(risky) flagged, \(exposures) param exposures). Visit the official domain directly or verify first.",
                isZh ? "Scanned \(total) links: \(risky) flagged and \(exposures) parameter exposures."
                     : "共扫描 \(total) 条外链：\(risky) 条需核实，\(exposures) 处追踪/身份参数暴露。"
            )
        case .verifyFirst:
            return (
                isZh ? "含追踪或跳转参数：建议核实后再打开" : "Tracking or Redirect Params Present — Verify First",
                isZh ? "未见高危域名欺骗，但检测到 \(exposures) 处查询参数（含营销追踪或跳转/身份标识）。使用“复制净化链接”可自动剥离追踪。"
                     : "No severe spoofing detected, but \(exposures) query parameters were decoded. Use Copy Clean URL to strip tracking.",
                isZh ? "No severe spoofing found; \(exposures) query parameters decoded across \(total) links."
                     : "未发现严重域名伪装；在 \(total) 条外链中共解码 \(exposures) 处查询参数。"
            )
        case .safe:
            return (
                isZh ? "外链结构正常，可安全访问" : "All Audited Outbound Links Appear Clean",
                isZh ? "共核验 \(total) 条外链，域名归属与传输协议均无异常，未发现隐蔽重定向或凭据泄露。"
                     : "Verified \(total) outbound links with consistent host alignment, HTTPS transport, and zero risky exposures.",
                isZh ? "All \(total) outbound links passed zero-network structural and parameter checks."
                     : "全部 \(total) 条外链均已通过零联网结构与参数隐私检查。"
            )
        }
    }

    private static func buildBaselineItemAudit(from sig: LinkLocalForensicSignal, isZh: Bool) -> LinkAiItemAudit {
        let intent: String
        let counterpartIntent: String
        if !sig.sensitiveActionPaths.isEmpty {
            let paths = sig.sensitiveActionPaths.joined(separator: ", ")
            intent = isZh ? "指向 \(sig.targetHost) 的敏感操作路径（\(paths)），可能涉及登录、账单或偏好设置。"
                          : "Points to a sensitive path (\(paths)) on \(sig.targetHost) such as account, billing, or preferences."
            counterpartIntent = isZh ? "Sensitive path (\(paths)) on \(sig.targetHost)." : "指向 \(sig.targetHost) 的敏感路径（\(paths)）。"
        } else if sig.isShortener {
            intent = isZh ? "短链接跳转服务（\(sig.targetHost)），离线状态下最终落地页不可见。"
                          : "URL shortener (\(sig.targetHost)) hiding the final destination without network expansion."
            counterpartIntent = isZh ? "Shortened redirect via \(sig.targetHost)." : "经由 \(sig.targetHost) 的短链接跳转。"
        } else {
            intent = isZh ? "指向 \(sig.targetHost) 的常规页面（锚文本：「\(sig.anchorText)」）。"
                          : "Directs to \(sig.targetHost) for \"\(sig.anchorText)\"."
            counterpartIntent = isZh ? "Links to \(sig.targetHost) (\"\(sig.anchorText)\")." : "指向 \(sig.targetHost)（\(sig.anchorText)）。"
        }

        let alignment: String
        if sig.hasMismatchedDisplayHost, let dh = sig.displayHost {
            alignment = isZh ? "高危伪装：锚文本展示 \(dh)，但实际 href 指向 \(sig.targetHost)。"
                             : "Spoofing alert: Anchor shows \(dh) while href routes to \(sig.targetHost)."
        } else if sig.senderDomainMismatch, let sd = sig.senderDomain {
            alignment = isZh ? "域外主机：发件域为 \(sd)，而目标主机为 \(sig.targetHost)。"
                             : "Cross-domain host: Sender domain is \(sd), target host is \(sig.targetHost)."
        } else {
            alignment = isZh ? "锚文本与目标主机 \(sig.targetHost) 一致。" : "Anchor text aligns with destination host \(sig.targetHost)."
        }

        let privacyNote: String = sig.paramFindings.isEmpty
            ? (isZh ? "未检测到敏感查询参数或身份泄露。" : "No tracking or identity-leaking query parameters detected.")
            : (isZh ? "检测到 \(sig.paramFindings.count) 个参数（\(sig.paramFindings.map(\.paramName).joined(separator: ", "))）：可能暴露身份、归因或跳转。"
                    : "Detected \(sig.paramFindings.count) param(s) (\(sig.paramFindings.map(\.paramName).joined(separator: ", "))) carrying identity, trackers, or redirects.")

        let safeAction: String
        switch sig.baselineVerdict {
        case .doNotClick:
            safeAction = isZh ? "切勿直接点击。请手动访问官网已知域名，或使用下方工坊向发件人发送脱敏核验邮件。"
                              : "Do not click. Visit the official domain manually or send an out-of-band verification draft below."
        case .suspicious:
            safeAction = isZh ? "请先通过官方渠道确认\(sig.isInsecureHttp ? "（明文 HTTP）" : "")，切勿输入密码或付款信息。"
                              : "Verify via a known official site first\(sig.isInsecureHttp ? " (plaintext HTTP)" : ""); do not enter credentials."
        case .verifyFirst:
            safeAction = isZh ? "如需访问，建议先“复制净化链接”剥离追踪参数并核对落地域名。"
                              : "Use Copy Clean URL to strip tracking parameters and confirm the redirect destination."
        case .safe:
            safeAction = isZh ? "结构正常，可使用“复制净化链接”或正常打开。" : "Structure appears clean; safe to open or copy clean URL."
        }

        return LinkAiItemAudit(
            linkId: sig.linkId, anchorText: sig.anchorText, targetHost: sig.targetHost,
            displayHost: sig.displayHost, cleanUrl: sig.cleanUrl, defangedUrl: sig.defangedUrl,
            verdict: sig.baselineVerdict, destinationIntentSummary: intent,
            bilingualCounterpartIntent: counterpartIntent, anchorTargetAlignmentNote: alignment,
            paramPrivacyExplanation: privacyNote, safeAlternativeAction: safeAction,
            exposureKinds: sig.exposureKinds, paramFindings: sig.paramFindings,
            sensitiveActionPaths: sig.sensitiveActionPaths, nestedRedirectHosts: sig.nestedRedirectHosts,
            senderDomainMismatch: sig.senderDomainMismatch, hasMismatchedDisplayHost: sig.hasMismatchedDisplayHost,
            isPunycode: sig.isPunycode, isShortener: sig.isShortener, isInsecureHttp: sig.isInsecureHttp,
            occurrenceCount: sig.occurrenceCount
        )
    }

    private static func firstTopRedFlag(from items: [LinkAiItemAudit], isZh: Bool) -> String? {
        guard let worst = items.max(by: { $0.verdict.severityRank < $1.verdict.severityRank }), worst.verdict != .safe else { return nil }
        if worst.hasMismatchedDisplayHost, let dh = worst.displayHost {
            return isZh ? "锚文本伪装：\(dh) → \(defangHost(worst.targetHost))" : "Spoofed anchor: \(dh) → \(defangHost(worst.targetHost))"
        }
        if worst.isPunycode {
            return isZh ? "Punycode 域名：\(defangHost(worst.targetHost))" : "Punycode / homograph host: \(defangHost(worst.targetHost))"
        }
        if worst.isShortener {
            return isZh ? "含身份参数的短链跳转：\(defangHost(worst.targetHost))" : "Shortened link with identity params: \(defangHost(worst.targetHost))"
        }
        if worst.isInsecureHttp {
            return isZh ? "明文 HTTP 外链：\(defangHost(worst.targetHost))" : "Insecure plaintext HTTP: \(defangHost(worst.targetHost))"
        }
        if !worst.nestedRedirectHosts.isEmpty {
            let hosts = worst.nestedRedirectHosts.map { defangHost($0) }.joined(separator: ", ")
            return isZh ? "嵌套跳转至 \(hosts)" : "Nested redirect → \(hosts)"
        }
        return worst.anchorTargetAlignmentNote
    }

    // MARK: - Live AI Audit Prompts & Resilient JSON Parser

    public static func buildAuditPrompt(
        signals: [LinkLocalForensicSignal], subject: String, senderAddress: String, bodyExcerpt: String,
        targetLanguage: TranslationTargetLanguage, uiLocaleCode: String, glossaryTerms: [TranslationGlossaryEntry]
    ) -> String {
        let counterpartLang = targetLanguage == .zhHans ? TranslationTargetLanguage.en : TranslationTargetLanguage.zhHans
        let glossaryBlock = buildGlossaryConstraintBlock(entries: glossaryTerms)
        let compactSignals = signals.prefix(maxAuditedLinks).map { sig -> String in
            let paramsDesc = sig.paramFindings.map { "\($0.paramName)=\($0.exposureKind.rawValue)(\($0.maskedValuePreview))" }.joined(separator: "; ")
            return "- linkId: \"\(sig.linkId)\" | anchor: \"\(sig.anchorText)\" | host: \"\(sig.targetHost)\" | displayHost: \"\(sig.displayHost ?? "")\" | defanged: \"\(sig.defangedUrl)\" | baseline: \"\(sig.baselineVerdict.rawValue)\" | senderMismatch: \(sig.senderDomainMismatch) | paths: \(sig.sensitiveActionPaths) | nested: \(sig.nestedRedirectHosts) | params: [\(paramsDesc)]"
        }.joined(separator: "\n")

        return """
        Perform a privacy-safe, zero-network outbound link forensic audit in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        Also provide concise counterpart summaries in \(counterpartLang.nativeName) (\(counterpartLang.aiLanguageCode)).
        Subject: "\(subject)" | Sender: "\(senderAddress)" | Excerpt: "\(String(bodyExcerpt.prefix(700)))"
        \(glossaryBlock)
        Links:\n\(compactSignals)
        RULES: Never suggest fetching raw URLs; keep risky URLs defanged (hxxps://, [.]). Never downgrade do_not_click when displayHost mismatches targetHost or punycode is present.
        Return ONLY valid JSON: {"overallVerdict":"safe|verify_first|suspicious|do_not_click","headline":"...","executiveSummary":"...","bilingualCounterpartSummary":"...","topRedFlag":"...","items":[{"linkId":"...","verdict":"safe|verify_first|suspicious|do_not_click","destinationIntentSummary":"...","bilingualCounterpartIntent":"...","anchorTargetAlignmentNote":"...","paramPrivacyExplanation":"...","safeAlternativeAction":"..."}]}
        """
    }

    private struct RawAiAuditResponse: Decodable {
        let overallVerdict: String?; let headline: String?; let executiveSummary: String?
        let bilingualCounterpartSummary: String?; let topRedFlag: String?; let items: [RawAiItem]?
        struct RawAiItem: Decodable {
            let linkId: String?; let verdict: String?; let destinationIntentSummary: String?
            let bilingualCounterpartIntent: String?; let anchorTargetAlignmentNote: String?
            let paramPrivacyExplanation: String?; let safeAlternativeAction: String?
        }
    }

    public static func parseAuditResponse(_ rawText: String, fallback: LinkAuditBilingualReport, targetLanguage: TranslationTargetLanguage) -> LinkAuditBilingualReport {
        let jsonText = extractJsonObject(from: rawText)
        guard let data = jsonText.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawAiAuditResponse.self, from: data) else { return fallback }

        let byId = Dictionary((decoded.items ?? []).compactMap { item -> (String, RawAiAuditResponse.RawAiItem)? in
            guard let id = nonEmpty(item.linkId) else { return nil }
            return (id, item)
        }, uniquingKeysWith: { first, _ in first })

        let mergedItems: [LinkAiItemAudit] = fallback.items.map { base in
            guard let ai = byId[base.linkId] else { return base }
            let parsed = ai.verdict.flatMap { LinkClearanceVerdict(rawValue: $0) } ?? base.verdict
            let verdict: LinkClearanceVerdict = (base.hasMismatchedDisplayHost || base.isPunycode) ? .doNotClick : parsed
            return LinkAiItemAudit(
                linkId: base.linkId, anchorText: base.anchorText, targetHost: base.targetHost,
                displayHost: base.displayHost, cleanUrl: base.cleanUrl, defangedUrl: base.defangedUrl,
                verdict: verdict,
                destinationIntentSummary: nonEmpty(ai.destinationIntentSummary) ?? base.destinationIntentSummary,
                bilingualCounterpartIntent: nonEmpty(ai.bilingualCounterpartIntent) ?? base.bilingualCounterpartIntent,
                anchorTargetAlignmentNote: nonEmpty(ai.anchorTargetAlignmentNote) ?? base.anchorTargetAlignmentNote,
                paramPrivacyExplanation: nonEmpty(ai.paramPrivacyExplanation) ?? base.paramPrivacyExplanation,
                safeAlternativeAction: nonEmpty(ai.safeAlternativeAction) ?? base.safeAlternativeAction,
                exposureKinds: base.exposureKinds, paramFindings: base.paramFindings,
                sensitiveActionPaths: base.sensitiveActionPaths, nestedRedirectHosts: base.nestedRedirectHosts,
                senderDomainMismatch: base.senderDomainMismatch, hasMismatchedDisplayHost: base.hasMismatchedDisplayHost,
                isPunycode: base.isPunycode, isShortener: base.isShortener, isInsecureHttp: base.isInsecureHttp,
                occurrenceCount: base.occurrenceCount
            )
        }

        let computedOverall = mergedItems.map(\.verdict).max(by: { $0.severityRank < $1.severityRank }) ?? fallback.overallVerdict
        let parsedOverall = decoded.overallVerdict.flatMap { LinkClearanceVerdict(rawValue: $0) } ?? computedOverall
        let finalOverall = parsedOverall.severityRank >= computedOverall.severityRank ? parsedOverall : computedOverall
        let riskyCount = mergedItems.filter { $0.verdict.severityRank >= LinkClearanceVerdict.verifyFirst.severityRank }.count

        return LinkAuditBilingualReport(
            overallVerdict: finalOverall,
            headline: nonEmpty(decoded.headline) ?? fallback.headline,
            executiveSummary: nonEmpty(decoded.executiveSummary) ?? fallback.executiveSummary,
            bilingualCounterpartSummary: nonEmpty(decoded.bilingualCounterpartSummary) ?? fallback.bilingualCounterpartSummary,
            bilingualCounterpartLanguageCode: targetLanguage == .zhHans ? "en" : "zh-Hans",
            topRedFlag: nonEmpty(decoded.topRedFlag) ?? fallback.topRedFlag,
            privacyExposureCount: fallback.privacyExposureCount, riskyLinkCount: riskyCount,
            totalAuditedCount: mergedItems.count, detectedSenderLanguageCode: fallback.detectedSenderLanguageCode,
            items: mergedItems, targetLanguage: targetLanguage,
            isFromCache: false, isDemoFallback: false, isHeuristicFallback: false
        )
    }

    // MARK: - Verification Reply Prompts, Parsing & Fact Guard

    public static func buildVerificationReplyPrompt(
        report: LinkAuditBilingualReport, subject: String, senderAddress: String, bodyExcerpt: String,
        tone: LinkVerificationReplyTone, recipientLanguage: TranslationTargetLanguage,
        uiLocaleCode: String, glossaryTerms: [TranslationGlossaryEntry]
    ) -> String {
        let nativeLang = TranslationTargetLanguage.from(code: uiLocaleCode)
        let glossaryBlock = buildGlossaryConstraintBlock(entries: glossaryTerms)
        let flagged = report.items.filter { $0.verdict != .safe }.prefix(5)
        let linksSummary = (flagged.isEmpty ? Array(report.items.prefix(3)) : Array(flagged))
            .map { "- Anchor: \"\($0.anchorText)\" | Defanged: \($0.defangedUrl) | Verdict: \($0.verdict.rawValue)" }
            .joined(separator: "\n")

        return """
        Draft a \(tone.rawValue) reply in \(recipientLanguage.nativeName) (\(recipientLanguage.aiLanguageCode)) asking \(senderAddress) to confirm links in "\(subject)".
        CRITICAL: NEVER include clickable http:// or https:// URLs—use ONLY defanged domains/URLs (hxxps://example[.]com). Preserve invoice/order IDs, amounts, and domains verbatim.
        Provide back-translation into \(nativeLang.nativeName) (\(nativeLang.aiLanguageCode)).
        \(glossaryBlock)
        Flagged links:\n\(linksSummary)
        Context:\n\(String(bodyExcerpt.prefix(600)))
        Return ONLY valid JSON: {"subject":"Re: ...","body":"...","backTranslation":"..."}
        """
    }

    private struct RawVerificationReply: Decodable { let subject: String?; let body: String?; let backTranslation: String? }

    public static func parseVerificationReplyResponse(
        _ rawText: String, rawSubject: String?, report: LinkAuditBilingualReport, subject: String,
        senderAddress: String, bodyExcerpt: String, tone: LinkVerificationReplyTone,
        recipientLanguage: TranslationTargetLanguage, uiLocaleCode: String, glossaryEntries: [TranslationGlossaryEntry]
    ) -> LinkVerificationDraftResult {
        let fallback = demoVerificationReply(
            report: report, subject: subject, senderAddress: senderAddress, tone: tone,
            recipientLanguage: recipientLanguage, uiLocaleCode: uiLocaleCode, glossaryEntries: glossaryEntries, isDemoFallback: false
        )
        let jsonText = extractJsonObject(from: rawText)
        let decodedSubject: String; let decodedBody: String; let decodedBack: String
        if let data = jsonText.data(using: .utf8),
           let parsed = try? JSONDecoder().decode(RawVerificationReply.self, from: data),
           let body = nonEmpty(parsed.body) {
            decodedSubject = nonEmpty(parsed.subject) ?? nonEmpty(rawSubject) ?? fallback.subject
            decodedBody = body; decodedBack = nonEmpty(parsed.backTranslation) ?? ""
        } else {
            let cleaned = stripCodeFences(rawText).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { return fallback }
            decodedSubject = nonEmpty(rawSubject) ?? fallback.subject
            decodedBody = cleaned; decodedBack = ""
        }
        let (safeSubject, subjectUrls) = redactRawUrls(in: decodedSubject)
        let (safeBody, bodyUrls) = redactRawUrls(in: decodedBody)
        let (safeBack, _) = redactRawUrls(in: decodedBack)
        let sourceContext = "\(subject)\n\(bodyExcerpt)\n\(report.items.map(\.targetHost).joined(separator: " "))"
        let guardReport = verifyFactGuard(
            sourceContext: sourceContext, generatedReply: "\(safeSubject)\n\(safeBody)",
            glossary: glossaryEntries, autoDefangedUrls: subjectUrls + bodyUrls
        )
        return LinkVerificationDraftResult(
            subject: safeSubject, body: safeBody, backTranslation: safeBack,
            targetLanguage: recipientLanguage, tone: tone, factGuard: guardReport, isDemoFallback: false
        )
    }

    public static func verifyFactGuard(
        sourceContext: String, generatedReply: String,
        glossary: [TranslationGlossaryEntry], autoDefangedUrls: [String] = []
    ) -> LinkFactGuardReport {
        let (_, residualRawUrls) = redactRawUrls(in: generatedReply)
        let allUnredacted = Array(Set(autoDefangedUrls + residualRawUrls))
        let replyLower = generatedReply.lowercased()
        var preserved: [String] = []; var missing: [String] = []
        for tok in extractReferenceTokens(from: sourceContext).prefix(8) {
            if replyLower.contains(tok.lowercased()) { preserved.append(tok) } else { missing.append(tok) }
        }
        var glossaryOk = 0
        for entry in glossary.prefix(maxGlossaryEntries) {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            if (entry.preserveOriginal && !src.isEmpty && replyLower.contains(src.lowercased()))
                || (!tgt.isEmpty && replyLower.contains(tgt.lowercased())) { glossaryOk += 1 }
        }
        let currencyShifts = detectCurrencyShifts(source: sourceContext, generated: generatedReply)
        return LinkFactGuardReport(
            passed: residualRawUrls.isEmpty && currencyShifts.isEmpty,
            preservedTokens: preserved, missingTokens: missing,
            unredactedUrlsFound: allUnredacted, glossaryVerifiedCount: glossaryOk, currencyShifts: currencyShifts
        )
    }

    private static func extractReferenceTokens(from text: String) -> [String] {
        guard !text.isEmpty else { return [] }
        let ns = text as NSString
        var out: [String] = []
        var seen = Set<String>()
        for m in referenceTokenRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let tok = ns.substring(with: m.range)
            if seen.insert(tok.lowercased()).inserted { out.append(tok) }
        }
        return out
    }

    private static func detectCurrencyShifts(source: String, generated: String) -> [String] {
        let srcCodes = Set(currencyMatches(in: source).map(\.1))
        guard !srcCodes.isEmpty else { return [] }
        return currencyMatches(in: generated).compactMap { raw, code in
            srcCodes.contains(code) ? nil : "\(srcCodes.sorted().joined(separator: "/")) → \(raw)"
        }
    }

    private static func currencyMatches(in text: String) -> [(String, String)] {
        let ns = text as NSString
        return currencyAmountRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            let raw = ns.substring(with: m.range)
            let lower = raw.lowercased()
            if lower.contains("usd") || lower.contains("$") { return (raw, "USD") }
            if lower.contains("eur") || lower.contains("€") { return (raw, "EUR") }
            if lower.contains("gbp") || lower.contains("£") { return (raw, "GBP") }
            if lower.contains("cny") || lower.contains("rmb") || lower.contains("¥") || lower.contains("￥") { return (raw, "CNY") }
            return nil
        }
    }

    // MARK: - Demo & Offline Verification Drafts + Markdown Report

    public static func demoVerificationReply(
        report: LinkAuditBilingualReport,
        subject: String,
        senderAddress: String,
        tone: LinkVerificationReplyTone,
        recipientLanguage: TranslationTargetLanguage,
        uiLocaleCode: String,
        glossaryEntries: [TranslationGlossaryEntry],
        isDemoFallback: Bool = true
    ) -> LinkVerificationDraftResult {
        let flagged = report.items.filter { $0.verdict != .safe }.prefix(3)
        let focus = flagged.isEmpty ? Array(report.items.prefix(2)) : Array(flagged)
        let bullets = focus.map { "• \($0.anchorText): \($0.defangedUrl)" }.joined(separator: "\n")
        let domain = defangHost(extractSenderDomain(from: senderAddress) ?? "official-domain.example")
        let replySubj = subject.lowercased().hasPrefix("re:") ? subject : "Re: \(subject)"

        let body: String
        if recipientLanguage == .zhHans {
            switch tone {
            case .politeVendorCheck:
                body = "您好，\n\n在打开贵方邮件「\(subject)」中的链接前，安全核验注意到以下脱敏链接涉及跳转或追踪参数：\n\(bullets)\n\n为确保账户安全，能否确认上述链接由 \(domain) 官方发出，或提供官方直达路径？谢谢！"
            case .securityEscalation:
                body = "您好（安全核验），\n\n邮件「\(subject)」中的以下外链触发安全风险预警（已脱敏防误点）：\n\(bullets)\n\n在收到 \(domain) 官方书面确认前我们暂不点击，请协助核查。"
            case .conciseConfirm:
                body = "您好，请确认邮件「\(subject)」中以下脱敏链接是否为贵司官方链接：\n\(bullets)\n\n如有官方直达域名，请直接回复告知，谢谢。"
            }
        } else {
            switch tone {
            case .politeVendorCheck:
                body = "Hello,\n\nBefore opening the links in \"\(subject)\", our safety check flagged these defanged URLs:\n\(bullets)\n\nCould you confirm they are official from \(domain), or share a direct path on your website?\n\nThank you!"
            case .securityEscalation:
                body = "Security Verification Notice,\n\nLinks in \"\(subject)\" triggered high-risk alerts (defanged below):\n\(bullets)\n\nWe are holding clicks pending confirmation via \(domain)."
            case .conciseConfirm:
                body = "Hi,\n\nQuick check—can you confirm these defanged links from \"\(subject)\" are official?\n\(bullets)"
            }
        }

        let nativeIsZh = uiLocaleCode.lowercased().hasPrefix("zh")
        let backText = nativeIsZh
            ? "【回译核对】礼貌请求发件方（\(domain)）确认已脱敏外链是否真实有效（绝不含可点击链接）。"
            : "[Back-Translation] Asks \(domain) to confirm the defanged URLs from \"\(subject)\" (zero clickable links)."
        let guardReport = verifyFactGuard(
            sourceContext: "\(subject)\n\(report.items.map(\.targetHost).joined(separator: " "))",
            generatedReply: "\(replySubj)\n\(body)",
            glossary: glossaryEntries
        )
        return LinkVerificationDraftResult(
            subject: replySubj, body: body, backTranslation: backText,
            targetLanguage: recipientLanguage, tone: tone, factGuard: guardReport, isDemoFallback: isDemoFallback
        )
    }

    public static func exportMarkdownReport(
        report: LinkAuditBilingualReport,
        subject: String,
        senderAddress: String,
        localeCode: String,
        includeBilingual: Bool = true
    ) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        var lines: [String] = [isZh ? "# 外链 AI 双语安全鉴证报告" : "# Outbound Link AI Bilingual Security Report"]
        if !subject.isEmpty { lines.append("- **\(isZh ? "主题" : "Subject")**: \(subject)") }
        if !senderAddress.isEmpty { lines.append("- **\(isZh ? "发件人" : "Sender")**: \(senderAddress)") }
        lines.append("- **\(isZh ? "综合裁决" : "Verdict")**: \(report.overallVerdict.localizedTitle(localeCode: localeCode))")
        lines.append("- **\(isZh ? "统计" : "Summary")**: \(report.totalAuditedCount) audited / \(report.riskyLinkCount) flagged / \(report.privacyExposureCount) param exposures")
        lines.append(contentsOf: ["", "> \(report.executiveSummary)"])
        if includeBilingual, let bi = report.bilingualCounterpartSummary, !bi.isEmpty { lines.append("> \(bi)") }
        lines.append("")
        for (idx, item) in report.items.enumerated() {
            let safeRef = item.verdict.shouldDefangByDefault ? item.defangedUrl : item.cleanUrl
            lines.append("### \(idx + 1). [\(item.verdict.localizedTitle(localeCode: localeCode))] \(item.anchorText)")
            lines.append("- **URL**: `\(safeRef)`")
            lines.append("- **\(isZh ? "意图" : "Intent")**: \(item.destinationIntentSummary)")
            if includeBilingual, let bi = item.bilingualCounterpartIntent, !bi.isEmpty { lines.append("- **\(isZh ? "对照" : "Counterpart")**: \(bi)") }
            lines.append("- **\(isZh ? "对齐" : "Alignment")**: \(item.anchorTargetAlignmentNote)")
            lines.append("- **\(isZh ? "隐私" : "Privacy")**: \(item.paramPrivacyExplanation)")
            lines.append("- **\(isZh ? "建议" : "Safe Action")**: \(item.safeAlternativeAction)\n")
        }
        return lines.joined(separator: "\n")
    }

    private static func stripCodeFences(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("```") else { return trimmed }
        var inner = trimmed
        if let nl = inner.firstIndex(of: "\n") { inner = String(inner[inner.index(after: nl)...]) }
        if inner.hasSuffix("```") { inner = String(inner.dropLast(3)) }
        return inner.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractJsonObject(from raw: String) -> String {
        let cleaned = stripCodeFences(raw)
        if let s = cleaned.firstIndex(of: "{"), let e = cleaned.lastIndex(of: "}"), s <= e {
            return String(cleaned[s...e])
        }
        return cleaned
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
