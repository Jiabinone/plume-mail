import Foundation
import PlumeModels

/// Pure, deterministic engine for built-in prompt templates, variable interpolation,
/// filtering/sorting, and validated JSON import/export.
public enum AiCustomPromptEngine: Sendable {
    public static let defaultMaxBodyChars = 2_400
    public static let maxImportPayloadBytes = 512 * 1024
    public static let maxTemplateCount = 100
    public static let maxNameChars = 80
    public static let maxInstructionChars = 4_000

    public static let curatedIcons: [String] = [
        "sparkles",
        "list.bullet.rectangle",
        "hand.raised",
        "ticket",
        "calendar.badge.checkmark",
        "exclamationmark.shield",
        "arrow.uturn.forward",
        "text.quote",
        "pencil.and.outline",
        "doc.text.magnifyingglass",
    ]

    public static let builtInIds: Set<String> = Set(builtInTemplates().map(\.id))

    /// Six curated starter templates whose titles and instructions resolve dynamically by locale.
    public static func builtInTemplates(nowTs: Int64 = 1_700_000_000) -> [AiCustomPromptTemplate] {
        [
            AiCustomPromptTemplate(
                id: "builtin-exec-brief",
                name: AiCustomPromptsL10n.string("builtin.exec_brief.name", localeCode: "en"),
                localizedNameKey: "builtin.exec_brief.name",
                icon: "list.bullet.rectangle",
                category: .extract,
                mode: .copyPrompt,
                instructionTemplate: AiCustomPromptsL10n.string("builtin.exec_brief.instruction", localeCode: "en"),
                localizedInstructionKey: "builtin.exec_brief.instruction",
                isBuiltIn: true,
                isPinned: true,
                usageCount: 0,
                updatedAtTs: nowTs
            ),
            AiCustomPromptTemplate(
                id: "builtin-polite-decline",
                name: AiCustomPromptsL10n.string("builtin.polite_decline.name", localeCode: "en"),
                localizedNameKey: "builtin.polite_decline.name",
                icon: "hand.raised",
                category: .reply,
                mode: .draftReply,
                instructionTemplate: AiCustomPromptsL10n.string("builtin.polite_decline.instruction", localeCode: "en"),
                localizedInstructionKey: "builtin.polite_decline.instruction",
                isBuiltIn: true,
                isPinned: true,
                usageCount: 0,
                updatedAtTs: nowTs
            ),
            AiCustomPromptTemplate(
                id: "builtin-extract-ticket",
                name: AiCustomPromptsL10n.string("builtin.extract_ticket.name", localeCode: "en"),
                localizedNameKey: "builtin.extract_ticket.name",
                icon: "ticket",
                category: .extract,
                mode: .copyPrompt,
                instructionTemplate: AiCustomPromptsL10n.string("builtin.extract_ticket.instruction", localeCode: "en"),
                localizedInstructionKey: "builtin.extract_ticket.instruction",
                isBuiltIn: true,
                isPinned: true,
                usageCount: 0,
                updatedAtTs: nowTs
            ),
            AiCustomPromptTemplate(
                id: "builtin-next-steps",
                name: AiCustomPromptsL10n.string("builtin.next_steps.name", localeCode: "en"),
                localizedNameKey: "builtin.next_steps.name",
                icon: "calendar.badge.checkmark",
                category: .reply,
                mode: .draftReply,
                instructionTemplate: AiCustomPromptsL10n.string("builtin.next_steps.instruction", localeCode: "en"),
                localizedInstructionKey: "builtin.next_steps.instruction",
                isBuiltIn: true,
                isPinned: false,
                usageCount: 0,
                updatedAtTs: nowTs
            ),
            AiCustomPromptTemplate(
                id: "builtin-risk-check",
                name: AiCustomPromptsL10n.string("builtin.risk_check.name", localeCode: "en"),
                localizedNameKey: "builtin.risk_check.name",
                icon: "exclamationmark.shield",
                category: .review,
                mode: .copyPrompt,
                instructionTemplate: AiCustomPromptsL10n.string("builtin.risk_check.instruction", localeCode: "en"),
                localizedInstructionKey: "builtin.risk_check.instruction",
                isBuiltIn: true,
                isPinned: false,
                usageCount: 0,
                updatedAtTs: nowTs
            ),
            AiCustomPromptTemplate(
                id: "builtin-formal-followup",
                name: AiCustomPromptsL10n.string("builtin.formal_followup.name", localeCode: "en"),
                localizedNameKey: "builtin.formal_followup.name",
                icon: "arrow.uturn.forward",
                category: .reply,
                mode: .draftReply,
                instructionTemplate: AiCustomPromptsL10n.string("builtin.formal_followup.instruction", localeCode: "en"),
                localizedInstructionKey: "builtin.formal_followup.instruction",
                isBuiltIn: true,
                isPinned: false,
                usageCount: 0,
                updatedAtTs: nowTs
            ),
        ]
    }

    public static func demoSampleContext(
        localeCode: String,
        outputLanguageSetting: String = ""
    ) -> AiPromptRenderContext {
        AiPromptRenderContext(
            sender: AiCustomPromptsL10n.string("studio.sample.sender", localeCode: localeCode),
            subject: AiCustomPromptsL10n.string("studio.sample.subject", localeCode: localeCode),
            dateText: "2027-01-01 09:30",
            outputLanguage: resolvedOutputLanguageLabel(
                rawSetting: outputLanguageSetting,
                localeCode: localeCode
            ),
            bodyText: AiCustomPromptsL10n.string("studio.sample.body", localeCode: localeCode)
        )
    }

    public static func resolvedOutputLanguageLabel(rawSetting: String, localeCode: String) -> String {
        let lang = AiOutputLanguage.from(code: rawSetting)
        switch lang {
        case .followTarget, .auto:
            let resolved = AiCustomPromptsL10n.resolvedLocaleCode(from: localeCode)
            return resolved == "zh-Hans" ? "简体中文" : "English"
        default:
            return lang.localizedTitle(localeCode: localeCode)
        }
    }

    /// Strips ASCII control characters while optionally preserving newlines and tabs.
    public static func sanitizeControlCharacters(_ text: String, preserveNewlines: Bool = true) -> String {
        var out = String()
        out.reserveCapacity(text.count)
        for scalar in text.unicodeScalars {
            if scalar.value == 0x7F {
                continue
            }
            if scalar.value < 0x20 {
                if preserveNewlines && (scalar.value == 0x0A || scalar.value == 0x09) {
                    out.unicodeScalars.append(scalar)
                } else if preserveNewlines && scalar.value == 0x0D {
                    continue
                }
                continue
            }
            out.unicodeScalars.append(scalar)
        }
        return out
    }

    /// Deterministic single-pass interpolation for `{{sender}}`, `{{subject}}`, `{{date}}`,
    /// `{{output_language}}`, and `{{snippet}}` with safe truncation and field fallbacks.
    public static func renderInstruction(
        template: AiCustomPromptTemplate,
        context: AiPromptRenderContext,
        localeCode: String,
        maxBodyChars: Int = defaultMaxBodyChars
    ) -> String {
        let rawTemplate = template.resolvedInstruction(localeCode: localeCode)
        let senderVal = nonEmptyOrFallback(
            sanitizeControlCharacters(context.sender, preserveNewlines: false),
            fallbackKey: "fallback.unknown_sender",
            localeCode: localeCode
        )
        let subjectVal = nonEmptyOrFallback(
            sanitizeControlCharacters(context.subject, preserveNewlines: false),
            fallbackKey: "fallback.no_subject",
            localeCode: localeCode
        )
        let dateVal = nonEmptyOrFallback(
            sanitizeControlCharacters(context.dateText, preserveNewlines: false),
            fallbackKey: "fallback.unknown_date",
            localeCode: localeCode
        )
        let outputLangVal = {
            let cleaned = sanitizeControlCharacters(context.outputLanguage, preserveNewlines: false)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            return cleaned.isEmpty
                ? resolvedOutputLanguageLabel(rawSetting: "", localeCode: localeCode)
                : cleaned
        }()
        let snippetVal = cappedBodyExcerpt(
            context.bodyText,
            maxChars: max(0, maxBodyChars),
            localeCode: localeCode
        )

        let replacements: [String: String] = [
            AiPromptPlaceholder.sender.token: senderVal,
            AiPromptPlaceholder.subject.token: subjectVal,
            AiPromptPlaceholder.date.token: dateVal,
            AiPromptPlaceholder.outputLanguage.token: outputLangVal,
            AiPromptPlaceholder.snippet.token: snippetVal,
        ]

        let rendered = singlePassReplace(in: rawTemplate, replacements: replacements)

        // When a user-authored .copyPrompt template omits {{snippet}}, append a compact email excerpt
        // so copying always yields a self-contained prompt.
        if template.mode == .copyPrompt && !rawTemplate.contains(AiPromptPlaceholder.snippet.token) {
            return rendered.trimmingCharacters(in: .whitespacesAndNewlines)
                + "\n\n---\n\(senderVal) | \(subjectVal)\n\n\(snippetVal)"
        }
        return rendered
    }

    public static func filter(
        templates: [AiCustomPromptTemplate],
        category: AiPromptCategory? = nil,
        query: String = "",
        pinnedOnly: Bool = false,
        localeCode: String
    ) -> [AiCustomPromptTemplate] {
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return templates
            .filter { item in
                if let category, item.category != category {
                    return false
                }
                if pinnedOnly && !item.isPinned {
                    return false
                }
                if !trimmedQuery.isEmpty {
                    let name = item.resolvedName(localeCode: localeCode).lowercased()
                    let body = item.resolvedInstruction(localeCode: localeCode).lowercased()
                    let cat = item.category.localizedTitle(localeCode: localeCode).lowercased()
                    if !name.contains(trimmedQuery) && !body.contains(trimmedQuery) && !cat.contains(trimmedQuery) {
                        return false
                    }
                }
                return true
            }
            .sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned {
                    return lhs.isPinned && !rhs.isPinned
                }
                if lhs.usageCount != rhs.usageCount {
                    return lhs.usageCount > rhs.usageCount
                }
                if lhs.isBuiltIn != rhs.isBuiltIn {
                    return lhs.isBuiltIn && !rhs.isBuiltIn
                }
                if lhs.updatedAtTs != rhs.updatedAtTs {
                    return lhs.updatedAtTs > rhs.updatedAtTs
                }
                return lhs.id < rhs.id
            }
    }

    public static func exportJSON(
        templates: [AiCustomPromptTemplate],
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) throws -> Data {
        let doc = AiPromptLibraryExportDocument(
            schemaVersion: AiPromptLibraryExportDocument.currentSchemaVersion,
            exportedAtTs: nowTs,
            templates: templates
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(doc)
    }

    public static func importJSON(data: Data) throws -> AiPromptImportResult {
        if data.count > maxImportPayloadBytes {
            throw AiPromptLibraryError.payloadTooLarge
        }
        let doc: AiPromptLibraryExportDocument
        do {
            doc = try JSONDecoder().decode(AiPromptLibraryExportDocument.self, from: data)
        } catch {
            throw AiPromptLibraryError.invalidJSON
        }
        guard doc.schemaVersion == AiPromptLibraryExportDocument.currentSchemaVersion else {
            throw AiPromptLibraryError.unsupportedSchemaVersion(doc.schemaVersion)
        }
        if doc.templates.count > maxTemplateCount {
            throw AiPromptLibraryError.tooManyTemplates(doc.templates.count)
        }

        var valid: [AiCustomPromptTemplate] = []
        var skipped = 0
        var seenIds: Set<String> = []

        for raw in doc.templates {
            let cleanName = String(
                sanitizeControlCharacters(raw.name, preserveNewlines: false)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .prefix(maxNameChars)
            )
            let cleanInstruction = String(
                sanitizeControlCharacters(raw.instructionTemplate, preserveNewlines: true)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .prefix(maxInstructionChars)
            )
            guard !cleanName.isEmpty, !cleanInstruction.isEmpty else {
                skipped += 1
                continue
            }

            let rawIcon = sanitizeControlCharacters(raw.icon, preserveNewlines: false)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let cleanIcon = rawIcon.isEmpty ? "sparkles" : String(rawIcon.prefix(48))

            let rawId = sanitizeControlCharacters(raw.id, preserveNewlines: false)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            var resolvedId = rawId.isEmpty ? UUID().uuidString : rawId
            if seenIds.contains(resolvedId) {
                resolvedId = UUID().uuidString
            }
            seenIds.insert(resolvedId)

            let isKnownBuiltIn = builtInIds.contains(resolvedId) && raw.isBuiltIn
            valid.append(
                AiCustomPromptTemplate(
                    id: resolvedId,
                    name: cleanName,
                    localizedNameKey: isKnownBuiltIn ? raw.localizedNameKey : nil,
                    icon: cleanIcon,
                    category: raw.category,
                    mode: raw.mode,
                    instructionTemplate: cleanInstruction,
                    localizedInstructionKey: isKnownBuiltIn ? raw.localizedInstructionKey : nil,
                    isBuiltIn: isKnownBuiltIn,
                    isPinned: raw.isPinned,
                    usageCount: max(0, raw.usageCount),
                    updatedAtTs: raw.updatedAtTs > 0 ? raw.updatedAtTs : Int64(Date().timeIntervalSince1970)
                )
            )
        }

        guard !valid.isEmpty else {
            throw AiPromptLibraryError.noValidTemplates
        }
        return AiPromptImportResult(templates: valid, skippedCount: skipped)
    }

    // MARK: - Private Helpers

    private static func nonEmptyOrFallback(_ value: String, fallbackKey: String, localeCode: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? AiCustomPromptsL10n.string(fallbackKey, localeCode: localeCode) : trimmed
    }

    private static func cappedBodyExcerpt(_ rawBody: String, maxChars: Int, localeCode: String) -> String {
        let sanitized = sanitizeControlCharacters(rawBody, preserveNewlines: true)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sanitized.isEmpty else {
            return AiCustomPromptsL10n.string("fallback.empty_body", localeCode: localeCode)
        }
        if maxChars == 0 {
            return ""
        }
        if sanitized.count <= maxChars {
            return sanitized
        }
        let endIdx = sanitized.index(sanitized.startIndex, offsetBy: maxChars)
        return String(sanitized[..<endIdx]).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
    }

    private static func singlePassReplace(in source: String, replacements: [String: String]) -> String {
        var result = String()
        result.reserveCapacity(source.count)
        var idx = source.startIndex

        while idx < source.endIndex {
            if source[idx...].hasPrefix("{{") {
                var matched = false
                for (token, value) in replacements {
                    if source[idx...].hasPrefix(token) {
                        result.append(value)
                        idx = source.index(idx, offsetBy: token.count)
                        matched = true
                        break
                    }
                }
                if matched {
                    continue
                }
            }
            result.append(source[idx])
            idx = source.index(after: idx)
        }
        return result
    }
}
