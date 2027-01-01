import Foundation
import PlumeModels

// MARK: - Categories & Sort Orders

public enum ReplyTemplateCategory: String, Codable, Sendable, CaseIterable, Identifiable, Equatable, Hashable {
    case general = "general"
    case followUp = "follow_up"
    case meeting = "meeting"
    case support = "support"
    case gratitude = "gratitude"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .general: return "text.bubble"
        case .followUp: return "arrow.uturn.right.circle"
        case .meeting: return "calendar"
        case .support: return "lifepreserver"
        case .gratitude: return "heart"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        ReplyTemplatesStudioL10n.string("category.\(rawValue)", localeCode: localeCode)
    }
}

public enum ReplyTemplateSortOrder: String, Codable, Sendable, CaseIterable, Identifiable, Equatable {
    case usage = "usage"
    case updatedAt = "updated_at"
    case title = "title"
    case shortcut = "shortcut"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ReplyTemplatesStudioL10n.string("sort.\(rawValue)", localeCode: localeCode)
    }
}

// MARK: - Sidecar Metadata & Portable Bundle Models

public struct ReplyTemplateMetadata: Codable, Sendable, Equatable {
    public var templateId: String
    public var category: ReplyTemplateCategory
    public var isFavorite: Bool
    public var customTags: [String]

    enum CodingKeys: String, CodingKey {
        case templateId = "template_id"
        case category
        case isFavorite = "is_favorite"
        case customTags = "custom_tags"
    }

    public init(
        templateId: String,
        category: ReplyTemplateCategory = .general,
        isFavorite: Bool = false,
        customTags: [String] = []
    ) {
        self.templateId = templateId
        self.category = category
        self.isFavorite = isFavorite
        self.customTags = customTags
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.templateId = try c.decode(String.self, forKey: .templateId)
        self.category = try c.decodeIfPresent(ReplyTemplateCategory.self, forKey: .category) ?? .general
        self.isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        self.customTags = try c.decodeIfPresent([String].self, forKey: .customTags) ?? []
    }
}

public struct ReplyTemplatePortableItem: Codable, Sendable, Equatable, Identifiable {
    public var title: String
    public var shortcut: String
    public var body: String
    public var category: ReplyTemplateCategory
    public var isFavorite: Bool
    public var customTags: [String]

    public var id: String {
        let norm = ReplyTemplatesStudioEngine.sanitizeShortcut(shortcut)
        return norm.isEmpty ? "title:\(title.lowercased())" : "shortcut:\(norm)"
    }

    enum CodingKeys: String, CodingKey {
        case title, shortcut, body, category
        case isFavorite = "is_favorite"
        case customTags = "custom_tags"
    }

    public init(
        title: String,
        shortcut: String = "",
        body: String,
        category: ReplyTemplateCategory = .general,
        isFavorite: Bool = false,
        customTags: [String] = []
    ) {
        self.title = title
        self.shortcut = shortcut
        self.body = body
        self.category = category
        self.isFavorite = isFavorite
        self.customTags = customTags
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.title = try c.decode(String.self, forKey: .title)
        self.shortcut = try c.decodeIfPresent(String.self, forKey: .shortcut) ?? ""
        self.body = try c.decode(String.self, forKey: .body)
        self.category = try c.decodeIfPresent(ReplyTemplateCategory.self, forKey: .category) ?? .general
        self.isFavorite = try c.decodeIfPresent(Bool.self, forKey: .isFavorite) ?? false
        self.customTags = try c.decodeIfPresent([String].self, forKey: .customTags) ?? []
    }
}

public struct ReplyTemplateStudioBundle: Codable, Sendable, Equatable {
    public static let currentVersion = 1

    public var version: Int
    public var exportedAtTs: Int64
    public var items: [ReplyTemplatePortableItem]

    enum CodingKeys: String, CodingKey {
        case version
        case exportedAtTs = "exported_at_ts"
        case items
    }

    public init(
        version: Int = currentVersion,
        exportedAtTs: Int64 = Int64(Date().timeIntervalSince1970),
        items: [ReplyTemplatePortableItem]
    ) {
        self.version = version
        self.exportedAtTs = exportedAtTs
        self.items = items
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.version = try c.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion
        self.exportedAtTs = try c.decodeIfPresent(Int64.self, forKey: .exportedAtTs) ?? 0
        self.items = try c.decodeIfPresent([ReplyTemplatePortableItem].self, forKey: .items) ?? []
    }
}

public enum ReplyTemplateStudioImportError: Error, Sendable, Equatable {
    case invalidJSON
    case unsupportedVersion(Int)
    case emptyBundle

    public func localizedMessage(localeCode: String) -> String {
        switch self {
        case .invalidJSON:
            return ReplyTemplatesStudioL10n.string("import_error.invalid_json", localeCode: localeCode)
        case .unsupportedVersion(let ver):
            return ReplyTemplatesStudioL10n.format("import_error.unsupported_version", localeCode: localeCode, Int64(ver))
        case .emptyBundle:
            return ReplyTemplatesStudioL10n.string("import_error.empty_bundle", localeCode: localeCode)
        }
    }
}

public enum ReplyTemplateImportConflictPolicy: String, Codable, Sendable, CaseIterable, Identifiable {
    case skipConflicts = "skip"
    case overwriteExisting = "overwrite"

    public var id: String { rawValue }
}

public struct ReplyTemplateImportConflict: Sendable, Equatable, Identifiable {
    public enum Reason: String, Sendable, Equatable {
        case shortcut
        case title
    }

    public let incoming: ReplyTemplatePortableItem
    public let existing: ReplyTemplate
    public let reason: Reason

    public var id: String { "\(existing.id)|\(incoming.id)|\(reason.rawValue)" }

    public init(incoming: ReplyTemplatePortableItem, existing: ReplyTemplate, reason: Reason) {
        self.incoming = incoming
        self.existing = existing
        self.reason = reason
    }
}

public struct ReplyTemplateImportPlan: Sendable, Equatable {
    public let totalItems: Int
    public let newItems: [ReplyTemplatePortableItem]
    public let conflicts: [ReplyTemplateImportConflict]
    public let invalidItemsCount: Int
    public let policy: ReplyTemplateImportConflictPolicy

    public var insertCount: Int { newItems.count }
    public var conflictCount: Int { conflicts.count }
    public var skippedCount: Int { policy == .skipConflicts ? conflicts.count : 0 }
    public var updateCount: Int { policy == .overwriteExisting ? conflicts.count : 0 }

    public func skippedCount(for overridePolicy: ReplyTemplateImportConflictPolicy) -> Int {
        overridePolicy == .skipConflicts ? conflicts.count : 0
    }

    public func updateCount(for overridePolicy: ReplyTemplateImportConflictPolicy) -> Int {
        overridePolicy == .overwriteExisting ? conflicts.count : 0
    }

    public func actionableCount(for overridePolicy: ReplyTemplateImportConflictPolicy) -> Int {
        insertCount + updateCount(for: overridePolicy)
    }
}

// MARK: - Variable Descriptors & Preview Context

public struct ReplyTemplateVariableDescriptor: Sendable, Equatable, Identifiable {
    public let key: String
    public let token: String
    public let labelKey: String
    public let descriptionKey: String

    public var id: String { key }

    public init(key: String, labelKey: String, descriptionKey: String) {
        self.key = key
        self.token = "{{\(key)}}"
        self.labelKey = labelKey
        self.descriptionKey = descriptionKey
    }
}

public struct ReplyTemplatePreviewContext: Sendable, Equatable {
    public var recipientName: String
    public var recipientEmail: String
    public var subject: String
    public var myName: String
    public var date: Date
    public var customValues: [String: String]

    public init(
        recipientName: String = "",
        recipientEmail: String = "",
        subject: String = "",
        myName: String = "",
        date: Date = Date(),
        customValues: [String: String] = [:]
    ) {
        self.recipientName = recipientName
        self.recipientEmail = recipientEmail
        self.subject = subject
        self.myName = myName
        self.date = date
        self.customValues = customValues
    }

    public static func sample(localeCode: String) -> ReplyTemplatePreviewContext {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh {
            return ReplyTemplatePreviewContext(
                recipientName: "林致远",
                recipientEmail: "zhiyuan.lin@acme.example.com",
                subject: "Re: Q2 产品合作方案与排期确认",
                myName: "陈安宁",
                customValues: [
                    "company": "星云智造",
                    "project": "Q2 邮件协同工作流",
                    "deadline": "本周五 18:00",
                    "amount": "¥48,000",
                    "owner": "陈安宁",
                ]
            )
        }
        return ReplyTemplatePreviewContext(
            recipientName: "Alex Rivera",
            recipientEmail: "alex.rivera@acme.example.com",
            subject: "Re: Q2 Partnership Proposal & Timeline",
            myName: "Jordan Lee",
            customValues: [
                "company": "Acme Labs",
                "project": "Q2 Mail Workflow",
                "deadline": "Friday 5:00 PM",
                "amount": "$12,500",
                "owner": "Jordan Lee",
            ]
        )
    }
}

// MARK: - Studio Engine

public enum ReplyTemplatesStudioEngine: Sendable {
    public static let maxShortcutLength = 24

    public static let availableVariables: [ReplyTemplateVariableDescriptor] = [
        ReplyTemplateVariableDescriptor(
            key: "first_name",
            labelKey: "var.first_name",
            descriptionKey: "var.first_name.desc"
        ),
        ReplyTemplateVariableDescriptor(
            key: "name",
            labelKey: "var.name",
            descriptionKey: "var.name.desc"
        ),
        ReplyTemplateVariableDescriptor(
            key: "email",
            labelKey: "var.email",
            descriptionKey: "var.email.desc"
        ),
        ReplyTemplateVariableDescriptor(
            key: "date",
            labelKey: "var.date",
            descriptionKey: "var.date.desc"
        ),
        ReplyTemplateVariableDescriptor(
            key: "my_name",
            labelKey: "var.my_name",
            descriptionKey: "var.my_name.desc"
        ),
        ReplyTemplateVariableDescriptor(
            key: "subject",
            labelKey: "var.subject",
            descriptionKey: "var.subject.desc"
        ),
    ]

    /// Normalizes a slash shortcut into a safe lowercase slug (`[a-z0-9_-]`),
    /// stripping leading `/`, converting internal spaces to `-`, and capping length.
    public static func sanitizeShortcut(_ raw: String) -> String {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while trimmed.hasPrefix("/") {
            trimmed.removeFirst()
        }
        trimmed = trimmed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }

        var result = ""
        result.reserveCapacity(min(trimmed.count, maxShortcutLength))
        var pendingHyphen = false
        for ch in trimmed.lowercased() {
            if ch.isWhitespace {
                if !result.isEmpty {
                    pendingHyphen = true
                }
                continue
            }
            if ch.isASCII && (ch.isLetter || ch.isNumber || ch == "_" || ch == "-") {
                if pendingHyphen && !result.hasSuffix("-") && !result.hasSuffix("_") {
                    result.append("-")
                }
                pendingHyphen = false
                result.append(ch)
                if result.count >= maxShortcutLength {
                    break
                }
            }
        }
        while result.hasSuffix("-") {
            result.removeLast()
        }
        return result
    }

    /// Detects whether `shortcut` collides with another template in `templates` (ignoring `excludingId`).
    public static func detectShortcutConflict(
        shortcut: String,
        excludingId: String?,
        in templates: [ReplyTemplate]
    ) -> ReplyTemplate? {
        let target = sanitizeShortcut(shortcut)
        guard !target.isEmpty else { return nil }
        return templates.first { tpl in
            if let excludingId, !excludingId.isEmpty, tpl.id == excludingId {
                return false
            }
            let existingNorm = sanitizeShortcut(tpl.shortcut)
            return !existingNorm.isEmpty && existingNorm == target
        }
    }

    /// Filters templates by category, favorite flag, and keyword/tag query, then sorts deterministically.
    public static func filterAndSort(
        templates: [ReplyTemplate],
        metadataById: [String: ReplyTemplateMetadata],
        category: ReplyTemplateCategory?,
        favoritesOnly: Bool,
        query: String,
        sortOrder: ReplyTemplateSortOrder,
        pinFavoritesFirst: Bool = true
    ) -> [ReplyTemplate] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let strippedSlashQuery = trimmedQuery.hasPrefix("/")
            ? String(trimmedQuery.dropFirst())
            : trimmedQuery

        let filtered = templates.filter { tpl in
            let meta = metadataById[tpl.id]
            let resolvedCategory = meta?.category ?? .general
            let isFav = meta?.isFavorite ?? false

            if favoritesOnly && !isFav {
                return false
            }
            if let category, resolvedCategory != category {
                return false
            }
            guard !trimmedQuery.isEmpty else { return true }

            if tpl.title.lowercased().contains(trimmedQuery)
                || tpl.body.lowercased().contains(trimmedQuery)
            {
                return true
            }
            let normShortcut = sanitizeShortcut(tpl.shortcut)
            if !normShortcut.isEmpty && (
                normShortcut.contains(strippedSlashQuery)
                    || "/\(normShortcut)".contains(trimmedQuery)
            ) {
                return true
            }
            if let tags = meta?.customTags,
               tags.contains(where: { $0.lowercased().contains(trimmedQuery) })
            {
                return true
            }
            return false
        }

        return filtered.sorted { lhs, rhs in
            if pinFavoritesFirst {
                let lhsFav = metadataById[lhs.id]?.isFavorite ?? false
                let rhsFav = metadataById[rhs.id]?.isFavorite ?? false
                if lhsFav != rhsFav {
                    return lhsFav && !rhsFav
                }
            }

            switch sortOrder {
            case .usage:
                if lhs.usageCount != rhs.usageCount {
                    return lhs.usageCount > rhs.usageCount
                }
                if lhs.updatedAtTs != rhs.updatedAtTs {
                    return lhs.updatedAtTs > rhs.updatedAtTs
                }
            case .updatedAt:
                if lhs.updatedAtTs != rhs.updatedAtTs {
                    return lhs.updatedAtTs > rhs.updatedAtTs
                }
                if lhs.usageCount != rhs.usageCount {
                    return lhs.usageCount > rhs.usageCount
                }
            case .title:
                let cmp = lhs.title.localizedCaseInsensitiveCompare(rhs.title)
                if cmp != .orderedSame {
                    return cmp == .orderedAscending
                }
            case .shortcut:
                let lhsShort = sanitizeShortcut(lhs.shortcut)
                let rhsShort = sanitizeShortcut(rhs.shortcut)
                if lhsShort.isEmpty != rhsShort.isEmpty {
                    return !lhsShort.isEmpty
                }
                if lhsShort != rhsShort {
                    return lhsShort < rhsShort
                }
            }

            let titleCmp = lhs.title.localizedCaseInsensitiveCompare(rhs.title)
            if titleCmp != .orderedSame {
                return titleCmp == .orderedAscending
            }
            return lhs.id < rhs.id
        }
    }

    /// Renders live preview output supporting studio variables (`{{first_name}}`, `{{name}}`, `{{email}}`,
    /// `{{date}}`, `{{my_name}}`, `{{subject}}`), legacy `ReplyTemplateRenderer` variables, and custom placeholders.
    public static func renderPreview(
        body: String,
        sampleContext: ReplyTemplatePreviewContext
    ) -> String {
        let baseContext = ReplyTemplateRenderer.Context(
            senderName: sampleContext.recipientName,
            senderEmail: sampleContext.recipientEmail,
            subject: sampleContext.subject,
            myName: sampleContext.myName,
            date: sampleContext.date
        )
        var rendered = ReplyTemplateRenderer.render(body: body, context: baseContext)

        let trimmedEmail = sampleContext.recipientEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedName = sampleContext.recipientName.trimmingCharacters(in: .whitespacesAndNewlines)
        let fullName: String
        if !trimmedName.isEmpty {
            fullName = trimmedName
        } else if let atIdx = trimmedEmail.firstIndex(of: "@") {
            fullName = String(trimmedEmail[..<atIdx])
        } else {
            fullName = trimmedEmail
        }

        let firstName: String
        if !trimmedName.isEmpty {
            firstName = trimmedName.split(whereSeparator: { $0.isWhitespace }).first.map(String.init) ?? trimmedName
        } else {
            firstName = fullName
        }

        var extraValues = sampleContext.customValues
        extraValues["first_name"] = firstName
        extraValues["name"] = fullName
        extraValues["email"] = trimmedEmail

        rendered = ComposeSnippetEngine.substitutePlaceholders(in: rendered, values: extraValues)
        return rendered
    }

    /// Curated 6-item bilingual starter pack (meeting confirmation, proposal follow-up,
    /// polite decline, receipt ack, out-of-office handoff, gratitude & feedback).
    public static func starterPacks(localeCode: String) -> [ReplyTemplatePortableItem] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh {
            return [
                ReplyTemplatePortableItem(
                    title: "会议确认",
                    shortcut: "confirm",
                    body: "{{first_name}} 你好，\n\n已确认我们关于「{{subject}}」的会议安排，届时准时参会。如有议程补充请提前发我。\n\n祝好，\n{{my_name}}",
                    category: .meeting,
                    isFavorite: true,
                    customTags: ["会议", "日程"]
                ),
                ReplyTemplatePortableItem(
                    title: "报价与方案跟进",
                    shortcut: "followup",
                    body: "{{first_name}} 你好，\n\n跟进一下此前发送的「{{subject}}」方案与报价，不知团队内部目前评估进展如何？如需补充说明或安排简短沟通，欢迎随时告知。\n\n祝好，\n{{my_name}}",
                    category: .followUp,
                    isFavorite: true,
                    customTags: ["商务", "跟进"]
                ),
                ReplyTemplatePortableItem(
                    title: "礼貌婉拒",
                    shortcut: "decline",
                    body: "{{first_name}} 你好，\n\n非常感谢你的邀请与来信。由于近期排期已满，此次「{{subject}}」暂无法参与，后续如有合适窗口期再与你同步。\n\n祝好，\n{{my_name}}",
                    category: .general,
                    isFavorite: false,
                    customTags: ["礼貌回复"]
                ),
                ReplyTemplatePortableItem(
                    title: "收件回执确认",
                    shortcut: "ack",
                    body: "{{first_name}} 你好，\n\n「{{subject}}」相关材料已于 {{date}} 收到，我将在整理确认后第一时间回复你。\n\n祝好，\n{{my_name}}",
                    category: .support,
                    isFavorite: false,
                    customTags: ["回执"]
                ),
                ReplyTemplatePortableItem(
                    title: "请假与工作交接",
                    shortcut: "ooo",
                    body: "{{first_name}} 你好，\n\n我目前暂时休假离线，关于「{{subject}}」的紧急事宜可先联系 {{email}} 同步的协同同事处理，我返回后将尽快跟进。\n\n祝好，\n{{my_name}}",
                    category: .support,
                    isFavorite: false,
                    customTags: ["交接", "休假"]
                ),
                ReplyTemplatePortableItem(
                    title: "致谢与反馈同步",
                    shortcut: "thanks",
                    body: "{{first_name}} 你好，\n\n非常感谢你在「{{subject}}」中提供的细致反馈，我们已经记录并纳入下一步优化计划，有新进展再向你同步。\n\n祝好，\n{{my_name}}",
                    category: .gratitude,
                    isFavorite: true,
                    customTags: ["致谢"]
                ),
            ]
        }

        return [
            ReplyTemplatePortableItem(
                title: "Meeting Confirmation",
                shortcut: "confirm",
                body: "Hi {{first_name}},\n\nConfirming our meeting regarding \"{{subject}}\". Looking forward to speaking with you—let me know if you'd like to add anything to the agenda.\n\nBest,\n{{my_name}}",
                category: .meeting,
                isFavorite: true,
                customTags: ["meeting", "calendar"]
            ),
            ReplyTemplatePortableItem(
                title: "Proposal & Quote Follow-Up",
                shortcut: "followup",
                body: "Hi {{first_name}},\n\nFollowing up on \"{{subject}}\" to see if your team has had a chance to review the proposal. Happy to clarify any details or hop on a quick call.\n\nBest,\n{{my_name}}",
                category: .followUp,
                isFavorite: true,
                customTags: ["sales", "followup"]
            ),
            ReplyTemplatePortableItem(
                title: "Polite Decline",
                shortcut: "decline",
                body: "Hi {{first_name}},\n\nThank you for reaching out about \"{{subject}}\". Unfortunately, my schedule is at capacity right now, so I won't be able to take this on. Appreciate your understanding!\n\nBest,\n{{my_name}}",
                category: .general,
                isFavorite: false,
                customTags: ["decline"]
            ),
            ReplyTemplatePortableItem(
                title: "Quick Receipt Acknowledgment",
                shortcut: "ack",
                body: "Hi {{first_name}},\n\nConfirming receipt of \"{{subject}}\" on {{date}}. I'll review everything and get back to you shortly.\n\nBest,\n{{my_name}}",
                category: .support,
                isFavorite: false,
                customTags: ["receipt"]
            ),
            ReplyTemplatePortableItem(
                title: "Out-of-Office Handoff",
                shortcut: "ooo",
                body: "Hi {{first_name}},\n\nI'm currently away from my desk. For urgent help on \"{{subject}}\", our coverage team has context and I'll follow up directly once I'm back.\n\nBest,\n{{my_name}}",
                category: .support,
                isFavorite: false,
                customTags: ["ooo", "handoff"]
            ),
            ReplyTemplatePortableItem(
                title: "Gratitude & Feedback Note",
                shortcut: "thanks",
                body: "Hi {{first_name}},\n\nThanks so much for your thoughtful feedback on \"{{subject}}\". We've captured every point and will keep you posted on our next update.\n\nBest,\n{{my_name}}",
                category: .gratitude,
                isFavorite: true,
                customTags: ["thanks"]
            ),
        ]
    }

    // MARK: - Import / Export & Duplicate

    public static func exportBundle(
        templates: [ReplyTemplate],
        metadataById: [String: ReplyTemplateMetadata],
        exportedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) throws -> Data {
        let items = templates.map { tpl in
            let meta = metadataById[tpl.id]
            return ReplyTemplatePortableItem(
                title: tpl.title,
                shortcut: sanitizeShortcut(tpl.shortcut),
                body: tpl.body,
                category: meta?.category ?? .general,
                isFavorite: meta?.isFavorite ?? false,
                customTags: meta?.customTags ?? []
            )
        }
        let bundle = ReplyTemplateStudioBundle(
            version: ReplyTemplateStudioBundle.currentVersion,
            exportedAtTs: exportedAtTs,
            items: items
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(bundle)
    }

    public static func decodeBundle(from data: Data) throws -> ReplyTemplateStudioBundle {
        let decoder = JSONDecoder()
        guard let bundle = try? decoder.decode(ReplyTemplateStudioBundle.self, from: data) else {
            throw ReplyTemplateStudioImportError.invalidJSON
        }
        guard bundle.version == ReplyTemplateStudioBundle.currentVersion else {
            throw ReplyTemplateStudioImportError.unsupportedVersion(bundle.version)
        }
        guard !bundle.items.isEmpty else {
            throw ReplyTemplateStudioImportError.emptyBundle
        }
        return bundle
    }

    public static func buildImportPlan(
        bundle: ReplyTemplateStudioBundle,
        existing: [ReplyTemplate],
        policy: ReplyTemplateImportConflictPolicy = .skipConflicts
    ) -> ReplyTemplateImportPlan {
        var newItems: [ReplyTemplatePortableItem] = []
        var conflicts: [ReplyTemplateImportConflict] = []
        var invalidCount = 0

        var seenNewShortcuts: Set<String> = []
        var seenNewTitles: Set<String> = []

        for rawItem in bundle.items {
            let trimmedTitle = rawItem.title.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedBody = rawItem.body.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedTitle.isEmpty, !trimmedBody.isEmpty else {
                invalidCount += 1
                continue
            }
            let normShortcut = sanitizeShortcut(rawItem.shortcut)
            let item = ReplyTemplatePortableItem(
                title: trimmedTitle,
                shortcut: normShortcut,
                body: trimmedBody,
                category: rawItem.category,
                isFavorite: rawItem.isFavorite,
                customTags: rawItem.customTags
            )

            if !normShortcut.isEmpty,
               let existingByShortcut = existing.first(where: { sanitizeShortcut($0.shortcut) == normShortcut })
            {
                conflicts.append(ReplyTemplateImportConflict(incoming: item, existing: existingByShortcut, reason: .shortcut))
                continue
            }

            if let existingByTitle = existing.first(where: {
                $0.title.trimmingCharacters(in: .whitespacesAndNewlines)
                    .caseInsensitiveCompare(trimmedTitle) == .orderedSame
            }) {
                conflicts.append(ReplyTemplateImportConflict(incoming: item, existing: existingByTitle, reason: .title))
                continue
            }

            if !normShortcut.isEmpty && !seenNewShortcuts.insert(normShortcut).inserted {
                invalidCount += 1
                continue
            }
            let loweredTitle = trimmedTitle.lowercased()
            if !seenNewTitles.insert(loweredTitle).inserted {
                invalidCount += 1
                continue
            }
            newItems.append(item)
        }

        return ReplyTemplateImportPlan(
            totalItems: bundle.items.count,
            newItems: newItems,
            conflicts: conflicts,
            invalidItemsCount: invalidCount,
            policy: policy
        )
    }

    public static func makeDuplicate(
        of template: ReplyTemplate,
        metadata: ReplyTemplateMetadata?,
        existing: [ReplyTemplate],
        localeCode: String = "en"
    ) -> (draft: ReplyTemplate, category: ReplyTemplateCategory) {
        let copyWord = ReplyTemplatesStudioL10n.string("fallback.copy_suffix", localeCode: localeCode)
        let baseTitle = template.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let existingTitles = Set(
            existing.map { $0.title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )
        var candidateTitle = "\(baseTitle) (\(copyWord))"
        var index = 2
        while existingTitles.contains(candidateTitle.lowercased()) {
            candidateTitle = "\(baseTitle) (\(copyWord) \(index))"
            index += 1
        }

        let baseShortcut = sanitizeShortcut(template.shortcut)
        var candidateShortcut = ""
        if !baseShortcut.isEmpty {
            let existingShortcuts = Set(existing.map { sanitizeShortcut($0.shortcut) }.filter { !$0.isEmpty })
            let prefix = String(baseShortcut.prefix(maxShortcutLength - 8))
            var shortcutTry = sanitizeShortcut("\(prefix)-copy")
            var suffixIndex = 2
            while existingShortcuts.contains(shortcutTry) {
                shortcutTry = sanitizeShortcut("\(prefix)-copy-\(suffixIndex)")
                suffixIndex += 1
            }
            candidateShortcut = shortcutTry
        }

        let draft = ReplyTemplate(
            id: "",
            title: candidateTitle,
            shortcut: candidateShortcut,
            body: template.body,
            usageCount: 0,
            createdAtTs: 0,
            updatedAtTs: 0
        )
        return (draft: draft, category: metadata?.category ?? .general)
    }
}
