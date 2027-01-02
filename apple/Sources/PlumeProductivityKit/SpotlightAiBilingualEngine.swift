import Foundation
import PlumeModels

/// Pure-Foundation cross-language semantic enrichment, JSON parser,
/// deterministic multilingual fallback, and Before/After Spotlight recall simulator.
public enum SpotlightAiBilingualEngine: Sendable {
    public static let maxBatchMessages = 20
    public static let maxKeywordsPerEntry = 10

    // MARK: - Batch Prompt Construction

    public static func buildBatchPrompt(
        messages: [MessageSummary],
        languagePack: SpotlightBilingualLanguagePack,
        privacySubjectAndSenderOnly: Bool,
        localeCode: String
    ) -> (system: String, prompt: String) {
        let _ = localeCode
        let targetCodes = languagePack.languageCodes.joined(separator: ", ")
        let privacyInstruction = privacySubjectAndSenderOnly
            ? "PRIVACY MODE IS ON: Only subject, sender, and labels are provided. You MUST set `bilingual_snippet` to \"\" (empty string) and NEVER guess or invent body details."
            : "Privacy mode is off: you may generate a concise 1-sentence `bilingual_snippet` summarizing the provided snippet across the target languages."

        let system = """
        You are Plume Mail's macOS Spotlight Cross-Language Semantic Indexer.
        Your job is to enrich emails with high-recall bilingual search keywords and a concise bilingual title alias so users searching macOS Spotlight in any language in [\(targetCodes)] immediately find matching emails.

        Strict Rules:
        1. Output ONLY valid JSON matching the exact schema below. Do not output markdown prose outside JSON.
        2. NEVER invent, alter, or guess invoice numbers, order IDs, amounts, tracking codes, OTP codes, dates, or email addresses. Preserve exact numbers/IDs from the input if included.
        3. \(privacyInstruction)
        4. `cross_language_keywords` must contain 5 to 8 concise, high-signal search terms spanning [\(targetCodes)] (nouns, synonyms, translated concepts, domain tags). Avoid generic filler words.
        5. `semantic_category` must be one of: Finance, Legal, Travel, Shipping, Meeting, Security, HR, Cloud, Support, General.

        Output JSON Schema:
        {
          "entries": [
            {
              "message_id": "<exact message_id from input>",
              "detected_language": "<ISO code e.g. en, zh, ja, de, fr, es, ko>",
              "bilingual_title": "<concise cross-language title alias>",
              "cross_language_keywords": ["term1", "term2", "..."],
              "bilingual_snippet": "<empty string when privacy mode is on>",
              "semantic_category": "Finance"
            }
          ]
        }
        """

        let batch = Array(
            messages
                .sorted { lhs, rhs in
                    if lhs.dateTs != rhs.dateTs { return lhs.dateTs > rhs.dateTs }
                    return lhs.id < rhs.id
                }
                .prefix(maxBatchMessages)
        )

        var lines: [String] = [
            "Language Pack: \(languagePack.shortBadge) (\(targetCodes))",
            "Privacy Subject & Sender Only: \(privacySubjectAndSenderOnly ? "true" : "false")",
            "Messages (\(batch.count)):",
        ]

        for msg in batch {
            let sender = formatSender(msg.from)
            let subject = normalizeWhitespace(msg.subject)
            let labels = msg.labels.map(\.name).filter { !$0.isEmpty }.joined(separator: ", ")
            lines.append("---")
            lines.append("message_id: \(msg.id)")
            lines.append("subject: \(subject)")
            lines.append("from: \(sender)")
            if !labels.isEmpty {
                lines.append("labels: \(labels)")
            }
            if !privacySubjectAndSenderOnly {
                let snippet = truncate(normalizeWhitespace(msg.snippet), maxLength: 180)
                if !snippet.isEmpty {
                    lines.append("snippet: \(snippet)")
                }
            }
        }

        return (system, lines.joined(separator: "\n"))
    }

    // MARK: - Fence-Tolerant Batch JSON Parser

    private struct RawBatchPayload: Decodable {
        let entries: [RawEntry]?
    }

    private struct RawEntry: Decodable {
        let messageId: String
        let detectedLanguage: String?
        let bilingualTitle: String?
        let crossLanguageKeywords: [String]?
        let bilingualSnippet: String?
        let semanticCategory: String?

        enum CodingKeys: String, CodingKey {
            case messageId = "message_id"
            case detectedLanguage = "detected_language"
            case bilingualTitle = "bilingual_title"
            case crossLanguageKeywords = "cross_language_keywords"
            case bilingualSnippet = "bilingual_snippet"
            case semanticCategory = "semantic_category"
        }
    }

    public static func parseBatchResponse(
        rawText: String,
        messages: [MessageSummary],
        languagePack: SpotlightBilingualLanguagePack,
        privacySubjectAndSenderOnly: Bool,
        localeCode: String,
        now: Date = Date()
    ) -> [SpotlightBilingualEnrichmentEntry] {
        let fallbackEntries = buildDeterministicFallback(
            messages: messages, languagePack: languagePack,
            privacySubjectAndSenderOnly: privacySubjectAndSenderOnly, localeCode: localeCode, now: now
        )
        let fallbackById = Dictionary(uniqueKeysWithValues: fallbackEntries.map { ($0.messageId, $0) })
        let messageById = Dictionary(uniqueKeysWithValues: messages.map { ($0.id, $0) })
        let decodedItems = decodeRawEntries(from: rawText)
        guard !decodedItems.isEmpty else { return fallbackEntries }

        var parsedById: [String: SpotlightBilingualEnrichmentEntry] = [:]
        for raw in decodedItems {
            let trimmedId = raw.messageId.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let sourceMsg = messageById[trimmedId] else { continue }
            let fallback = fallbackById[trimmedId]
            let allowedNumbers = extractNumericTokens(from: sourceMsg, privacySubjectAndSenderOnly: privacySubjectAndSenderOnly)

            var sanitizedKeywords = sanitizeKeywords(raw.crossLanguageKeywords ?? [], allowedNumericTokens: allowedNumbers, limit: maxKeywordsPerEntry)
            if sanitizedKeywords.isEmpty, let fallback { sanitizedKeywords = fallback.crossLanguageKeywords }

            let titleCandidate = normalizeWhitespace(raw.bilingualTitle ?? "")
            let safeTitle = (!titleCandidate.isEmpty && !containsForeignNumericToken(titleCandidate, allowedNumericTokens: allowedNumbers))
                ? titleCandidate : (fallback?.bilingualTitle ?? normalizeWhitespace(sourceMsg.subject))
            let detectedLang = normalizeWhitespace(raw.detectedLanguage ?? "").lowercased()
            let resolvedLang = detectedLang.isEmpty ? (fallback?.detectedLanguage ?? detectLanguage(sourceMsg.subject)) : detectedLang
            let categoryCandidate = normalizeWhitespace(raw.semanticCategory ?? "")
            let resolvedCategory = categoryCandidate.isEmpty ? (fallback?.semanticCategory ?? "General") : categoryCandidate

            let safeSnippet: String?
            if privacySubjectAndSenderOnly {
                safeSnippet = nil
            } else {
                let candidate = normalizeWhitespace(raw.bilingualSnippet ?? "")
                safeSnippet = (candidate.isEmpty || containsForeignNumericToken(candidate, allowedNumericTokens: allowedNumbers))
                    ? fallback?.bilingualSnippet : truncate(candidate, maxLength: 180)
            }

            parsedById[trimmedId] = SpotlightBilingualEnrichmentEntry(
                messageId: trimmedId, detectedLanguage: resolvedLang, bilingualTitle: safeTitle,
                crossLanguageKeywords: sanitizedKeywords, bilingualSnippet: safeSnippet,
                semanticCategory: resolvedCategory, privacySubjectOnly: privacySubjectAndSenderOnly,
                enrichedAt: now, source: .ai
            )
        }
        return fallbackEntries.map { parsedById[$0.messageId] ?? $0 }
    }

    private static func decodeRawEntries(from rawText: String) -> [RawEntry] {
        let stripped = stripCodeFences(rawText)
        let candidates = [
            stripped,
            extractDelimitedBlock(from: stripped, open: "{", close: "}"),
            extractDelimitedBlock(from: stripped, open: "[", close: "]"),
        ].compactMap { $0 }

        for candidate in candidates {
            guard let data = candidate.data(using: .utf8) else { continue }
            if let payload = try? JSONDecoder().decode(RawBatchPayload.self, from: data), let entries = payload.entries, !entries.isEmpty {
                return entries
            }
            if let array = try? JSONDecoder().decode([RawEntry].self, from: data), !array.isEmpty {
                return array
            }
        }
        return []
    }

    // MARK: - Deterministic Multilingual Fallback Engine

    private struct ConceptRule: Sendable {
        let category: String
        let triggers: [String]
        let byLang: [String: [String]]
    }

    private static let conceptRules: [ConceptRule] = [
        ConceptRule(
            category: "Finance",
            triggers: [
                "invoice", "receipt", "billing", "payment", "reimbursement", "expense", "tax", "refund",
                "statement", "subscription", "renewal", "charge", "发票", "报销", "收据", "账单", "付款",
                "税务", "退款", "续费", "订阅", "结算", "請求書", "領収書", "rechnung", "facture", "factura", "영수증",
            ],
            byLang: [
                "zh-Hans": ["发票", "报销", "账单", "收据", "付款"], "en": ["invoice", "receipt", "billing", "reimbursement", "payment"],
                "ja": ["請求書", "領収書", "経費精算"], "de": ["Rechnung", "Beleg", "Zahlung"],
                "fr": ["Facture", "Reçu", "Paiement"], "es": ["Factura", "Recibo", "Reembolso"], "ko": ["영수증", "청구서", "결제"],
            ]
        ),
        ConceptRule(
            category: "Legal",
            triggers: [
                "contract", "agreement", "msa", "nda", "docusign", "signature", "sign", "compliance",
                "policy", "terms", "amendment", "合同", "协议", "保密协议", "续签", "签署", "合规", "条款",
                "契約書", "vertrag", "contrat", "contrato", "계약서",
            ],
            byLang: [
                "zh-Hans": ["合同", "协议", "签署", "续签", "合规"], "en": ["contract", "agreement", "signature", "NDA", "compliance"],
                "ja": ["契約書", "合意書", "署名"], "de": ["Vertrag", "Vereinbarung", "Unterschrift"],
                "fr": ["Contrat", "Accord", "Signature"], "es": ["Contrato", "Acuerdo", "Firma"], "ko": ["계약서", "협약", "서명"],
            ]
        ),
        ConceptRule(
            category: "Travel",
            triggers: [
                "visa", "invitation", "flight", "boarding", "hotel", "itinerary", "travel", "trip",
                "passport", "booking", "airline", "签证", "邀请函", "机票", "航班", "酒店", "行程", "出差",
                "差旅", "ビザ", "出張", "visum", "reise", "voyage", "viaje", "비자", "출장",
            ],
            byLang: [
                "zh-Hans": ["签证", "差旅", "行程", "机票", "酒店", "邀请函"], "en": ["visa", "travel", "itinerary", "flight", "hotel", "invitation"],
                "ja": ["ビザ", "出張", "旅程", "航空券"], "de": ["Visum", "Dienstreise", "Flug", "Hotel"],
                "fr": ["Visa", "Voyage", "Vol", "Hôtel"], "es": ["Visa", "Viaje", "Vuelo", "Hotel"], "ko": ["비자", "출장", "항공권", "호텔"],
            ]
        ),
        ConceptRule(
            category: "Shipping",
            triggers: [
                "shipment", "tracking", "delivery", "package", "order", "customs", "courier", "dispatch",
                "warehouse", "fedex", "dhl", "ups", "物流", "快递", "发货", "运单", "订单", "清关", "配送",
                "包裹", "追跡", "lieferung", "livraison", "envío", "배송",
            ],
            byLang: [
                "zh-Hans": ["物流", "快递", "运单", "订单", "配送"], "en": ["shipping", "tracking", "delivery", "order", "package"],
                "ja": ["配送", "追跡番号", "注文"], "de": ["Lieferung", "Sendung", "Bestellung"],
                "fr": ["Livraison", "Suivi", "Commande"], "es": ["Envío", "Seguimiento", "Pedido"], "ko": ["배송", "운송장", "주문"],
            ]
        ),
        ConceptRule(
            category: "Meeting",
            triggers: [
                "meeting", "calendar", "invite", "agenda", "sync", "standup", "review", "interview",
                "zoom", "call", "workshop", "会议", "日程", "议程", "同步", "评审", "面试", "例会", "纪要",
                "会議", "打ち合わせ", "termin", "réunion", "reunión", "회의",
            ],
            byLang: [
                "zh-Hans": ["会议", "日程", "议程", "评审", "面试"], "en": ["meeting", "calendar", "agenda", "review", "sync"],
                "ja": ["会議", "日程", "アジェンダ"], "de": ["Besprechung", "Termin", "Agenda"],
                "fr": ["Réunion", "Calendrier", "Ordre du jour"], "es": ["Reunión", "Agenda", "Calendario"], "ko": ["회의", "일정", "안건"],
            ]
        ),
        ConceptRule(
            category: "Security",
            triggers: [
                "security", "verification", "verify", "otp", "passcode", "password", "login", "sign-in",
                "alert", "2fa", "mfa", "token", "suspicious", "安全", "验证码", "动态码", "登录", "告警",
                "密码", "双因素", "授权", "認証", "セキュリティ", "sicherheit", "sécurité", "seguridad", "보안",
            ],
            byLang: [
                "zh-Hans": ["安全", "验证码", "登录", "告警", "密码"], "en": ["security", "verification", "OTP", "login", "alert"],
                "ja": ["セキュリティ", "認証コード", "ログイン"], "de": ["Sicherheit", "Bestätigungscode", "Anmeldung"],
                "fr": ["Sécurité", "Code de vérification", "Connexion"], "es": ["Seguridad", "Código", "Inicio de sesión"], "ko": ["보안", "인증번호", "로그인"],
            ]
        ),
        ConceptRule(
            category: "HR",
            triggers: [
                "payroll", "salary", "offer", "onboarding", "leave", "pto", "benefits", "hr",
                "performance", "compensation", "薪资", "工资", "入职", "录用", "请假", "年假", "福利",
                "人事", "绩效", "給与", "入社", "gehalt", "salaire", "nómina", "급여",
            ],
            byLang: [
                "zh-Hans": ["薪资", "入职", "录用", "请假", "福利"], "en": ["payroll", "offer", "onboarding", "leave", "HR"],
                "ja": ["給与", "入社案内", "休暇"], "de": ["Gehalt", "Einarbeitung", "Urlaub"],
                "fr": ["Salaire", "Intégration", "Congés"], "es": ["Nómina", "Oferta", "Vacaciones"], "ko": ["급여", "온보딩", "휴가"],
            ]
        ),
        ConceptRule(
            category: "Cloud",
            triggers: [
                "cloud", "aws", "gcp", "azure", "server", "outage", "incident", "deploy", "release",
                "github", "pull request", "api", "quota", "webhook", "云服务", "服务器", "故障", "发布",
                "工单", "接口", "配额", "部署", "クラウド", "障害", "serveur", "servidor", "서버",
            ],
            byLang: [
                "zh-Hans": ["云服务", "服务器", "部署", "接口", "故障"], "en": ["cloud", "server", "incident", "deploy", "API"],
                "ja": ["クラウド", "サーバー", "障害"], "de": ["Cloud", "Server", "Vorfall"],
                "fr": ["Cloud", "Serveur", "Incident"], "es": ["Nube", "Servidor", "Incidente"], "ko": ["클라우드", "서버", "장애"],
            ]
        ),
    ]

    public static func buildDeterministicFallback(
        messages: [MessageSummary],
        languagePack: SpotlightBilingualLanguagePack,
        privacySubjectAndSenderOnly: Bool,
        localeCode: String,
        now: Date = Date()
    ) -> [SpotlightBilingualEnrichmentEntry] {
        let _ = localeCode
        let sorted = messages.sorted { lhs, rhs in
            if lhs.dateTs != rhs.dateTs { return lhs.dateTs > rhs.dateTs }
            return lhs.id < rhs.id
        }

        return sorted.map { msg in
            let subject = normalizeWhitespace(msg.subject)
            let sender = formatSender(msg.from)
            let labels = msg.labels.map(\.name).joined(separator: " ")
            let snippet = privacySubjectAndSenderOnly ? "" : normalizeWhitespace(msg.snippet)
            let corpus = "\(subject) \(sender) \(labels) \(snippet)".lowercased()

            let detected = detectLanguage("\(subject) \(snippet)")
            let matchedRules = conceptRules.filter { rule in
                rule.triggers.contains { corpus.contains($0.lowercased()) }
            }

            let primaryCategory = matchedRules.first?.category ?? defaultCategory(for: msg.category)
            var keywordCandidates: [String] = []

            for rule in matchedRules {
                for code in languagePack.languageCodes {
                    keywordCandidates.append(contentsOf: terms(for: rule, languageCode: code))
                }
            }

            if keywordCandidates.isEmpty {
                for code in languagePack.languageCodes {
                    keywordCandidates.append(contentsOf: fallbackCategoryTerms(category: primaryCategory, languageCode: code))
                }
            }

            // Preserve exact numeric/code identifiers found in permitted fields.
            let numericIds = extractNumericTokens(
                from: msg,
                privacySubjectAndSenderOnly: privacySubjectAndSenderOnly
            )
            keywordCandidates.append(contentsOf: numericIds.prefix(2))

            let dedupedKeywords = sanitizeKeywords(
                keywordCandidates,
                allowedNumericTokens: numericIds,
                limit: maxKeywordsPerEntry
            )

            let aliasSuffix = buildBilingualAliasSuffix(
                rules: matchedRules,
                category: primaryCategory,
                detectedLanguage: detected,
                languagePack: languagePack
            )
            let bilingualTitle: String
            if subject.isEmpty {
                bilingualTitle = aliasSuffix
            } else if aliasSuffix.isEmpty {
                bilingualTitle = subject
            } else {
                bilingualTitle = "\(subject) · \(aliasSuffix)"
            }

            let bilingualSnippet: String?
            if privacySubjectAndSenderOnly {
                bilingualSnippet = nil
            } else if snippet.isEmpty {
                bilingualSnippet = nil
            } else {
                let tagPrefix = dedupedKeywords.prefix(4).joined(separator: " / ")
                bilingualSnippet = tagPrefix.isEmpty
                    ? truncate(snippet, maxLength: 160)
                    : truncate("[\(tagPrefix)] \(snippet)", maxLength: 180)
            }

            return SpotlightBilingualEnrichmentEntry(
                messageId: msg.id,
                detectedLanguage: detected,
                bilingualTitle: bilingualTitle,
                crossLanguageKeywords: dedupedKeywords,
                bilingualSnippet: bilingualSnippet,
                semanticCategory: primaryCategory,
                privacySubjectOnly: privacySubjectAndSenderOnly,
                enrichedAt: now,
                source: .localFallback
            )
        }
    }

    // MARK: - CoreSpotlight Record Enrichment Merge

    public static func applyEnrichments(
        to records: [SpotlightSearchableRecord],
        enrichments: [String: SpotlightBilingualEnrichmentEntry],
        preferences: SpotlightIndexingPreferences
    ) -> [SpotlightSearchableRecord] {
        guard !enrichments.isEmpty else { return records }
        return records.map { record in
            guard let entry = enrichments[record.messageId] else {
                return record
            }

            var mergedKeywords = record.keywords
            var seenLower = Set(record.keywords.map { $0.lowercased() })

            let alias = normalizeWhitespace(entry.bilingualTitle)
            if !alias.isEmpty, seenLower.insert(alias.lowercased()).inserted {
                mergedKeywords.append(alias)
            }

            for kw in entry.crossLanguageKeywords {
                let cleaned = normalizeWhitespace(kw)
                guard !cleaned.isEmpty, seenLower.insert(cleaned.lowercased()).inserted else { continue }
                mergedKeywords.append(cleaned)
            }

            let enrichedDescription: String
            if !preferences.privacySubjectAndSenderOnly,
               !entry.privacySubjectOnly,
               let biSnippet = entry.bilingualSnippet.map(normalizeWhitespace),
               !biSnippet.isEmpty,
               !record.contentDescription.localizedCaseInsensitiveContains(biSnippet)
            {
                if record.contentDescription.isEmpty {
                    enrichedDescription = truncate(biSnippet, maxLength: 320)
                } else {
                    enrichedDescription = truncate("\(record.contentDescription) · \(biSnippet)", maxLength: 360)
                }
            } else {
                enrichedDescription = record.contentDescription
            }

            return SpotlightSearchableRecord(
                uniqueIdentifier: record.uniqueIdentifier,
                domainIdentifier: record.domainIdentifier,
                messageId: record.messageId,
                title: record.title,
                contentDescription: enrichedDescription,
                keywords: mergedKeywords,
                contentModificationDate: record.contentModificationDate
            )
        }
    }

    // MARK: - Before vs. After Spotlight Recall Simulator

    public static func simulateRecall(
        query: String,
        messages: [MessageSummary],
        enrichments: [String: SpotlightBilingualEnrichmentEntry],
        preferences: SpotlightIndexingPreferences,
        localeCode: String
    ) -> SpotlightAiRecallProbeReport {
        let normalizedQuery = normalizeWhitespace(query)
        guard !normalizedQuery.isEmpty else {
            return SpotlightAiRecallProbeReport(query: "", rawHitCount: 0, enrichedHitCount: 0, netGainCount: 0, hits: [])
        }
        let tokens = queryTokens(from: normalizedQuery)
        let rawRecords = SpotlightSearchableRecord.buildRecords(from: messages, preferences: preferences, localeCode: localeCode)
        let messageById = Dictionary(uniqueKeysWithValues: messages.map { ($0.id, $0) })

        var hits: [SpotlightAiRecallHit] = []
        var rawHitCount = 0
        var enrichedHitCount = 0

        for rawRecord in rawRecords {
            var matchedRawFields: [String] = []
            if matchesQuery(rawRecord.title, fullQuery: normalizedQuery, tokens: tokens) {
                matchedRawFields.append(SpotlightAiBilingualL10n.string("spotlight_ai.recall.field.title", localeCode: localeCode))
            }
            if !preferences.privacySubjectAndSenderOnly, matchesQuery(rawRecord.contentDescription, fullQuery: normalizedQuery, tokens: tokens) {
                matchedRawFields.append(SpotlightAiBilingualL10n.string("spotlight_ai.recall.field.snippet", localeCode: localeCode))
            }
            if rawRecord.keywords.contains(where: { matchesQuery($0, fullQuery: normalizedQuery, tokens: tokens) }) {
                matchedRawFields.append(SpotlightAiBilingualL10n.string("spotlight_ai.recall.field.sender_labels", localeCode: localeCode))
            }

            let isRawMatch = !matchedRawFields.isEmpty
            var matchedAiKeywords: [String] = []
            if let entry = enrichments[rawRecord.messageId] {
                for kw in entry.crossLanguageKeywords where matchesQuery(kw, fullQuery: normalizedQuery, tokens: tokens) {
                    if !matchedAiKeywords.contains(where: { $0.caseInsensitiveCompare(kw) == .orderedSame }) {
                        matchedAiKeywords.append(kw)
                    }
                }
                if matchesQuery(entry.bilingualTitle, fullQuery: normalizedQuery, tokens: tokens),
                   !matchedAiKeywords.contains(where: { $0.caseInsensitiveCompare(entry.bilingualTitle) == .orderedSame }) {
                    matchedAiKeywords.append(entry.bilingualTitle)
                }
                if !preferences.privacySubjectAndSenderOnly, !entry.privacySubjectOnly,
                   let biSnippet = entry.bilingualSnippet, matchesQuery(biSnippet, fullQuery: normalizedQuery, tokens: tokens) {
                    matchedAiKeywords.append(truncate(biSnippet, maxLength: 36))
                }
            }

            let isEnrichedMatch = isRawMatch || !matchedAiKeywords.isEmpty
            if isRawMatch { rawHitCount += 1 }
            if isEnrichedMatch {
                enrichedHitCount += 1
                let senderDisplay = messageById[rawRecord.messageId].map { formatSender($0.from) } ?? rawRecord.contentDescription
                hits.append(SpotlightAiRecallHit(
                    messageId: rawRecord.messageId, subject: rawRecord.title, senderDisplay: senderDisplay,
                    matchedRawFields: matchedRawFields, matchedAiKeywords: matchedAiKeywords,
                    isRawMatch: isRawMatch, isEnrichedMatch: isEnrichedMatch
                ))
            }
        }

        let orderedHits = hits.sorted { lhs, rhs in
            if lhs.isRescuedByAi != rhs.isRescuedByAi { return lhs.isRescuedByAi && !rhs.isRescuedByAi }
            return lhs.matchedAiKeywords.count > rhs.matchedAiKeywords.count
        }
        return SpotlightAiRecallProbeReport(
            query: normalizedQuery, rawHitCount: rawHitCount, enrichedHitCount: enrichedHitCount,
            netGainCount: max(0, enrichedHitCount - rawHitCount), hits: orderedHits
        )
    }

    public static func sampleProbeChips(localeCode: String) -> [SpotlightAiProbeChip] {
        let isZh = SpotlightIndexingL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        if isZh {
            return [
                SpotlightAiProbeChip(query: "发票", hint: "Invoice"),
                SpotlightAiProbeChip(query: "合同", hint: "Contract"),
                SpotlightAiProbeChip(query: "签证", hint: "Visa"),
                SpotlightAiProbeChip(query: "Invoice", hint: "发票 / 账单"),
                SpotlightAiProbeChip(query: "验证码", hint: "OTP / Security"),
                SpotlightAiProbeChip(query: "会议", hint: "Meeting"),
            ]
        }
        return [
            SpotlightAiProbeChip(query: "发票", hint: "Invoice"),
            SpotlightAiProbeChip(query: "Invoice", hint: "发票 / 账单"),
            SpotlightAiProbeChip(query: "合同", hint: "Contract"),
            SpotlightAiProbeChip(query: "Visa", hint: "签证 / 出差"),
            SpotlightAiProbeChip(query: "报销", hint: "Expense"),
            SpotlightAiProbeChip(query: "Meeting", hint: "会议 / 日程"),
        ]
    }

    // MARK: - Language, Numeric Guard & Sanitization Helpers

    public static func detectLanguage(_ text: String) -> String {
        var cjkCount = 0
        var hiraganaKatakanaCount = 0
        var hangulCount = 0
        var latinCount = 0

        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x30FF).contains(v) {
                hiraganaKatakanaCount += 1
            } else if (0xAC00...0xD7AF).contains(v) {
                hangulCount += 1
            } else if (0x4E00...0x9FFF).contains(v) {
                cjkCount += 1
            } else if (0x0041...0x007A).contains(v) || (0x00C0...0x024F).contains(v) {
                latinCount += 1
            }
        }

        if hiraganaKatakanaCount > 0 { return "ja" }
        if hangulCount > 0 { return "ko" }
        if cjkCount >= max(2, latinCount / 2) { return "zh" }

        let lower = " \(text.lowercased()) "
        if lower.contains(" rechnung ") || lower.contains(" vertrag ") || lower.contains(" und ") {
            return "de"
        }
        if lower.contains(" facture ") || lower.contains(" bonjour ") || lower.contains(" avec ") {
            return "fr"
        }
        if lower.contains(" factura ") || lower.contains(" reunión ") || lower.contains(" para ") {
            return "es"
        }
        return "en"
    }

    public static func extractNumericTokens(
        from message: MessageSummary,
        privacySubjectAndSenderOnly: Bool
    ) -> Set<String> {
        var parts = [message.subject, message.from.name ?? "", message.from.address]
        parts.append(contentsOf: message.labels.map(\.name))
        if !privacySubjectAndSenderOnly {
            parts.append(message.snippet)
        }
        return Set(numericDigitRuns(in: parts.joined(separator: " ")))
    }

    private static func containsForeignNumericToken(
        _ candidate: String,
        allowedNumericTokens: Set<String>
    ) -> Bool {
        let found = numericDigitRuns(in: candidate)
        return found.contains { !allowedNumericTokens.contains($0) }
    }

    private static func numericDigitRuns(in text: String) -> [String] {
        var runs: [String] = []
        var current = ""
        for scalar in text.unicodeScalars {
            if CharacterSet.decimalDigits.contains(scalar) {
                current.unicodeScalars.append(scalar)
            } else {
                if current.count >= 3 {
                    runs.append(current)
                }
                current = ""
            }
        }
        if current.count >= 3 {
            runs.append(current)
        }
        return runs
    }

    private static func sanitizeKeywords(
        _ candidates: [String],
        allowedNumericTokens: Set<String>,
        limit: Int
    ) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in candidates {
            let cleaned = normalizeWhitespace(raw)
            guard cleaned.count >= 2,
                  !containsForeignNumericToken(cleaned, allowedNumericTokens: allowedNumericTokens),
                  seen.insert(cleaned.lowercased()).inserted else {
                continue
            }
            result.append(cleaned)
            if result.count >= limit {
                break
            }
        }
        return result
    }

    private static func terms(for rule: ConceptRule, languageCode: String) -> [String] {
        rule.byLang[languageCode] ?? rule.byLang["en"] ?? []
    }

    private static func fallbackCategoryTerms(category: String, languageCode: String) -> [String] {
        switch (category, languageCode) {
        case ("Support", "zh-Hans"): ["客服", "工单", "支持"]
        case ("Support", "en"): ["support", "ticket", "helpdesk"]
        case ("Updates", "zh-Hans"): ["通知", "动态", "更新"]
        case ("Updates", "en"): ["update", "notification", "digest"]
        case (_, "zh-Hans"): ["邮件", "工作", "跟进"]
        case (_, "ja"): ["メール", "連絡", "確認"]
        case (_, "de"): ["E-Mail", "Nachricht"]
        case (_, "fr"): ["Courriel", "Message"]
        case (_, "es"): ["Correo", "Mensaje"]
        case (_, "ko"): ["이메일", "안내"]
        default: ["email", "follow-up", "thread"]
        }
    }

    private static func defaultCategory(for category: MailCategory) -> String {
        switch category {
        case .primary: "General"
        case .updates: "Updates"
        case .promotions: "Finance"
        case .newsletters: "Updates"
        }
    }

    private static func buildBilingualAliasSuffix(
        rules: [ConceptRule],
        category: String,
        detectedLanguage: String,
        languagePack: SpotlightBilingualLanguagePack
    ) -> String {
        let targetCodes = languagePack.languageCodes.filter { code in
            if detectedLanguage == "zh" {
                return code != "zh-Hans"
            }
            return code != detectedLanguage
        }
        let chosenCode = targetCodes.first ?? (detectedLanguage == "zh" ? "en" : "zh-Hans")
        if let firstRule = rules.first {
            return terms(for: firstRule, languageCode: chosenCode).prefix(2).joined(separator: " / ")
        }
        return fallbackCategoryTerms(category: category, languageCode: chosenCode).prefix(2).joined(separator: " / ")
    }

    private static func queryTokens(from query: String) -> [String] {
        query
            .split(whereSeparator: { $0.isWhitespace || $0 == "," || $0 == ";" || $0 == "、" })
            .map(String.init)
            .filter { !$0.isEmpty }
    }

    private static func matchesQuery(_ candidate: String, fullQuery: String, tokens: [String]) -> Bool {
        guard !candidate.isEmpty else { return false }
        if candidate.localizedCaseInsensitiveContains(fullQuery) {
            return true
        }
        guard tokens.count > 1 else { return false }
        return tokens.allSatisfy { candidate.localizedCaseInsensitiveContains($0) }
    }

    private static func stripCodeFences(_ text: String) -> String {
        var trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("```") {
            if let firstNewline = trimmed.firstIndex(of: "\n") {
                trimmed = String(trimmed[trimmed.index(after: firstNewline)...])
            }
            if trimmed.hasSuffix("```") {
                trimmed = String(trimmed.dropLast(3))
            }
        }
        return trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractDelimitedBlock(from text: String, open: Character, close: Character) -> String? {
        guard let start = text.firstIndex(of: open),
              let end = text.lastIndex(of: close),
              start < end else {
            return nil
        }
        return String(text[start...end])
    }

    private static func formatSender(_ from: EmailAddress) -> String {
        let name = normalizeWhitespace(from.name ?? "")
        let addr = normalizeWhitespace(from.address)
        if !name.isEmpty && !addr.isEmpty && name.caseInsensitiveCompare(addr) != .orderedSame {
            return "\(name) <\(addr)>"
        }
        return !name.isEmpty ? name : addr
    }

    private static func normalizeWhitespace(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    private static func truncate(_ text: String, maxLength: Int) -> String {
        guard text.count > maxLength else { return text }
        guard maxLength > 1 else { return String(text.prefix(maxLength)) }
        return String(text.prefix(maxLength - 1)) + "…"
    }
}
