import Foundation
import PlumeModels

/// Deterministic cultural etiquette engine providing recipient/culture detection,
/// local pronoun & honorific auditing, signature-safe greeting/closing replacement,
/// Fact-Guard verification, structured AI prompt/JSON parsing, and rich `--demo` fallbacks.
public enum ComposeHonorificsEngine: Sendable {

    // MARK: - Recipient & Culture Detection

    /// Extracts the primary recipient display name (or humanized local-part) from a `To:` header.
    public static func extractPrimaryRecipientName(from toField: String) -> String {
        let firstRecipient = toField
            .split(separator: ",", omittingEmptySubsequences: true)
            .first.map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !firstRecipient.isEmpty else { return "" }

        if let ltIndex = firstRecipient.firstIndex(of: "<") {
            let display = String(firstRecipient[..<ltIndex])
                .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'")))
            if !display.isEmpty { return display }
            let emailPart = String(firstRecipient[firstRecipient.index(after: ltIndex)...])
                .replacingOccurrences(of: ">", with: "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return humanizeEmailLocalPart(emailPart)
        }
        return firstRecipient.contains("@")
            ? humanizeEmailLocalPart(firstRecipient)
            : firstRecipient.trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
    }

    /// Extracts the primary recipient domain hint (e.g. `corp.co.jp`) if present.
    public static func extractPrimaryDomainHint(from toField: String) -> String {
        guard let atIdx = toField.firstIndex(of: "@") else { return "" }
        let afterAt = toField[toField.index(after: atIdx)...]
        return afterAt
            .split(whereSeparator: { $0 == ">" || $0 == "," || $0.isWhitespace })
            .first.map(String.init)?.lowercased() ?? ""
    }

    private static func humanizeEmailLocalPart(_ email: String) -> String {
        guard let atIndex = email.firstIndex(of: "@") else { return email }
        return String(email[..<atIndex])
            .split(whereSeparator: { $0 == "." || $0 == "_" || $0 == "-" })
            .map { part in
                let lower = part.lowercased()
                return lower.first.map { $0.uppercased() + lower.dropFirst() } ?? ""
            }
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    /// Infers the most likely target etiquette culture from recipient TLD, draft script, or reply language.
    public static func detectRecommendedCulture(
        toField: String,
        subject: String,
        body: String,
        suggestedLanguage: TranslationTargetLanguage? = nil
    ) -> ComposeEtiquetteCulture {
        let domain = extractPrimaryDomainHint(from: toField)
        let tldRules: [(String, ComposeEtiquetteCulture)] = [
            (".jp", .ja), (".kr", .ko), (".de", .de), (".at", .de), (".ch", .de),
            (".fr", .fr), (".es", .es), (".mx", .es), (".ar", .es),
            (".tw", .zhHant), (".hk", .zhHant), (".mo", .zhHant), (".cn", .zhHans),
            (".co.uk", .enGB), (".ac.uk", .enGB), (".uk", .enGB),
        ]
        if let hit = tldRules.first(where: { domain.hasSuffix($0.0) }) { return hit.1 }

        let sample = "\(subject)\n\(body)"
        if sample.unicodeScalars.contains(where: { (0x3040...0x30FF).contains($0.value) }) { return .ja }
        if sample.unicodeScalars.contains(where: { (0xAC00...0xD7AF).contains($0.value) }) { return .ko }
        let tradMarkers: [String] = ["貴", "臺", "敬", "啟", "體", "謝", "請", "聯", "業務", "確認", "鈞", "鑒"]
        if tradMarkers.filter({ sample.contains($0) }).count >= 2 { return .zhHant }
        if sample.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }) { return .zhHans }

        let lower = sample.lowercased()
        if lower.contains("sehr geehrte") || lower.contains("mit freundlichen grüßen") || sample.contains("ß") { return .de }
        if lower.contains("madame, monsieur") || lower.contains("bonjour") || lower.contains("cordialement") { return .fr }
        if lower.contains("estimado") || lower.contains("atentamente") || lower.contains("saludos cordiales") { return .es }

        if let suggestedLanguage {
            switch suggestedLanguage {
            case .ja: return .ja
            case .ko: return .ko
            case .de: return .de
            case .fr: return .fr
            case .zhHans: return .zhHans
            case .es: return .es
            case .en: return .enUS
            }
        }
        return .enUS
    }

    // MARK: - Deterministic Local Honorific & Pronoun Auditor

    /// Audits greeting/closing presence and pronoun/honorific consistency without any network call.
    public static func runLocalDiagnostic(
        body: String,
        toField: String = "",
        culture: ComposeEtiquetteCulture,
        hierarchy: ComposeRecipientHierarchy,
        activeSignature: String? = nil,
        localeCode: String = "en"
    ) -> ComposeHonorificDiagnostic {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let editable = ComposeSignatureHelper.splitBodyAndSignature(body, signature: activeSignature)
            .editableBody.trimmingCharacters(in: .whitespacesAndNewlines)

        let recipientName = extractPrimaryRecipientName(from: toField)
        let domainHint = extractPrimaryDomainHint(from: toField)
        let lines = editable.split(separator: "\n", omittingEmptySubsequences: true)
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let hasGreeting = detectGreetingPresence(firstLine: lines.first ?? "", culture: culture)
        let hasClosing = detectClosingPresence(tailText: lines.suffix(2).joined(separator: "\n"))

        var issues: [ComposeHonorificIssue] = []
        var score = 100

        if !editable.isEmpty && !hasGreeting {
            score -= 18
            issues.append(ComposeHonorificIssue(
                id: "missing_greeting", severity: .warning,
                title: isZh ? "缺少文化适配的开场称谓" : "Missing culturally matched salutation",
                detail: isZh
                    ? "当前正文开头未检测到「\(culture.nativeTitle)」的标准称谓或寒暄开场。"
                    : "No recognized opening salutation was detected for \(culture.nativeTitle).",
                bilingualTip: isZh
                    ? "建议点击下方任一礼仪卡的「仅应用开场与落款」，在不改动正文的前提下补齐称谓。"
                    : "Use 'Apply Opening & Closing' on a tier below to add a calibrated salutation without altering your middle paragraphs."
            ))
        }

        if !editable.isEmpty && !hasClosing {
            score -= 15
            issues.append(ComposeHonorificIssue(
                id: "missing_closing", severity: .caution,
                title: isZh ? "缺少收尾礼仪句或落款敬辞" : "Missing closing courtesy or sign-off",
                detail: isZh
                    ? "邮件末尾（签名档之前）缺少符合受众身份的收尾礼仪句与敬辞。"
                    : "The draft ends abruptly before the signature without a matched closing phrase or sign-off.",
                bilingualTip: isZh
                    ? "跨文化商务往来中，收尾敬辞（如「何卒よろしくお願い申し上げます」或「Mit freundlichen Grüßen」）能显著提升专业度。"
                    : "A culture-aligned closing wrapper prevents abrupt tone in external cross-border correspondence."
            ))
        }

        for item in detectCultureRegisterIssues(text: editable, culture: culture, hierarchy: hierarchy, isZh: isZh) {
            score -= item.severity == .warning ? 22 : 12
            issues.append(item)
        }

        let summary = issues.isEmpty
            ? ComposeHonorificsL10n.formatArgs("honorifics.diag.clean_summary", localeCode: localeCode, arguments: [culture.honorificSystemLabel])
            : (isZh
                ? "检测到 \(issues.count) 项「\(culture.honorificSystemLabel)」称谓或敬语可优化点。"
                : "Detected \(issues.count) etiquette or pronoun-register adjustment(s) for \(culture.honorificSystemLabel).")

        return ComposeHonorificDiagnostic(
            score: editable.isEmpty ? 85 : max(20, score),
            hasGreeting: hasGreeting, hasClosing: hasClosing,
            detectedRecipientName: recipientName, detectedDomainHint: domainHint,
            pronounRegisterSummary: summary, issues: issues
        )
    }

    private static func detectCultureRegisterIssues(
        text: String, culture: ComposeEtiquetteCulture, hierarchy: ComposeRecipientHierarchy, isZh: Bool
    ) -> [ComposeHonorificIssue] {
        guard !text.isEmpty else { return [] }
        let lower = text.lowercased()
        let isFormal = hierarchy == .executiveClient || hierarchy == .firstContact || hierarchy == .seniorInternal
        var findings: [ComposeHonorificIssue] = []

        switch culture {
        case .de:
            let hasSie = matchesWord(text, pattern: #"\b(Sie|Ihnen|Ihr|Ihre|Ihrem|Ihren|Ihrer)\b"#)
            let hasDu = matchesWord(lower, pattern: #"\b(du|dir|dich|dein|deine|deinem|deinen|euch|euer)\b"#)
            if hasSie && hasDu {
                findings.append(ComposeHonorificIssue(
                    id: "de_mixed_sie_du", severity: .warning,
                    title: isZh ? "德语敬称混用：同时出现 Sie 与 du" : "German register clash: mixed Sie and du",
                    detail: isZh ? "正文中同时出现了正式「Sie/Ihnen」与非正式「du/dir」。" : "Draft mixes formal 'Sie/Ihnen' with informal 'du/dir'.",
                    bilingualTip: isZh ? "高管及外部客户邮件请全篇统一使用「Sie / Ihnen / Ihr」。" : "Standardize on 'Sie / Ihnen / Ihr' throughout external correspondence."
                ))
            } else if isFormal && hasDu {
                findings.append(ComposeHonorificIssue(
                    id: "de_du_formal", severity: .warning,
                    title: isZh ? "对外部/高层使用了非正式「du」" : "Informal 'du' used for formal recipient",
                    detail: isZh ? "初次联系或高管往来建议升级为「Sie」。" : "Upgrade 'du' to formal 'Sie' for executive or first-contact German outreach.",
                    bilingualTip: isZh ? "建议改用「Sehr geehrte Frau/Herr …」搭配「Mit freundlichen Grüßen」。" : "Pair 'Sehr geehrte Frau/Herr …' with 'Mit freundlichen Grüßen'."
                ))
            }
        case .fr:
            let hasVous = matchesWord(lower, pattern: #"\b(vous|votre|vos)\b"#)
            let hasTu = matchesWord(lower, pattern: #"\b(tu|toi|ton|ta|tes)\b"#)
            if hasVous && hasTu {
                findings.append(ComposeHonorificIssue(
                    id: "fr_mixed_vous_tu", severity: .warning,
                    title: isZh ? "法语人称混用：同时出现 vous 与 tu" : "French register clash: mixed vous and tu",
                    detail: isZh ? "同一封法语邮件中混用了尊称「vous」与熟人称呼「tu」。" : "The message mixes formal 'vous' with familiar 'tu'.",
                    bilingualTip: isZh ? "商务场合请全篇统一使用「vous / votre / vos」。" : "Keep the entire message consistently in 'vous / votre / vos'."
                ))
            } else if isFormal && (hasTu || lower.contains("salut")) {
                findings.append(ComposeHonorificIssue(
                    id: "fr_informal_formal", severity: .caution,
                    title: isZh ? "法语开场或人称偏口语化" : "Casual French greeting or 'tu' detected",
                    detail: isZh ? "高管与初次商务联系避免使用「Salut」或「tu」。" : "Avoid 'Salut' or 'tu' for executive or initial French business outreach.",
                    bilingualTip: isZh ? "建议使用「Bonjour [称谓]」搭配「Bien cordialement」。" : "Use 'Bonjour Madame/Monsieur' and 'Bien cordialement'."
                ))
            }
        case .zhHans, .zhHant:
            let hasNin = text.contains("您"), hasNi = text.contains("你")
            if hasNin && hasNi {
                findings.append(ComposeHonorificIssue(
                    id: "zh_mixed_nin_ni", severity: .warning,
                    title: isZh ? "中文敬称混用：同时出现「您」与「你」" : "Chinese honorific clash: mixed 您 and 你",
                    detail: isZh ? "同一封邮件混用「您」与「你」会让人觉得语气摇摆。" : "Draft alternates between respectful '您' and casual '你'.",
                    bilingualTip: isZh ? "面向外部客户或上级建议全篇统一为「您」与「贵司/貴司」。" : "Use '您' consistently for external clients or senior leaders."
                ))
            } else if isFormal && hasNi && !hasNin {
                findings.append(ComposeHonorificIssue(
                    id: "zh_ni_formal", severity: .caution,
                    title: isZh ? "对高管/外部客户使用了平级「你」" : "Casual '你' used for senior/client recipient",
                    detail: isZh ? "当前收件人层级较高，建议升级为「您」与「顺颂商祺」。" : "Upgrading '你' to '您' aligns better with senior Chinese etiquette.",
                    bilingualTip: isZh ? "可采用「尊敬的…」「顺颂商祺」或「此致敬礼」。" : "Consider '尊敬的…' paired with '顺颂商祺'."
                ))
            }
        case .ja:
            if isFormal && text.contains("さん") && !text.contains("様") {
                findings.append(ComposeHonorificIssue(
                    id: "ja_san_instead_of_sama", severity: .warning,
                    title: isZh ? "外部客户称谓使用了「さん」而非「様」" : "Japanese honorific 'さん' used instead of '様'",
                    detail: isZh ? "外部客户或初次往来应使用「〇〇様」而非「さん」。" : "External Japanese business etiquette expects '-sama (様)' rather than '-san'.",
                    bilingualTip: isZh ? "建议改为「〇〇様」并配合「お世話になっております」。" : "Use '〇〇様' with '平素より大変お世話になっております。'."
                ))
            }
            if isFormal && text.contains("よろしく。") && !text.contains("お願い") {
                findings.append(ComposeHonorificIssue(
                    id: "ja_casual_yoroshiku", severity: .caution,
                    title: isZh ? "日语结尾过于口语化" : "Casual Japanese sign-off phrasing",
                    detail: isZh ? "正式商务邮件应使用「何卒よろしくお願い申し上げます」。" : "Use '何卒よろしくお願い申し上げます' instead of casual 'よろしく'.",
                    bilingualTip: isZh ? "点击下方礼仪卡即可直接补齐标准敬语收尾。" : "Apply a package below to upgrade the closing to proper Keigo."
                ))
            }
        case .ko:
            if matchesWord(text, pattern: #"(안녕|고마워|미안해|해줘|바래)"#) {
                findings.append(ComposeHonorificIssue(
                    id: "ko_casual_ending", severity: .warning,
                    title: isZh ? "韩语检测到非敬语/半语表达" : "Informal Korean phrasing (반말) detected",
                    detail: isZh ? "商务场合应使用「합쇼체 (-습니다/드립니다)」与「님 / 귀하」。" : "Business Korean requires '합쇼체 (-습니다)' honorifics and '-님' / '귀하'.",
                    bilingualTip: isZh ? "建议使用「○○님」与「감사합니다 / 부탁드립니다」。" : "Standardize on '○○님' and '-습니다 / 드립니다'."
                ))
            }
        case .es:
            let hasUsted = matchesWord(lower, pattern: #"\b(usted|ustedes)\b"#)
            let hasTu = matchesWord(lower, pattern: #"\b(tú|te|tu|tus|contigo|vosotros)\b"#)
            if hasUsted && hasTu {
                findings.append(ComposeHonorificIssue(
                    id: "es_mixed_usted_tu", severity: .warning,
                    title: isZh ? "西班牙语敬称混用：同时出现 usted 与 tú" : "Spanish register clash: mixed usted and tú",
                    detail: isZh ? "混用正式「usted」与非正式「tú」会导致语气不协调。" : "Mixing formal 'usted' with informal 'tú' breaks tone consistency.",
                    bilingualTip: isZh ? "对外高管与首次联系请统一使用「Estimado/a」+「usted」。" : "Use 'usted' consistently for formal Spanish outreach."
                ))
            }
        case .enUS, .enGB:
            if isFormal && (lower.hasPrefix("hey ") || lower.hasPrefix("yo ") || lower.contains("thx")) {
                findings.append(ComposeHonorificIssue(
                    id: "en_casual_opener", severity: .caution,
                    title: isZh ? "英语开场或缩写偏随意" : "Overly casual opener or shorthand for formal tier",
                    detail: isZh ? "面向高管或初次联系建议将「Hey / Thx」替换为「Dear … / Thank you」。" : "Replace casual 'Hey' or 'Thx' with 'Dear …' / 'Thank you' for formal emails.",
                    bilingualTip: isZh ? "英式正式书信可用「Yours sincerely」，美式商务常用「Best regards」。" : "Choose 'Best regards' (US) or 'Yours sincerely' (UK formal)."
                ))
            }
        }
        return findings
    }

    private static func matchesWord(_ text: String, pattern: String) -> Bool {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return false }
        return regex.firstMatch(in: text, options: [], range: NSRange(text.startIndex..<text.endIndex, in: text)) != nil
    }

    private static func detectGreetingPresence(firstLine: String, culture: ComposeEtiquetteCulture) -> Bool {
        let lower = firstLine.lowercased()
        guard !lower.isEmpty else { return false }
        let markers = [
            "dear ", "hi ", "hello ", "good morning", "good afternoon", "sehr geehrte", "guten tag", "hallo ",
            "bonjour", "madame", "monsieur", "estimado", "estimada", "hola ", "尊敬的", "您好", "你好", "敬啟",
            "臺端", "様", "さん", "先生", "関係各位", "各位", "안녕", "님", "귀하", "御中", "お世話になっております",
        ]
        if markers.contains(where: { lower.contains($0) || firstLine.contains($0) }) { return true }
        if culture == .ko && (firstLine.contains("귀중") || firstLine.contains("께")) { return true }
        return firstLine.count <= 48 && (firstLine.hasSuffix(",") || firstLine.hasSuffix(":") || firstLine.hasSuffix("："))
    }

    private static func detectClosingPresence(tailText: String) -> Bool {
        let lower = tailText.lowercased()
        guard !lower.isEmpty else { return false }
        let markers = [
            "best regards", "kind regards", "warm regards", "sincerely", "yours sincerely", "yours faithfully", "thank you", "regards,",
            "mit freundlichen grüßen", "viele grüße", "beste grüße", "hochachtungsvoll", "bien cordialement", "cordialement",
            "veuillez agréer", "atentamente", "saludos cordiales", "un cordial saludo", "顺颂商祺", "此致", "敬礼", "順頌商祺",
            "敬上", "謹上", "谢谢", "感謝", "よろしくお願い申し上げます", "よろしくお願いいたします", "敬具", "감사합니다", "드림", "올림",
        ]
        return markers.contains(where: { lower.contains($0) || tailText.contains($0) })
    }

    // MARK: - Signature-Safe Opening & Closing Applicator

    /// Upgrades only the greeting/opener and closing/sign-off wrapper while keeping middle paragraphs
    /// and any trailing RFC 3676 signature block untouched.
    public static func applyGreetingAndClosing(
        to body: String, salutation: String, opener: String, closing: String, signOff: String, activeSignature: String? = nil
    ) -> String {
        let split = ComposeSignatureHelper.splitBodyAndSignature(body, signature: activeSignature)
        let editable = split.editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let coreParagraphs = extractCoreBodyParagraphs(from: editable)

        var sections: [String] = []
        for piece in [salutation, opener] {
            let trimmed = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { sections.append(trimmed) }
        }
        if !coreParagraphs.isEmpty { sections.append(coreParagraphs.joined(separator: "\n\n")) }
        for piece in [closing, signOff] {
            let trimmed = piece.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { sections.append(trimmed) }
        }

        return ComposeSignatureHelper.rejoin(
            editableBody: sections.joined(separator: "\n\n"),
            trailingSignatureBlock: split.trailingSignatureBlock
        )
    }

    private static func extractCoreBodyParagraphs(from editable: String) -> [String] {
        guard !editable.isEmpty else { return [] }
        var paragraphs = editable.replacingOccurrences(of: "\r\n", with: "\n")
            .components(separatedBy: "\n\n")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        if paragraphs.count == 1, let only = paragraphs.first {
            let lines = only.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
            if lines.count > 1, isPureGreetingParagraph(lines[0]) {
                paragraphs = [lines.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)]
            }
        }
        if let first = paragraphs.first, paragraphs.count > 1, isPureGreetingParagraph(first) { paragraphs.removeFirst() }
        if let first = paragraphs.first, paragraphs.count > 1, isPureOpenerParagraph(first) { paragraphs.removeFirst() }
        if let last = paragraphs.last, paragraphs.count > 1, isPureSignOffParagraph(last) { paragraphs.removeLast() }
        if let last = paragraphs.last, paragraphs.count > 1, isPureClosingParagraph(last) { paragraphs.removeLast() }
        return paragraphs.filter { !$0.isEmpty }
    }

    private static func isPureGreetingParagraph(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= 72, !trimmed.contains("\n") else { return false }
        let lower = trimmed.lowercased()
        let prefixes = ["dear ", "hi ", "hello ", "hey ", "sehr geehrte", "guten tag", "hallo ", "bonjour", "madame", "monsieur", "estimado", "estimada", "hola ", "尊敬的", "您好", "你好", "안녕"]
        if prefixes.contains(where: { lower.hasPrefix($0) || trimmed.hasPrefix($0) }) { return true }
        return ["様", "様、", "さん", "御中", "님", "귀하", "您好：", "您好:"].contains(where: { trimmed.hasSuffix($0) })
    }

    private static func isPureOpenerParagraph(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= 90 else { return false }
        let lower = trimmed.lowercased()
        return trimmed.contains("お世話になっております") || lower.contains("hope this email finds you well")
            || lower.contains("hope you are doing well") || lower.contains("vielen dank für") || lower.contains("j'espère que vous allez bien")
    }

    private static func isPureSignOffParagraph(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= 64 else { return false }
        let lower = trimmed.lowercased()
        let markers = ["best regards", "kind regards", "warm regards", "sincerely", "yours sincerely", "yours faithfully", "regards,", "mit freundlichen grüßen", "viele grüße", "bien cordialement", "cordialement", "atentamente", "saludos cordiales", "顺颂商祺", "此致", "敬礼", "敬上", "謹上", "敬具", "감사합니다", "드림", "올림"]
        return markers.contains(where: { lower.contains($0) || trimmed.contains($0) })
    }

    private static func isPureClosingParagraph(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count <= 96 else { return false }
        return trimmed.contains("よろしくお願い申し上げます") || trimmed.contains("よろしくお願いいたします") || trimmed.lowercased().contains("veuillez agréer")
    }

    // MARK: - Fact-Guard Verification

    /// Ensures numbers, currencies, percentages, dates, emails, and URLs survive full harmonization.
    public static func verifyFactGuard(original: String, rewritten: String) -> ComposeHonorificFactGuard {
        let tokens = extractCriticalFactTokens(from: original)
        guard !tokens.isEmpty else {
            return ComposeHonorificFactGuard(preservedFactCount: 0, totalFactCount: 0, missingFacts: [])
        }
        let lowTarget = rewritten.lowercased()
        let compactTarget = lowTarget.replacingOccurrences(of: ",", with: "")
        let missing = tokens.filter { token in
            let low = token.lowercased()
            return !lowTarget.contains(low) && !compactTarget.contains(low.replacingOccurrences(of: ",", with: ""))
        }
        return ComposeHonorificFactGuard(preservedFactCount: tokens.count - missing.count, totalFactCount: tokens.count, missingFacts: missing)
    }

    private static func extractCriticalFactTokens(from text: String) -> [String] {
        let patterns = [
            #"https?://[^\s<>()]+"#, #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#,
            #"\b\d{4}-\d{1,2}-\d{1,2}\b"#, #"[$€£¥₩]\s?\d[\d,]*(?:\.\d+)?"#,
            #"\b\d+(?:\.\d+)?%"#, #"\b\d[\d,]*(?:\.\d+)?\b"#,
        ]
        var seen: Set<String> = [], ordered: [String] = []
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { continue }
            for match in regex.matches(in: text, options: [], range: nsRange) {
                guard let range = Range(match.range, in: text) else { continue }
                let token = String(text[range]).trimmingCharacters(in: CharacterSet(charactersIn: ".,;:!?"))
                if !token.isEmpty, seen.insert(token.lowercased()).inserted { ordered.append(token) }
            }
        }
        return ordered
    }

    // MARK: - AI Prompt Builder & Tolerant JSON Parser

    public static func buildPrompt(
        subject: String, editableBody: String, toField: String, recipientContext: String,
        culture: ComposeEtiquetteCulture, hierarchy: ComposeRecipientHierarchy,
        uiLocale: String, glossary: [TranslationGlossaryEntry]
    ) -> (system: String, prompt: String) {
        let explainLang = AppLanguage.from(code: uiLocale) == .zhHans ? "Simplified Chinese (zh-Hans)" : "English"
        let resolvedRecipient = recipientContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? extractPrimaryRecipientName(from: toField)
            : recipientContext.trimmingCharacters(in: .whitespacesAndNewlines)

        let glossaryLines = glossary.filter(\.isEnabled).prefix(20).map { entry -> String in
            let target = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            return (entry.preserveOriginal || target.isEmpty) ? "- Keep verbatim: \(entry.source)" : "- \(entry.source) => \(target)"
        }.joined(separator: "\n")

        let system = """
        You are an elite cross-cultural business communication and honorifics architect.
        Respond strictly with a single valid JSON object (no markdown fences, no extra prose).
        Write all `bilingual_back_translation`, `cultural_rationale`, `full_draft_back_translation`, and `pronoun_register_summary` in \(explainLang).
        Write `salutation`, `cultural_opener`, `closing_line`, `sign_off`, and `full_harmonized_body` in \(culture.nativeTitle) (\(culture.targetLanguageCode)).
        Preserve every number, currency, percentage, date, URL, and email verbatim.
        """

        let prompt = """
        Target Culture: \(culture.nativeTitle) (\(culture.honorificSystemLabel))
        Recipient Relationship: \(hierarchy.rawValue) — \(hierarchy.promptGuidance)
        Recipient Name / Title: \(resolvedRecipient.isEmpty ? "(unspecified)" : resolvedRecipient)
        Subject: \(subject)
        \(glossaryLines.isEmpty ? "" : "\nLocked Glossary:\n\(glossaryLines)\n")
        Original Draft Body (signature stripped):
        \"\"\"
        \(editableBody)
        \"\"\"

        Return JSON with keys:
        - "pronoun_register_summary": string
        - "packages": array of 3 objects for tiers ["ceremonial_formal", "standard_business", "warm_professional"], each having:
          "tier", "salutation", "cultural_opener", "closing_line", "sign_off", "honorific_system_badge", "bilingual_back_translation", "cultural_rationale"
        - "full_harmonized_body": complete rewritten email body (no signature) matching standard/formal honorifics
        - "full_draft_back_translation": back-translation in \(explainLang)
        """
        return (system, prompt)
    }

    public static func parseAiResponse(
        rawText: String, originalEditableBody: String, toField: String,
        culture: ComposeEtiquetteCulture, hierarchy: ComposeRecipientHierarchy,
        activeSignature: String? = nil, uiLocale: String, elapsedMs: Int, usedLocalAi: Bool, endpointHost: String
    ) -> ComposeHonorificsReport? {
        struct RawPackage: Decodable {
            let tier, salutation, cultural_opener, closing_line, sign_off, honorific_system_badge, bilingual_back_translation, cultural_rationale: String?
        }
        struct RawResponse: Decodable {
            let pronoun_register_summary, full_harmonized_body, full_draft_back_translation: String?
            let packages: [RawPackage]?
        }

        guard let jsonStr = unwrapJson(from: rawText),
              let data = jsonStr.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(RawResponse.self, from: data),
              let rawPackages = decoded.packages, !rawPackages.isEmpty else {
            return nil
        }

        let localDiag = runLocalDiagnostic(
            body: originalEditableBody, toField: toField, culture: culture,
            hierarchy: hierarchy, activeSignature: activeSignature, localeCode: uiLocale
        )
        let summaryText = (decoded.pronoun_register_summary ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let mergedDiag = ComposeHonorificDiagnostic(
            score: localDiag.score, hasGreeting: localDiag.hasGreeting, hasClosing: localDiag.hasClosing,
            detectedRecipientName: localDiag.detectedRecipientName, detectedDomainHint: localDiag.detectedDomainHint,
            pronounRegisterSummary: summaryText.isEmpty ? localDiag.pronounRegisterSummary : summaryText, issues: localDiag.issues
        )
        let fallbackReport = buildDemoReport(
            editableBody: originalEditableBody, toField: toField, recipientContext: localDiag.detectedRecipientName,
            culture: culture, hierarchy: hierarchy, activeSignature: activeSignature, uiLocale: uiLocale
        )

        var byTier: [ComposeHonorificPackageTier: ComposeHonorificPackage] = [:]
        for (idx, raw) in rawPackages.enumerated() {
            let fallbackTier = ComposeHonorificPackageTier.allCases[min(idx, ComposeHonorificPackageTier.allCases.count - 1)]
            let tier = ComposeHonorificPackageTier(rawValue: (raw.tier ?? "").trimmingCharacters(in: .whitespacesAndNewlines)) ?? fallbackTier
            let fb = fallbackReport.packages.first(where: { $0.tier == tier }) ?? fallbackReport.packages[0]
            byTier[tier] = ComposeHonorificPackage(
                tier: tier,
                salutation: nonEmpty(raw.salutation, fallback: fb.salutation),
                culturalOpener: nonEmpty(raw.cultural_opener, fallback: fb.culturalOpener),
                closingLine: nonEmpty(raw.closing_line, fallback: fb.closingLine),
                signOff: nonEmpty(raw.sign_off, fallback: fb.signOff),
                honorificSystemBadge: nonEmpty(raw.honorific_system_badge, fallback: fb.honorificSystemBadge),
                bilingualBackTranslation: nonEmpty(raw.bilingual_back_translation, fallback: fb.bilingualBackTranslation),
                culturalRationale: nonEmpty(raw.cultural_rationale, fallback: fb.culturalRationale)
            )
        }

        let ordered = ComposeHonorificPackageTier.allCases.compactMap { tier in
            byTier[tier] ?? fallbackReport.packages.first(where: { $0.tier == tier })
        }
        let harmonized = nonEmpty(decoded.full_harmonized_body, fallback: fallbackReport.fullHarmonizedBody)
        let backTrans = nonEmpty(decoded.full_draft_back_translation, fallback: fallbackReport.fullDraftBackTranslation)
        return ComposeHonorificsReport(
            culture: culture, hierarchy: hierarchy, diagnostic: mergedDiag, packages: ordered,
            fullHarmonizedBody: harmonized, fullDraftBackTranslation: backTrans,
            factGuard: verifyFactGuard(original: originalEditableBody, rewritten: harmonized),
            isDemoFallback: false, usedLocalAi: usedLocalAi, endpointHost: endpointHost, elapsedMs: elapsedMs
        )
    }

    private static func nonEmpty(_ value: String?, fallback: String) -> String {
        let trimmed = (value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? fallback : trimmed
    }

    private static func unwrapJson(from rawText: String) -> String? {
        var trimmed = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let nl = trimmed.firstIndex(of: "\n") { trimmed = String(trimmed[trimmed.index(after: nl)...]) }
            if trimmed.hasSuffix("```") { trimmed = String(trimmed.dropLast(3)) }
            trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        struct Wrapper: Decodable { let translated_body: String? }
        if let data = trimmed.data(using: .utf8),
           let wrapped = try? JSONDecoder().decode(Wrapper.self, from: data),
           let inner = wrapped.translated_body, let extracted = firstJsonObject(in: inner) {
            return extracted
        }
        return firstJsonObject(in: trimmed)
    }

    private static func firstJsonObject(in text: String) -> String? {
        guard let start = text.firstIndex(of: "{") else { return nil }
        var depth = 0, inString = false, escaped = false, idx = start
        while idx < text.endIndex {
            let ch = text[idx]
            if inString {
                if escaped { escaped = false }
                else if ch == "\\" { escaped = true }
                else if ch == "\"" { inString = false }
            } else {
                if ch == "\"" { inString = true }
                else if ch == "{" { depth += 1 }
                else if ch == "}" { depth -= 1; if depth == 0 { return String(text[start...idx]) } }
            }
            idx = text.index(after: idx)
        }
        return nil
    }

    // MARK: - Deterministic Cultural Samples & `--demo` Generator

    public static func sampleDemoDraft(culture: ComposeEtiquetteCulture, localeCode: String) -> (to: String, subject: String, body: String) {
        let _ = localeCode
        switch culture {
        case .ja:
            return ("Tanaka Kenji <k.tanaka@kuroda-tech.co.jp>", "Q3 エンタープライズ契約更新（$48,500 / 2026-05-15 締切）のご確認", "田中さん、\n\nQ3 の 120 席更新プラン（年間 $48,500、18% 割引）について、2026-05-15 までに最終承認をお願いできますか？\n詳細は https://status.plume.mail/sla を確認して、よろしく。")
        case .de:
            return ("Dr. Hans Müller <h.mueller@alpenwerk.de>", "Rückfrage zur Q3-Verlängerung ($48,500 bis 2026-05-15)", "Hallo Herr Müller,\n\nkönnten Sie bis zum 2026-05-15 das Budget von $48,500 für 120 Lizenzen (18% Rabatt) freigeben? Wenn du noch Fragen hast, melde dich gern.")
        case .fr:
            return ("Claire Laurent <c.laurent@lumiere-group.fr>", "Validation du renouvellement Q3 ($48,500 avant le 2026-05-15)", "Bonjour Claire,\n\nPourrais-tu confirmer l'accord pour les 120 licences à $48,500 (18% de remise) avant le 2026-05-15 ? Vous pouvez consulter https://status.plume.mail/sla.")
        case .ko:
            return ("Kim Min-jun <mj.kim@hanbit.co.kr>", "Q3 엔터프라이즈 갱신 건 ($48,500 / 2026-05-15 마감)", "민준님 안녕,\n\n120석 기준 연간 $48,500(18% 할인) 견적을 2026-05-15까지 확정해 줄 수 있나요? 확인 후 회신 바래.")
        case .zhHans:
            return ("陈明远 <mingyuan@huaxin-cloud.cn>", "关于 Q3 企业版续约 $48,500 报价确认（2026-05-15 前）", "陈总你好，\n\n关于贵司 120 席位续约方案（年度 $48,500，含 18% 折扣），请你协助于 2026-05-15 前确认最终签署，谢谢您。")
        case .zhHant:
            return ("林志遠 <lin@formosa-tech.tw>", "關於 Q3 企業版續約 $48,500 報價確認（2026-05-15 前）", "林總你好，\n\n關於貴司 120 席位續約方案（年度 $48,500，含 18% 折扣），請你協助於 2026-05-15 前確認最終簽署，謝謝您。")
        case .es:
            return ("Carlos Mendoza <c.mendoza@iberia-sys.es>", "Confirmación renovación Q3 ($48,500 antes del 2026-05-15)", "Hola Carlos,\n\n¿Podría confirmar usted la propuesta de 120 licencias por $48,500 (18% de descuento) antes del 2026-05-15? Avísame si necesitas algo más.")
        case .enGB:
            return ("Eleanor Vance <e.vance@thamescapital.co.uk>", "Q3 Enterprise Renewal Sign-off ($48,500 by 2026-05-15)", "Hey Eleanor,\n\nQuick check-in on the 120-seat Q3 renewal at $48,500 (18% discount). Need sign-off before 2026-05-15 — thx!")
        case .enUS:
            return ("Jordan Vance <j.vance@apexventures.com>", "Q3 Enterprise Renewal Sign-off ($48,500 by 2026-05-15)", "Hey Jordan,\n\nQuick check-in on the 120-seat Q3 renewal at $48,500 (18% discount). Need sign-off before 2026-05-15 — thx!")
        }
    }

    public static func buildDemoReport(
        editableBody: String, toField: String, recipientContext: String,
        culture: ComposeEtiquetteCulture, hierarchy: ComposeRecipientHierarchy,
        activeSignature: String? = nil, uiLocale: String
    ) -> ComposeHonorificsReport {
        let isZh = AppLanguage.from(code: uiLocale) == .zhHans
        let resolvedName = recipientContext.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? extractPrimaryRecipientName(from: toField)
            : recipientContext.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveBody = editableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? sampleDemoDraft(culture: culture, localeCode: uiLocale).body
            : editableBody

        let diagnostic = runLocalDiagnostic(
            body: effectiveBody, toField: toField, culture: culture,
            hierarchy: hierarchy, activeSignature: activeSignature, localeCode: uiLocale
        )
        let packages = demoPackages(for: culture, recipientName: resolvedName, isZh: isZh)
        let primaryPkg = packages[min(1, packages.count - 1)]
        let harmonized = applyGreetingAndClosing(
            to: demoHarmonizedMiddle(original: effectiveBody, culture: culture),
            salutation: primaryPkg.salutation, opener: primaryPkg.culturalOpener,
            closing: primaryPkg.closingLine, signOff: primaryPkg.signOff, activeSignature: nil
        )
        let backTrans = isZh
            ? "【全篇敬语回译】已将称谓、动词敬体及收尾敬辞统一为「\(culture.honorificSystemLabel)」，并完整保留所有金额、席位与截止日期。"
            : "Back-translation: Salutation, body verb forms, and closing wrapper are harmonized into \(culture.honorificSystemLabel) with all figures and dates preserved."

        return ComposeHonorificsReport(
            culture: culture, hierarchy: hierarchy, diagnostic: diagnostic, packages: packages,
            fullHarmonizedBody: harmonized, fullDraftBackTranslation: backTrans,
            factGuard: verifyFactGuard(original: effectiveBody, rewritten: harmonized),
            isDemoFallback: true, usedLocalAi: false, endpointHost: "Demo", elapsedMs: 95
        )
    }

    private static func demoHarmonizedMiddle(original: String, culture: ComposeEtiquetteCulture) -> String {
        switch culture {
        case .de: return original.replacingOccurrences(of: "Wenn du noch Fragen hast, melde dich gern.", with: "Für Rückfragen stehe ich Ihnen jederzeit gern zur Verfügung.")
        case .fr: return original.replacingOccurrences(of: "Pourrais-tu", with: "Pourriez-vous")
        case .zhHans: return original.replacingOccurrences(of: "请你", with: "恳请您").replacingOccurrences(of: "你", with: "您")
        case .zhHant: return original.replacingOccurrences(of: "請你", with: "懇請您").replacingOccurrences(of: "你", with: "您")
        case .ja: return original.replacingOccurrences(of: "お願いできますか？", with: "ご承認を賜れますと幸いです。").replacingOccurrences(of: "確認して", with: "ご確認いただき")
        case .ko: return original.replacingOccurrences(of: "확정해 줄 수 있나요?", with: "최종 확정 부탁드립니다.")
        case .es: return original.replacingOccurrences(of: "Avísame si necesitas", with: "No dude en indicarme si necesita")
        case .enUS, .enGB: return original.replacingOccurrences(of: "Need sign-off", with: "We would appreciate your sign-off")
        }
    }

    private struct DemoPkgSpec {
        let tier: ComposeHonorificPackageTier
        let salutation, opener, closing, signOff, badge, glossEn, glossZh, rationaleEn, rationaleZh: String
    }

    private static func demoPackages(for culture: ComposeEtiquetteCulture, recipientName: String, isZh: Bool) -> [ComposeHonorificPackage] {
        let n = recipientName.isEmpty ? defaultPlaceholderName(for: culture) : recipientName
        let t = culture == .zhHant
        let uk = culture == .enGB
        let specs: [DemoPkgSpec] = switch culture {
        case .ja:
            [
                DemoPkgSpec(tier: .ceremonialFormal, salutation: "\(n) 様", opener: "拝啓　貴社におかれましては、ますますご清栄のこととお慶び申し上げます。平素は格別のご高配を賜り、厚く御礼申し上げます。", closing: "ご多忙の折、誠に恐れ入りますが、何卒ご検討のほどよろしくお願い申し上げます。", signOff: "敬具", badge: "敬語 · 最敬体 (尊敬語+謙譲語)", glossEn: "Respectfully: Wishing your company continued prosperity; kindly review at your convenience. Sincerely.", glossZh: "敬启：谨祝贵司日益昌隆，素蒙厚爱不胜感激。百忙之中恳请赐予审阅，敬具。", rationaleEn: "Pairs '様', '貴社', and '拝啓/敬具' with elevated Keigo.", rationaleZh: "使用「様」「貴社」「拝啓／敬具」及最高敬体，适用于高管及重要外部客户。"),
                DemoPkgSpec(tier: .standardBusiness, salutation: "\(n) 様", opener: "いつも大変お世話になっております。", closing: "お忙しいところ恐れ入りますが、ご確認のほど何卒よろしくお願いいたします。", signOff: "よろしくお願いいたします。", badge: "敬語 · ビジネス標準", glossEn: "Thank you for your continued support; please confirm at your convenience.", glossZh: "承蒙平日关照。百忙之中烦请确认，还望多多关照。", rationaleEn: "Standard Japanese corporate opening and closing.", rationaleZh: "日本企业日常商务邮件标准开场「お世話になっております」与礼貌收尾。"),
                DemoPkgSpec(tier: .warmProfessional, salutation: "\(n) 様", opener: "いつもご丁寧なご対応をいただき、誠にありがとうございます。", closing: "ご不明な点がございましたら、いつでもお気軽にお知らせください。", signOff: "引き続きよろしくお願いいたします。", badge: "敬語 · 親和的ビジネス", glossEn: "Thank you sincerely for your thoughtful collaboration; let me know anytime.", glossZh: "感谢您一贯的细致配合。如有疑问欢迎随时告知，今后请多多指教。", rationaleEn: "Maintains '-sama' with a warmer collaborative cadence.", rationaleZh: "保留「様」与敬体同时缓和距离感，适合持续合作伙伴。"),
            ]
        case .ko:
            [
                DemoPkgSpec(tier: .ceremonialFormal, salutation: "\(n) 귀하", opener: "안녕하십니까. 귀사의 무궁한 발전을 기원하며, 항상 깊은 관심과 성원에 진심으로 감사드립니다.", closing: "바쁘신 중에도 검토해 주셔서 감사드리며, 고견 기다리겠습니다.", signOff: "감사합니다.", badge: "합쇼체 · 극존칭", glossEn: "Greetings. Wishing prosperity and thanking you sincerely; awaiting your guidance.", glossZh: "您好，祝贵司昌盛发展，衷心感谢支持。感谢百忙中审阅，静候尊见。", rationaleEn: "Uses formal '귀하' and deferential '합쇼체'.", rationaleZh: "采用正式称谓「귀하」与最高敬体「-ㅂ니다/드립니다」。"),
                DemoPkgSpec(tier: .standardBusiness, salutation: "안녕하세요, \(n)님.", opener: "항상 원활한 협업과 지원에 감사드립니다.", closing: "확인 후 편하신 시간에 회신 부탁드립니다.", signOff: "감사합니다.", badge: "합쇼체 · 표준 비즈니스", glossEn: "Hello. Thank you for smooth collaboration; please reply at your convenience.", glossZh: "您好，感谢一贯顺畅协作。确认后请在方便时回复。", rationaleEn: "Everyday Korean corporate standard with '-님'.", rationaleZh: "韩国企业标准「○○님」+「감사드립니다 / 부탁드립니다」。"),
                DemoPkgSpec(tier: .warmProfessional, salutation: "\(n)님, 안녕하세요!", opener: "이번 주 잘 보내고 계신지요? 항상 세심하게 챙겨 주셔서 감사해요.", closing: "필요한 사항 있으시면 언제든 편하게 말씀해 주세요.", signOff: "좋은 하루 보내세요.", badge: "해요체 · 친화적 존댓말", glossEn: "Hello! Hope your week is going well; feel free to reach out anytime.", glossZh: "您好！本周顺遂吗？感谢细心照料，有需要随时告诉我。", rationaleEn: "Warm '해요체' while keeping '-님' boundaries.", rationaleZh: "采用亲切「해요체」敬语，适合熟络同事或伙伴。"),
            ]
        case .de:
            [
                DemoPkgSpec(tier: .ceremonialFormal, salutation: "Sehr geehrte(r) \(n),", opener: "vielen Dank für Ihre geschätzte Zusammenarbeit und Ihr entgegengebrachtes Vertrauen.", closing: "Für Ihre Rückmeldung danke ich Ihnen im Voraus herzlich.", signOff: "Mit vorzüglicher Hochachtung", badge: "Sie-Form · Hochformal", glossEn: "Dear …: Thank you for your valued trust and advance reply. With highest regards.", glossZh: "尊敬的……：衷心感谢信任与合作，谨预先致谢，致以崇高敬意。", rationaleEn: "Highest German executive register with strict 'Sie/Ihnen'.", rationaleZh: "德语高管正式敬称「Sehr geehrte(r)」配全篇「Sie」。"),
                DemoPkgSpec(tier: .standardBusiness, salutation: "Sehr geehrte(r) \(n),", opener: "ich hoffe, Sie sind gut in die Woche gestartet.", closing: "Bei Rückfragen stehe ich Ihnen jederzeit gern zur Verfügung.", signOff: "Mit freundlichen Grüßen", badge: "Sie-Form · Standard", glossEn: "Dear …: Hope your week started well; happy to help. Kind regards.", glossZh: "尊敬的……：祝本周顺利，如有疑问随时联系。谨致问候。", rationaleEn: "Gold-standard German corporate salutation and sign-off.", rationaleZh: "德国商务通信黄金标准「Sehr geehrte(r)」+「Mit freundlichen Grüßen」。"),
                DemoPkgSpec(tier: .warmProfessional, salutation: "Guten Tag \(n),", opener: "vielen Dank für den angenehmen Austausch bisher.", closing: "Ich freue mich auf Ihre Rückmeldung und wünsche Ihnen eine angenehme Woche.", signOff: "Beste Grüße", badge: "Sie-Form · Nahbar", glossEn: "Hello …: Thanks for the pleasant exchange; looking forward. Best regards.", glossZh: "您好……：感谢此前愉快沟通，期待反馈，致以诚挚问候。", rationaleEn: "Modern German business tone while keeping 'Sie'.", rationaleZh: "保留「Sie」距离同时采用更温和的「Guten Tag / Beste Grüße」。"),
            ]
        case .fr:
            [
                DemoPkgSpec(tier: .ceremonialFormal, salutation: "Madame, Monsieur \(n),", opener: "je vous remercie vivement de l'attention que vous voudrez bien porter à ce message.", closing: "Je vous prie d'agréer, Madame, Monsieur, l'expression de ma considération distinguée.", signOff: "Respectueusement,", badge: "Vouvoiement · Soutenu", glossEn: "Dear Madam/Sir: Thank you kindly; please accept my distinguished consideration.", glossZh: "尊敬的女士/先生：感谢垂注此信，谨致以最崇高的敬意。", rationaleEn: "Classic ceremonial French formula with strict 'vous'.", rationaleZh: "法语传统高阶公函敬辞，严格采用「vous」。"),
                DemoPkgSpec(tier: .standardBusiness, salutation: "Bonjour \(n),", opener: "j'espère que vous passez une excellente semaine.", closing: "Je reste à votre entière disposition pour tout complément d'information.", signOff: "Bien cordialement,", badge: "Vouvoiement · Business", glossEn: "Hello …: Hope you are having a great week; at your disposal. Warm regards.", glossZh: "您好……：祝本周愉快，如需补充信息随时效劳。诚挚问候。", rationaleEn: "Contemporary French corporate standard.", rationaleZh: "现代法语商务标配「Bonjour」+「Bien cordialement」。"),
                DemoPkgSpec(tier: .warmProfessional, salutation: "Bonjour \(n),", opener: "merci encore pour votre collaboration fluide sur ce dossier.", closing: "Au plaisir d'échanger avec vous très prochainement.", signOff: "Cordialement,", badge: "Vouvoiement · Chaleureux", glossEn: "Hello …: Thanks for the smooth collaboration; speak soon. Regards.", glossZh: "您好……：感谢顺畅配合，期待近期交流。谨致问候。", rationaleEn: "Warm, cooperative tone preserving 'vous'.", rationaleZh: "保持「vous」同时营造积极协作语气。"),
            ]
        case .zhHans, .zhHant:
            [
                DemoPkgSpec(tier: .ceremonialFormal, salutation: t ? "尊敬的 \(n) 臺鑒：" : "尊敬的 \(n) 阁下：", opener: t ? "謹祝貴司駿業宏開！素蒙鼎力支持，謹致由衷謝忱。" : "谨祝贵司骏业宏开！素蒙鼎力支持，谨致由衷谢忱。", closing: t ? "專此奉達，敬候佳音，不勝感激。" : "专此奉达，敬候佳音，不胜感激。", signOff: t ? "順頌商祺" : "顺颂商祺", badge: t ? "書面敬語 · 臺鑒/商祺" : "书面敬语 · 阁下/商祺", glossEn: "Formal honorific opening wishing prosperity and closing with commercial blessings.", glossZh: "传统高阶商务书信礼仪：谨祝贵司昌隆并致谢忱，顺颂商祺。", rationaleEn: "High-formality Chinese correspondence using '您' and '順頌商祺/顺颂商祺'.", rationaleZh: "高阶商务敬辞组合，全篇严格统一「您」与「贵司/貴司」。"),
                DemoPkgSpec(tier: .standardBusiness, salutation: t ? "尊敬的 \(n)，您好：" : "尊敬的 \(n)，您好：", opener: t ? "感謝貴司一直以來的信任與高效配合。" : "感谢贵司一直以来的信任与高效配合。", closing: t ? "如有任何需進一步對齊之處，歡迎隨時聯繫。" : "如有任何需进一步对齐之处，欢迎随时联系。", signOff: t ? "此致\n敬禮" : "此致\n敬礼", badge: t ? "標準商務 · 您/此致敬禮" : "标准商务 · 您/此致敬礼", glossEn: "Standard respectful Chinese business greeting and closing ('Best regards').", glossZh: "标准商务礼仪：感谢贵司信任与配合，此致敬礼。", rationaleEn: "Polished everyday Chinese corporate format.", rationaleZh: "稳重得体的现代商务书信格式。"),
                DemoPkgSpec(tier: .warmProfessional, salutation: t ? "\(n) 您好：" : "\(n) 您好：", opener: t ? "祝您本週工作順心！感謝近期在項目上的大力協助。" : "祝您本周工作顺心！感谢近期在项目上的大力协助。", closing: t ? "期待您的回覆，祝一切順利！" : "期待您的回复，祝一切顺利！", signOff: "祝好", badge: "亲和敬语 · 您/祝好", glossEn: "Warm professional greeting wishing a smooth week and friendly closing.", glossZh: "亲和敬语：祝本周工作顺心，期待回复，祝好。", rationaleEn: "Approachable yet respectful using '您'.", rationaleZh: "在保留「您」的前提下减轻生硬感。"),
            ]
        case .es:
            [
                DemoPkgSpec(tier: .ceremonialFormal, salutation: "Estimado/a \(n):", opener: "Le agradezco de antemano la amable atención que tenga a bien brindar a este mensaje.", closing: "Quedo a su entera disposición y le envío un respetuoso saludo.", signOff: "Atentamente,", badge: "Usted · Formal Ejecutivo", glossEn: "Dear …: Thank you in advance for your attention; at your disposal. Sincerely.", glossZh: "尊敬的……：预先感谢关注，随时效劳，谨致敬意。", rationaleEn: "Formal Spanish executive standard with consistent 'usted'.", rationaleZh: "西班牙语高管正式书信「Estimado/a + usted + Atentamente」。"),
                DemoPkgSpec(tier: .standardBusiness, salutation: "Estimado/a \(n):", opener: "Espero que usted y su equipo se encuentren muy bien.", closing: "Quedo atento a sus comentarios para coordinar los siguientes pasos.", signOff: "Saludos cordiales,", badge: "Usted · Estándar", glossEn: "Dear …: Hope you and your team are well; looking forward. Kind regards.", glossZh: "您好……：希望您与团队安好，期待反馈。诚挚问候。", rationaleEn: "Widely accepted Spanish business standard.", rationaleZh: "西班牙及拉美企业通用商务礼貌体。"),
                DemoPkgSpec(tier: .warmProfessional, salutation: "Hola \(n):", opener: "Muchas gracias por su constante apoyo y colaboración.", closing: "Cualquier duda, por favor avísenos con total confianza.", signOff: "Un cordial saludo,", badge: "Cortesía Cercana", glossEn: "Hello …: Many thanks for your ongoing support. Warm regards.", glossZh: "您好……：感谢一贯支持与协作，有疑问随时告知。亲切问候。", rationaleEn: "Approachable yet respectful Spanish framing.", rationaleZh: "语气亲切自然又不失商务边界。"),
            ]
        case .enUS, .enGB:
            [
                DemoPkgSpec(tier: .ceremonialFormal, salutation: "Dear \(n),", opener: uk ? "I trust this note finds you well. Thank you for your continued partnership." : "I hope this message finds you well. Thank you for your executive partnership.", closing: uk ? "Should you require any further clarification, please do not hesitate to let me know." : "Please let me know if you need any additional context ahead of your review.", signOff: uk ? "Yours sincerely," : "Respectfully yours,", badge: uk ? "UK Ceremonial · Yours sincerely" : "US Executive Formal", glossEn: "High-deference formal English opening and closing for executives.", glossZh: "尊敬的……：敬候安好，如需补充说明请随时告知。谨致。", rationaleEn: uk ? "Follows UK convention ('Yours sincerely' for named recipients)." : "High-polish US executive register.", rationaleZh: uk ? "遵循英式规范：称呼姓名时落款用「Yours sincerely」。" : "美式高管正式商务礼仪。"),
                DemoPkgSpec(tier: .standardBusiness, salutation: "Dear \(n),", opener: "Thank you for your collaboration as we finalize the upcoming milestone.", closing: uk ? "I look forward to hearing from you at your convenience." : "Looking forward to your confirmation so we can keep everything on track.", signOff: uk ? "Kind regards," : "Best regards,", badge: uk ? "UK Standard · Kind regards" : "US Business · Best regards", glossEn: "Crisp, polite everyday business English opening and closing.", glossZh: "您好……：感谢配合推进节点，期待方便时回复。谨致问候。", rationaleEn: "Universal corporate English standard.", rationaleZh: "跨国英语商务沟通标准礼仪组合。"),
                DemoPkgSpec(tier: .warmProfessional, salutation: "Hi \(n),", opener: "Hope your week is going smoothly—appreciate your ongoing partnership.", closing: "Happy to jump on a quick call if anything would be helpful to walk through.", signOff: "Warm regards,", badge: "Warm Professional", glossEn: "Friendly, collaborative English register ideal for recurring partners.", glossZh: "您好……：祝本周顺利，感谢持续配合，欢迎随时通话。诚挚问候。", rationaleEn: "Approachable and confident without drifting into slang.", rationaleZh: "拉近协作距离而不失礼貌分寸。"),
            ]
        }

        return specs.map { spec in
            ComposeHonorificPackage(
                tier: spec.tier, salutation: spec.salutation, culturalOpener: spec.opener,
                closingLine: spec.closing, signOff: spec.signOff, honorificSystemBadge: spec.badge,
                bilingualBackTranslation: isZh ? spec.glossZh : spec.glossEn,
                culturalRationale: isZh ? spec.rationaleZh : spec.rationaleEn
            )
        }
    }

    private static func defaultPlaceholderName(for culture: ComposeEtiquetteCulture) -> String {
        switch culture {
        case .ja: "田中"
        case .ko: "김민준"
        case .de: "Dr. Müller"
        case .fr: "Mme Laurent"
        case .zhHans: "陈总"
        case .zhHant: "林總"
        case .es: "Sr. Mendoza"
        case .enUS, .enGB: "Ms. Vance"
        }
    }
}
