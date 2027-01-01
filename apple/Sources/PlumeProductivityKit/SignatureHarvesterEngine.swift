import Foundation
import PlumeModels

/// Pure local deterministic bilingual (EN / ZH) email signature extractor,
/// multi-message contact aggregator, and RFC 6350 vCard / RFC 4180 CSV exporter.
public enum SignatureHarvesterEngine: Sendable {
    private static let automatedPrefixes: [String] = [
        "noreply", "no-reply", "donotreply", "do-not-reply",
        "mailer-daemon", "postmaster", "notifications", "notification",
        "bounce", "automated", "newsletter", "digest",
    ]

    private static let englishSalutations: [String] = [
        "best regards", "kind regards", "warm regards", "with regards",
        "yours sincerely", "yours truly", "many thanks", "thank you",
        "best wishes", "talk soon", "regards", "sincerely",
        "cheers", "thanks", "warmly", "best",
    ]

    private static let chineseSalutations: [String] = [
        "此致敬礼", "顺颂商祺", "顺祝商祺", "祝工作顺利",
        "此致", "顺祝", "祝好", "祝安", "祝顺利",
        "谢谢", "感谢", "致礼", "敬上", "谨上",
    ]

    private static let roleKeywords: [String] = [
        "chief executive", "chief technology", "chief operating", "chief financial",
        "chief product", "chief marketing", "managing partner", "general partner",
        "general counsel", "vice president", "product manager", "engineering manager",
        "co-founder", "cofounder", "founder", "partner", "principal", "director",
        "president", "chairman", "head of", "lead", "architect", "engineer",
        "developer", "designer", "counsel", "attorney", "lawyer", "advisor",
        "analyst", "associate", "specialist", "consultant", "producer", "editor",
        "recruiter", "manager", "ceo", "cto", "cfo", "coo", "cmo", "cpo", "cro",
        "cso", "svp", "evp", "avp", "vp", "pm",
        "联合创始人", "创始人", "合伙人", "董事长", "副总裁", "总裁", "总经理",
        "负责人", "架构师", "工程师", "设计师", "研究员", "分析师", "制片人",
        "总监", "经理", "主管", "律师", "顾问", "编辑", "教授", "博士",
    ]

    private static let companySuffixes: [String] = [
        "incorporated", "corporation", "technologies", "technology", "foundation",
        "solutions", "ventures", "holdings", "partners", "software", "institute",
        "university", "studios", "systems", "capital", "digital", "robotics",
        "studio", "group", "media", "design", "labs", "corp.", "corp", "inc.",
        "inc", "ltd.", "ltd", "l.l.c.", "llc", "gmbh", "pte.", "pte", "ai",
        "有限责任公司", "股份有限公司", "律师事务所", "有限公司", "研究院", "研究所",
        "实验室", "工作室", "事务所", "科技", "资本", "创投", "投资", "集团",
        "网络", "信息", "软件", "咨询", "设计", "文化", "传媒", "大学",
    ]

    private static let knownCities: [String] = [
        "san francisco", "new york", "palo alto", "mountain view", "menlo park",
        "seattle", "austin", "boston", "los angeles", "chicago", "london",
        "singapore", "tokyo", "hong kong", "taipei", "berlin", "paris",
        "toronto", "sydney", "shenzhen", "shanghai", "beijing", "hangzhou",
        "guangzhou", "chengdu", "nanjing", "suzhou", "wuhan", "xi'an",
        "北京", "上海", "深圳", "杭州", "广州", "成都", "南京", "苏州", "武汉", "西安", "香港", "台北",
    ]

    private static let ignoredTrackingTokens: [String] = [
        "unsubscribe", "list-manage", "sendgrid", "doubleclick",
        "mandrillapp", "mailchimp", "trk.", "tracking",
    ]

    // MARK: - Single-Message Parsing

    public static func parseFromMessage(
        senderAddr: String,
        senderName: String,
        textBody: String,
        messageId: String,
        subject: String,
        dateTs: Int64
    ) -> HarvestedContactCard? {
        let normalizedEmail = ContactsDirectoryBuilder.normalizeEmail(senderAddr)
        guard ContactsDirectoryBuilder.isValidContactEmail(normalizedEmail),
              !isAutomatedAddress(normalizedEmail) else {
            return nil
        }
        guard let slice = extractSignatureLines(from: textBody) else {
            return nil
        }

        let extracted = extractFields(
            from: slice.lines,
            senderName: senderName,
            senderEmail: normalizedEmail
        )

        let signalCount = countSignals(in: extracted)
        let minimumSignals = slice.hasExplicitDelimiter ? 1 : 2
        guard signalCount >= minimumSignals else {
            return nil
        }

        let confidence = computeConfidence(
            hasExplicitDelimiter: slice.hasExplicitDelimiter,
            fields: extracted
        )

        let cleanName = ContactsDirectoryBuilder.cleanDisplayName(
            senderName.isEmpty ? (extracted.inferredName ?? "") : senderName,
            email: normalizedEmail
        )

        return HarvestedContactCard(
            email: normalizedEmail,
            displayName: cleanName,
            jobTitle: extracted.jobTitle,
            company: extracted.company,
            phones: extracted.phones,
            wechatId: extracted.wechatId,
            location: extracted.location,
            socialLinks: extracted.socialLinks,
            sourceMessageId: messageId,
            sourceSubject: subject.trimmingCharacters(in: .whitespacesAndNewlines),
            extractedAtTs: dateTs,
            confidence: confidence,
            isExistingContact: false,
            isEnrichable: true,
            isDismissed: false,
            isMerged: false,
            isDemoSample: false
        )
    }

    // MARK: - Multi-Message Harvest & Merge

    public static func harvest(
        from messages: [MessageSummary],
        bodiesByMessageId: [String: String],
        existingContacts: [ContactSuggestion],
        dismissedEmails: Set<String>,
        mergedEmails: Set<String>
    ) -> [HarvestedContactCard] {
        let existingByEmail: [String: ContactSuggestion] = Dictionary(
            existingContacts.map { (ContactsDirectoryBuilder.normalizeEmail($0.email), $0) },
            uniquingKeysWith: { lhs, rhs in
                lhs.displayName.count >= rhs.displayName.count ? lhs : rhs
            }
        )
        let normalizedDismissed = Set(dismissedEmails.map(ContactsDirectoryBuilder.normalizeEmail))
        let normalizedMerged = Set(mergedEmails.map(ContactsDirectoryBuilder.normalizeEmail))

        var cardsBySender: [String: [HarvestedContactCard]] = [:]
        for msg in messages {
            guard let body = bodiesByMessageId[msg.id], !body.isEmpty else { continue }
            guard let parsed = parseFromMessage(
                senderAddr: msg.from.address,
                senderName: msg.from.name ?? "",
                textBody: body,
                messageId: msg.id,
                subject: msg.subject,
                dateTs: msg.dateTs
            ) else {
                continue
            }
            cardsBySender[parsed.email, default: []].append(parsed)
        }

        var mergedResults: [HarvestedContactCard] = []
        mergedResults.reserveCapacity(cardsBySender.count)

        for (email, senderCards) in cardsBySender {
            let sorted = senderCards.sorted { lhs, rhs in
                if lhs.extractedAtTs != rhs.extractedAtTs {
                    return lhs.extractedAtTs > rhs.extractedAtTs
                }
                return fieldRichnessScore(lhs) > fieldRichnessScore(rhs)
            }
            guard var primary = sorted.first else { continue }

            for older in sorted.dropFirst() {
                primary = mergeCards(primary: primary, secondary: older)
            }

            let existing = existingByEmail[email]
            let isExisting = existing != nil
            if primary.displayName.isEmpty, let existingName = existing?.displayName, !existingName.isEmpty {
                primary.displayName = existingName
            }
            primary.isExistingContact = isExisting
            primary.isEnrichable = !isExisting
                || primary.hasRichFields
                || (!primary.displayName.isEmpty && (existing?.displayName.isEmpty ?? true))
            primary.isDismissed = normalizedDismissed.contains(email)
            primary.isMerged = normalizedMerged.contains(email)
            mergedResults.append(primary)
        }

        return sortHarvestedCards(mergedResults)
    }
}

// MARK: - Parsing Internals

private extension SignatureHarvesterEngine {
    struct ExtractedFields {
        var inferredName: String?
        var jobTitle: String?
        var company: String?
        var phones: [String] = []
        var wechatId: String?
        var location: String?
        var socialLinks: [HarvestedSocialLink] = []
    }

    static func isAutomatedAddress(_ email: String) -> Bool {
        guard let local = email.split(separator: "@").first.map({ String($0).lowercased() }) else {
            return true
        }
        return automatedPrefixes.contains { local == $0 || local.hasPrefix("\($0)+") || local.hasPrefix("\($0).") }
    }

    static func stripQuotedReplies(from text: String) -> [String] {
        let normalized = text
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let rawLines = normalized.components(separatedBy: "\n")
        var kept: [String] = []

        for line in rawLines {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            if isQuoteBoundary(trimmed) {
                break
            }
            kept.append(line)
        }

        while let last = kept.last, last.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            kept.removeLast()
        }
        return kept
    }

    static func isQuoteBoundary(_ trimmed: String) -> Bool {
        if trimmed.hasPrefix(">") { return true }
        let lower = trimmed.lowercased()
        if lower == "-----original message-----"
            || lower == "--- original message ---"
            || trimmed == "原始邮件"
            || (trimmed.contains("原始邮件") && trimmed.hasPrefix("---")) {
            return true
        }
        if matchesRegex(trimmed, pattern: #"(?i)^on\s+.+\s+wrote:\s*$"#) {
            return true
        }
        if matchesRegex(trimmed, pattern: #"^在.+写道[：:]\s*$"#) {
            return true
        }
        if matchesRegex(trimmed, pattern: #"^(?:发件人\s*[:：]\s*\S+|From\s*[:：]\s*.+@.+)$"#) {
            return true
        }
        return false
    }

    static func extractSignatureLines(from text: String) -> (lines: [String], hasExplicitDelimiter: Bool)? {
        let lines = stripQuotedReplies(from: text)
        guard !lines.isEmpty else { return nil }

        // Scan backward within the trailing 24 lines for explicit delimiters
        let minScanIdx = max(0, lines.count - 24)
        var bestDelimiterIdx: Int?

        for idx in stride(from: lines.count - 1, through: minScanIdx, by: -1) {
            let raw = lines[idx]
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if isExplicitDelimiterLine(raw: raw, trimmed: trimmed) {
                let trailingNonEmpty = lines[(idx + 1)...].filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
                if !trailingNonEmpty.isEmpty && trailingNonEmpty.count <= 16 {
                    bestDelimiterIdx = idx
                    break
                }
            }
        }

        if let delimIdx = bestDelimiterIdx {
            var slice = Array(lines[(delimIdx + 1)...])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            while let first = slice.first, isSeparatorOnly(first) {
                slice.removeFirst()
            }
            guard !slice.isEmpty else { return nil }
            return (Array(slice.prefix(16)), true)
        }

        // Fallback: no explicit delimiter -> take up to trailing 10 non-empty compact lines
        let tail = Array(lines.suffix(12))
        var compact: [String] = []
        for raw in tail.reversed() {
            let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                if !compact.isEmpty {
                    // Keep going up to 10 lines unless we already collected a signature block above prose
                    continue
                }
                continue
            }
            if trimmed.count > 120 || isProseOrNoiseLine(trimmed) {
                break
            }
            compact.append(trimmed)
            if compact.count >= 10 {
                break
            }
        }
        compact.reverse()
        guard !compact.isEmpty else { return nil }
        return (compact, false)
    }

    static func isExplicitDelimiterLine(raw: String, trimmed: String) -> Bool {
        if raw == "-- " || trimmed == "--" || isSeparatorOnly(trimmed) {
            return true
        }
        guard trimmed.count <= 48 else { return false }
        let lower = trimmed.lowercased()
        for salutation in englishSalutations {
            if lower == salutation { return true }
            if lower.hasPrefix(salutation) {
                let rest = lower.dropFirst(salutation.count)
                if let first = rest.first, ",.!！， ".contains(first), rest.count <= 18 {
                    return true
                }
            }
        }
        for salutation in chineseSalutations {
            if trimmed == salutation { return true }
            if trimmed.hasPrefix(salutation) {
                let rest = trimmed.dropFirst(salutation.count)
                if rest.count <= 8 {
                    return true
                }
            }
        }
        return false
    }

    static func isSeparatorOnly(_ trimmed: String) -> Bool {
        trimmed.count >= 2 && trimmed.allSatisfy { $0 == "-" || $0 == "_" || $0 == "—" || $0 == "=" }
    }

    static func isProseOrNoiseLine(_ line: String) -> Bool {
        let lower = line.lowercased()
        if lower.contains("订单") || lower.contains("order #") || lower.contains("客服热线")
            || lower.contains("验证码") || lower.contains("unsubscribe") || lower.contains("confidentiality notice")
            || lower.contains("sent from my iphone") || lower.hasPrefix("发自我的") {
            return true
        }
        return false
    }

    static func extractFields(
        from lines: [String],
        senderName: String,
        senderEmail: String
    ) -> ExtractedFields {
        var fields = ExtractedFields()
        var phoneByKey: [String: String] = [:]
        var phoneOrder: [String] = []
        var linkUrlsSeen: Set<String> = []

        for (index, line) in lines.enumerated() {
            let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, !isProseOrNoiseLine(trimmed) else { continue }

            // 1. Social / Website URLs
            for link in extractSocialLinks(from: trimmed) {
                let key = link.urlString.lowercased()
                if linkUrlsSeen.insert(key).inserted {
                    fields.socialLinks.append(link)
                }
            }

            // 2. WeChat ID
            if fields.wechatId == nil, let wechat = extractWeChatId(from: trimmed) {
                fields.wechatId = wechat
            }

            // 3. Phones
            for phone in extractPhones(from: trimmed) {
                let canon = canonicalPhoneKey(phone)
                if let matchingKey = phoneOrder.first(where: { isEquivalentPhoneKey($0, canon) }) {
                    if let existing = phoneByKey[matchingKey], shouldPreferPhone(candidate: phone, existing: existing) {
                        phoneByKey[matchingKey] = phone
                    }
                } else {
                    phoneOrder.append(canon)
                    phoneByKey[canon] = phone
                }
            }

            // 4. Location
            if fields.location == nil, let loc = extractLocation(from: trimmed) {
                fields.location = loc
            }

            // 5. Role & Company
            if shouldAttemptRoleCompany(line: trimmed, index: index, senderName: senderName, senderEmail: senderEmail) {
                let (title, comp) = parseRoleAndCompany(from: trimmed)
                if fields.jobTitle == nil, let title {
                    fields.jobTitle = title
                }
                if fields.company == nil, let comp {
                    fields.company = comp
                } else if fields.jobTitle != nil, fields.company == nil, title == nil,
                          looksLikeStandaloneCompanyLine(trimmed) {
                    fields.company = trimmed
                }
            } else if index == 0, fields.inferredName == nil, !containsDigitsOrUrl(trimmed),
                      !looksLikeRoleOrCompany(trimmed) {
                fields.inferredName = trimmed
            }
        }

        fields.phones = phoneOrder.compactMap { phoneByKey[$0] }
        return fields
    }

    static func extractWeChatId(from line: String) -> String? {
        let pattern = #"(?i)(?:wechat(?:\s+id)?|微信号?|wx(?:\s+id)?)\s*[:：\s]\s*([A-Za-z][A-Za-z0-9_-]{4,24})"#
        guard let match = firstCapture(in: line, pattern: pattern) else { return nil }
        return match
    }

    static func extractPhones(from line: String) -> [String] {
        let lower = line.lowercased()
        if lower.contains("fax") || lower.contains("传真") {
            return []
        }
        var results: [String] = []
        var acceptedRanges: [Range<String.Index>] = []
        let patterns = [
            #"(?i)(?:^|[\s|/,])(?:m|mob|mobile|tel|telephone|phone|ph|cell|direct|office|o|t|手机|电话|座机)\s*[:：\.]\s*([+\(]?\d[\d\s.\-()]{5,20}\d)"#,
            #"(?:^|[^\dA-Za-z])(\+\d{1,3}[\s.-]?(?:\(\d{1,4}\)[\s.-]?|\d{1,4}[\s.-]?)\d{3,4}[\s.-]?\d{3,4}(?:[\s.-]?\d{1,4})?)(?=$|[^\d])"#,
            #"(?:^|[^\d])(1[3-9]\d[\s-]?\d{4}[\s-]?\d{4})(?=$|[^\d])"#,
            #"(?:^|[^\d])(\(\d{3}\)\s*\d{3}[\s.-]?\d{4}|\d{3}[\s.-]\d{3}[\s.-]\d{4})(?=$|[^\d])"#,
        ]

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let fullRange = NSRange(line.startIndex..<line.endIndex, in: line)
            for match in regex.matches(in: line, range: fullRange) {
                guard match.numberOfRanges > 1,
                      let capRange = Range(match.range(at: 1), in: line) else {
                    continue
                }
                if acceptedRanges.contains(where: { $0.overlaps(capRange) }) {
                    continue
                }
                let candidate = String(line[capRange]).trimmingCharacters(in: .whitespacesAndNewlines)
                if isValidPhoneCandidate(candidate, contextLine: line) {
                    acceptedRanges.append(capRange)
                    results.append(candidate)
                }
            }
        }
        return results
    }

    static func isValidPhoneCandidate(_ candidate: String, contextLine: String) -> Bool {
        let digits = candidate.filter(\.isNumber)
        guard digits.count >= 7 && digits.count <= 15 else { return false }
        // Reject ISO dates like 2026-01-15 or 01-15-2026
        if matchesRegex(candidate, pattern: #"^(?:19|20)\d{2}[-./]\d{1,2}[-./]\d{1,2}$"#) {
            return false
        }
        let hasExplicitPhoneLabel = matchesRegex(
            contextLine,
            pattern: #"(?i)(?:m|mob|mobile|tel|telephone|phone|ph|cell|direct|office|手机|电话|座机)\s*[:：\.]"#
        )
        if (digits.hasPrefix("400") || digits.hasPrefix("800")) && !hasExplicitPhoneLabel {
            return false
        }
        return true
    }

    static func canonicalPhoneKey(_ phone: String) -> String {
        let digits = phone.filter(\.isNumber)
        if digits.count == 11, digits.hasPrefix("1"), let second = digits.dropFirst().first, "3456789".contains(second) {
            return "86" + digits
        }
        return digits
    }

    static func isEquivalentPhoneKey(_ lhs: String, _ rhs: String) -> Bool {
        if lhs == rhs { return true }
        if lhs.count == 11, lhs.hasPrefix("1"), lhs.dropFirst() == rhs[rhs.startIndex...] {
            return true
        }
        if rhs.count == 11, rhs.hasPrefix("1"), rhs.dropFirst() == lhs[lhs.startIndex...] {
            return true
        }
        return false
    }

    static func shouldPreferPhone(candidate: String, existing: String) -> Bool {
        let candPlus = candidate.trimmingCharacters(in: .whitespaces).hasPrefix("+")
        let existPlus = existing.trimmingCharacters(in: .whitespaces).hasPrefix("+")
        if candPlus != existPlus { return candPlus }
        return candidate.count > existing.count
    }

    static func extractSocialLinks(from line: String) -> [HarvestedSocialLink] {
        let pattern = #"(?i)(?:https?://|(?:www\.)?(?:linkedin\.com|github\.com|x\.com|twitter\.com)/)[^\s<>\"'\)\]]+"#
        var links: [HarvestedSocialLink] = []

        for raw in allMatches(in: line, pattern: pattern) {
            var trimmed = raw.trimmingCharacters(in: CharacterSet(charactersIn: ".,;)]}>，。；"))
            guard !trimmed.isEmpty else { continue }
            let lower = trimmed.lowercased()
            if ignoredTrackingTokens.contains(where: { lower.contains($0) }) {
                continue
            }
            if lower.hasSuffix(".png") || lower.hasSuffix(".jpg") || lower.hasSuffix(".jpeg")
                || lower.hasSuffix(".gif") || lower.hasSuffix(".svg") {
                continue
            }
            if !lower.hasPrefix("http://") && !lower.hasPrefix("https://") {
                trimmed = "https://" + trimmed
            }
            while trimmed.hasSuffix("/") && trimmed.count > 10 {
                trimmed.removeLast()
            }
            guard let url = URL(string: trimmed), let host = url.host?.lowercased() else { continue }

            let platform: HarvestedSocialPlatform
            let label: String
            if host.contains("linkedin.com") {
                platform = .linkedin
                label = "LinkedIn"
            } else if host.contains("github.com") {
                platform = .github
                label = "GitHub"
            } else if host == "x.com" || host.hasSuffix(".x.com") || host.contains("twitter.com") {
                platform = .twitterX
                label = "X"
            } else {
                platform = .website
                label = "Website"
            }
            links.append(HarvestedSocialLink(platform: platform, urlString: trimmed, label: label))
        }
        return links
    }

    static func extractLocation(from line: String) -> String? {
        if let explicit = firstCapture(
            in: line,
            pattern: #"(?i)^(?:address|addr|location|office|base|based in|地址|办公地址|坐标|城市)\s*[:：]\s*(.+)$"#
        ) {
            let cleaned = explicit.trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty ? nil : cleaned
        }
        let lower = line.lowercased()
        guard line.count <= 60, !lower.contains("@"), !lower.contains("http") else { return nil }
        if knownCities.contains(where: { city in
            if city.allSatisfy(\.isASCII) {
                return matchesRegex(lower, pattern: "(?:^|[\\s,])\(NSRegularExpression.escapedPattern(for: city))(?:$|[\\s,])")
            }
            return line.contains(city)
        }) {
            return line
        }
        return nil
    }

    static func shouldAttemptRoleCompany(
        line: String,
        index: Int,
        senderName: String,
        senderEmail: String
    ) -> Bool {
        let lower = line.lowercased()
        if lower.contains("http://") || lower.contains("https://") { return false }
        if matchesRegex(line, pattern: #"(?i)^(?:m|mob|mobile|tel|telephone|phone|wechat|wx|address|addr|location|手机|电话|座机|微信|微信号|地址)\s*[:：]"#) {
            return false
        }
        if matchesRegex(line, pattern: #"^[+\d\s.\-()]{7,}$"#) { return false }
        if extractLocation(from: line) != nil && !looksLikeRoleOrCompany(line) { return false }
        if isEmailOnlyLine(line) { return false }
        if index == 0, isSenderNameLine(line, senderName: senderName, senderEmail: senderEmail) {
            return false
        }
        return true
    }

    static func parseRoleAndCompany(from line: String) -> (title: String?, company: String?) {
        // 1. Pipe / Slash / Bullet / Dash separators
        for sep in [" | ", "|", " / ", " · ", " • ", " — ", " – ", " - "] {
            let parts = line.components(separatedBy: sep)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if parts.count == 2 {
                let lhs = parts[0]
                let rhs = parts[1]
                if looksLikeCompany(lhs) && looksLikeRole(rhs) && !looksLikeRole(lhs) {
                    return (rhs, lhs)
                }
                return (lhs, rhs)
            }
        }

        // 2. "Role @ Company" or "Role at Company"
        if let range = line.range(of: " @ ") ?? line.range(of: "@") {
            let lhs = String(line[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rhs = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !lhs.isEmpty && !rhs.isEmpty && !rhs.contains(".") {
                return (lhs, rhs)
            }
            if !lhs.isEmpty && !rhs.isEmpty && looksLikeRole(lhs) {
                return (lhs, rhs)
            }
        }
        if let range = line.range(of: " at ", options: .caseInsensitive) {
            let lhs = String(line[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            let rhs = String(line[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !lhs.isEmpty && !rhs.isEmpty && looksLikeRole(lhs) {
                return (lhs, rhs)
            }
        }

        // 3. "Role, Company" or "职位，公司"
        for comma in [", ", "，"] {
            let parts = line.components(separatedBy: comma)
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if parts.count == 2, looksLikeRole(parts[0]), !isCompanySuffixOnly(parts[1]) {
                return (parts[0], parts[1])
            }
        }

        // 4. Single item line
        if looksLikeRole(line) && !looksLikeCompany(line) {
            return (line, nil)
        }
        if looksLikeCompany(line) && !looksLikeRole(line) {
            return (nil, line)
        }
        return (nil, nil)
    }

    static func looksLikeRole(_ text: String) -> Bool {
        let lower = text.lowercased()
        return roleKeywords.contains { kw in
            if kw.allSatisfy(\.isASCII) {
                return matchesRegex(lower, pattern: "\\b\(NSRegularExpression.escapedPattern(for: kw))\\b")
            }
            return text.contains(kw)
        }
    }

    static func looksLikeCompany(_ text: String) -> Bool {
        let lower = text.lowercased()
        return companySuffixes.contains { suffix in
            if suffix.allSatisfy(\.isASCII) {
                return matchesRegex(lower, pattern: "\\b\(NSRegularExpression.escapedPattern(for: suffix))\\b")
            }
            return text.contains(suffix)
        }
    }

    static func looksLikeRoleOrCompany(_ text: String) -> Bool {
        looksLikeRole(text) || looksLikeCompany(text)
    }

    static func looksLikeStandaloneCompanyLine(_ text: String) -> Bool {
        text.count <= 56 && !isEmailOnlyLine(text) && !containsDigitsOrUrl(text) && extractWeChatId(from: text) == nil
    }

    static func isCompanySuffixOnly(_ text: String) -> Bool {
        let lower = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return ["inc.", "inc", "ltd.", "ltd", "llc", "l.l.c.", "corp.", "corp"].contains(lower)
    }

    static func isSenderNameLine(_ line: String, senderName: String, senderEmail: String) -> Bool {
        let cleanLine = line.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanName = senderName.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanName.isEmpty && (cleanLine == cleanName || cleanLine.contains(cleanName)) {
            return true
        }
        if let local = senderEmail.split(separator: "@").first.map({ String($0).replacingOccurrences(of: ".", with: " ") }),
           cleanLine == local {
            return true
        }
        return false
    }

    static func isEmailOnlyLine(_ line: String) -> Bool {
        ContactsDirectoryBuilder.isValidContactEmail(line)
    }

    static func containsDigitsOrUrl(_ line: String) -> Bool {
        line.contains("http") || line.contains("@") || line.contains(where: \.isNumber)
    }

    static func countSignals(in fields: ExtractedFields) -> Int {
        var count = 0
        if !fields.phones.isEmpty { count += 1 }
        if fields.jobTitle != nil || fields.company != nil { count += 1 }
        if fields.wechatId != nil { count += 1 }
        if !fields.socialLinks.isEmpty { count += 1 }
        if fields.location != nil { count += 1 }
        return count
    }

    static func computeConfidence(hasExplicitDelimiter: Bool, fields: ExtractedFields) -> Double {
        var score = hasExplicitDelimiter ? 0.45 : 0.30
        if !fields.phones.isEmpty { score += 0.25 }
        if fields.jobTitle != nil { score += 0.15 }
        if fields.company != nil { score += 0.15 }
        if fields.wechatId != nil { score += 0.12 }
        if !fields.socialLinks.isEmpty { score += 0.12 }
        if fields.location != nil { score += 0.08 }
        return min(1.0, (score * 100.0).rounded() / 100.0)
    }

    static func mergeCards(primary: HarvestedContactCard, secondary: HarvestedContactCard) -> HarvestedContactCard {
        var merged = primary
        if merged.displayName.isEmpty && !secondary.displayName.isEmpty {
            merged.displayName = secondary.displayName
        }
        if merged.jobTitle == nil { merged.jobTitle = secondary.jobTitle }
        if merged.company == nil { merged.company = secondary.company }
        if merged.wechatId == nil { merged.wechatId = secondary.wechatId }
        if merged.location == nil { merged.location = secondary.location }

        var phoneKeys = merged.phones.map(canonicalPhoneKey)
        for phone in secondary.phones {
            let key = canonicalPhoneKey(phone)
            if !phoneKeys.contains(where: { isEquivalentPhoneKey($0, key) }) {
                phoneKeys.append(key)
                merged.phones.append(phone)
            }
        }

        var linkKeys = Set(merged.socialLinks.map { $0.urlString.lowercased() })
        for link in secondary.socialLinks {
            if linkKeys.insert(link.urlString.lowercased()).inserted {
                merged.socialLinks.append(link)
            }
        }

        merged.confidence = max(merged.confidence, secondary.confidence)
        return merged
    }

    static func fieldRichnessScore(_ card: HarvestedContactCard) -> Int {
        var score = 0
        if card.jobTitle != nil { score += 1 }
        if card.company != nil { score += 1 }
        score += card.phones.count
        if card.wechatId != nil { score += 1 }
        if card.location != nil { score += 1 }
        score += card.socialLinks.count
        return score
    }

    static func sortHarvestedCards(_ cards: [HarvestedContactCard]) -> [HarvestedContactCard] {
        cards.sorted { lhs, rhs in
            if lhs.isDismissed != rhs.isDismissed { return !lhs.isDismissed && rhs.isDismissed }
            if lhs.isMerged != rhs.isMerged { return !lhs.isMerged && rhs.isMerged }
            if lhs.confidence != rhs.confidence { return lhs.confidence > rhs.confidence }
            if lhs.extractedAtTs != rhs.extractedAtTs { return lhs.extractedAtTs > rhs.extractedAtTs }
            return lhs.email < rhs.email
        }
    }

    // MARK: - Regex Helpers

    static func matchesRegex(_ text: String, pattern: String) -> Bool {
        (try? NSRegularExpression(pattern: pattern)).map {
            $0.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) != nil
        } ?? false
    }

    static func firstCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
              match.numberOfRanges > 1,
              let capRange = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[capRange])
    }

    static func allMatches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        }
    }
}
