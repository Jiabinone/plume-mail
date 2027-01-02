import Foundation
import PlumeModels

// MARK: - Risk & Severity Taxonomy

/// Per-document commercial/legal risk level in cross-document synthesis.
public enum AttachmentsHubAiRiskLevel: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case low
    case medium
    case high

    public var id: String { rawValue }
    public var sortRank: Int { self == .low ? 0 : (self == .medium ? 1 : 2) }
    public var l10nKey: String { "hub_ai.risk.\(rawValue)" }
    public var sfSymbolName: String {
        switch self {
        case .low: "checkmark.shield"
        case .medium: "exclamationmark.circle"
        case .high: "exclamationmark.triangle.fill"
        }
    }
}

/// Severity level for cross-document discrepancy and missing-deliverable alerts.
public enum AttachmentsHubAiDiscrepancySeverity: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case high
    case medium
    case low

    public var id: String { rawValue }
    public var sortRank: Int { self == .low ? 0 : (self == .medium ? 1 : 2) }
    public var l10nKey: String { "hub_ai.severity.\(rawValue)" }
    public var sfSymbolName: String {
        switch self {
        case .high: "exclamationmark.triangle.fill"
        case .medium: "exclamationmark.circle.fill"
        case .low: "info.circle"
        }
    }
}

/// Cross-language outreach / briefing mode for the draft composer tab.
public enum AttachmentsHubAiOutreachMode: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case executivePackageBrief
    case vendorDiscrepancyClarification
    case signOffChecklist

    public var id: String { rawValue }
    public var l10nKey: String { "hub_ai.outreach.mode.\(rawValue)" }
    public var descL10nKey: String { "hub_ai.outreach.mode.\(rawValue).desc" }
    public var sfSymbolName: String {
        switch self {
        case .executivePackageBrief: "doc.richtext"
        case .vendorDiscrepancyClarification: "questionmark.bubble"
        case .signOffChecklist: "checklist.checked"
        }
    }
}

// MARK: - Document Input & Matrix Models

/// Normalized attachment document payload passed into the cross-document synthesizer.
public struct AttachmentsHubAiDocInput: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var filename: String
    public var contentType: String
    public var sizeBytes: UInt64
    public var messageId: String
    public var threadId: String
    public var subject: String
    public var sender: String
    public var extractedText: String
    public var detectedLanguage: String

    public var hasExtractedContent: Bool {
        !extractedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public init(
        id: String, filename: String, contentType: String, sizeBytes: UInt64,
        messageId: String, threadId: String, subject: String, sender: String,
        extractedText: String, detectedLanguage: String
    ) {
        self.id = id; self.filename = filename; self.contentType = contentType; self.sizeBytes = sizeBytes
        self.messageId = messageId; self.threadId = threadId; self.subject = subject; self.sender = sender
        self.extractedText = extractedText; self.detectedLanguage = detectedLanguage
    }
}

/// Structured per-document comparison row inside the bilingual comparison matrix.
public struct AttachmentsHubAiMatrixRow: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { attachmentId }
    public var attachmentId: String
    public var filename: String
    public var detectedLanguage: String
    public var scope: String
    public var commercialTerms: String
    public var keyDates: String
    public var riskLevel: AttachmentsHubAiRiskLevel
    public var translatedTakeaway: String

    public init(
        attachmentId: String, filename: String, detectedLanguage: String,
        scope: String, commercialTerms: String, keyDates: String,
        riskLevel: AttachmentsHubAiRiskLevel, translatedTakeaway: String
    ) {
        self.attachmentId = attachmentId; self.filename = filename; self.detectedLanguage = detectedLanguage
        self.scope = scope; self.commercialTerms = commercialTerms; self.keyDates = keyDates
        self.riskLevel = riskLevel; self.translatedTakeaway = translatedTakeaway
    }
}

/// Cross-document commercial, timeline, currency, or deliverable mismatch alert.
public struct AttachmentsHubAiDiscrepancy: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var severity: AttachmentsHubAiDiscrepancySeverity
    public var category: String
    public var title: String
    public var detail: String
    public var affectedFilenames: [String]
    public var recommendedResolution: String

    public init(
        id: String = UUID().uuidString, severity: AttachmentsHubAiDiscrepancySeverity,
        category: String, title: String, detail: String,
        affectedFilenames: [String], recommendedResolution: String
    ) {
        self.id = id; self.severity = severity; self.category = category
        self.title = title; self.detail = detail
        self.affectedFilenames = affectedFilenames; self.recommendedResolution = recommendedResolution
    }
}

// MARK: - Fact Guard Models

public struct AttachmentsHubAiFactGuardItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var token: String
    public var category: String
    public var isPreserved: Bool

    public init(id: String? = nil, token: String, category: String, isPreserved: Bool) {
        self.id = id ?? "\(category):\(token)"
        self.token = token; self.category = category; self.isPreserved = isPreserved
    }
}

public struct AttachmentsHubAiFactGuardReport: Codable, Sendable, Equatable, Hashable {
    public var checkedCount: Int
    public var preservedCount: Int
    public var missingTokens: [String]
    public var passed: Bool
    public var items: [AttachmentsHubAiFactGuardItem]

    public init(
        checkedCount: Int, preservedCount: Int, missingTokens: [String],
        passed: Bool, items: [AttachmentsHubAiFactGuardItem] = []
    ) {
        self.checkedCount = checkedCount; self.preservedCount = preservedCount
        self.missingTokens = missingTokens; self.passed = passed; self.items = items
    }

    public static let empty = AttachmentsHubAiFactGuardReport(
        checkedCount: 0, preservedCount: 0, missingTokens: [], passed: true, items: []
    )
}

// MARK: - Synthesis & Outreach Draft Results

public struct AttachmentsHubAiSynthesisResult: Codable, Sendable, Equatable, Hashable {
    public var headline: String
    public var executiveSummary: String
    public var parallelSummary: String
    public var targetLanguage: String
    public var matrixRows: [AttachmentsHubAiMatrixRow]
    public var discrepancies: [AttachmentsHubAiDiscrepancy]
    public var missingDeliverables: [String]
    public var factGuard: AttachmentsHubAiFactGuardReport
    public var usedLiveAi: Bool
    public var cached: Bool
    public var generatedAt: Int64
    public var glossaryTermCount: Int

    public init(
        headline: String, executiveSummary: String, parallelSummary: String, targetLanguage: String,
        matrixRows: [AttachmentsHubAiMatrixRow], discrepancies: [AttachmentsHubAiDiscrepancy],
        missingDeliverables: [String], factGuard: AttachmentsHubAiFactGuardReport,
        usedLiveAi: Bool, cached: Bool = false,
        generatedAt: Int64 = Int64(Date().timeIntervalSince1970), glossaryTermCount: Int = 0
    ) {
        self.headline = headline; self.executiveSummary = executiveSummary
        self.parallelSummary = parallelSummary; self.targetLanguage = targetLanguage
        self.matrixRows = matrixRows; self.discrepancies = discrepancies
        self.missingDeliverables = missingDeliverables; self.factGuard = factGuard
        self.usedLiveAi = usedLiveAi; self.cached = cached
        self.generatedAt = generatedAt; self.glossaryTermCount = glossaryTermCount
    }
}

public struct AttachmentsHubAiDraftResult: Codable, Sendable, Equatable, Hashable {
    public var mode: AttachmentsHubAiOutreachMode
    public var subject: String
    public var body: String
    public var targetLanguage: String
    public var backTranslationSubject: String
    public var backTranslation: String
    public var factGuard: AttachmentsHubAiFactGuardReport
    public var usedLiveAi: Bool
    public var cached: Bool
    public var glossaryTermCount: Int

    public init(
        mode: AttachmentsHubAiOutreachMode, subject: String, body: String, targetLanguage: String,
        backTranslationSubject: String, backTranslation: String,
        factGuard: AttachmentsHubAiFactGuardReport, usedLiveAi: Bool,
        cached: Bool = false, glossaryTermCount: Int = 0
    ) {
        self.mode = mode; self.subject = subject; self.body = body; self.targetLanguage = targetLanguage
        self.backTranslationSubject = backTranslationSubject; self.backTranslation = backTranslation
        self.factGuard = factGuard; self.usedLiveAi = usedLiveAi
        self.cached = cached; self.glossaryTermCount = glossaryTermCount
    }
}

/// 6-hour TTL persistent SQLite cache envelope wrapping live AI synthesis or draft payloads.
public struct AttachmentsHubAiCacheEnvelope<Payload: Codable & Sendable & Equatable>: Codable, Sendable, Equatable {
    public var cachedAtTs: Int64
    public var ttlSeconds: Int64
    public var payload: Payload

    public init(
        cachedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        ttlSeconds: Int64 = 21_600,
        payload: Payload
    ) {
        self.cachedAtTs = cachedAtTs; self.ttlSeconds = ttlSeconds; self.payload = payload
    }

    public func isExpired(nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> Bool {
        nowTs - cachedAtTs > ttlSeconds
    }
}

// MARK: - High-Fidelity --demo Multi-Language Package Fixtures

enum AttachmentsHubAiDemoFixtures {
    static func bundle(localeCode: String) -> (items: [IndexedAttachmentItem], inputs: [AttachmentsHubAiDocInput]) {
        let now = Int64(Date().timeIntervalSince1970)
        let msaText = """
        ACME CLOUD MASTER SERVICES AGREEMENT (MSA-2027-01)
        Parties: Plume Studio Inc. & Acme Cloud Japan KK.
        Annual Subscription Fee: $48,000 USD (v2.1 pricing schedule).
        Payment Terms: Net-30 from invoice receipt; late fee 1.5%/month.
        Effective Date: 2027-03-01 | Term: 12 months | Uptime SLA: 99.95%.
        Note: Signed Exhibit B (Security & DPA Addendum) and SLA Escalation Matrix not yet attached.
        """
        let quoteText = """
        株式会社アクメクラウド 御見積書 (見積番号: QT-2027-088)
        発行日: 2027-02-18 / 有効期限: 2027-03-15
        合計金額: ¥7,200,000 JPY（年額・税抜）
        支払条件: Net-45（請求書発行翌月末払い）
        中途解約違約金: 残存期間契約額の 15% を申し受けます。
        導入開始予定: 2027-03-15（MSA 締結完了後）
        """
        let scheduleText = """
        Milestone,Owner,TargetDate,BudgetCap,AcceptanceCriteria
        M1 环境开通与SSO联调,Infra,2027-02-28,¥340000 CNY,完成 Okta SAML 登录与日志审计验收
        M2 生产集群压测与SLA验证,SRE,2027-03-10,$48000 USD,达到 99.95% 可用性并提交压测报告
        M3 合同用印与DPA归档,Legal,2027-03-01,N/A,补齐 Exhibit B 安全附录签字页及发票税号
        """
        let items: [IndexedAttachmentItem] = [
            IndexedAttachmentItem(
                messageId: "demo-crossdoc-msg-1", accountId: "demo-acct", partId: "acme-cloud-msa-2027",
                filename: "Acme_Cloud_MSA_2027.pdf", contentType: "application/pdf", sizeBytes: 418_200,
                category: .pdfInvoice, senderName: "Kenji Takahashi (Acme Legal)", senderAddr: "legal@acmecloud.jp",
                subject: "Q1 Enterprise Cloud Renewal — MSA, Quote & Delivery Schedule", messageDateTs: now - 7_200
            ),
            IndexedAttachmentItem(
                messageId: "demo-crossdoc-msg-1", accountId: "demo-acct", partId: "tokyo-vendor-quote-q1",
                filename: "Tokyo_Vendor_Quote_Q1.pdf", contentType: "application/pdf", sizeBytes: 264_500,
                category: .pdfInvoice, senderName: "Kenji Takahashi (Acme Sales)", senderAddr: "sales@acmecloud.jp",
                subject: "Q1 Enterprise Cloud Renewal — MSA, Quote & Delivery Schedule", messageDateTs: now - 5_400
            ),
            IndexedAttachmentItem(
                messageId: "demo-crossdoc-msg-1", accountId: "demo-acct", partId: "q1-delivery-schedule-csv",
                filename: "Q1_交付排期与验收标准.csv", contentType: "text/csv", sizeBytes: 18_400,
                category: .documents, senderName: "Lin Wei (Delivery PM)", senderAddr: "linwei@plumestudio.dev",
                subject: "Q1 Enterprise Cloud Renewal — MSA, Quote & Delivery Schedule", messageDateTs: now - 3_600
            ),
        ]
        let inputs = zip(items, [msaText, quoteText, scheduleText]).map { item, txt in
            AttachmentsHubAiEngine.makeDocInput(item: item, extractedText: txt, threadId: "demo-crossdoc-thread-1")
        }
        _ = localeCode
        return (items, inputs)
    }

    static func synthesisResult(
        docs: [AttachmentsHubAiDocInput],
        targetLanguage: TranslationTargetLanguage,
        uiLocaleCode: String,
        glossaryTermCount: Int
    ) -> AttachmentsHubAiSynthesisResult {
        let isZhUi = AttachmentsHubAiL10n.resolvedLocaleCode(from: uiLocaleCode) == "zh-Hans"
        let isTargetZh = targetLanguage == .zhHans
        let headline = isZhUi
            ? "3 份跨语种附件存在币种汇率偏差（$48,000 vs ¥7,200,000）、账期冲突（Net-30 vs Net-45）及交付前置倒挂"
            : "3-Doc Cross-Language Audit: Currency Drift ($48,000 vs ¥7,200,000), Net-30 vs Net-45 Conflict & Timeline Inversion"
        let execSummary = isZhUi
            ? "综合 EN 主协议《Acme_Cloud_MSA_2027.pdf》、JA 报价单《Tokyo_Vendor_Quote_Q1.pdf》与 ZH 排期表《Q1_交付排期与验收标准.csv》，三方在关键商务与排期节点存在明显不一致：MSA 约定 $48,000 USD / Net-30，而日文报价单按 ¥7,200,000 JPY / Net-45 计价并附带 15% 提前解约违约金；此外排期表要求 2027-02-28 开通环境，早于 MSA 生效日 2027-03-01 与报价上线日 2027-03-15。"
            : "Synthesizing Acme_Cloud_MSA_2027.pdf (EN), Tokyo_Vendor_Quote_Q1.pdf (JA), and Q1_交付排期与验收标准.csv (ZH) reveals three material conflicts: the MSA sets $48,000 USD on Net-30 terms whereas the Japanese quote bills ¥7,200,000 JPY on Net-45 with a 15% early-termination penalty; furthermore, M1 provisioning is scheduled for 2027-02-28 before the 2027-03-01 MSA effective date and 2027-03-15 quote kickoff."
        let parallelSummary: String = switch targetLanguage {
        case .zhHans: "综合英文主协议（$48,000 USD / Net-30）、日文报价单（¥7,200,000 JPY / Net-45，含 15% 违约金）与中文交付排期表（2027-02-28 开通，¥340,000 CNY 预算上限），发现跨文档币种口径、付款账期及上线时间线冲突，且缺少 Exhibit B 安全附录与 DPA 签字页。"
        case .ja: "英語MSA（$48,000 USD・Net-30）、日本語見積書（¥7,200,000 JPY・Net-45・中途解約違約金15%）、中国語スケジュール表（2027-02-28開始・¥340,000 CNY上限）を統合分析した結果、通貨・支払サイト・開始日程の矛盾とExhibit B/DPA署名ページの欠落が確認されました。"
        case .en: "Cross-document synthesis of the EN MSA ($48,000 USD / Net-30), JA Quote (¥7,200,000 JPY / Net-45 with 15% exit fee), and ZH Schedule (2027-02-28 kickoff, ¥340,000 CNY cap) flags currency/payment-term mismatches, schedule inversion, and missing Exhibit B & DPA signature pages."
        default: "[\(targetLanguage.nativeName)] Cross-doc synthesis: MSA $48,000 USD (Net-30) vs Quote ¥7,200,000 JPY (Net-45, 15% fee); schedule 2027-02-28 vs 2027-03-01 / 2027-03-15; missing Exhibit B & DPA."
        }
        let rows: [AttachmentsHubAiMatrixRow] = docs.map { doc in
            switch doc.filename {
            case "Acme_Cloud_MSA_2027.pdf":
                return AttachmentsHubAiMatrixRow(
                    attachmentId: doc.id, filename: doc.filename, detectedLanguage: "en",
                    scope: isZhUi ? "企业云主服务框架协议与 99.95% SLA" : "Enterprise Cloud MSA & 99.95% Uptime SLA",
                    commercialTerms: "$48,000 USD · Net-30 · 1.5%/mo late fee · v2.1", keyDates: "2027-03-01 (Effective, 12m)",
                    riskLevel: .high,
                    translatedTakeaway: isTargetZh ? "英文主协议锁定 $48,000 USD 与 Net-30 账期，但尚缺 Exhibit B 安全/DPA 附录。" : "MSA locks $48,000 USD and Net-30, while Exhibit B (Security/DPA) remains unattached."
                )
            case "Tokyo_Vendor_Quote_Q1.pdf":
                return AttachmentsHubAiMatrixRow(
                    attachmentId: doc.id, filename: doc.filename, detectedLanguage: "ja",
                    scope: isZhUi ? "日本供应商 Q1 年付报价（QT-2027-088）" : "Japan Vendor Q1 Annual Quote (QT-2027-088)",
                    commercialTerms: "¥7,200,000 JPY · Net-45 · 15% early-exit fee", keyDates: "2027-02-18 (Issue) · 2027-03-15 (Valid/Start)",
                    riskLevel: .high,
                    translatedTakeaway: isTargetZh ? "日文报价改为 ¥7,200,000 JPY 与 Net-45，并新增 15% 残存期解约违约金。" : "Quote bills ¥7,200,000 JPY on Net-45 and introduces a 15% remaining-term exit penalty."
                )
            default:
                return AttachmentsHubAiMatrixRow(
                    attachmentId: doc.id, filename: doc.filename, detectedLanguage: "zh-Hans",
                    scope: isZhUi ? "M1-M3 交付排期、SSO 与压测验收" : "M1–M3 Delivery Milestones, SSO & Load-Test UAT",
                    commercialTerms: "¥340,000 CNY (M1 cap) · $48,000 USD (M2 cap)", keyDates: "2027-02-28 (M1) · 2027-03-10 (M2) · 2027-03-01 (M3)",
                    riskLevel: .medium,
                    translatedTakeaway: isTargetZh ? "中文排期表要求 2027-02-28 开通 M1 环境，并要求 M3 补齐安全附录签字页。" : "Schedule targets 2027-02-28 for M1 provisioning and requires signed Exhibit B by M3."
                )
            }
        }
        let discrepancies: [AttachmentsHubAiDiscrepancy] = [
            AttachmentsHubAiDiscrepancy(
                id: "demo-disc-terms", severity: .high, category: "payment_terms",
                title: isZhUi ? "付款账期与币种冲突：Net-30 ($48,000) vs Net-45 (¥7,200,000)" : "Currency & Payment Conflict: Net-30 ($48,000) vs Net-45 (¥7,200,000)",
                detail: isZhUi ? "MSA 约定 $48,000 USD 与 Net-30，而日文报价单 QT-2027-088 写明 ¥7,200,000 JPY 与 Net-45，同时排期表混用 ¥340,000 CNY 与 $48,000 USD，且报价单新增 15% 解约违约金。" : "MSA specifies $48,000 USD / Net-30, Tokyo Quote QT-2027-088 specifies ¥7,200,000 JPY / Net-45 plus a 15% exit fee, and the CSV mixes ¥340,000 CNY and $48,000 USD.",
                affectedFilenames: ["Acme_Cloud_MSA_2027.pdf", "Tokyo_Vendor_Quote_Q1.pdf", "Q1_交付排期与验收标准.csv"],
                recommendedResolution: isZhUi ? "统一结算币种与锁定汇率（明确 USD 或 JPY），并在主协议与报价单中统一为 Net-30 或 Net-45，明确是否豁免 15% 违约金。" : "Lock billing currency and FX rate in one governing schedule, align Net-30 vs Net-45, and clarify the 15% exit fee."
            ),
            AttachmentsHubAiDiscrepancy(
                id: "demo-disc-dates", severity: .medium, category: "timeline",
                title: isZhUi ? "交付启动倒挂：M1 (2027-02-28) 早于 MSA 生效 (2027-03-01)" : "Schedule Inversion: M1 (2027-02-28) Precedes MSA (2027-03-01)",
                detail: isZhUi ? "排期表要求 2027-02-28 完成 M1 环境开通、2027-03-10 压测，但 MSA 2027-03-01 才生效且日文报价写明 2027-03-15 才开始导入。" : "CSV sets M1 kickoff on 2027-02-28 and M2 on 2027-03-10, prior to MSA effective date 2027-03-01 and Quote kickoff 2027-03-15.",
                affectedFilenames: ["Acme_Cloud_MSA_2027.pdf", "Tokyo_Vendor_Quote_Q1.pdf", "Q1_交付排期与验收标准.csv"],
                recommendedResolution: isZhUi ? "将 M1 顺延至 MSA 签署后（2027-03-05），或签署临时预启动授权函。" : "Shift M1 post-signature (e.g., 2027-03-05) or issue a written early-access authorization."
            ),
        ]
        let missing = isZhUi
            ? ["缺少《Acme_Cloud_MSA_2027.pdf》提及的 Exhibit B（Security & DPA Addendum）签字附件", "缺少 99.95% SLA 故障响应与赔付升级附表（SLA Escalation Matrix）", "日文报价单 QT-2027-088 未标注含税总额与开票税号（Tax ID）"]
            : ["Missing signed Exhibit B (Security & DPA Addendum) referenced in Acme_Cloud_MSA_2027.pdf", "Missing 99.95% SLA Escalation Matrix & service-credit schedule", "Tax registration ID & tax-inclusive breakdown absent on Quote QT-2027-088"]
        let combinedOut = ([headline, execSummary, parallelSummary] + rows.flatMap { [$0.commercialTerms, $0.keyDates, $0.translatedTakeaway] } + discrepancies.map(\.detail)).joined(separator: "\n")
        return AttachmentsHubAiSynthesisResult(
            headline: headline, executiveSummary: execSummary, parallelSummary: parallelSummary,
            targetLanguage: targetLanguage.rawValue, matrixRows: rows, discrepancies: discrepancies,
            missingDeliverables: missing, factGuard: AttachmentsHubAiEngine.verifyFactGuard(docs: docs, outputText: combinedOut),
            usedLiveAi: false, cached: false, glossaryTermCount: glossaryTermCount
        )
    }

    static func outreachDraft(
        docs: [AttachmentsHubAiDocInput],
        synthesis: AttachmentsHubAiSynthesisResult,
        mode: AttachmentsHubAiOutreachMode,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage,
        glossaryTermCount: Int,
        factTokens: String
    ) -> AttachmentsHubAiDraftResult {
        let filenames = docs.map(\.filename).joined(separator: ", ")
        let isTargetZh = targetLanguage == .zhHans
        let isNativeZh = nativeLanguage == .zhHans
        let (subject, body): (String, String) = switch (mode, isTargetZh) {
        case (.executivePackageBrief, false):
            ("Executive Cross-Doc Brief: \(docs.count) Attachments (\(docs.first?.filename ?? "Package"))",
             "Team,\n\nPlease find the cross-document synthesis covering \(filenames):\n\nKey Verdict: \(synthesis.headline)\n\nSummary:\n\(synthesis.parallelSummary)\n\nKey Figures Verified: \(factTokens.isEmpty ? "See matrix" : factTokens)\n\nRecommended Actions:\n\(synthesis.discrepancies.enumerated().map { "\($0.offset + 1). [\($0.element.severity.rawValue.uppercased())] \($0.element.title) — \($0.element.recommendedResolution)" }.joined(separator: "\n"))")
        case (.executivePackageBrief, true):
            ("【跨文档综合汇报】\(docs.count) 份附件比对与风险结论",
             "各位好：\n\n以下为针对 \(filenames) 的跨语种综合编译结论：\n\n核心结论：\(synthesis.headline)\n\n摘要说明：\n\(synthesis.parallelSummary)\n\n核验关键数值：\(factTokens.isEmpty ? "详见矩阵" : factTokens)\n\n建议处理事项：\n\(synthesis.discrepancies.enumerated().map { "\($0.offset + 1). [\($0.element.severity.rawValue.uppercased())] \($0.element.title) —— \($0.element.recommendedResolution)" }.joined(separator: "\n"))")
        case (.vendorDiscrepancyClarification, false):
            ("Clarification Needed: Discrepancies Across \(docs.first?.filename ?? "MSA") & Quote",
             "Hi \(docs.first?.sender ?? "Team"),\n\nThank you for sending \(filenames). Before finalizing signature, please help reconcile the following items:\n\n\(synthesis.discrepancies.enumerated().map { "\($0.offset + 1). \($0.element.title): \($0.element.detail)\n   Proposed alignment: \($0.element.recommendedResolution)" }.joined(separator: "\n\n"))\n\n\(synthesis.missingDeliverables.isEmpty ? "" : "Missing items:\n" + synthesis.missingDeliverables.map { "- \($0)" }.joined(separator: "\n"))\n\nBest regards,")
        case (.vendorDiscrepancyClarification, true):
            ("关于 \(docs.first?.filename ?? "协议与报价单") 跨文档条款差异的澄清函",
             "\(docs.first?.sender ?? "供应商团队") 您好：\n\n感谢提供 \(filenames)。在推进正式签署前，烦请协助核对并统一以下差异项：\n\n\(synthesis.discrepancies.enumerated().map { "\($0.offset + 1). \($0.element.title)：\($0.element.detail)\n   建议口径：\($0.element.recommendedResolution)" }.joined(separator: "\n\n"))\n\n\(synthesis.missingDeliverables.isEmpty ? "" : "待补充附件：\n" + synthesis.missingDeliverables.map { "- \($0)" }.joined(separator: "\n"))\n\n祝好，")
        case (.signOffChecklist, false):
            ("[Sign-Off Checklist] Pre-Execution Audit (\(docs.count) Documents)",
             "Legal & Procurement Team,\n\nPre-execution checklist for \(filenames):\n\n1. Alignment: \(synthesis.discrepancies.first?.detail ?? "Confirm unified currency and Net terms.")\n2. Missing Deliverables:\n\(synthesis.missingDeliverables.isEmpty ? "- None flagged" : synthesis.missingDeliverables.map { "- [ ] \($0)" }.joined(separator: "\n"))\n3. Fact Guard Tokens: \(factTokens.isEmpty ? "N/A" : factTokens)\n\nPlease reply with sign-off confirmation.")
        case (.signOffChecklist, true):
            ("【法务/采购核验清单】签署前跨文档检查（共 \(docs.count) 份）",
             "法务及采购同事：\n\n针对 \(filenames) 的签署前核验清单如下：\n\n1. 商务与账期一致性：\(synthesis.discrepancies.first?.detail ?? "请确认币种、金额与账期一致。")\n2. 缺失交付物：\n\(synthesis.missingDeliverables.isEmpty ? "- 暂无缺失项" : synthesis.missingDeliverables.map { "- [ ] \($0)" }.joined(separator: "\n"))\n3. 关键数值与编号：\(factTokens.isEmpty ? "无" : factTokens)\n\n确认闭环后请回复同意用印。")
        }
        let (backSubject, backBody): (String, String) = if isNativeZh == isTargetZh {
            (subject, body)
        } else if isNativeZh {
            ("【母语回译核对】\(subject)", "模式：\(AttachmentsHubAiL10n.string(mode.l10nKey, localeCode: "zh-Hans"))\n涉及文档：\(filenames)\n\n\(synthesis.executiveSummary)\n\n核验数值：\(factTokens)")
        } else {
            ("[Back-Translation] \(subject)", "Mode: \(AttachmentsHubAiL10n.string(mode.l10nKey, localeCode: "en"))\nDocuments: \(filenames)\n\n\(synthesis.executiveSummary)\n\nKey figures: \(factTokens)")
        }
        return AttachmentsHubAiDraftResult(
            mode: mode, subject: subject, body: body, targetLanguage: targetLanguage.rawValue,
            backTranslationSubject: backSubject, backTranslation: backBody,
            factGuard: AttachmentsHubAiEngine.verifyFactGuard(docs: docs, outputText: "\(subject)\n\(body)"),
            usedLiveAi: false, cached: false, glossaryTermCount: glossaryTermCount
        )
    }
}
