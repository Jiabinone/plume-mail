import Foundation
import PlumeModels

public enum HarvestedSocialPlatform: String, CaseIterable, Codable, Sendable, Equatable, Hashable, Identifiable {
    case linkedin
    case github
    case twitterX
    case website

    public var id: String { rawValue }
}

public struct HarvestedSocialLink: Codable, Sendable, Equatable, Hashable, Identifiable {
    public var id: String { "\(platform.rawValue):\(urlString)" }
    public var platform: HarvestedSocialPlatform
    public var urlString: String
    public var label: String

    public init(platform: HarvestedSocialPlatform, urlString: String, label: String) {
        self.platform = platform
        self.urlString = urlString
        self.label = label
    }
}

public struct HarvestedContactCard: Codable, Sendable, Identifiable, Equatable, Hashable {
    public var id: String
    public var email: String
    public var displayName: String
    public var jobTitle: String?
    public var company: String?
    public var phones: [String]
    public var wechatId: String?
    public var location: String?
    public var socialLinks: [HarvestedSocialLink]
    public var sourceMessageId: String
    public var sourceSubject: String
    public var extractedAtTs: Int64
    public var confidence: Double
    public var isExistingContact: Bool
    public var isEnrichable: Bool
    public var isDismissed: Bool
    public var isMerged: Bool
    public var isDemoSample: Bool

    public init(
        email: String,
        displayName: String = "",
        jobTitle: String? = nil,
        company: String? = nil,
        phones: [String] = [],
        wechatId: String? = nil,
        location: String? = nil,
        socialLinks: [HarvestedSocialLink] = [],
        sourceMessageId: String = "",
        sourceSubject: String = "",
        extractedAtTs: Int64 = 0,
        confidence: Double = 0.0,
        isExistingContact: Bool = false,
        isEnrichable: Bool = true,
        isDismissed: Bool = false,
        isMerged: Bool = false,
        isDemoSample: Bool = false
    ) {
        let normalized = ContactsDirectoryBuilder.normalizeEmail(email)
        self.id = normalized
        self.email = normalized
        self.displayName = ContactsDirectoryBuilder.cleanDisplayName(displayName, email: normalized)
        self.jobTitle = jobTitle?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        self.company = company?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        self.phones = phones
        self.wechatId = wechatId?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        self.location = location?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty
        self.socialLinks = socialLinks
        self.sourceMessageId = sourceMessageId
        self.sourceSubject = sourceSubject
        self.extractedAtTs = extractedAtTs
        self.confidence = min(1.0, max(0.0, confidence))
        self.isExistingContact = isExistingContact
        self.isEnrichable = isEnrichable
        self.isDismissed = isDismissed
        self.isMerged = isMerged
        self.isDemoSample = isDemoSample
    }

    public var effectiveName: String {
        displayName.isEmpty ? email : displayName
    }

    public var hasRichFields: Bool {
        jobTitle != nil
            || company != nil
            || !phones.isEmpty
            || wechatId != nil
            || location != nil
            || !socialLinks.isEmpty
    }

    public var hasRoleOrCompany: Bool {
        jobTitle != nil || company != nil
    }

    public var roleSummary: String? {
        switch (jobTitle, company) {
        case let (.some(title), .some(comp)):
            return "\(title) · \(comp)"
        case let (.some(title), .none):
            return title
        case let (.none, .some(comp)):
            return comp
        case (.none, .none):
            return nil
        }
    }

    public var confidencePercent: Int {
        Int((min(1.0, max(0.0, confidence)) * 100.0).rounded())
    }
}

public enum SignatureHarvesterFilter: String, CaseIterable, Identifiable, Sendable {
    case all
    case hasPhone
    case hasTitleOrCompany
    case newOrEnrichable
    case dismissed

    public var id: String { rawValue }
}

public struct SignatureHarvesterSummary: Equatable, Sendable {
    public var totalCards: Int
    public var withPhoneCount: Int
    public var withRoleCount: Int
    public var newContactCount: Int
    public var enrichableCount: Int
    public var mergedCount: Int

    public init(
        totalCards: Int,
        withPhoneCount: Int,
        withRoleCount: Int,
        newContactCount: Int,
        enrichableCount: Int,
        mergedCount: Int
    ) {
        self.totalCards = totalCards
        self.withPhoneCount = withPhoneCount
        self.withRoleCount = withRoleCount
        self.newContactCount = newContactCount
        self.enrichableCount = enrichableCount
        self.mergedCount = mergedCount
    }

    public static func summarize(_ cards: [HarvestedContactCard]) -> SignatureHarvesterSummary {
        let active = cards.filter { !$0.isDismissed }
        let withPhone = active.filter { !$0.phones.isEmpty }.count
        let withRole = active.filter { $0.hasRoleOrCompany }.count
        let newCount = active.filter { !$0.isExistingContact && !$0.isMerged }.count
        let enrichable = active.filter { $0.isExistingContact && $0.isEnrichable && !$0.isMerged }.count
        let merged = active.filter { $0.isMerged }.count
        return SignatureHarvesterSummary(
            totalCards: active.count,
            withPhoneCount: withPhone,
            withRoleCount: withRole,
            newContactCount: newCount,
            enrichableCount: enrichable,
            mergedCount: merged
        )
    }
}

private extension String {
    var nilIfEmpty: String? {
        isEmpty ? nil : self
    }
}

// MARK: - Filtering, Portability Export & Demo Showcase

public extension SignatureHarvesterEngine {
    static func filterCards(
        _ cards: [HarvestedContactCard],
        filter: SignatureHarvesterFilter,
        query: String
    ) -> [HarvestedContactCard] {
        let folded = query
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)

        return cards.filter { card in
            switch filter {
            case .all:
                guard !card.isDismissed else { return false }
            case .hasPhone:
                guard !card.isDismissed && !card.phones.isEmpty else { return false }
            case .hasTitleOrCompany:
                guard !card.isDismissed && card.hasRoleOrCompany else { return false }
            case .newOrEnrichable:
                guard !card.isDismissed && !card.isMerged && (!card.isExistingContact || card.isEnrichable) else {
                    return false
                }
            case .dismissed:
                guard card.isDismissed else { return false }
            }

            guard !folded.isEmpty else { return true }
            let haystack = [
                card.displayName,
                card.email,
                card.jobTitle ?? "",
                card.company ?? "",
                card.wechatId ?? "",
                card.location ?? "",
                card.sourceSubject,
                card.phones.joined(separator: " "),
                card.socialLinks.map(\.urlString).joined(separator: " "),
            ]
            .joined(separator: " ")
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            return haystack.contains(folded)
        }
    }

    static func exportVCard(_ cards: [HarvestedContactCard]) -> String {
        var blocks: [String] = []
        blocks.reserveCapacity(cards.count)

        for card in cards {
            let email = ContactsDirectoryBuilder.normalizeEmail(card.email)
            guard !email.isEmpty else { continue }
            let display = card.effectiveName
            let escapedFN = escapeVCardText(display)
            let structuredN = structuredVCardName(from: card.displayName)

            var lines = [
                "BEGIN:VCARD",
                "VERSION:3.0",
                "FN:\(escapedFN)",
                "N:\(structuredN)",
            ]

            if let company = card.company, !company.isEmpty {
                lines.append("ORG:\(escapeVCardText(company))")
            }
            if let title = card.jobTitle, !title.isEmpty {
                lines.append("TITLE:\(escapeVCardText(title))")
            }
            for phone in card.phones {
                lines.append("TEL;TYPE=CELL:\(phone)")
            }
            lines.append("EMAIL;TYPE=INTERNET:\(email)")

            if let primaryUrl = card.socialLinks.first(where: { $0.platform == .website }) ?? card.socialLinks.first {
                lines.append("URL:\(primaryUrl.urlString)")
            }
            if let location = card.location, !location.isEmpty {
                lines.append("ADR;TYPE=WORK:;;\(escapeVCardText(location));;;;")
            }

            var noteParts: [String] = []
            if let wechat = card.wechatId, !wechat.isEmpty {
                noteParts.append("WeChat: \(wechat)")
            }
            for link in card.socialLinks where link.platform != .website {
                noteParts.append("\(link.label): \(link.urlString)")
            }
            if !noteParts.isEmpty {
                lines.append("NOTE:\(escapeVCardText(noteParts.joined(separator: "\n")))")
            }

            lines.append("END:VCARD")
            blocks.append(lines.joined(separator: "\r\n"))
        }

        guard !blocks.isEmpty else { return "" }
        return blocks.joined(separator: "\r\n") + "\r\n"
    }

    static func exportCSV(_ cards: [HarvestedContactCard]) -> String {
        var rows = ["name,email,title,company,phones,wechat,location,social_links,source_subject"]
        rows.reserveCapacity(cards.count + 1)

        for card in cards {
            let cells = [
                card.displayName,
                card.email,
                card.jobTitle ?? "",
                card.company ?? "",
                card.phones.joined(separator: " ; "),
                card.wechatId ?? "",
                card.location ?? "",
                card.socialLinks.map(\.urlString).joined(separator: " ; "),
                card.sourceSubject,
            ].map { escapeCSVField(ContactsPortabilityCodec.sanitizeCSVFormulaCell($0)) }
            rows.append(cells.joined(separator: ","))
        }

        return rows.joined(separator: "\n") + "\n"
    }

    static func demoShowcaseCards(
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        localeCode: String = "en"
    ) -> [HarvestedContactCard] {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        return [
            HarvestedContactCard(
                email: "zhiyao.lin@studio.example.com",
                displayName: isZh ? "林知遥" : "Lin Zhiyao",
                jobTitle: isZh ? "创始合伙人" : "Founding Partner",
                company: isZh ? "红杉前瞻基金" : "Sequoia Frontier",
                phones: ["+86 138 0013 8000"],
                wechatId: "linzhiyao_vc",
                location: isZh ? "上海市静安区" : "Shanghai, China",
                socialLinks: [
                    HarvestedSocialLink(platform: .linkedin, urlString: "https://linkedin.com/in/zhiyaolin", label: "LinkedIn"),
                    HarvestedSocialLink(platform: .twitterX, urlString: "https://x.com/zhiyaolin", label: "X"),
                ],
                sourceMessageId: "demo-msg-1",
                sourceSubject: isZh ? "Q1 投后复盘与生态合作" : "Q1 Portfolio Sync & Partnership",
                extractedAtTs: nowTs - 1_800,
                confidence: 0.96,
                isExistingContact: true,
                isEnrichable: true,
                isDemoSample: true
            ),
            HarvestedContactCard(
                email: "elena.vance@apexlabs.ai",
                displayName: "Elena Vance",
                jobTitle: isZh ? "工程副总裁" : "VP of Engineering",
                company: "Apex Labs, Inc.",
                phones: ["+1 (415) 555-0192"],
                wechatId: "elena_apex",
                location: "San Francisco, CA",
                socialLinks: [
                    HarvestedSocialLink(platform: .github, urlString: "https://github.com/elenavance", label: "GitHub"),
                    HarvestedSocialLink(platform: .website, urlString: "https://apexlabs.ai", label: "Website"),
                ],
                sourceMessageId: "demo-msg-2",
                sourceSubject: isZh ? "Rust Core SDK 架构评审邀请" : "Rust Core SDK Architecture Review",
                extractedAtTs: nowTs - 5_400,
                confidence: 0.94,
                isExistingContact: false,
                isEnrichable: true,
                isDemoSample: true
            ),
            HarvestedContactCard(
                email: "david@partner.dev",
                displayName: isZh ? "吴大卫 (David Wu)" : "David Wu",
                jobTitle: isZh ? "首席技术架构师" : "Principal Systems Architect",
                company: "Partner Cloud",
                phones: ["+1 650 555 0148", "+86 139 2211 4400"],
                wechatId: "davidwu_arch",
                location: isZh ? "新加坡" : "Singapore",
                socialLinks: [
                    HarvestedSocialLink(platform: .github, urlString: "https://github.com/davidwu", label: "GitHub"),
                ],
                sourceMessageId: "demo-msg-3",
                sourceSubject: isZh ? "IMAP IDLE 长连接压测数据" : "IMAP IDLE Benchmark Results",
                extractedAtTs: nowTs - 14_400,
                confidence: 0.91,
                isExistingContact: true,
                isEnrichable: true,
                isDemoSample: true
            ),
            HarvestedContactCard(
                email: "claire.oconnor@veritaslaw.llp",
                displayName: "Claire O'Connor",
                jobTitle: isZh ? "高级知识产权顾问" : "Senior IP Counsel",
                company: "Veritas Law LLP",
                phones: ["+44 20 7946 0821"],
                location: "London",
                socialLinks: [
                    HarvestedSocialLink(platform: .linkedin, urlString: "https://linkedin.com/in/claireoconnor", label: "LinkedIn"),
                    HarvestedSocialLink(platform: .website, urlString: "https://veritaslaw.llp", label: "Website"),
                ],
                sourceMessageId: "demo-msg-4",
                sourceSubject: isZh ? "开源协议与隐私合规条款审阅" : "OSS License & Privacy Addendum Review",
                extractedAtTs: nowTs - 28_800,
                confidence: 0.89,
                isExistingContact: false,
                isEnrichable: true,
                isDemoSample: true
            ),
            HarvestedContactCard(
                email: "mika.tanaka@atelier-kaze.jp",
                displayName: isZh ? "田中美佳 (Mika Tanaka)" : "Mika Tanaka",
                jobTitle: isZh ? "设计总监" : "Design Director",
                company: isZh ? "风之设计工作室" : "Atelier Kaze Studio",
                phones: ["+81 3-5555-0194"],
                wechatId: "mikakaze_design",
                location: "Tokyo",
                socialLinks: [
                    HarvestedSocialLink(platform: .twitterX, urlString: "https://x.com/mikatanaka", label: "X"),
                    HarvestedSocialLink(platform: .website, urlString: "https://atelier-kaze.jp", label: "Website"),
                ],
                sourceMessageId: "demo-msg-5",
                sourceSubject: isZh ? "Plume Atelier 品牌视觉规范定稿" : "Plume Atelier Brand System Final",
                extractedAtTs: nowTs - 52_000,
                confidence: 0.90,
                isExistingContact: false,
                isEnrichable: true,
                isDemoSample: true
            ),
        ]
    }

    private static func escapeVCardText(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\r\n", with: "\\n")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\n")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
    }

    private static func structuredVCardName(from displayName: String) -> String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return ";;;;" }
        let parts = trimmed.split(separator: " ", omittingEmptySubsequences: true).map(String.init)
        if parts.count == 2, parts.allSatisfy({ $0.allSatisfy(\.isASCII) }) {
            return "\(escapeVCardText(parts[1]));\(escapeVCardText(parts[0]));;;"
        }
        return ";\(escapeVCardText(trimmed));;;"
    }

    private static func escapeCSVField(_ value: String) -> String {
        let needsQuotes = value.contains(",") || value.contains("\"") || value.contains("\n") || value.contains("\r")
        guard needsQuotes else { return value }
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }
}
