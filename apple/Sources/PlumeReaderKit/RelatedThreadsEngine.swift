import Foundation
import PlumeModels

/// Explainable match signal surfaced for a related conversation candidate.
public enum RelatedThreadReason: Hashable, Sendable, Equatable {
    case sharedReference(String)
    case sharedTopic([String])
    case sameDomain(String)
    case sameSender
}

/// Ranked related conversation item computed locally with zero network/LLM cost.
public struct RelatedThreadCandidate: Identifiable, Hashable, Sendable {
    public var id: String { message.id }
    public let message: MessageSummary
    public let score: Double
    public let strength: Double
    public let reasons: [RelatedThreadReason]

    public init(
        message: MessageSummary,
        score: Double,
        strength: Double,
        reasons: [RelatedThreadReason]
    ) {
        self.message = message
        self.score = score
        self.strength = min(1.0, max(0.0, strength))
        self.reasons = reasons
    }
}

/// Pure, deterministic, zero-Token local engine for discovering related email threads.
public enum RelatedThreadsEngine: Sendable {
    public static let defaultLimit: Int = 4
    public static let defaultMinScore: Double = 1.6

    private struct TokenProfile {
        let fieldWeights: [String: Double]
        let displayForms: [String: String]
        let firstPositions: [String: Int]
        let cjkRuns: [String]
        let referenceTokens: Set<String>
        let senderEmail: String
        let organizationDomain: String?
    }

    // MARK: - Public API

    /// Deduplicates `primary` and `secondary` message lists by `id`, preserving order.
    public static func mergeCandidates(
        primary: [MessageSummary],
        secondary: [MessageSummary]
    ) -> [MessageSummary] {
        var seen: Set<String> = []
        seen.reserveCapacity(primary.count + secondary.count)
        var merged: [MessageSummary] = []
        merged.reserveCapacity(primary.count + secondary.count)

        for item in primary where seen.insert(item.id).inserted {
            merged.append(item)
        }
        for item in secondary where seen.insert(item.id).inserted {
            merged.append(item)
        }
        return merged
    }

    /// Finds up to `limit` related conversations in `candidates` for `detail`,
    /// excluding the current message, same-thread siblings, and drafts,
    /// and keeping only the highest-scoring representative per candidate thread.
    public static func findRelated(
        to detail: MessageDetail,
        in candidates: [MessageSummary],
        limit: Int = defaultLimit,
        minScore: Double = defaultMinScore
    ) -> [RelatedThreadCandidate] {
        guard limit > 0 else { return [] }

        let currentId = detail.summary.id
        let currentThreadId = detail.summary.threadId
        let eligible = candidates.filter { candidate in
            guard candidate.id != currentId, !candidate.isDraft else { return false }
            if !currentThreadId.isEmpty, candidate.threadId == currentThreadId {
                return false
            }
            return true
        }
        guard !eligible.isEmpty else { return [] }

        let queryBody = buildQueryBody(for: detail)
        let queryProfile = buildProfile(
            subject: detail.summary.subject,
            body: queryBody,
            senderAddress: detail.summary.from.address
        )

        var candidateProfiles: [(MessageSummary, TokenProfile)] = []
        candidateProfiles.reserveCapacity(eligible.count)
        var docFreq: [String: Int] = [:]

        for term in queryProfile.fieldWeights.keys {
            docFreq[term, default: 0] += 1
        }
        for candidate in eligible {
            let profile = buildProfile(
                subject: candidate.subject,
                body: candidate.snippet,
                senderAddress: candidate.from.address
            )
            candidateProfiles.append((candidate, profile))
            for term in profile.fieldWeights.keys {
                docFreq[term, default: 0] += 1
            }
        }

        let totalDocs = Double(eligible.count + 1)
        var idfByTerm: [String: Double] = [:]
        idfByTerm.reserveCapacity(docFreq.count)
        for (term, df) in docFreq {
            idfByTerm[term] = 1.0 + log((totalDocs + 1.0) / Double(df + 1))
        }

        var bestByThread: [String: RelatedThreadCandidate] = [:]
        for (candidate, candProfile) in candidateProfiles {
            guard let scored = scoreCandidate(
                candidate: candidate,
                candProfile: candProfile,
                queryProfile: queryProfile,
                idfByTerm: idfByTerm,
                minScore: minScore
            ) else {
                continue
            }

            let threadKey = candidate.threadId.isEmpty ? candidate.id : candidate.threadId
            if let existing = bestByThread[threadKey] {
                if isHigherRanked(scored, than: existing) {
                    bestByThread[threadKey] = scored
                }
            } else {
                bestByThread[threadKey] = scored
            }
        }

        return Array(
            bestByThread.values
                .sorted { isHigherRanked($0, than: $1) }
                .prefix(limit)
        )
    }

    /// Generates a clean Search 2.0 query string from matched related threads or current message.
    public static func buildSearchQuery(
        for related: [RelatedThreadCandidate],
        detail: MessageDetail
    ) -> String {
        for item in related {
            for reason in item.reasons {
                if case .sharedReference(let token) = reason, !token.isEmpty {
                    return token.contains(" ") ? "\"\(token)\"" : token
                }
            }
        }

        var termScores: [String: Double] = [:]
        var orderedTerms: [String] = []
        for (idx, item) in related.enumerated() {
            let decay = 1.0 / Double(idx + 1)
            for reason in item.reasons {
                if case .sharedTopic(let terms) = reason {
                    for term in terms {
                        let clean = term.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !clean.isEmpty else { continue }
                        if termScores[clean] == nil {
                            orderedTerms.append(clean)
                        }
                        termScores[clean, default: 0] += decay * item.score
                    }
                }
            }
        }
        if !orderedTerms.isEmpty {
            let topTerms = orderedTerms
                .sorted { (termScores[$0] ?? 0) > (termScores[$1] ?? 0) }
                .prefix(2)
            return topTerms.joined(separator: " ")
        }

        for item in related {
            for reason in item.reasons {
                if case .sameDomain(let domain) = reason, !domain.isEmpty {
                    return "from:\(domain)"
                }
            }
        }

        if let orgDomain = SenderRelationshipEngine.extractOrganizationDomain(from: detail.summary.from.address) {
            return "from:\(orgDomain)"
        }

        let subjectTokens = extractSubjectFallbackTokens(detail.summary.subject)
        if !subjectTokens.isEmpty {
            return subjectTokens.prefix(2).joined(separator: " ")
        }

        let sender = SenderRelationshipEngine.normalizeEmail(detail.summary.from.address)
        return sender.isEmpty ? detail.summary.subject : "from:\(sender)"
    }

    // MARK: - Scoring

    private static func scoreCandidate(
        candidate: MessageSummary,
        candProfile: TokenProfile,
        queryProfile: TokenProfile,
        idfByTerm: [String: Double],
        minScore: Double
    ) -> RelatedThreadCandidate? {
        var score = 0.0
        var reasons: [RelatedThreadReason] = []

        // 1. Structured reference tokens (highest signal)
        let sharedRefs = queryProfile.referenceTokens
            .intersection(candProfile.referenceTokens)
            .sorted { refPriority($0) > refPriority($1) || ($0 < $1 && refPriority($0) == refPriority($1)) }

        let hasRefHit = !sharedRefs.isEmpty
        if hasRefHit {
            for (index, token) in sharedRefs.enumerated() {
                let baseWeight = referenceWeight(for: token)
                score += index == 0 ? baseWeight : min(2.0, baseWeight * 0.45)
            }
            for token in sharedRefs.prefix(2) {
                reasons.append(.sharedReference(token))
            }
        }

        // 2. Bilingual TF-IDF + weighted Jaccard topic similarity
        var intersectionWeight = 0.0
        var unionWeight = 0.0
        var sharedTermScores: [(stem: String, display: String, weight: Double, inBothSubjects: Bool, position: Int)] = []

        let allTerms = Set(queryProfile.fieldWeights.keys).union(candProfile.fieldWeights.keys)
        for term in allTerms {
            let idf = idfByTerm[term] ?? 1.0
            let qField = queryProfile.fieldWeights[term] ?? 0.0
            let cField = candProfile.fieldWeights[term] ?? 0.0
            let wQ = qField * idf
            let wC = cField * idf

            if wQ > 0 && wC > 0 {
                let sharedW = min(wQ, wC)
                intersectionWeight += sharedW
                unionWeight += max(wQ, wC)
                let display = candProfile.displayForms[term] ?? queryProfile.displayForms[term] ?? term
                sharedTermScores.append((
                    stem: term,
                    display: display,
                    weight: sharedW,
                    inBothSubjects: qField >= 2.0 && cField >= 2.0,
                    position: queryProfile.firstPositions[term] ?? Int.max
                ))
            } else {
                unionWeight += max(wQ, wC)
            }
        }

        let jaccard = unionWeight > 0 ? (intersectionWeight / unionWeight) : 0.0
        let topicScore = jaccard * 8.0 + min(2.2, intersectionWeight * 0.45)
        let hasSignificantTopic = !sharedTermScores.isEmpty && (
            topicScore >= 1.35
                || sharedTermScores.count >= 2
                || sharedTermScores.contains(where: \.inBothSubjects)
        )

        if !sharedTermScores.isEmpty {
            score += topicScore
        }

        if hasSignificantTopic {
            let topDisplays = selectTopicDisplayTerms(
                from: sharedTermScores,
                queryCjkRuns: queryProfile.cjkRuns,
                candCjkRuns: candProfile.cjkRuns
            )
            if !topDisplays.isEmpty {
                reasons.append(.sharedTopic(topDisplays))
            }
        }

        // 3. Corporate domain bonus (freemail strictly excluded)
        if let qDomain = queryProfile.organizationDomain,
           let cDomain = candProfile.organizationDomain,
           qDomain == cDomain {
            score += 1.75
            reasons.append(.sameDomain(qDomain))
        }

        // 4. Same sender synergy (only when topic or reference also hit)
        if !queryProfile.senderEmail.isEmpty,
           queryProfile.senderEmail == candProfile.senderEmail,
           (hasRefHit || hasSignificantTopic) {
            score += 0.75
            reasons.append(.sameSender)
        }

        guard score >= minScore, !reasons.isEmpty else { return nil }

        return RelatedThreadCandidate(
            message: candidate,
            score: score,
            strength: min(1.0, max(0.15, score / 6.0)),
            reasons: reasons
        )
    }

    private static let maxMergedCjkDisplayLength = 8
    private static let cjkBoundaryGlueChars: Set<Character> = [
        "和", "与", "及", "或", "在", "于", "把", "被", "而", "但", "且", "该", "此", "已",
    ]

    private static func trimCjkBoundaryGlue(_ phrase: String) -> String {
        var chars = Array(phrase)
        while chars.count > 2, let first = chars.first, cjkBoundaryGlueChars.contains(first) {
            chars.removeFirst()
        }
        while chars.count > 2, let last = chars.last, cjkBoundaryGlueChars.contains(last) {
            chars.removeLast()
        }
        return String(chars)
    }

    private static func selectTopicDisplayTerms(
        from scored: [(stem: String, display: String, weight: Double, inBothSubjects: Bool, position: Int)],
        queryCjkRuns: [String],
        candCjkRuns: [String]
    ) -> [String] {
        var scoreByCjkBigram: [String: (weight: Double, position: Int)] = [:]
        for entry in scored where isCjkBigram(entry.stem) {
            scoreByCjkBigram[entry.stem] = (weight: entry.weight, position: entry.position)
        }

        var mergedCandidates: [(display: String, weight: Double, position: Int, isMergedCjk: Bool)] = []
        var consumedBigrams: Set<String> = []
        var seenMergedPhrases: Set<String> = []

        if scoreByCjkBigram.count >= 2 {
            for run in queryCjkRuns {
                let chars = Array(run)
                guard chars.count >= 3 else { continue }
                var i = 0
                while i < chars.count - 1 {
                    let bigram = String([chars[i], chars[i + 1]])
                    guard scoreByCjkBigram[bigram] != nil else {
                        i += 1
                        continue
                    }
                    let start = i
                    var end = i + 1
                    var runBigrams: [String] = [bigram]
                    while end < chars.count - 1 {
                        let nextBigram = String([chars[end], chars[end + 1]])
                        guard scoreByCjkBigram[nextBigram] != nil else { break }
                        runBigrams.append(nextBigram)
                        end += 1
                    }
                    if runBigrams.count >= 2 {
                        let rawPhrase = String(chars[start...end])
                        if rawPhrase.count <= maxMergedCjkDisplayLength,
                           candCjkRuns.contains(where: { $0.contains(rawPhrase) }) {
                            consumedBigrams.formUnion(runBigrams)
                            let displayPhrase = trimCjkBoundaryGlue(rawPhrase)
                            if seenMergedPhrases.insert(displayPhrase).inserted {
                                let maxWeight = runBigrams.compactMap { scoreByCjkBigram[$0]?.weight }.max() ?? 0.0
                                let minPos = runBigrams.compactMap { scoreByCjkBigram[$0]?.position }.min() ?? Int.max
                                mergedCandidates.append((
                                    display: displayPhrase,
                                    weight: maxWeight,
                                    position: minPos,
                                    isMergedCjk: true
                                ))
                            }
                        }
                    }
                    i = end
                }
            }
        }

        for entry in scored where !consumedBigrams.contains(entry.stem) {
            mergedCandidates.append((
                display: entry.display,
                weight: entry.weight,
                position: entry.position,
                isMergedCjk: false
            ))
        }

        let sorted = mergedCandidates.sorted {
            if $0.weight != $1.weight { return $0.weight > $1.weight }
            if $0.isMergedCjk != $1.isMergedCjk { return $0.isMergedCjk }
            if $0.position != $1.position { return $0.position < $1.position }
            return $0.display < $1.display
        }

        var chosen: [String] = []
        for entry in sorted {
            let candidate = entry.display
            if isCjkBigram(candidate) {
                // Skip bigrams already covered by or bridging against an existing CJK topic term.
                if chosen.contains(where: { prev in
                    guard prev.unicodeScalars.allSatisfy(isCjkHanScalar),
                          let firstChar = candidate.first,
                          let lastChar = candidate.last else { return false }
                    if prev.count > 2 && prev.contains(candidate) { return true }
                    return prev.last == firstChar || prev.first == lastChar
                }) {
                    continue
                }
            }
            if !chosen.contains(candidate) {
                chosen.append(candidate)
            }
            if chosen.count >= 3 {
                break
            }
        }
        return chosen
    }

    private static func isHigherRanked(
        _ lhs: RelatedThreadCandidate,
        than rhs: RelatedThreadCandidate
    ) -> Bool {
        if lhs.score != rhs.score { return lhs.score > rhs.score }
        if lhs.message.dateTs != rhs.message.dateTs { return lhs.message.dateTs > rhs.message.dateTs }
        return lhs.message.id < rhs.message.id
    }

    // MARK: - Tokenization & Profile Construction

    private static func buildQueryBody(for detail: MessageDetail) -> String {
        let snippet = detail.summary.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
        let rawBody = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let bodyExcerpt: String = {
            guard !rawBody.isEmpty else { return "" }
            let lines = rawBody
                .components(separatedBy: .newlines)
                .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix(">") }
                .joined(separator: " ")
            return String(lines.prefix(600))
        }()
        if snippet.isEmpty { return bodyExcerpt }
        if bodyExcerpt.isEmpty { return snippet }
        return snippet + "\n" + bodyExcerpt
    }

    private static func buildProfile(
        subject: String,
        body: String,
        senderAddress: String
    ) -> TokenProfile {
        let cleanSubject = stripSubjectPrefixes(subject)
        let cleanBody = stripUrlsAndEmails(body)
        let combinedForRefs = cleanSubject + "\n" + cleanBody
        let refs = extractReferenceTokens(from: combinedForRefs)
        let proseSubject = stripReferenceTokens(from: cleanSubject)
        let proseBody = stripReferenceTokens(from: cleanBody)

        var weights: [String: Double] = [:]
        var displayForms: [String: String] = [:]
        var firstPositions: [String: Int] = [:]
        var cjkRuns: [String] = []
        var nextPos = 0

        let subjectExtracted = extractProseTokensAndCjkRuns(proseSubject)
        for token in subjectExtracted.tokens where !refs.contains(token.stem.uppercased()) {
            weights[token.stem] = 2.0
            displayForms[token.stem] = preferredDisplay(existing: displayForms[token.stem], candidate: token.display)
            if firstPositions[token.stem] == nil {
                firstPositions[token.stem] = nextPos
            }
            nextPos += 1
        }
        cjkRuns.append(contentsOf: subjectExtracted.cjkRuns)

        let bodyExtracted = extractProseTokensAndCjkRuns(proseBody)
        for token in bodyExtracted.tokens where !refs.contains(token.stem.uppercased()) {
            if weights[token.stem] == nil {
                weights[token.stem] = 1.0
            }
            displayForms[token.stem] = preferredDisplay(existing: displayForms[token.stem], candidate: token.display)
            if firstPositions[token.stem] == nil {
                firstPositions[token.stem] = nextPos
            }
            nextPos += 1
        }
        cjkRuns.append(contentsOf: bodyExtracted.cjkRuns)

        return TokenProfile(
            fieldWeights: weights,
            displayForms: displayForms,
            firstPositions: firstPositions,
            cjkRuns: cjkRuns,
            referenceTokens: refs,
            senderEmail: SenderRelationshipEngine.normalizeEmail(senderAddress),
            organizationDomain: SenderRelationshipEngine.extractOrganizationDomain(from: senderAddress)
        )
    }

    private static func preferredDisplay(existing: String?, candidate: String) -> String {
        guard let existing else { return candidate }
        if candidate.count < existing.count { return candidate }
        return existing
    }

    private static func extractSubjectFallbackTokens(_ subject: String) -> [String] {
        let clean = stripSubjectPrefixes(subject)
        return tokenizeProse(clean).map(\.display)
    }

    private static func stripSubjectPrefixes(_ subject: String) -> String {
        var result = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefixes = ["re:", "fwd:", "fw:", "回复:", "回复：", "转发:", "转发：", "答复:", "答复："]
        var changed = true
        while changed {
            changed = false
            let lower = result.lowercased()
            for prefix in prefixes where lower.hasPrefix(prefix) {
                result = String(result.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                changed = true
                break
            }
        }
        return result
    }

    private static let urlRegex = try? NSRegularExpression(pattern: "https?://\\S+", options: [.caseInsensitive])
    private static let mailtoRegex = try? NSRegularExpression(pattern: "mailto:\\S+", options: [.caseInsensitive])
    private static let emailRegex = try? NSRegularExpression(
        pattern: "[A-Za-z0-9._%+\\-]+@[A-Za-z0-9.\\-]+\\.[A-Za-z]{2,}",
        options: [.caseInsensitive]
    )

    private static func stripUrlsAndEmails(_ text: String) -> String {
        var cleaned = text
        for regex in [urlRegex, mailtoRegex, emailRegex].compactMap({ $0 }) {
            let range = NSRange(location: 0, length: (cleaned as NSString).length)
            cleaned = regex.stringByReplacingMatches(in: cleaned, range: range, withTemplate: " ")
        }
        return cleaned
    }

    private static func stripReferenceTokens(from text: String) -> String {
        guard !text.isEmpty else { return text }
        var cleaned = text
        if let hyphenRefRegex {
            let ns = cleaned as NSString
            let matches = hyphenRefRegex.matches(in: cleaned, range: NSRange(location: 0, length: ns.length))
            var mutable = cleaned as NSString
            for m in matches.reversed() {
                let raw = mutable.substring(with: m.range)
                if raw.contains(where: \.isNumber) {
                    mutable = mutable.replacingCharacters(in: m.range, with: " ") as NSString
                }
            }
            cleaned = mutable as String
        }
        if let codeRefRegex {
            let range = NSRange(location: 0, length: (cleaned as NSString).length)
            cleaned = codeRefRegex.stringByReplacingMatches(in: cleaned, range: range, withTemplate: " ")
        }
        return cleaned
    }

    // MARK: - Reference Extraction

    private static let hyphenRefRegex = try? NSRegularExpression(
        pattern: "\\b[A-Za-z]{1,8}(?:-[A-Za-z0-9]{1,8})+\\b",
        options: []
    )
    private static let hashRefRegex = try? NSRegularExpression(
        pattern: "(?:^|[\\s(\\[【「,])(#[0-9]{2,8})(?=$|[\\s)\\]】」.,:;!?])",
        options: []
    )
    private static let codeRefRegex = try? NSRegularExpression(
        pattern: "\\b(?:[Qq][1-4]|[A-Z]{2,8}[0-9]{1,16})\\b",
        options: []
    )

    private static func extractReferenceTokens(from text: String) -> Set<String> {
        guard !text.isEmpty else { return [] }
        let ns = text as NSString
        let fullRange = NSRange(location: 0, length: ns.length)
        var tokens: Set<String> = []

        if let hyphenRefRegex {
            for m in hyphenRefRegex.matches(in: text, range: fullRange) {
                let raw = ns.substring(with: m.range)
                if raw.contains(where: \.isNumber) {
                    tokens.insert(raw.uppercased())
                }
            }
        }
        if let hashRefRegex {
            for m in hashRefRegex.matches(in: text, range: fullRange) where m.numberOfRanges >= 2 {
                tokens.insert(ns.substring(with: m.range(at: 1)))
            }
        }
        if let codeRefRegex {
            for m in codeRefRegex.matches(in: text, range: fullRange) {
                let raw = ns.substring(with: m.range)
                tokens.insert(raw.uppercased())
            }
        }
        return tokens
    }

    private static func referenceWeight(for token: String) -> Double {
        if token.contains("-") || token.hasPrefix("#") {
            return 4.5
        }
        if token.count <= 2 && token.hasPrefix("Q") {
            return 2.4
        }
        return 3.2
    }

    private static func refPriority(_ token: String) -> Int {
        if token.contains("-") || token.hasPrefix("#") { return 3 }
        if token.count >= 4 { return 2 }
        return 1
    }

    // MARK: - Bilingual Word & Bigram Tokenization

    private struct ProseToken {
        let stem: String
        let display: String
    }

    private static func tokenizeProse(_ text: String) -> [ProseToken] {
        extractProseTokensAndCjkRuns(text).tokens
    }

    private static func extractProseTokensAndCjkRuns(_ text: String) -> (tokens: [ProseToken], cjkRuns: [String]) {
        guard !text.isEmpty else { return ([], []) }
        var out: [ProseToken] = []
        var cjkRuns: [String] = []
        var latinBuffer = ""
        var cjkBuffer: [Character] = []

        func flushLatin() {
            guard !latinBuffer.isEmpty else { return }
            defer { latinBuffer.removeAll(keepingCapacity: true) }
            let lower = latinBuffer.lowercased()
            guard lower.count >= 2, !lower.allSatisfy(\.isNumber) else { return }
            guard !englishStopwords.contains(lower) else { return }
            let stemmed = stemEnglish(lower)
            guard stemmed.count >= 2, !englishStopwords.contains(stemmed) else { return }
            let display = (latinBuffer == latinBuffer.uppercased() && latinBuffer.count <= 6)
                ? latinBuffer
                : stemmed
            out.append(ProseToken(stem: stemmed, display: display))
        }

        func flushCjk() {
            guard cjkBuffer.count >= 2 else {
                cjkBuffer.removeAll(keepingCapacity: true)
                return
            }
            defer { cjkBuffer.removeAll(keepingCapacity: true) }
            var currentRun: [Character] = []
            for i in 0..<(cjkBuffer.count - 1) {
                let c1 = cjkBuffer[i]
                let c2 = cjkBuffer[i + 1]
                guard !cjkParticleChars.contains(c1), !cjkParticleChars.contains(c2) else {
                    if currentRun.count >= 2 {
                        cjkRuns.append(String(currentRun))
                    }
                    currentRun.removeAll(keepingCapacity: true)
                    continue
                }
                if currentRun.isEmpty {
                    currentRun.append(c1)
                }
                currentRun.append(c2)
                let bigram = String([c1, c2])
                guard !chineseStopwordBigrams.contains(bigram) else { continue }
                out.append(ProseToken(stem: bigram, display: bigram))
            }
            if currentRun.count >= 2 {
                cjkRuns.append(String(currentRun))
            }
        }

        for scalar in text.unicodeScalars {
            if isCjkHanScalar(scalar) {
                flushLatin()
                cjkBuffer.append(Character(scalar))
            } else if isAsciiAlphanumeric(scalar) {
                flushCjk()
                latinBuffer.unicodeScalars.append(scalar)
            } else {
                flushLatin()
                flushCjk()
            }
        }
        flushLatin()
        flushCjk()
        return (out, cjkRuns)
    }

    private static func isCjkHanScalar(_ scalar: Unicode.Scalar) -> Bool {
        let v = scalar.value
        return (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v)
    }

    private static func isAsciiAlphanumeric(_ scalar: Unicode.Scalar) -> Bool {
        let v = scalar.value
        return (0x30...0x39).contains(v) || (0x41...0x5A).contains(v) || (0x61...0x7A).contains(v)
    }

    private static func isCjkBigram(_ text: String) -> Bool {
        text.count == 2 && text.unicodeScalars.allSatisfy(isCjkHanScalar)
    }

    private static func stemEnglish(_ word: String) -> String {
        if word.count > 4 && word.hasSuffix("ies") {
            return String(word.dropLast(3)) + "y"
        }
        if word.count > 5 && word.hasSuffix("sses") {
            return String(word.dropLast(2))
        }
        if word.count > 4 && (word.hasSuffix("ches") || word.hasSuffix("shes") || word.hasSuffix("xes") || word.hasSuffix("zes")) {
            return String(word.dropLast(2))
        }
        if word.count > 3 && word.hasSuffix("s")
            && !word.hasSuffix("ss")
            && !word.hasSuffix("us")
            && !word.hasSuffix("is")
            && !word.hasSuffix("as")
            && !word.hasSuffix("os") {
            return String(word.dropLast())
        }
        return word
    }

    private static let englishStopwords: Set<String> = [
        "the", "and", "for", "with", "from", "that", "this", "your", "you", "are",
        "was", "were", "will", "have", "has", "had", "can", "could", "would", "should",
        "please", "thanks", "thank", "regards", "best", "hello", "dear", "hi", "hey",
        "fwd", "fw", "re", "into", "about", "more", "just", "been", "not", "but",
        "all", "any", "our", "out", "use", "using", "via", "per", "new", "see",
        "get", "let", "also", "may", "need", "here", "there", "when", "what", "which",
        "who", "how", "why", "their", "them", "they", "she", "him", "his", "her",
        "its", "mail", "email", "message", "thread", "sent", "received", "reply",
        "forward", "unsubscribe", "click", "view", "link", "team", "sincerely",
        "cheers", "kind", "soon", "today", "tomorrow", "know", "attached", "update",
        "monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday",
        "to", "of", "in", "on", "at", "by", "is", "it", "as", "or", "an", "be", "we",
        "he", "my", "so", "do", "if", "no", "up",
    ]

    private static let cjkParticleChars: Set<Character> = [
        "的", "了", "着", "过", "吗", "呢", "吧", "啊", "呀", "哦",
    ]

    private static let chineseStopwordBigrams: Set<String> = [
        "回复", "转发", "答复", "您好", "你好", "谢谢", "感谢", "请查", "查收",
        "祝好", "顺祝", "商祺", "附件", "邮件", "通知", "我们", "你们", "他们",
        "可以", "是否", "如果", "以及", "关于", "一个", "这个", "那个", "已经",
        "正在", "需要", "希望", "方便", "的话", "一下", "这里", "相关", "进行",
        "通过", "因为", "所以", "但是", "虽然", "或者", "而且", "非常", "十分",
        "尊敬", "敬请", "以下", "如下", "以上", "目前", "现在", "今天", "明天",
        "昨天", "上午", "下午", "晚上", "时间", "地点", "确认", "点击", "查看",
        "处理", "问题", "情况", "支持", "大家", "收到", "发送", "联系", "请您",
        "您的", "我的", "他的", "她的", "它们", "没有", "不是", "就是", "还是",
        "只是", "并且", "同时", "另外", "此外",
    ]
}
