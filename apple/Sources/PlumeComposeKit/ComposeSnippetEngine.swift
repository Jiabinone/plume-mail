import Foundation
import PlumeModels

/// Active `/token` query detected at the end of the editable compose body.
public struct SlashSnippetQuery: Equatable, Sendable {
    public let token: String
    public let range: Range<String.Index>

    public init(token: String, range: Range<String.Index>) {
        self.token = token
        self.range = range
    }
}

/// Pure, stateless engine for `/` slash-command snippet detection, deterministic template
/// ranking, custom `{{variable}}` extraction, substitution, and unresolved-placeholder guards.
public enum ComposeSnippetEngine: Sendable {
    public static let builtInVariables: Set<String> = [
        "sender_name",
        "subject",
        "date",
        "my_name",
    ]

    public static let maxSlashTokenLength = 24
    public static let maxPlaceholderKeyLength = 40

    // MARK: - Slash Detection & Completion

    /// Detects an active trailing `/token` inside the editable region of `body` (excluding
    /// `signatureBlock` if present, or any trailing RFC 3676 `-- ` signature block).
    ///
    /// Strictly rejects URLs (`http://`, `https://`, `mailto:`) and multi-segment filesystem paths
    /// (`/Users/...`, `/tmp/foo`, `foo/bar`).
    public static func detectTrailingSlashQuery(
        in body: String,
        signatureBlock: String = ""
    ) -> SlashSnippetQuery? {
        guard !body.isEmpty else { return nil }

        let editableEnd = resolveEditableEndIndex(in: body, signatureBlock: signatureBlock)
        guard editableEnd > body.startIndex else { return nil }

        let editableSlice = body[..<editableEnd]
        guard let slashIdx = editableSlice.lastIndex(of: "/") else { return nil }

        if slashIdx > body.startIndex {
            let prevChar = body[body.index(before: slashIdx)]
            guard prevChar.isWhitespace else { return nil }
        }

        let afterSlash = body.index(after: slashIdx)
        let tokenSlice = body[afterSlash..<editableEnd]
        guard tokenSlice.count <= maxSlashTokenLength else { return nil }
        guard tokenSlice.allSatisfy(isAllowedTokenChar) else { return nil }

        return SlashSnippetQuery(
            token: String(tokenSlice),
            range: slashIdx..<editableEnd
        )
    }

    /// Ranks templates deterministically for a slash query:
    /// exact shortcut match -> shortcut prefix -> title contains -> body contains.
    public static func matchTemplates(
        query: String,
        templates: [ReplyTemplate],
        limit: Int = 5
    ) -> [ReplyTemplate] {
        guard limit > 0, !templates.isEmpty else { return [] }

        let cleaned = String(
            query
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .drop(while: { $0 == "/" })
        ).lowercased()

        if cleaned.isEmpty {
            let sorted = templates.enumerated().sorted { lhs, rhs in
                if lhs.element.usageCount != rhs.element.usageCount {
                    return lhs.element.usageCount > rhs.element.usageCount
                }
                if lhs.element.updatedAtTs != rhs.element.updatedAtTs {
                    return lhs.element.updatedAtTs > rhs.element.updatedAtTs
                }
                return lhs.offset < rhs.offset
            }
            return Array(sorted.prefix(limit).map(\.element))
        }

        var scored: [(tier: Int, offset: Int, template: ReplyTemplate)] = []
        scored.reserveCapacity(templates.count)

        for (offset, template) in templates.enumerated() {
            let normShortcut = ReplyTemplateRenderer.normalizeShortcut(template.shortcut)
            let tier: Int
            if !normShortcut.isEmpty && normShortcut == cleaned {
                tier = 0
            } else if !normShortcut.isEmpty && normShortcut.hasPrefix(cleaned) {
                tier = 1
            } else if template.title.lowercased().contains(cleaned) {
                tier = 2
            } else if template.body.lowercased().contains(cleaned) {
                tier = 3
            } else {
                continue
            }
            scored.append((tier: tier, offset: offset, template: template))
        }

        scored.sort { lhs, rhs in
            if lhs.tier != rhs.tier {
                return lhs.tier < rhs.tier
            }
            if lhs.template.usageCount != rhs.template.usageCount {
                return lhs.template.usageCount > rhs.template.usageCount
            }
            if lhs.template.updatedAtTs != rhs.template.updatedAtTs {
                return lhs.template.updatedAtTs > rhs.template.updatedAtTs
            }
            return lhs.offset < rhs.offset
        }

        return Array(scored.prefix(limit).map(\.template))
    }

    /// Replaces only `query.range` with `expandedText`, preserving surrounding text and signature.
    public static func applySlashCompletion(
        in body: String,
        query: SlashSnippetQuery,
        expandedText: String
    ) -> String {
        guard query.range.lowerBound >= body.startIndex,
              query.range.upperBound <= body.endIndex else {
            return body
        }
        var updated = body
        updated.replaceSubrange(query.range, with: expandedText)
        return updated
    }

    /// Clamps `index` into `0..<count`, returning `0` when `count <= 0`.
    public static func clampedSelectionIndex(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(0, index), count - 1)
    }

    /// Moves the selection index by `delta` with modular wrap-around; returns `0` when `count <= 0`.
    public static func moveSelectionIndex(current: Int, count: Int, delta: Int) -> Int {
        guard count > 0 else { return 0 }
        let base = clampedSelectionIndex(current, count: count)
        let offset = delta % count
        return (base + offset + count) % count
    }

    /// Returns the template at the clamped selection index, or `nil` when `templates` is empty.
    public static func selectedTemplate(in templates: [ReplyTemplate], index: Int) -> ReplyTemplate? {
        guard !templates.isEmpty else { return nil }
        return templates[clampedSelectionIndex(index, count: templates.count)]
    }

    // MARK: - Custom Variable Extraction & Substitution

    /// Extracts ordered, deduplicated custom `{{key}}` placeholder names (trimmed,
    /// alphanumeric/underscore/hyphen/CJK, 1..40 chars), excluding `builtInVariables`.
    public static func extractCustomPlaceholders(from body: String) -> [String] {
        let matches = scanPlaceholders(in: body)
        var seenLowered: Set<String> = []
        var result: [String] = []
        for match in matches {
            let lowered = match.key.lowercased()
            guard !builtInVariables.contains(lowered) else { continue }
            if seenLowered.insert(lowered).inserted {
                result.append(match.key)
            }
        }
        return result
    }

    /// Replaces non-empty values for `{{key}}` using case-insensitive key matching and
    /// tolerating optional inner whitespace such as `{{ company }}`.
    public static func substitutePlaceholders(
        in body: String,
        values: [String: String]
    ) -> String {
        var lookup: [String: String] = [:]
        for (rawKey, rawValue) in values {
            let normKey = rawKey.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normKey.isEmpty,
                  !rawValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                continue
            }
            lookup[normKey] = rawValue
        }
        guard !lookup.isEmpty else { return body }

        let matches = scanPlaceholders(in: body)
        guard !matches.isEmpty else { return body }

        var output = ""
        output.reserveCapacity(body.count)
        var cursor = body.startIndex

        for match in matches {
            guard let replacement = lookup[match.key.lowercased()] else {
                continue
            }
            output.append(contentsOf: body[cursor..<match.range.lowerBound])
            output.append(replacement)
            cursor = match.range.upperBound
        }
        output.append(contentsOf: body[cursor..<body.endIndex])
        return output
    }

    /// Returns all remaining `{{...}}` placeholder keys in `body` (ordered, deduplicated)
    /// for the unresolved-placeholder safety guard pill.
    public static func unresolvedPlaceholders(in body: String) -> [String] {
        let matches = scanPlaceholders(in: body)
        var seenLowered: Set<String> = []
        var result: [String] = []
        for match in matches {
            let lowered = match.key.lowercased()
            if seenLowered.insert(lowered).inserted {
                result.append(match.key)
            }
        }
        return result
    }

    // MARK: - Demo Mode Templates

    /// Rich sample templates with custom `{{variable}}` placeholders for `--demo` mode.
    public static func demoTemplates(localeCode: String) -> [ReplyTemplate] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh {
            return [
                ReplyTemplate(
                    id: "demo-var-intro",
                    title: "合作介绍与方案",
                    shortcut: "intro",
                    body: "{{sender_name}} 你好，\n\n很高兴与 {{company}} 团队对接。关于「{{project}}」的方案已整理完成，建议我们在 {{deadline}} 前完成首轮确认。\n\n祝好，\n{{my_name}}",
                    usageCount: 8,
                    createdAtTs: 1_700_000_300,
                    updatedAtTs: 1_700_000_300
                ),
                ReplyTemplate(
                    id: "demo-var-quote",
                    title: "商务报价与排期",
                    shortcut: "quote",
                    body: "{{sender_name}} 你好，\n\n附上针对 {{company}}「{{project}}」的更新报价，总金额为 {{amount}}，有效期至 {{deadline}}。如需调整条款请随时告知。\n\n祝好，\n{{my_name}}",
                    usageCount: 5,
                    createdAtTs: 1_700_000_200,
                    updatedAtTs: 1_700_000_200
                ),
                ReplyTemplate(
                    id: "demo-var-handoff",
                    title: "版本交付同步",
                    shortcut: "handoff",
                    body: "{{sender_name}} 你好，\n\n「{{project}}」已完成提测，计划于 {{deadline}} 发布，当前负责人为 {{owner}}，请查收验收清单。\n\n祝好，\n{{my_name}}",
                    usageCount: 3,
                    createdAtTs: 1_700_000_100,
                    updatedAtTs: 1_700_000_100
                ),
            ]
        }

        return [
            ReplyTemplate(
                id: "demo-var-intro",
                title: "Partner Intro & Proposal",
                shortcut: "intro",
                body: "Hi {{sender_name}},\n\nGreat connecting with the {{company}} team. I've prepared the overview for {{project}} and targeted our first review by {{deadline}}.\n\nBest,\n{{my_name}}",
                usageCount: 8,
                createdAtTs: 1_700_000_300,
                updatedAtTs: 1_700_000_300
            ),
            ReplyTemplate(
                id: "demo-var-quote",
                title: "Commercial Quote Follow-up",
                shortcut: "quote",
                body: "Hi {{sender_name}},\n\nPlease find the updated quote for {{company}} ({{project}}) totaling {{amount}}, valid through {{deadline}}. Let me know if any adjustments are needed.\n\nBest,\n{{my_name}}",
                usageCount: 5,
                createdAtTs: 1_700_000_200,
                updatedAtTs: 1_700_000_200
            ),
            ReplyTemplate(
                id: "demo-var-handoff",
                title: "Release Handoff Summary",
                shortcut: "handoff",
                body: "Hi {{sender_name}},\n\n{{project}} is ready for QA sign-off. Target release window is {{deadline}} with {{owner}} as release lead.\n\nBest,\n{{my_name}}",
                usageCount: 3,
                createdAtTs: 1_700_000_100,
                updatedAtTs: 1_700_000_100
            ),
        ]
    }

    /// Merges `--demo` variable-rich templates alongside existing templates without duplicating shortcuts.
    public static func effectiveTemplates(
        base: [ReplyTemplate],
        isDemoMode: Bool,
        localeCode: String
    ) -> [ReplyTemplate] {
        guard isDemoMode else { return base }
        var seenShortcuts = Set(
            base.map { ReplyTemplateRenderer.normalizeShortcut($0.shortcut) }
                .filter { !$0.isEmpty }
        )
        var seenIds = Set(base.map(\.id))
        var merged = base
        for demo in demoTemplates(localeCode: localeCode) {
            let norm = ReplyTemplateRenderer.normalizeShortcut(demo.shortcut)
            if !seenIds.contains(demo.id) && (norm.isEmpty || !seenShortcuts.contains(norm)) {
                merged.append(demo)
                seenIds.insert(demo.id)
                if !norm.isEmpty {
                    seenShortcuts.insert(norm)
                }
            }
        }
        return merged
    }

    // MARK: - Private Helpers

    private static func resolveEditableEndIndex(
        in body: String,
        signatureBlock: String
    ) -> String.Index {
        if !signatureBlock.isEmpty, body.hasSuffix(signatureBlock) {
            var end = body.index(body.endIndex, offsetBy: -signatureBlock.count)
            if !signatureBlock.hasPrefix("\n") && !signatureBlock.hasPrefix("\r") {
                while end > body.startIndex {
                    let prev = body.index(before: end)
                    if body[prev] == "\n" || body[prev] == "\r" {
                        end = prev
                    } else {
                        break
                    }
                }
            }
            return end
        }

        let split = ComposeSignatureHelper.splitBodyAndSignature(body, signature: nil)
        if !split.trailingSignatureBlock.isEmpty {
            return body.index(body.endIndex, offsetBy: -split.trailingSignatureBlock.count)
        }
        return body.endIndex
    }

    private static func isAllowedTokenChar(_ ch: Character) -> Bool {
        ch.isLetter || ch.isNumber || ch == "_" || ch == "-"
    }

    private static func isValidPlaceholderKey(_ key: String) -> Bool {
        !key.isEmpty
            && key.count <= maxPlaceholderKeyLength
            && key.allSatisfy(isAllowedTokenChar)
    }

    private static func scanPlaceholders(
        in body: String
    ) -> [(range: Range<String.Index>, key: String)] {
        var matches: [(range: Range<String.Index>, key: String)] = []
        var cursor = body.startIndex

        while cursor < body.endIndex,
              let openRange = body.range(of: "{{", range: cursor..<body.endIndex) {
            let contentStart = openRange.upperBound
            guard let closeRange = body.range(of: "}}", range: contentStart..<body.endIndex) else {
                break
            }
            if let nestedOpen = body.range(of: "{{", range: contentStart..<closeRange.lowerBound) {
                cursor = nestedOpen.lowerBound
                continue
            }
            let rawInner = String(body[contentStart..<closeRange.lowerBound])
            let trimmed = rawInner.trimmingCharacters(in: .whitespacesAndNewlines)
            if isValidPlaceholderKey(trimmed) {
                matches.append((
                    range: openRange.lowerBound..<closeRange.upperBound,
                    key: trimmed
                ))
            }
            cursor = closeRange.upperBound
        }

        return matches
    }
}
