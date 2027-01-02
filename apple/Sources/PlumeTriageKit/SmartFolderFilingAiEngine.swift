import Foundation
import PlumeModels

// MARK: - AI Smart Folder Filing & Cross-Language Taxonomy Engine

public enum SmartFolderFilingAiEngine: Sendable {
    public static func detectLanguageTag(for text: String) -> String {
        var hasKana = false
        var hasHan = false
        var hasHangul = false

        for scalar in text.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) {
                hasKana = true
            } else if (0xAC00...0xD7AF).contains(v) {
                hasHangul = true
            } else if (0x4E00...0x9FFF).contains(v) || (0x3400...0x4DBF).contains(v) {
                hasHan = true
            }
        }
        if hasKana { return "JA" }
        if hasHangul { return "KO" }
        if hasHan { return "ZH" }

        let lower = text.lowercased()
        if text.contains("ß") || text.contains("ä") || text.contains("ö") || text.contains("ü")
            || lower.contains("rechnung") || lower.contains("vertrag") || lower.contains("sehr geehrte") {
            return "DE"
        }
        if lower.contains("facture") || lower.contains("bonjour") || lower.contains("pièce jointe") {
            return "FR"
        }
        return "EN"
    }

    public static func bodyExcerpt(from detail: MessageDetail, maxChars: Int = 2400) -> String {
        let plain = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if !plain.isEmpty { return String(plain.prefix(maxChars)) }
        if let html = detail.htmlBody ?? detail.sanitizedHtml {
            let stripped = html
                .replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
                .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !stripped.isEmpty { return String(stripped.prefix(maxChars)) }
        }
        return String(detail.summary.snippet.prefix(maxChars))
    }

    // MARK: - Candidate Folder Construction

    public static func candidateFolders(
        from folders: [FolderInfo],
        accountId: String?,
        isDemoMode: Bool
    ) -> [SmartFolderCandidate] {
        let scoped: [FolderInfo]
        if let accountId, !accountId.isEmpty {
            let matching = folders.filter { $0.accountId == accountId }
            scoped = matching.isEmpty ? folders : matching
        } else {
            scoped = folders
        }

        var result: [SmartFolderCandidate] = []
        var seenPaths: Set<String> = []

        for folder in scoped where isEligibleTargetFolder(folder) {
            let key = folder.path.lowercased()
            guard !seenPaths.contains(key) else { continue }
            seenPaths.insert(key)
            result.append(SmartFolderCandidate(
                folderPath: folder.path,
                displayName: folder.displayName,
                specialUse: folder.specialUse,
                messageCount: folder.totalCount
            ))
        }

        if isDemoMode && result.count < 6 {
            for demo in demoEnterpriseFolders where !seenPaths.contains(demo.folderPath.lowercased()) {
                seenPaths.insert(demo.folderPath.lowercased())
                result.append(demo)
            }
        }

        if result.isEmpty {
            result.append(SmartFolderCandidate(folderPath: "Archive", displayName: "Archive", specialUse: .archive, messageCount: 0))
        }

        return result.sorted { lhs, rhs in
            if lhs.specialUse == .custom && rhs.specialUse != .custom { return true }
            if lhs.specialUse != .custom && rhs.specialUse == .custom { return false }
            return lhs.folderPath.localizedCaseInsensitiveCompare(rhs.folderPath) == .orderedAscending
        }
    }

    private static func isEligibleTargetFolder(_ folder: FolderInfo) -> Bool {
        switch folder.specialUse {
        case .trash, .junk, .drafts, .sent, .inbox: return false
        case .archive, .all, .flagged, .custom: break
        }
        let blocked = ["inbox", "sent", "drafts", "draft", "trash", "deleted", "bin", "spam", "junk"]
        return !blocked.contains(folder.path.lowercased())
    }

    public static let demoEnterpriseFolders: [SmartFolderCandidate] = [
        SmartFolderCandidate(folderPath: "Finance/Invoices", displayName: "Finance/Invoices", specialUse: .custom, messageCount: 42),
        SmartFolderCandidate(folderPath: "财务/发票报销", displayName: "财务/发票报销", specialUse: .custom, messageCount: 28),
        SmartFolderCandidate(folderPath: "Legal/法务合同", displayName: "Legal/法务合同", specialUse: .custom, messageCount: 19),
        SmartFolderCandidate(folderPath: "クライアント/案件", displayName: "クライアント/案件", specialUse: .custom, messageCount: 34),
        SmartFolderCandidate(folderPath: "Receipts-2026", displayName: "Receipts-2026", specialUse: .custom, messageCount: 51),
        SmartFolderCandidate(folderPath: "Engineering/云架构与安全", displayName: "Engineering/云架构与安全", specialUse: .custom, messageCount: 63),
        SmartFolderCandidate(folderPath: "Travel/差旅行程", displayName: "Travel/差旅行程", specialUse: .custom, messageCount: 15),
        SmartFolderCandidate(folderPath: "HR/採用・候補者", displayName: "HR/採用・候補者", specialUse: .custom, messageCount: 12),
        SmartFolderCandidate(folderPath: "Archive", displayName: "Archive", specialUse: .archive, messageCount: 184),
    ]

    // MARK: - Prompt Builders

    public static func buildSingleFilingPrompt(
        detail: MessageDetail,
        candidates: [SmartFolderCandidate],
        localeCode: String
    ) -> (system: String, prompt: String) {
        let excerpt = bodyExcerpt(from: detail, maxChars: 2400)
        let sourceLang = detectLanguageTag(for: "\(detail.summary.subject)\n\(excerpt)")
        let attachmentNames = detail.attachments.prefix(6).map(\.filename).joined(separator: ", ")
        let folderCatalog = candidates.map {
            "- folderPath=\"\(sanitizeLine($0.folderPath))\" | displayName=\"\(sanitizeLine($0.displayName))\" | count=\($0.messageCount)"
        }.joined(separator: "\n")

        let system = """
        You are Plume Mail's Cross-Language Smart Folder Filing & Taxonomy Advisor.
        Analyze the email across English, Simplified Chinese, Japanese, German, French, or Korean.
        STRICT RULE: Every `folderPath` in `recommendations` and `autoRuleDraft.targetFolderPath` MUST EXACTLY match a `folderPath` from CANDIDATE_FOLDERS.
        Provide concise bilingual rationales (`rationaleEn` and `rationaleZh`, plus `summaryEn` and `summaryZh`).
        Return STRICT JSON ONLY (no markdown fences, no commentary).
        """

        let prompt = """
        UI Locale: \(localeCode) | Detected Language: \(sourceLang)
        From: \(sanitizeLine(detail.summary.from.displayLabel)) <\(detail.summary.from.address)>
        Subject: \(sanitizeLine(detail.summary.subject))
        Current Folder: \(sanitizeLine(detail.summary.folderPath))
        Attachments: \(attachmentNames.isEmpty ? "(none)" : attachmentNames)

        Body Excerpt (max 2400 chars):
        \(excerpt)

        CANDIDATE_FOLDERS (\(candidates.count)):
        \(folderCatalog)

        Return JSON:
        {
          "detectedSourceLanguage": "\(sourceLang)",
          "recommendations": [
            {
              "folderPath": "exact-candidate-folderPath",
              "confidence": 92,
              "matchedLanguageCue": "ZH → EN Finance",
              "rationaleEn": "Concise 1-sentence reason in English.",
              "rationaleZh": "简明扼要的一句话中文理由。",
              "matchedSignals": ["invoice", "sender-domain"]
            }
          ],
          "missingFolderProposal": {
            "suggestedPath": "Finance/Vendor-Cloud",
            "bilingualName": "Cloud & Vendor Billing / 云服务账单",
            "rationaleEn": "Why creating this subfolder improves filing.",
            "rationaleZh": "为何建议新建该子目录以沉淀同类邮件。",
            "parentPath": "Finance"
          },
          "autoRuleDraft": {
            "ruleName": "Concise rule name <= 60 chars",
            "matchMode": "any",
            "senderDomain": "example.com",
            "subjectKeywords": ["keyword1", "keyword2"],
            "targetFolderPath": "exact-candidate-folderPath",
            "summaryEn": "Route emails from example.com or matching keywords to exact-candidate-folderPath.",
            "summaryZh": "将来自 example.com 或包含关键词的邮件自动归档至 exact-candidate-folderPath。"
          }
        }
        Set `missingFolderProposal` to `null` if existing folders already cover the topic cleanly.
        """
        return (system, prompt)
    }

    public static func buildBatchFilingPrompt(
        messages: [MessageSummary],
        candidates: [SmartFolderCandidate],
        localeCode: String
    ) -> (system: String, prompt: String) {
        let batch = Array(messages.prefix(8))
        let folderCatalog = candidates.map {
            "- folderPath=\"\(sanitizeLine($0.folderPath))\" | displayName=\"\(sanitizeLine($0.displayName))\""
        }.joined(separator: "\n")
        let msgLines = batch.map { msg in
            let lang = detectLanguageTag(for: "\(msg.subject) \(msg.snippet)")
            let snippet = String(sanitizeLine(msg.snippet).prefix(140))
            return "- messageId=\"\(msg.id)\" | lang=\(lang) | from=\"\(sanitizeLine(msg.from.displayLabel)) <\(msg.from.address)>\" | subject=\"\(sanitizeLine(msg.subject))\" | snippet=\"\(snippet)\""
        }.joined(separator: "\n")

        let system = """
        You are Plume Mail's Cross-Language Inbox Batch Folder Router.
        Assign each message to the single best existing `folderPath` from CANDIDATE_FOLDERS.
        STRICT RULE: `recommendedFolderPath` MUST EXACTLY match a `folderPath` in CANDIDATE_FOLDERS. Return STRICT JSON ONLY.
        """
        let prompt = """
        UI Locale: \(localeCode)
        CANDIDATE_FOLDERS:
        \(folderCatalog)
        MESSAGES (\(batch.count)):
        \(msgLines)
        Return JSON: { "items": [{ "messageId": "exact-messageId", "detectedLanguage": "EN", "recommendedFolderPath": "exact-candidate-folderPath", "confidence": 88, "rationaleEn": "Short EN rationale.", "rationaleZh": "简短中文理由。" }] }
        """
        return (system, prompt)
    }

    // MARK: - Strict JSON Parsers

    private struct RawSingleResponse: Decodable {
        struct RawRec: Decodable {
            let folderPath: String?; let confidence: Int?; let matchedLanguageCue: String?
            let rationaleEn: String?; let rationaleZh: String?; let matchedSignals: [String]?
        }
        struct RawGap: Decodable {
            let suggestedPath: String?; let bilingualName: String?
            let rationaleEn: String?; let rationaleZh: String?; let parentPath: String?
        }
        struct RawRule: Decodable {
            let ruleName: String?; let matchMode: String?; let senderDomain: String?
            let subjectKeywords: [String]?; let targetFolderPath: String?
            let summaryEn: String?; let summaryZh: String?
        }
        let detectedSourceLanguage: String?
        let recommendations: [RawRec]?
        let missingFolderProposal: RawGap?
        let autoRuleDraft: RawRule?
    }

    private struct RawBatchResponse: Decodable {
        struct RawItem: Decodable {
            let messageId: String?; let detectedLanguage: String?; let recommendedFolderPath: String?
            let confidence: Int?; let rationaleEn: String?; let rationaleZh: String?
        }
        let items: [RawItem]?
    }

    public static func parseSingleFilingResponse(
        _ rawText: String,
        messageId: String,
        candidates: [SmartFolderCandidate],
        fallbackSourceLang: String,
        fallbackDomain: String,
        fallbackSubject: String,
        latencyMs: Int
    ) -> SmartFolderFilingReport? {
        guard let jsonString = extractJsonObject(from: rawText),
              let data = jsonString.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawSingleResponse.self, from: data) else {
            return nil
        }

        let candidateMap = Dictionary(uniqueKeysWithValues: candidates.map { ($0.folderPath.lowercased(), $0) })
        var recs: [SmartFolderRecommendation] = []
        var seenPaths: Set<String> = []

        for item in raw.recommendations ?? [] {
            guard let rawPath = item.folderPath?.trimmingCharacters(in: .whitespacesAndNewlines),
                  let matched = resolveCandidate(rawPath, candidateMap: candidateMap, candidates: candidates),
                  !seenPaths.contains(matched.folderPath.lowercased()) else { continue }
            seenPaths.insert(matched.folderPath.lowercased())

            let en = (item.rationaleEn ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let zh = (item.rationaleZh ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let cue = (item.matchedLanguageCue ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let signals = (item.matchedSignals ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

            recs.append(SmartFolderRecommendation(
                id: "rec-\(recs.count + 1)-\(matched.folderPath)",
                folderPath: matched.folderPath,
                folderDisplayName: matched.displayName,
                confidence: item.confidence ?? 80,
                matchedLanguageCue: cue.isEmpty ? "\(fallbackSourceLang) → \(detectLanguageTag(for: matched.displayName))" : cue,
                rationaleEn: en.isEmpty ? "Matches semantic topic of \(matched.displayName)." : en,
                rationaleZh: zh.isEmpty ? "语义契合目标目录「\(matched.displayName)」。" : zh,
                matchedSignals: Array(signals.prefix(4))
            ))
            if recs.count >= 3 { break }
        }
        guard !recs.isEmpty else { return nil }

        let gap: SmartFolderMissingGapProposal? = {
            guard let g = raw.missingFolderProposal,
                  let path = g.suggestedPath?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !path.isEmpty, candidateMap[path.lowercased()] == nil else { return nil }
            let parent = (g.parentPath ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let inferredParent = parent.isEmpty
                ? (path.contains("/") ? String(path.split(separator: "/").dropLast().joined(separator: "/")) : "")
                : parent
            return SmartFolderMissingGapProposal(
                suggestedPath: path,
                bilingualName: (g.bilingualName ?? path).trimmingCharacters(in: .whitespacesAndNewlines),
                rationaleEn: (g.rationaleEn ?? "Creates a dedicated sub-folder for recurring messages on this topic.").trimmingCharacters(in: .whitespacesAndNewlines),
                rationaleZh: (g.rationaleZh ?? "建议新增该子目录以集中沉淀同类跨语种邮件。").trimmingCharacters(in: .whitespacesAndNewlines),
                parentPath: inferredParent
            )
        }()

        let r = raw.autoRuleDraft
        let targetCandidate = r?.targetFolderPath
            .flatMap { resolveCandidate($0, candidateMap: candidateMap, candidates: candidates) }
            ?? candidates.first(where: { $0.folderPath == recs[0].folderPath })
            ?? candidates[0]
        let keywords = (r?.subjectKeywords ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let finalKeywords = keywords.isEmpty ? extractSubjectKeywords(from: fallbackSubject) : Array(keywords.prefix(4))
        let name = (r?.ruleName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        let ruleDraft = SmartFolderAutoRuleDraft(
            ruleName: name.isEmpty ? "Auto-File → \(targetCandidate.displayName)" : name,
            matchMode: (r?.matchMode?.lowercased() == "all") ? .all : .any,
            senderDomain: (r?.senderDomain ?? fallbackDomain).trimmingCharacters(in: .whitespacesAndNewlines),
            subjectKeywords: finalKeywords,
            targetFolderPath: targetCandidate.folderPath,
            summaryEn: (r?.summaryEn ?? "Automatically route matching messages into \(targetCandidate.displayName).").trimmingCharacters(in: .whitespacesAndNewlines),
            summaryZh: (r?.summaryZh ?? "将匹配邮件自动归档至「\(targetCandidate.displayName)」。").trimmingCharacters(in: .whitespacesAndNewlines)
        )

        let lang = (raw.detectedSourceLanguage ?? fallbackSourceLang).trimmingCharacters(in: .whitespacesAndNewlines)
        return SmartFolderFilingReport(
            messageId: messageId,
            detectedSourceLanguage: lang.isEmpty ? fallbackSourceLang : lang.uppercased(),
            recommendations: recs,
            missingFolderProposal: gap,
            autoRuleDraft: ruleDraft,
            source: .liveAi,
            latencyMs: latencyMs
        )
    }

    public static func parseBatchFilingResponse(
        _ rawText: String,
        messages: [MessageSummary],
        candidates: [SmartFolderCandidate]
    ) -> [SmartFolderBatchFilingItem]? {
        guard let jsonString = extractJsonObject(from: rawText),
              let data = jsonString.data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawBatchResponse.self, from: data),
              let rawItems = raw.items, !rawItems.isEmpty else { return nil }

        let candidateMap = Dictionary(uniqueKeysWithValues: candidates.map { ($0.folderPath.lowercased(), $0) })
        let msgMap = Dictionary(uniqueKeysWithValues: messages.map { ($0.id, $0) })
        var itemsByMsgId: [String: SmartFolderBatchFilingItem] = [:]

        for rawItem in rawItems {
            guard let mid = rawItem.messageId?.trimmingCharacters(in: .whitespacesAndNewlines),
                  let msg = msgMap[mid],
                  let rawPath = rawItem.recommendedFolderPath?.trimmingCharacters(in: .whitespacesAndNewlines),
                  let matched = resolveCandidate(rawPath, candidateMap: candidateMap, candidates: candidates) else { continue }
            let conf = min(100, max(0, rawItem.confidence ?? 80))
            let lang = (rawItem.detectedLanguage ?? detectLanguageTag(for: "\(msg.subject) \(msg.snippet)")).uppercased()
            itemsByMsgId[mid] = SmartFolderBatchFilingItem(
                messageId: mid,
                subject: msg.subject,
                senderLabel: msg.from.displayLabel,
                detectedLanguage: lang,
                recommendedFolderPath: matched.folderPath,
                recommendedFolderDisplayName: matched.displayName,
                confidence: conf,
                rationaleEn: (rawItem.rationaleEn ?? "Matched to \(matched.displayName).").trimmingCharacters(in: .whitespacesAndNewlines),
                rationaleZh: (rawItem.rationaleZh ?? "匹配到目标目录「\(matched.displayName)」。").trimmingCharacters(in: .whitespacesAndNewlines),
                isSelected: conf >= 72,
                isApplied: false
            )
        }
        guard !itemsByMsgId.isEmpty else { return nil }

        let fallbackAll = fallbackBatchItems(messages: messages, candidates: candidates)
        return messages.prefix(8).compactMap { msg in
            itemsByMsgId[msg.id] ?? fallbackAll.first(where: { $0.messageId == msg.id })
        }
    }

    // MARK: - Deterministic Cross-Language Fallback & Demo Fixture

    private struct TaxonomyCluster {
        let id: String; let labelEn: String; let labelZh: String
        let messageKeywords: [String]; let folderKeywords: [String]
        let suggestedGapPath: String; let suggestedGapBilingual: String; let suggestedParent: String
    }

    private static let clusters: [TaxonomyCluster] = [
        TaxonomyCluster(
            id: "finance", labelEn: "Finance & Invoices", labelZh: "财务与发票报销",
            messageKeywords: ["invoice", "receipt", "billing", "payment", "tax", "reimburse", "statement", "usd", "cny", "发票", "报销", "账单", "付款", "结算", "收据", "請求書", "領収書", "rechnung", "facture"],
            folderKeywords: ["finance", "invoice", "receipt", "billing", "tax", "财务", "发票", "报销", "账单", "請求書", "経理"],
            suggestedGapPath: "Finance/Cloud-Vendor-Invoices",
            suggestedGapBilingual: "Cloud & Vendor Invoices / 云服务与供应商账单",
            suggestedParent: "Finance"
        ),
        TaxonomyCluster(
            id: "legal", labelEn: "Legal & Contracts", labelZh: "法务合同与协议",
            messageKeywords: ["contract", "agreement", "nda", "msa", "dpa", "clause", "compliance", "signature", "legal", "合同", "协议", "法务", "签署", "条款", "保密", "契約書", "法務", "vertrag"],
            folderKeywords: ["legal", "contract", "nda", "compliance", "法务", "合同", "协议", "法務", "契約"],
            suggestedGapPath: "Legal/Signed-NDAs",
            suggestedGapBilingual: "Signed NDAs & MSAs / 已签署保密与主协议",
            suggestedParent: "Legal"
        ),
        TaxonomyCluster(
            id: "client", labelEn: "Clients & Deals", labelZh: "客户与项目推进",
            messageKeywords: ["client", "proposal", "quote", "deal", "renewal", "deliverable", "account", "partner", "客户", "报价", "方案", "项目", "商机", "交付", "クライアント", "案件", "見積", "顧客"],
            folderKeywords: ["client", "deal", "project", "partner", "customer", "客户", "项目", "案件", "クライアント"],
            suggestedGapPath: "Clients/Active-Proposals",
            suggestedGapBilingual: "Active Client Proposals / 进行中客户方案",
            suggestedParent: "Clients"
        ),
        TaxonomyCluster(
            id: "engineering", labelEn: "Engineering & Security", labelZh: "研发架构与安全",
            messageKeywords: ["architecture", "review", "github", "security", "verify", "deploy", "rust", "sqlite", "release", "incident", "架构", "评审", "安全", "验证码", "研发", "发版", "セキュリティ", "設計"],
            folderKeywords: ["engineering", "eng", "security", "infra", "cloud", "tech", "研发", "架构", "安全", "运维", "開発"],
            suggestedGapPath: "Engineering/Architecture-Reviews",
            suggestedGapBilingual: "Architecture & Release Reviews / 架构评审与发版",
            suggestedParent: "Engineering"
        ),
        TaxonomyCluster(
            id: "travel", labelEn: "Travel & Meetings", labelZh: "差旅行程与会议",
            messageKeywords: ["flight", "hotel", "itinerary", "booking", "boarding", "agenda", "calendar", "zoom", "invite", "ics", "差旅", "机票", "酒店", "行程", "会议", "邀请", "日程", "出張", "予定"],
            folderKeywords: ["travel", "trip", "itinerary", "calendar", "meeting", "差旅", "行程", "会议", "出張"],
            suggestedGapPath: "Travel/Conferences-2026",
            suggestedGapBilingual: "Conferences & Offsites / 峰会与差旅行程",
            suggestedParent: "Travel"
        ),
        TaxonomyCluster(
            id: "hr", labelEn: "HR & Recruiting", labelZh: "招聘与人事协作",
            messageKeywords: ["candidate", "interview", "offer", "recruiting", "resume", "onboarding", "payroll", "招聘", "面试", "候选人", "录用", "入职", "採用", "候補者", "面接"],
            folderKeywords: ["hr", "recruit", "talent", "people", "career", "招聘", "人事", "採用", "候補者"],
            suggestedGapPath: "HR/Engineering-Interviews",
            suggestedGapBilingual: "Engineering Interviews / 技术面试归档",
            suggestedParent: "HR"
        ),
    ]

    public static func fallbackSingleReport(
        detail: MessageDetail,
        candidates: [SmartFolderCandidate],
        isDemo: Bool
    ) -> SmartFolderFilingReport {
        let excerpt = bodyExcerpt(from: detail, maxChars: 1600)
        let fullText = "\(detail.summary.subject)\n\(detail.summary.from.displayLabel)\n\(detail.summary.from.address)\n\(excerpt)"
        let sourceLang = detectLanguageTag(for: fullText)

        let top3 = Array(rankFolders(
            subject: detail.summary.subject,
            senderLabel: detail.summary.from.displayLabel,
            senderAddress: detail.summary.from.address,
            bodyText: excerpt,
            sourceLang: sourceLang,
            candidates: candidates
        ).prefix(3))
        let topScore = top3.first?.confidence ?? 70
        let dominantCluster = detectDominantCluster(in: fullText.lowercased())

        let gapProposal: SmartFolderMissingGapProposal? = {
            if let cluster = dominantCluster,
               !candidates.contains(where: { $0.folderPath.caseInsensitiveCompare(cluster.suggestedGapPath) == .orderedSame }),
               (topScore < 88 || isDemo) {
                return SmartFolderMissingGapProposal(
                    suggestedPath: cluster.suggestedGapPath,
                    bilingualName: cluster.suggestedGapBilingual,
                    rationaleEn: "Existing folders are broad; a dedicated '\(cluster.suggestedGapPath)' subfolder separates \(cluster.labelEn.lowercased()) threads across languages.",
                    rationaleZh: "当前目录粒度较粗，建议新增「\(cluster.suggestedGapPath)」子目录，专门归档跨语种「\(cluster.labelZh)」邮件。",
                    parentPath: cluster.suggestedParent
                )
            }
            return nil
        }()

        let primaryTarget = top3.first?.folderPath ?? candidates.first?.folderPath ?? "Archive"
        let primaryDisplay = top3.first?.folderDisplayName ?? primaryTarget
        let domain = senderDomain(from: detail.summary.from.address)
        let keywords = extractSubjectKeywords(from: detail.summary.subject)
        let ruleName = dominantCluster.map { "\($0.labelZh) → \(primaryDisplay)" }
            ?? (domain.isEmpty ? "Auto-File → \(primaryDisplay)" : "\(domain) → \(primaryDisplay)")

        let ruleDraft = SmartFolderAutoRuleDraft(
            ruleName: ruleName,
            matchMode: keywords.count > 1 && !domain.isEmpty ? .any : .all,
            senderDomain: domain,
            subjectKeywords: keywords,
            targetFolderPath: primaryTarget,
            summaryEn: "Route mail from \(domain.isEmpty ? "matching subjects" : domain) into '\(primaryDisplay)'.",
            summaryZh: "将来自 \(domain.isEmpty ? "匹配主题" : domain) 的同类邮件自动归档至「\(primaryDisplay)」。"
        )

        return SmartFolderFilingReport(
            messageId: detail.summary.id,
            detectedSourceLanguage: sourceLang,
            recommendations: top3,
            missingFolderProposal: gapProposal,
            autoRuleDraft: ruleDraft,
            source: isDemo ? .demo : .localFallback,
            latencyMs: isDemo ? 18 : 6
        )
    }

    public static func fallbackBatchItems(
        messages: [MessageSummary],
        candidates: [SmartFolderCandidate]
    ) -> [SmartFolderBatchFilingItem] {
        messages.prefix(8).map { msg in
            let lang = detectLanguageTag(for: "\(msg.subject)\n\(msg.snippet)")
            let ranked = rankFolders(
                subject: msg.subject,
                senderLabel: msg.from.displayLabel,
                senderAddress: msg.from.address,
                bodyText: msg.snippet,
                sourceLang: lang,
                candidates: candidates
            )
            let best = ranked.first ?? SmartFolderRecommendation(
                folderPath: candidates.first?.folderPath ?? "Archive",
                folderDisplayName: candidates.first?.displayName ?? "Archive",
                confidence: 68,
                matchedLanguageCue: "\(lang) → Archive",
                rationaleEn: "Archive low-friction thread cleanly.",
                rationaleZh: "归档低干扰邮件以保持收件箱清爽。"
            )
            return SmartFolderBatchFilingItem(
                messageId: msg.id,
                subject: msg.subject,
                senderLabel: msg.from.displayLabel,
                detectedLanguage: lang,
                recommendedFolderPath: best.folderPath,
                recommendedFolderDisplayName: best.folderDisplayName,
                confidence: best.confidence,
                rationaleEn: best.rationaleEn,
                rationaleZh: best.rationaleZh,
                isSelected: best.confidence >= 72,
                isApplied: false
            )
        }
    }

    private static func rankFolders(
        subject: String,
        senderLabel: String,
        senderAddress: String,
        bodyText: String,
        sourceLang: String,
        candidates: [SmartFolderCandidate]
    ) -> [SmartFolderRecommendation] {
        let lowerMsg = "\(subject)\n\(senderLabel)\n\(senderAddress)\n\(bodyText)".lowercased()
        let subjectLower = subject.lowercased()
        var scored: [(candidate: SmartFolderCandidate, score: Int, cue: String, rEn: String, rZh: String, signals: [String])] = []

        for candidate in candidates {
            let folderLower = "\(candidate.folderPath) \(candidate.displayName)".lowercased()
            let folderLang = detectLanguageTag(for: candidate.displayName)
            var score = candidate.specialUse == .archive ? 54 : 58
            var matchedSignals: [String] = []
            var matchedCluster: TaxonomyCluster?

            for cluster in clusters {
                let msgHits = cluster.messageKeywords.filter { lowerMsg.contains($0) }
                let folderHits = cluster.folderKeywords.filter { folderLower.contains($0) }
                if !msgHits.isEmpty && !folderHits.isEmpty {
                    score += min(32, msgHits.count * 8 + folderHits.count * 7)
                    matchedCluster = cluster
                    matchedSignals.append(contentsOf: msgHits.prefix(3))
                    break
                } else if !msgHits.isEmpty && candidate.specialUse == .archive {
                    score += 6
                }
            }

            let folderSegments = folderLower.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { $0.count >= 3 }
            for seg in folderSegments where subjectLower.contains(seg) || senderAddress.lowercased().contains(seg) {
                score += 12
                matchedSignals.append(seg)
            }

            var dedupSignals: [String] = []
            var seenSignals: Set<String> = []
            for signal in matchedSignals where !seenSignals.contains(signal) {
                seenSignals.insert(signal)
                dedupSignals.append(signal)
                if dedupSignals.count >= 4 { break }
            }

            let cue: String; let rEn: String; let rZh: String
            if let cluster = matchedCluster {
                cue = "\(sourceLang) → \(folderLang) \(cluster.labelEn.components(separatedBy: " ").first ?? cluster.labelEn)"
                rEn = "Cross-language \(cluster.labelEn.lowercased()) cues (\(dedupSignals.joined(separator: ", "))) map directly to '\(candidate.displayName)'."
                rZh = "识别到「\(cluster.labelZh)」跨语种线索（\(dedupSignals.joined(separator: "、"))），精准匹配目录「\(candidate.displayName)」。"
            } else if candidate.specialUse == .archive {
                cue = "\(sourceLang) → Archive"
                rEn = "Safe general archive target to keep inbox clean while preserving searchability."
                rZh = "稳妥的通用归档目录，可在保持可检索性的同时清空收件箱。"
            } else {
                cue = "\(sourceLang) → \(folderLang)"
                rEn = "Candidate folder '\(candidate.displayName)' fits as a secondary organizational destination."
                rZh = "「\(candidate.displayName)」可作为备选跨语种归档目录。"
            }
            scored.append((candidate, min(96, max(52, score)), cue, rEn, rZh, dedupSignals))
        }

        scored.sort { $0.score != $1.score ? $0.score > $1.score : $0.candidate.folderPath < $1.candidate.folderPath }
        return scored.enumerated().map { idx, entry in
            SmartFolderRecommendation(
                id: "fallback-\(idx)-\(entry.candidate.folderPath)",
                folderPath: entry.candidate.folderPath,
                folderDisplayName: entry.candidate.displayName,
                confidence: entry.score,
                matchedLanguageCue: entry.cue,
                rationaleEn: entry.rEn,
                rationaleZh: entry.rZh,
                matchedSignals: entry.signals
            )
        }
    }

    private static func detectDominantCluster(in lowerText: String) -> TaxonomyCluster? {
        var best: (cluster: TaxonomyCluster, hits: Int)?
        for cluster in clusters {
            let count = cluster.messageKeywords.filter { lowerText.contains($0) }.count
            if count > 0, best == nil || count > best!.hits { best = (cluster, count) }
        }
        return best?.cluster
    }

    private static func resolveCandidate(_ rawPath: String, candidateMap: [String: SmartFolderCandidate], candidates: [SmartFolderCandidate]) -> SmartFolderCandidate? {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let exact = candidateMap[trimmed.lowercased()] { return exact }
        return candidates.first {
            $0.displayName.caseInsensitiveCompare(trimmed) == .orderedSame
                || $0.folderPath.split(separator: "/").last.map(String.init)?.caseInsensitiveCompare(trimmed) == .orderedSame
        }
    }

    private static func extractJsonObject(from raw: String) -> String? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            let lines = cleaned.components(separatedBy: .newlines)
            cleaned = lines
                .drop(while: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("```") })
                .reversed()
                .drop(while: { $0.trimmingCharacters(in: .whitespaces).hasPrefix("```") })
                .reversed()
                .joined(separator: "\n")
        }
        guard let start = cleaned.firstIndex(of: "{"), let end = cleaned.lastIndex(of: "}"), start <= end else { return nil }
        return String(cleaned[start...end])
    }

    private static func senderDomain(from address: String) -> String {
        let parts = address.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: "@")
        return parts.count == 2 ? String(parts[1]).lowercased() : ""
    }

    private static func extractSubjectKeywords(from subject: String) -> [String] {
        let stopWords: Set<String> = ["re", "fwd", "fw", "the", "and", "for", "with", "your", "please", "from", "this", "that"]
        let tokens = subject.replacingOccurrences(of: "[", with: " ").replacingOccurrences(of: "]", with: " ")
            .components(separatedBy: CharacterSet.whitespacesAndNewlines.union(.punctuationCharacters))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.count >= 2 && !stopWords.contains($0.lowercased()) }
        var unique: [String] = []
        var seen: Set<String> = []
        for token in tokens {
            let key = token.lowercased()
            if !seen.contains(key) { seen.insert(key); unique.append(token) }
            if unique.count >= 3 { break }
        }
        return unique
    }

    private static func sanitizeLine(_ text: String) -> String {
        text.replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\"", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
