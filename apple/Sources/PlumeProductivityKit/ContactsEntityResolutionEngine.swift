import Foundation
import PlumeModels

/// Deterministic cross-script transliteration matcher, candidate cluster scanner,
/// AI entity-resolution prompt/parser, and reversible safe-merge executor.
public enum ContactsEntityResolutionEngine: Sendable {
    private static let publicWebmailDomains: Set<String> = [
        "gmail.com", "googlemail.com", "outlook.com", "hotmail.com", "live.com",
        "icloud.com", "me.com", "mac.com", "yahoo.com", "qq.com", "163.com",
        "126.com", "foxmail.com", "proton.me", "protonmail.com", "aol.com"
    ]

    // Supplementary Kanji / Hangul / Cantonese-aware token equivalents for scripts
    // where ICU `.toLatin` yields Mandarin Pinyin or unspaced Hangul.
    private static let crossScriptLexicon: [String: [String]] = [
        "田中": ["tanaka"], "太郎": ["taro", "tarou"], "佐藤": ["sato", "satou"],
        "鈴木": ["suzuki"], "高橋": ["takahashi"], "山本": ["yamamoto"],
        "渡辺": ["watanabe"], "小林": ["kobayashi"], "加藤": ["kato", "katou"],
        "伊藤": ["ito", "itou"], "山田": ["yamada"],
        "김": ["kim", "gim"], "민수": ["minsoo", "minsu"], "박": ["park", "bak"],
        "이": ["lee", "yi", "li"], "최": ["choi", "choe"], "정": ["jung", "jeong"],
        "陈": ["chen", "tan", "chan"], "張": ["zhang", "cheung", "chang"],
        "张": ["zhang", "cheung", "chang"], "黄": ["huang", "wong", "ng"],
        "周": ["zhou", "chow"], "吴": ["wu", "ng", "goh"], "李": ["li", "lee"],
        "王": ["wang", "wong"], "林": ["lin", "lim", "lam"]
    ]

    // MARK: - Normalization & Transliteration

    public static func transliterateToAsciiTokens(_ name: String) -> [String] {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        // Expand German umlauts & sharp-s before Foundation Latin transliteration & diacritic stripping.
        let umlautExpanded = trimmed
            .replacingOccurrences(of: "ä", with: "ae").replacingOccurrences(of: "Ä", with: "ae")
            .replacingOccurrences(of: "ö", with: "oe").replacingOccurrences(of: "Ö", with: "oe")
            .replacingOccurrences(of: "ü", with: "ue").replacingOccurrences(of: "Ü", with: "ue")
            .replacingOccurrences(of: "ß", with: "ss")

        let latinized = umlautExpanded.applyingTransform(.toLatin, reverse: false) ?? umlautExpanded
        let stripped = latinized.applyingTransform(.stripDiacritics, reverse: false) ?? latinized
        return stripped
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    private static func simpleFoldedTokens(_ name: String) -> [String] {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let latinized = trimmed.applyingTransform(.toLatin, reverse: false) ?? trimmed
        let stripped = latinized.applyingTransform(.stripDiacritics, reverse: false) ?? latinized
        return stripped
            .lowercased()
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }
    }

    private static func expandedTokenVariants(for name: String) -> Set<String> {
        var result = Set(transliterateToAsciiTokens(name))
        result.formUnion(simpleFoldedTokens(name))
        for (fragment, equivalents) in crossScriptLexicon where name.contains(fragment) {
            result.formUnion(equivalents)
        }
        return result
    }

    public static func plusAliasBaseEmail(_ email: String) -> String {
        let norm = ContactsDirectoryBuilder.normalizeEmail(email)
        guard let atIdx = norm.lastIndex(of: "@") else { return norm }
        let local = String(norm[..<atIdx])
        let domain = String(norm[norm.index(after: atIdx)...])
        let baseLocal = local.split(separator: "+", maxSplits: 1).first.map(String.init) ?? local
        let normalizedDomain = (domain == "googlemail.com") ? "gmail.com" : domain
        return "\(baseLocal)@\(normalizedDomain)"
    }

    public static func domainSiblingRoot(_ domain: String) -> String {
        var host = domain.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let multiSuffixes = [".co.jp", ".co.uk", ".com.cn", ".com.hk", ".com.tw", ".co.kr", ".com.sg", ".com.au"]
        for suffix in multiSuffixes where host.hasSuffix(suffix) {
            host = String(host.dropLast(suffix.count))
            break
        }
        if host.contains(".") {
            let parts = host.split(separator: ".")
            if parts.count >= 2 { host = parts.dropLast().joined(separator: ".") }
        }
        let branchSuffixes = ["-global", "-corp", "-hq", "-eu", "-us", "-apac", "-jp", "-cn", "-uk", "-intl"]
        for suffix in branchSuffixes where host.hasSuffix(suffix) {
            host = String(host.dropLast(suffix.count))
            break
        }
        return host
    }

    private static func localPartTokens(_ email: String) -> [String] {
        let base = plusAliasBaseEmail(email)
        let local = base.split(separator: "@", maxSplits: 1).first.map(String.init) ?? base
        return local
            .components(separatedBy: CharacterSet.alphanumerics.inverted)
            .map { $0.lowercased() }
            .filter { !$0.isEmpty }
    }

    private static func containsNonAsciiScript(_ text: String) -> Bool {
        text.unicodeScalars.contains { !$0.isASCII }
    }

    private static func containsDiacritic(_ text: String) -> Bool {
        text.unicodeScalars.contains { scalar in
            let s = String(scalar)
            return s.folding(options: .diacriticInsensitive, locale: nil) != s
        }
    }

    // MARK: - Candidate Cluster Detection

    public static func detectCandidateClusters(
        records: [DirectoryContactRecord],
        excludedPairs: Set<String>,
        isDemoMode: Bool
    ) -> [ContactDuplicateCluster] {
        let candidates = records.map { ContactCandidateRecord(from: $0) }.sorted { $0.email < $1.email }
        let n = candidates.count
        var parent = Array(0..<n)

        func find(_ x: Int) -> Int {
            var cur = x
            while parent[cur] != cur {
                parent[cur] = parent[parent[cur]]
                cur = parent[cur]
            }
            return cur
        }

        func unite(_ a: Int, _ b: Int) {
            let ra = find(a)
            let rb = find(b)
            if ra != rb { parent[rb] = ra }
        }

        var edgeSignals: [String: Set<ContactMatchSignalKind>] = [:]
        var edgeScores: [String: Int] = [:]

        if n >= 2 {
            for i in 0..<(n - 1) {
                for j in (i + 1)..<n {
                    let pairKey = ContactsEntityExclusionStore.pairKey(candidates[i].email, candidates[j].email)
                    guard !excludedPairs.contains(pairKey), let match = evaluatePair(candidates[i], candidates[j]) else {
                        continue
                    }
                    unite(i, j)
                    edgeSignals[pairKey] = match.signals
                    edgeScores[pairKey] = match.confidence
                }
            }
        }

        var groupedIndices: [Int: [Int]] = [:]
        for idx in 0..<n { groupedIndices[find(idx), default: []].append(idx) }

        var clusters: [ContactDuplicateCluster] = []
        for (_, indices) in groupedIndices where indices.count >= 2 {
            let members = indices.map { candidates[$0] }.sorted { $0.email < $1.email }
            let pairKeys = ContactsEntityExclusionStore.pairKeys(for: members.map(\.email))
            if !pairKeys.isEmpty && pairKeys.allSatisfy({ excludedPairs.contains($0) }) { continue }

            var combinedSignals = Set<ContactMatchSignalKind>()
            var bestConfidence = 60
            for key in pairKeys {
                if let sigs = edgeSignals[key] { combinedSignals.formUnion(sigs) }
                if let score = edgeScores[key] { bestConfidence = max(bestConfidence, score) }
            }

            let orderedSignals = ContactMatchSignalKind.allCases.filter { combinedSignals.contains($0) }
            clusters.append(
                ContactDuplicateCluster(
                    members: members,
                    signals: orderedSignals,
                    initialConfidence: bestConfidence,
                    isDemoSample: false,
                    sharedScriptHint: inferScriptHint(members: members, signals: orderedSignals)
                )
            )
        }

        if isDemoMode && clusters.count < 2 {
            let existingIds = Set(clusters.map(\.id))
            for demoCluster in demoSeedClusters(excludedPairs: excludedPairs) where !existingIds.contains(demoCluster.id) {
                clusters.append(demoCluster)
            }
        }

        return clusters.sorted { lhs, rhs in
            if lhs.hasHomonymRisk != rhs.hasHomonymRisk { return !lhs.hasHomonymRisk && rhs.hasHomonymRisk }
            if lhs.initialConfidence != rhs.initialConfidence { return lhs.initialConfidence > rhs.initialConfidence }
            return lhs.id < rhs.id
        }
    }

    private struct PairMatch {
        let signals: Set<ContactMatchSignalKind>
        let confidence: Int
    }

    private static func evaluatePair(_ lhs: ContactCandidateRecord, _ rhs: ContactCandidateRecord) -> PairMatch? {
        var signals = Set<ContactMatchSignalKind>()
        var score = 0

        let isPlusAlias = (plusAliasBaseEmail(lhs.email) == plusAliasBaseEmail(rhs.email)) && (lhs.email != rhs.email)
        if isPlusAlias {
            signals.insert(.plusAliasVariant)
            score = max(score, 96)
        }

        let domLhs = lhs.domain
        let domRhs = rhs.domain
        let sameDomain = !domLhs.isEmpty && domLhs == domRhs
        let rootLhs = domainSiblingRoot(domLhs)
        let rootRhs = domainSiblingRoot(domRhs)
        let siblingCorporateDomain = !publicWebmailDomains.contains(domLhs)
            && !publicWebmailDomains.contains(domRhs)
            && !rootLhs.isEmpty && rootLhs == rootRhs

        if sameDomain || siblingCorporateDomain {
            signals.insert(.domainSiblingOverlap)
        }

        let tokensLhs = expandedTokenVariants(for: lhs.displayName)
        let tokensRhs = expandedTokenVariants(for: rhs.displayName)
        let sharedNameTokens = tokensLhs.intersection(tokensRhs)
        let orderedLhs = transliterateToAsciiTokens(lhs.displayName)
        let orderedRhs = transliterateToAsciiTokens(rhs.displayName)
        let hasNameSetMatch = !tokensLhs.isEmpty && !tokensRhs.isEmpty
            && sharedNameTokens.count >= min(2, min(orderedLhs.count, orderedRhs.count))
            && !sharedNameTokens.isEmpty

        let crossScript = containsNonAsciiScript(lhs.displayName) != containsNonAsciiScript(rhs.displayName)
        if crossScript && hasNameSetMatch {
            signals.insert(.transliterationMatch)
            score = max(score, (siblingCorporateDomain || sameDomain) ? 93 : 78)
        }

        let orderFlipped = !orderedLhs.isEmpty && orderedLhs != orderedRhs && Set(orderedLhs) == Set(orderedRhs)
        let hasDiacriticDiff = containsDiacritic(lhs.displayName) || containsDiacritic(rhs.displayName)
        if (hasDiacriticDiff || orderFlipped) && hasNameSetMatch {
            signals.insert(.diacriticOrOrderFlip)
            score = max(score, (sameDomain || siblingCorporateDomain || isPlusAlias) ? 94 : 76)
        }

        let localLhs = localPartTokens(lhs.email)
        let localRhs = localPartTokens(rhs.email)
        let localOverlap = Set(localLhs).intersection(Set(localRhs))
        let localMatchesOtherName = !Set(localLhs).intersection(tokensRhs).isEmpty
            || !Set(localRhs).intersection(tokensLhs).isEmpty

        if !hasNameSetMatch && (sameDomain || siblingCorporateDomain) && !localOverlap.isEmpty && localMatchesOtherName {
            if crossScript { signals.insert(.transliterationMatch) }
            score = max(score, 84)
        }

        if hasNameSetMatch && !isPlusAlias {
            let deptConflict: Bool = {
                guard let d1 = lhs.departmentHint, let d2 = rhs.departmentHint else { return false }
                return d1.caseInsensitiveCompare(d2) != .orderedSame
            }()
            let unrelatedDomains = !sameDomain && !siblingCorporateDomain
            if deptConflict || (unrelatedDomains && !crossScript && orderedLhs.count <= 2) {
                signals.insert(.homonymRisk)
                score = max(score, 82)
            }
        }

        guard !signals.isEmpty, score >= 72 else { return nil }
        return PairMatch(signals: signals, confidence: score)
    }

    private static func inferScriptHint(members: [ContactCandidateRecord], signals: [ContactMatchSignalKind]) -> String {
        if signals.contains(.homonymRisk) { return "Homonym Trap" }
        if signals.contains(.plusAliasVariant) { return "Umlaut + +Alias" }
        if signals.contains(.transliterationMatch) {
            let joined = members.map(\.displayName).joined(separator: " ")
            if joined.unicodeScalars.contains(where: { (0x3040...0x30FF).contains($0.value) })
                || joined.contains("田中") || joined.contains("佐藤") {
                return "Kanji ↔ Romaji"
            }
            if joined.unicodeScalars.contains(where: { (0xAC00...0xD7AF).contains($0.value) }) {
                return "Hangul ↔ Latin"
            }
            return "Hanzi ↔ Pinyin"
        }
        if signals.contains(.diacriticOrOrderFlip) { return "Diacritic / Name Order" }
        return "Sibling Domain"
    }

    // MARK: - Demo Seed Clusters

    public static func demoSeedClusters(excludedPairs: Set<String> = []) -> [ContactDuplicateCluster] {
        let now = Int64(Date().timeIntervalSince1970)
        let raw: [ContactDuplicateCluster] = [
            ContactDuplicateCluster(
                members: [
                    ContactCandidateRecord(email: "wei.zhang@acme-optics.com", displayName: "张伟", interactionCount: 28, lastUsedTs: now - 1_200, isVip: true, isPinned: true, source: .pinned),
                    ContactCandidateRecord(email: "wzhang@acme-global.com", displayName: "Wei Zhang", interactionCount: 11, lastUsedTs: now - 18_400, isVip: false, isPinned: false, source: .mailbox),
                ],
                signals: [.transliterationMatch, .domainSiblingOverlap],
                initialConfidence: 96, isDemoSample: true, sharedScriptHint: "Hanzi ↔ Pinyin"
            ),
            ContactDuplicateCluster(
                members: [
                    ContactCandidateRecord(email: "t.tanaka@kuroda-precision.jp", displayName: "田中太郎", interactionCount: 19, lastUsedTs: now - 4_600, isVip: false, isPinned: true, source: .pinned),
                    ContactCandidateRecord(email: "tanaka.taro@kuroda-eu.de", displayName: "Taro Tanaka", interactionCount: 4, lastUsedTs: now - 92_000, isVip: false, isPinned: false, source: .sent),
                ],
                signals: [.transliterationMatch, .domainSiblingOverlap],
                initialConfidence: 79, isDemoSample: true, sharedScriptHint: "Kanji ↔ Romaji"
            ),
            ContactDuplicateCluster(
                members: [
                    ContactCandidateRecord(email: "h.muller@berlin-werk.de", displayName: "Müller, Hans", interactionCount: 15, lastUsedTs: now - 7_200, isVip: false, isPinned: false, source: .sent),
                    ContactCandidateRecord(email: "hans.mueller+invoices@berlin-werk.de", displayName: "Hans Mueller", interactionCount: 6, lastUsedTs: now - 41_000, isVip: false, isPinned: false, source: .mailbox),
                ],
                signals: [.plusAliasVariant, .diacriticOrOrderFlip, .domainSiblingOverlap],
                initialConfidence: 97, isDemoSample: true, sharedScriptHint: "Umlaut + +Alias"
            ),
            ContactDuplicateCluster(
                members: [
                    ContactCandidateRecord(email: "wei.zhang@northstar-finance.com", displayName: "Wei Zhang", interactionCount: 22, lastUsedTs: now - 3_100, isVip: true, isPinned: false, source: .mailbox, departmentHint: "Finance · Treasury"),
                    ContactCandidateRecord(email: "w.zhang@veritas-legal.org", displayName: "Wei Zhang", interactionCount: 9, lastUsedTs: now - 54_000, isVip: false, isPinned: false, source: .mailbox, departmentHint: "Legal · IP Counsel"),
                ],
                signals: [.homonymRisk],
                initialConfidence: 91, isDemoSample: true, sharedScriptHint: "Homonym Trap"
            ),
        ]

        return raw.filter { cluster in
            let keys = cluster.pairKeys
            return keys.isEmpty || !keys.allSatisfy { excludedPairs.contains($0) }
        }
    }

    // MARK: - AI Prompt Builder & Tolerant JSON Parser

    public static func buildPrompt(
        clusters: [ContactDuplicateCluster],
        outputLanguage: TranslationTargetLanguage
    ) -> (system: String, prompt: String) {
        let system = """
        You are Plume Mail's Contact Entity Resolution Auditor.
        Analyze candidate duplicate contact clusters across CJK/Latin transliterations, diacritics, +alias variants, and homonym risks.
        STRICT RULES:
        1. Only use the exact cluster_id and email addresses provided in the input. Never invent emails or clusters.
        2. Flag distinct organizations or conflicting departments with common names as verdict="distinct_homonym" so two different people are never merged.
        3. Use verdict="confirmed_same_person" only when transliteration + domain/alias evidence strongly confirms one person.
        4. Use verdict="likely_alias_or_move" when regional/entity migration needs a polite verification email, and include a concise bilingual verification_note_draft.
        5. Write all rationale text in \(outputLanguage.nativeName) (\(outputLanguage.aiLanguageCode)).
        Return ONLY valid JSON: {"assessments":[{"cluster_id":"...","verdict":"confirmed_same_person|likely_alias_or_move|distinct_homonym","confidence_percent":0-100,"rationale":"...","canonical_display_name":"...","recommended_primary_email":"...","preserved_alias_emails":["..."],"should_inherit_vip":true|false,"verification_note_draft":"optional"}]}
        """

        let clusterDescriptions = clusters.map { cluster -> String in
            let memberLines = cluster.members.map { m in
                let dept = m.departmentHint.map { " | dept=\($0)" } ?? ""
                return "  - email=\(m.email) | name=\"\(m.displayName)\" | interactions=\(m.interactionCount) | vip=\(m.isVip) | pinned=\(m.isPinned)\(dept)"
            }.joined(separator: "\n")
            let sigs = cluster.signals.map(\.rawValue).joined(separator: ", ")
            return "cluster_id=\(cluster.id) | script=\(cluster.sharedScriptHint) | signals=[\(sigs)]\n\(memberLines)"
        }.joined(separator: "\n\n")

        let prompt = """
        Target explanation language: \(outputLanguage.nativeName) (\(outputLanguage.aiLanguageCode))
        Evaluate the following \(clusters.count) candidate contact cluster(s):

        \(clusterDescriptions)
        """
        return (system: system, prompt: prompt)
    }

    private struct AiAssessmentPayload: Decodable {
        let assessments: [AiAssessmentItem]
    }

    private struct AiAssessmentItem: Decodable {
        let clusterId: String
        let verdict: String
        let confidencePercent: Int?
        let rationale: String?
        let canonicalDisplayName: String?
        let recommendedPrimaryEmail: String?
        let preservedAliasEmails: [String]?
        let shouldInheritVip: Bool?
        let verificationNoteDraft: String?

        enum CodingKeys: String, CodingKey {
            case clusterId = "cluster_id", verdict, rationale
            case confidencePercent = "confidence_percent"
            case canonicalDisplayName = "canonical_display_name"
            case recommendedPrimaryEmail = "recommended_primary_email"
            case preservedAliasEmails = "preserved_alias_emails"
            case shouldInheritVip = "should_inherit_vip"
            case verificationNoteDraft = "verification_note_draft"
        }
    }

    public static func parseResponse(
        _ raw: String,
        clusters: [ContactDuplicateCluster],
        outputLanguage: TranslationTargetLanguage,
        usedAi: Bool,
        modelName: String?,
        latencyMs: Int?
    ) -> ContactsEntityResolutionReport? {
        guard let jsonData = extractJsonData(from: raw) else { return nil }
        let decoder = JSONDecoder()

        let items: [AiAssessmentItem]
        if let wrapped = try? decoder.decode(AiAssessmentPayload.self, from: jsonData) {
            items = wrapped.assessments
        } else if let directArray = try? decoder.decode([AiAssessmentItem].self, from: jsonData) {
            items = directArray
        } else {
            return nil
        }

        let baseline = buildDeterministicAssessment(clusters: clusters, outputLanguage: outputLanguage)
        var resolved = baseline.assessmentsByClusterId
        let clustersById = Dictionary(uniqueKeysWithValues: clusters.map { ($0.id, $0) })

        for item in items {
            guard let cluster = clustersById[item.clusterId] else { continue }
            let memberEmails = Set(cluster.members.map(\.email))
            let fallback = resolved[cluster.id]

            let parsedVerdict = ContactEntityVerdict(rawValue: item.verdict) ?? fallback?.verdict ?? .likelyAliasOrMove
            let safeVerdict: ContactEntityVerdict = (cluster.hasHomonymRisk && parsedVerdict == .confirmedSamePerson)
                ? .distinctHomonym : parsedVerdict

            let rawPrimary = item.recommendedPrimaryEmail.map(ContactsDirectoryBuilder.normalizeEmail) ?? ""
            let primaryEmail = memberEmails.contains(rawPrimary) ? rawPrimary : (fallback?.recommendedPrimaryEmail ?? cluster.defaultPrimaryEmail)

            let aliases = (item.preservedAliasEmails ?? [])
                .map(ContactsDirectoryBuilder.normalizeEmail)
                .filter { memberEmails.contains($0) && $0 != primaryEmail }
            let finalAliases = aliases.isEmpty ? cluster.members.map(\.email).filter { $0 != primaryEmail } : aliases

            let canonicalName = (item.canonicalDisplayName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
                $0.isEmpty ? nil : $0
            } ?? fallback?.canonicalDisplayName ?? recommendedCanonicalName(for: cluster)

            let rationale = (item.rationale?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap {
                $0.isEmpty ? nil : $0
            } ?? fallback?.rationale ?? ""

            let noteDraft = (safeVerdict == .likelyAliasOrMove)
                ? (item.verificationNoteDraft ?? fallback?.verificationNoteDraft)
                : nil

            resolved[cluster.id] = ContactClusterAiAssessment(
                clusterId: cluster.id,
                verdict: safeVerdict,
                confidencePercent: item.confidencePercent ?? fallback?.confidencePercent ?? cluster.initialConfidence,
                rationale: rationale,
                canonicalDisplayName: canonicalName,
                recommendedPrimaryEmail: primaryEmail,
                preservedAliasEmails: finalAliases,
                shouldInheritVip: item.shouldInheritVip ?? cluster.members.contains(where: \.isVip),
                verificationNoteDraft: noteDraft
            )
        }

        return ContactsEntityResolutionReport(
            clusters: clusters,
            assessmentsByClusterId: resolved,
            outputLanguage: outputLanguage,
            usedAi: usedAi,
            modelName: modelName,
            latencyMs: latencyMs
        )
    }

    private static func extractJsonData(from raw: String) -> Data? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let filtered = text.components(separatedBy: "\n").filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("```") }
            text = filtered.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let startObj = text.firstIndex(of: "{"), let endObj = text.lastIndex(of: "}"), startObj <= endObj {
            return String(text[startObj...endObj]).data(using: .utf8)
        }
        if let startArr = text.firstIndex(of: "["), let endArr = text.lastIndex(of: "]"), startArr <= endArr {
            return String(text[startArr...endArr]).data(using: .utf8)
        }
        return text.data(using: .utf8)
    }

    // MARK: - Deterministic Offline Evaluator

    public static func buildDeterministicAssessment(
        clusters: [ContactDuplicateCluster],
        outputLanguage: TranslationTargetLanguage
    ) -> ContactsEntityResolutionReport {
        var assessments: [String: ContactClusterAiAssessment] = [:]
        for cluster in clusters {
            let verdict = resolveDeterministicVerdict(for: cluster)
            let primary = cluster.defaultPrimaryEmail
            let aliases = cluster.members.map(\.email).filter { $0 != primary }
            let canonical = recommendedCanonicalName(for: cluster)
            let draftNote: String? = (verdict == .likelyAliasOrMove)
                ? buildVerificationDraft(cluster: cluster, canonicalName: canonical, primaryEmail: primary, outputLanguage: outputLanguage).body
                : nil

            assessments[cluster.id] = ContactClusterAiAssessment(
                clusterId: cluster.id,
                verdict: verdict,
                confidencePercent: cluster.initialConfidence,
                rationale: deterministicRationale(for: cluster, verdict: verdict, outputLanguage: outputLanguage),
                canonicalDisplayName: canonical,
                recommendedPrimaryEmail: primary,
                preservedAliasEmails: aliases,
                shouldInheritVip: cluster.members.contains(where: \.isVip),
                verificationNoteDraft: draftNote
            )
        }

        return ContactsEntityResolutionReport(
            clusters: clusters,
            assessmentsByClusterId: assessments,
            outputLanguage: outputLanguage,
            usedAi: false
        )
    }

    private static func resolveDeterministicVerdict(for cluster: ContactDuplicateCluster) -> ContactEntityVerdict {
        if cluster.hasHomonymRisk { return .distinctHomonym }
        if cluster.signals.contains(.plusAliasVariant) { return .confirmedSamePerson }
        if cluster.initialConfidence >= 86 && cluster.signals.contains(.domainSiblingOverlap) { return .confirmedSamePerson }
        return .likelyAliasOrMove
    }

    public static func recommendedCanonicalName(for cluster: ContactDuplicateCluster) -> String {
        let nonEmptyNames = cluster.members.map(\.displayName).filter { !$0.isEmpty }
        guard !nonEmptyNames.isEmpty else { return cluster.defaultPrimaryEmail }

        let latinNames = nonEmptyNames.filter { !containsNonAsciiScript($0) }
        let nonAsciiNames = nonEmptyNames.filter { containsNonAsciiScript($0) }

        if let latin = latinNames.first, let native = nonAsciiNames.first {
            let cleanLatin = normalizeOrderName(latin)
            if cleanLatin.caseInsensitiveCompare(native) != .orderedSame {
                return "\(cleanLatin) (\(native))"
            }
        }
        if let preferred = nonEmptyNames.max(by: { lhs, rhs in
            let lhsScore = (containsDiacritic(lhs) ? 3 : 0) + (lhs.contains(",") ? -2 : 2) + lhs.count
            let rhsScore = (containsDiacritic(rhs) ? 3 : 0) + (rhs.contains(",") ? -2 : 2) + rhs.count
            return lhsScore < rhsScore
        }) {
            return normalizeOrderName(preferred)
        }
        return nonEmptyNames[0]
    }

    private static func normalizeOrderName(_ raw: String) -> String {
        let parts = raw.split(separator: ",", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        if parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty {
            return "\(parts[1]) \(parts[0])"
        }
        return raw.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func deterministicRationale(
        for cluster: ContactDuplicateCluster,
        verdict: ContactEntityVerdict,
        outputLanguage: TranslationTargetLanguage
    ) -> String {
        let isZh = (outputLanguage == .zhHans)
        let names = cluster.members.map(\.effectiveTitle).joined(separator: " ↔ ")
        let domains = Array(Set(cluster.members.map(\.domain))).sorted().joined(separator: " / ")

        switch verdict {
        case .confirmedSamePerson:
            if cluster.signals.contains(.plusAliasVariant) {
                return isZh
                    ? "邮箱仅存在 +别名与德语变音/姓名序差异（\(names)），同属 \(domains)，可安全合并为主联系人并保留标准姓名。"
                    : "Records match via +alias folding and diacritic/name-order equivalence (\(names)) on \(domains). Safe to consolidate."
            }
            return isZh
                ? "跨语种音译高度吻合（\(names)），且同属关联企业域名（\(domains)），确认为同一联系人，合并后将保留双语姓名与 VIP 优先级。"
                : "Transliteration aligns cleanly across scripts (\(names)) on sibling corporate domains (\(domains)). Safe to merge while preserving bilingual display name."
        case .likelyAliasOrMove:
            return isZh
                ? "姓名音译一致（\(names)），但邮箱跨越不同区域或分部域名（\(domains)）。建议合并前发送一封礼貌的双语邮箱确认函核对常用收件地址。"
                : "Name transliteration matches (\(names)), but addresses span different regional domains (\(domains)). Send a quick verification note before consolidating."
        case .distinctHomonym:
            let depts = cluster.members.compactMap(\.departmentHint).joined(separator: " vs ")
            let detail = depts.isEmpty ? domains : depts
            return isZh
                ? "同名风险预警：虽同名为 \(cluster.members.first?.displayName ?? "")，但分属不同业务/机构（\(detail)），极可能为同名不同人，禁止直接合并。"
                : "Homonym risk detected: although both entries share the name \(cluster.members.first?.displayName ?? ""), signals point to distinct organizations/departments (\(detail)). Do not merge."
        }
    }

    public static func buildVerificationDraft(
        cluster: ContactDuplicateCluster,
        canonicalName: String,
        primaryEmail: String,
        outputLanguage: TranslationTargetLanguage
    ) -> (subject: String, body: String) {
        let secondaryEmails = cluster.members.map(\.email).filter { $0 != primaryEmail }.joined(separator: ", ")
        if outputLanguage == .zhHans {
            let subject = "确认常用联系邮箱 / Preferred Email Confirmation (\(canonicalName))"
            let body = """
            \(canonicalName) 您好：

            整理通讯录时注意到您名下有多个联系邮箱（主邮箱：\(primaryEmail)，以及 \(secondaryEmails)）。为确保后续重要邮件准确送达，想与您确认今后优先使用哪一个邮箱地址即可。

            ---
            Hi \(canonicalName),

            I noticed both \(primaryEmail) and \(secondaryEmails) in my contacts. Could you confirm which address you prefer for future correspondence?

            Best regards
            """
            return (subject, body)
        }
        let subject = "Quick confirmation: preferred email address (\(canonicalName))"
        let body = """
        Hi \(canonicalName),

        While updating my address book, I noticed both \(primaryEmail) and \(secondaryEmails) under your name. Could you kindly confirm which email address you prefer I use going forward?

        Thank you!
        """
        return (subject, body)
    }

    // MARK: - Safe Merge & Reversible Undo Executor

    public static func executeSafeMerge(
        cluster: ContactDuplicateCluster,
        canonicalName: String,
        primaryEmail: String,
        contactStore: ContactAutocompleteStore
    ) -> ContactMergeUndoSnapshot? {
        let normalizedPrimary = ContactsDirectoryBuilder.normalizeEmail(primaryEmail)
        guard ContactsDirectoryBuilder.isValidContactEmail(normalizedPrimary) else { return nil }

        let memberEmails = cluster.members.map { ContactsDirectoryBuilder.normalizeEmail($0.email) }
        guard memberEmails.contains(normalizedPrimary) else { return nil }

        let cleanCanonical = ContactsDirectoryBuilder.cleanDisplayName(canonicalName, email: normalizedPrimary)
        let resolvedName = cleanCanonical.isEmpty
            ? (cluster.members.first(where: { $0.email == normalizedPrimary })?.displayName ?? "")
            : cleanCanonical

        let previousPrimary = contactStore.suggestion(for: normalizedPrimary)
        let primaryExistedBefore = (previousPrimary != nil)
        let anyPinned = cluster.members.contains(where: \.isPinned) || (previousPrimary?.isPinned ?? false)
        let anyVip = cluster.members.contains(where: \.isVip)
        let previousVipEmails = cluster.members.filter(\.isVip).map(\.email)

        var removedSuggestions: [ContactSuggestion] = []
        for email in memberEmails where email != normalizedPrimary {
            if let existing = contactStore.suggestion(for: email) {
                removedSuggestions.append(existing)
                _ = contactStore.removeContact(email: email)
            }
        }

        let maxTs = cluster.members.map(\.lastUsedTs).max() ?? Int64(Date().timeIntervalSince1970)
        _ = contactStore.upsertManualContact(
            email: normalizedPrimary,
            displayName: resolvedName,
            isPinned: anyPinned,
            now: maxTs
        )

        return ContactMergeUndoSnapshot(
            clusterId: cluster.id,
            canonicalName: resolvedName,
            primaryEmail: normalizedPrimary,
            previousPrimarySuggestion: previousPrimary,
            primaryExistedBefore: primaryExistedBefore,
            removedSuggestions: removedSuggestions,
            mergedMemberEmails: memberEmails,
            inheritedVip: anyVip,
            previousVipEmails: previousVipEmails,
            isDemoSample: cluster.isDemoSample
        )
    }

    public static func undoMerge(
        _ snapshot: ContactMergeUndoSnapshot,
        contactStore: ContactAutocompleteStore
    ) {
        if snapshot.primaryExistedBefore, let prev = snapshot.previousPrimarySuggestion {
            _ = contactStore.upsertManualContact(email: prev.email, displayName: prev.displayName, isPinned: prev.isPinned, now: prev.lastUsedTs)
            contactStore.setPinned(email: prev.email, isPinned: prev.isPinned)
        } else {
            _ = contactStore.removeContact(email: snapshot.primaryEmail)
        }

        for removed in snapshot.removedSuggestions {
            _ = contactStore.upsertManualContact(email: removed.email, displayName: removed.displayName, isPinned: removed.isPinned, now: removed.lastUsedTs)
            contactStore.setPinned(email: removed.email, isPinned: removed.isPinned)
        }
    }
}
