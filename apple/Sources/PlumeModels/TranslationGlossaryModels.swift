import Foundation
import Observation

// MARK: - Translation Tone

public enum TranslationTone: String, Codable, Sendable, CaseIterable, Identifiable {
    case natural
    case formal
    case technical
    case literal

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .natural: "sparkles"
        case .formal: "briefcase"
        case .technical: "cpu"
        case .literal: "text.alignleft"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TranslationGlossaryL10n.string("tone.\(rawValue)", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        TranslationGlossaryL10n.string("tone.\(rawValue).desc", localeCode: localeCode)
    }
}

// MARK: - Glossary Models & RPC Payloads

public struct TranslationGlossaryEntry: Identifiable, Codable, Sendable, Equatable {
    public var id: UUID
    public var source: String
    public var target: String
    public var preserveOriginal: Bool
    public var note: String
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(),
        source: String,
        target: String = "",
        preserveOriginal: Bool = false,
        note: String = "",
        isEnabled: Bool = true
    ) {
        self.id = id
        self.source = source
        self.target = target
        self.preserveOriginal = preserveOriginal
        self.note = note
        self.isEnabled = isEnabled
    }

    public var effectivePreserveOriginal: Bool {
        preserveOriginal || target.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func toRpcParam() -> TranslationGlossaryParam? {
        let trimmedSource = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSource.isEmpty else { return nil }
        let trimmedTarget = target.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let preserve = preserveOriginal || trimmedTarget.isEmpty
        return TranslationGlossaryParam(
            source: trimmedSource,
            target: preserve ? nil : trimmedTarget,
            preserveOriginal: preserve,
            note: trimmedNote.isEmpty ? nil : trimmedNote
        )
    }

    public static func fingerprint(for entries: [TranslationGlossaryEntry]) -> String {
        var canonical: [String] = []
        for entry in entries where entry.isEnabled {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { continue }
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            let note = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
            let preserve = entry.preserveOriginal || tgt.isEmpty
            canonical.append("\(src.lowercased())|\(preserve ? "1" : "0")|\(preserve ? "" : tgt)|\(note)")
        }
        guard !canonical.isEmpty else { return "none" }
        canonical.sort()
        let joined = canonical.joined(separator: "\n")
        return String(format: "%016llx", fnv1a64(joined))
    }

    private static func fnv1a64(_ text: String) -> UInt64 {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return hash
    }
}

public struct TranslationGlossaryParam: Codable, Sendable, Equatable {
    public var source: String
    public var target: String?
    public var preserveOriginal: Bool
    public var note: String?

    enum CodingKeys: String, CodingKey {
        case source, target, note
        case preserveOriginal = "preserve_original"
    }

    public init(
        source: String,
        target: String? = nil,
        preserveOriginal: Bool = false,
        note: String? = nil
    ) {
        self.source = source
        self.target = target
        self.preserveOriginal = preserveOriginal
        self.note = note
    }
}

public struct AiTranslateStreamResult: Codable, Sendable {
    public var streamId: String
    public var cached: AiTranslateResult?

    enum CodingKeys: String, CodingKey {
        case streamId = "stream_id"
        case cached
    }

    public init(streamId: String, cached: AiTranslateResult? = nil) {
        self.streamId = streamId
        self.cached = cached
    }
}

// MARK: - Glossary Presets

public enum TranslationGlossaryPreset: String, CaseIterable, Identifiable, Sendable {
    case engineering
    case business
    case legal

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .engineering: "terminal"
        case .business: "chart.line.uptrend.xyaxis"
        case .legal: "doc.text.magnifyingglass"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        TranslationGlossaryL10n.string("preset.\(rawValue)", localeCode: localeCode)
    }

    public func entries(localeCode: String) -> [TranslationGlossaryEntry] {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        switch self {
        case .engineering:
            return [
                TranslationGlossaryEntry(
                    source: "Plume Mail",
                    preserveOriginal: true,
                    note: isZh ? "产品品牌名" : "Product brand name"
                ),
                TranslationGlossaryEntry(
                    source: "Responses API",
                    preserveOriginal: true,
                    note: isZh ? "OpenAI 流式协议接口" : "OpenAI streaming API"
                ),
                TranslationGlossaryEntry(
                    source: "SSE",
                    preserveOriginal: true,
                    note: isZh ? "服务端推送事件" : "Server-Sent Events"
                ),
                TranslationGlossaryEntry(
                    source: "WKWebView",
                    preserveOriginal: true,
                    note: isZh ? "Apple 系统组件" : "Apple WebKit view"
                ),
                TranslationGlossaryEntry(
                    source: "Pull Request",
                    target: isZh ? "拉取请求 (PR)" : "Pull Request",
                    preserveOriginal: !isZh,
                    note: isZh ? "代码评审术语" : "Code review term"
                ),
            ]
        case .business:
            return [
                TranslationGlossaryEntry(
                    source: "ARR",
                    target: isZh ? "年度经常性收入 (ARR)" : "Annual Recurring Revenue (ARR)",
                    preserveOriginal: false,
                    note: isZh ? "SaaS 核心财务指标" : "SaaS revenue metric"
                ),
                TranslationGlossaryEntry(
                    source: "SLA",
                    target: isZh ? "服务级别协议 (SLA)" : "Service Level Agreement (SLA)",
                    preserveOriginal: false,
                    note: isZh ? "客户服务承诺" : "Customer uptime commitment"
                ),
                TranslationGlossaryEntry(
                    source: "QBR",
                    target: isZh ? "季度业务复盘 (QBR)" : "Quarterly Business Review (QBR)",
                    preserveOriginal: false,
                    note: isZh ? "企业客户季度会议" : "Enterprise quarterly review"
                ),
                TranslationGlossaryEntry(
                    source: "OKR",
                    preserveOriginal: true,
                    note: isZh ? "目标与关键结果" : "Objectives & Key Results"
                ),
            ]
        case .legal:
            return [
                TranslationGlossaryEntry(
                    source: "NDA",
                    target: isZh ? "保密协议 (NDA)" : "Non-Disclosure Agreement (NDA)",
                    preserveOriginal: false,
                    note: isZh ? "商务保密条款" : "Confidentiality contract"
                ),
                TranslationGlossaryEntry(
                    source: "MSA",
                    target: isZh ? "主服务协议 (MSA)" : "Master Services Agreement (MSA)",
                    preserveOriginal: false,
                    note: isZh ? "企业框架合同" : "Framework contract"
                ),
                TranslationGlossaryEntry(
                    source: "DPA",
                    target: isZh ? "数据处理协议 (DPA)" : "Data Processing Addendum (DPA)",
                    preserveOriginal: false,
                    note: isZh ? "隐私合规附录" : "Privacy compliance addendum"
                ),
                TranslationGlossaryEntry(
                    source: "GDPR",
                    preserveOriginal: true,
                    note: isZh ? "欧盟数据保护条例" : "EU data protection law"
                ),
                TranslationGlossaryEntry(
                    source: "Force Majeure",
                    target: isZh ? "不可抗力" : "Force Majeure",
                    preserveOriginal: !isZh,
                    note: isZh ? "合同免责条款" : "Contractual relief clause"
                ),
            ]
        }
    }
}

// MARK: - Glossary Store

@Observable
@MainActor
public final class TranslationGlossaryStore {
    public static let shared = TranslationGlossaryStore()
    private static let defaultsKey = "plume.translation.glossary.v1"

    public var entries: [TranslationGlossaryEntry] = []
    public var isDemoIsolated: Bool = false
    private var hasSeededDemo: Bool = false

    public var enabledEntries: [TranslationGlossaryEntry] {
        entries.filter {
            $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
    }

    public var enabledCount: Int {
        enabledEntries.count
    }

    public var glossaryFingerprint: String {
        TranslationGlossaryEntry.fingerprint(for: entries)
    }

    public var rpcGlossaryParams: [TranslationGlossaryParam] {
        enabledEntries.compactMap { $0.toRpcParam() }
    }

    public init() {
        loadFromDefaults()
    }

    public func configureForDemoIfNeeded(isDemo: Bool, localeCode: String) {
        if isDemo {
            isDemoIsolated = true
            guard !hasSeededDemo else { return }
            hasSeededDemo = true
            let isZh = localeCode.lowercased().hasPrefix("zh")
            entries = [
                TranslationGlossaryEntry(
                    source: "Plume Mail",
                    preserveOriginal: true,
                    note: isZh ? "品牌名称保留原文" : "Keep product brand verbatim"
                ),
                TranslationGlossaryEntry(
                    source: "Responses API",
                    preserveOriginal: true,
                    note: isZh ? "OpenAI 流式接口" : "OpenAI streaming endpoint"
                ),
                TranslationGlossaryEntry(
                    source: "SLA",
                    target: isZh ? "服务级别协议 (SLA)" : "Service Level Agreement (SLA)",
                    preserveOriginal: false,
                    note: isZh ? "统一商务术语" : "Standard business term"
                ),
                TranslationGlossaryEntry(
                    source: "ARR",
                    target: isZh ? "年度经常性收入 (ARR)" : "Annual Recurring Revenue (ARR)",
                    preserveOriginal: false,
                    note: isZh ? "核心财务指标" : "Core financial metric"
                ),
            ]
        } else if isDemoIsolated {
            isDemoIsolated = false
            hasSeededDemo = false
            loadFromDefaults()
        }
    }

    @discardableResult
    public func addEntry(
        source: String,
        target: String,
        preserveOriginal: Bool,
        note: String = ""
    ) -> Bool {
        let trimmedSource = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSource.isEmpty else { return false }
        let trimmedTarget = target.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectivePreserve = preserveOriginal || trimmedTarget.isEmpty

        if let existingIdx = entries.firstIndex(where: {
            $0.source.trimmingCharacters(in: .whitespacesAndNewlines)
                .caseInsensitiveCompare(trimmedSource) == .orderedSame
        }) {
            entries[existingIdx].source = trimmedSource
            entries[existingIdx].target = effectivePreserve ? "" : trimmedTarget
            entries[existingIdx].preserveOriginal = effectivePreserve
            entries[existingIdx].note = trimmedNote
            entries[existingIdx].isEnabled = true
        } else {
            entries.insert(
                TranslationGlossaryEntry(
                    source: trimmedSource,
                    target: effectivePreserve ? "" : trimmedTarget,
                    preserveOriginal: effectivePreserve,
                    note: trimmedNote,
                    isEnabled: true
                ),
                at: 0
            )
        }
        persistIfNeeded()
        return true
    }

    public func toggleEntry(id: UUID) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].isEnabled.toggle()
        persistIfNeeded()
    }

    public func togglePreserveOriginal(id: UUID) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        entries[idx].preserveOriginal.toggle()
        if entries[idx].preserveOriginal {
            entries[idx].target = ""
        }
        persistIfNeeded()
    }

    public func updateEntry(
        id: UUID,
        source: String,
        target: String,
        preserveOriginal: Bool,
        note: String
    ) {
        guard let idx = entries.firstIndex(where: { $0.id == id }) else { return }
        let trimmedSource = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedSource.isEmpty else { return }
        let trimmedTarget = target.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectivePreserve = preserveOriginal || trimmedTarget.isEmpty
        entries[idx].source = trimmedSource
        entries[idx].target = effectivePreserve ? "" : trimmedTarget
        entries[idx].preserveOriginal = effectivePreserve
        entries[idx].note = trimmedNote
        persistIfNeeded()
    }

    public func deleteEntry(id: UUID) {
        entries.removeAll { $0.id == id }
        persistIfNeeded()
    }

    @discardableResult
    public func applyPreset(_ preset: TranslationGlossaryPreset, localeCode: String) -> Int {
        var added = 0
        for candidate in preset.entries(localeCode: localeCode) {
            let exists = entries.contains {
                $0.source.trimmingCharacters(in: .whitespacesAndNewlines)
                    .caseInsensitiveCompare(candidate.source) == .orderedSame
            }
            if !exists {
                entries.append(candidate)
                added += 1
            }
        }
        if added > 0 {
            persistIfNeeded()
        }
        return added
    }

    public func clearAll() {
        entries.removeAll()
        persistIfNeeded()
    }

    private func loadFromDefaults() {
        guard let data = UserDefaults.standard.data(forKey: Self.defaultsKey),
              let decoded = try? JSONDecoder().decode([TranslationGlossaryEntry].self, from: data) else {
            entries = []
            return
        }
        entries = decoded
    }

    private func persistIfNeeded() {
        guard !isDemoIsolated else { return }
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }
}

// MARK: - Streaming Translation Parser

public enum StreamingTranslationParser {
    public struct ParsedState: Sendable, Equatable {
        public var subject: String?
        public var segments: [Int: String]
        public var plainBody: String
        public var hasSegmentMarkers: Bool

        public init(
            subject: String? = nil,
            segments: [Int: String] = [:],
            plainBody: String = "",
            hasSegmentMarkers: Bool = false
        ) {
            self.subject = subject
            self.segments = segments
            self.plainBody = plainBody
            self.hasSegmentMarkers = hasSegmentMarkers
        }
    }

    public static func parse(
        _ raw: String,
        allowedIndices: Set<Int>? = nil
    ) -> ParsedState {
        let normalized = stripLeadingCodeFence(
            raw
                .replacingOccurrences(of: "\r\n", with: "\n")
                .replacingOccurrences(of: "\r", with: "\n")
        )
        let lines = normalized.components(separatedBy: "\n")

        var subject: String? = nil
        var bodyStartLine = 0

        if let firstNonEmptyIdx = lines.firstIndex(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
            if let extracted = extractSubjectLine(lines[firstNonEmptyIdx]) {
                subject = extracted.isEmpty ? nil : extracted
                bodyStartLine = firstNonEmptyIdx + 1
                while bodyStartLine < lines.count {
                    let trimmed = lines[bodyStartLine].trimmingCharacters(in: .whitespaces)
                    if trimmed.isEmpty || trimmed == "---" {
                        bodyStartLine += 1
                    } else {
                        break
                    }
                }
            }
        }

        let bodyLines = bodyStartLine < lines.count ? Array(lines[bodyStartLine...]) : []
        let plainBody = bodyLines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)

        var segments: [Int: String] = [:]
        var currentSegIdx: Int? = nil
        var currentBuffer: [String] = []
        var sawMarker = false

        func flushCurrent() {
            guard let idx = currentSegIdx else { return }
            if let allowedIndices, !allowedIndices.contains(idx) {
                currentSegIdx = nil
                currentBuffer = []
                return
            }
            let text = currentBuffer.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !text.isEmpty {
                segments[idx] = text
            }
            currentSegIdx = nil
            currentBuffer = []
        }

        for line in bodyLines {
            if let (segIdx, content) = extractSegmentLine(line) {
                sawMarker = true
                flushCurrent()
                currentSegIdx = segIdx
                currentBuffer = [content]
            } else if currentSegIdx != nil {
                currentBuffer.append(line)
            }
        }
        flushCurrent()

        return ParsedState(
            subject: subject,
            segments: segments,
            plainBody: plainBody,
            hasSegmentMarkers: sawMarker
        )
    }

    private static func stripLeadingCodeFence(_ text: String) -> String {
        var working = text
        let trimmedStart = working.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedStart.hasPrefix("```") {
            if let firstNewline = trimmedStart.firstIndex(of: "\n") {
                working = String(trimmedStart[trimmedStart.index(after: firstNewline)...])
            } else {
                return ""
            }
        }
        if working.hasSuffix("```") {
            working = String(working.dropLast(3))
        }
        return working
    }

    private static func extractSubjectLine(_ line: String) -> String? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.count >= 8, trimmed.prefix(8).lowercased() == "subject:" {
            return String(trimmed.dropFirst(8)).trimmingCharacters(in: .whitespaces)
        }
        for prefix in ["SUBJECT：", "主题:", "主题："] {
            if trimmed.hasPrefix(prefix) {
                return String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }

    private static func extractSegmentLine(_ line: String) -> (Int, String)? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("[SEG ") else { return nil }
        let afterPrefix = trimmed.dropFirst(5)
        guard let closeBracket = afterPrefix.firstIndex(of: "]") else { return nil }
        let numStr = String(afterPrefix[..<closeBracket]).trimmingCharacters(in: .whitespaces)
        guard let idx = Int(numStr) else { return nil }
        var rest = String(afterPrefix[afterPrefix.index(after: closeBracket)...])
            .trimmingCharacters(in: .whitespaces)
        if rest.hasPrefix(":") || rest.hasPrefix("：") {
            rest = String(rest.dropFirst()).trimmingCharacters(in: .whitespaces)
        }
        return (idx, rest)
    }
}

// MARK: - Bilingual Localization (EN / ZH-Hans 100% Key Parity)

public enum TranslationGlossaryL10n {
    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        if isZh, let zh = zhHans[key] {
            return zh
        }
        return en[key] ?? key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, arguments: args)
    }

    private static let en: [String: String] = [
        "tone.section": "Translation Style",
        "tone.natural": "Natural & Idiomatic",
        "tone.natural.desc": "Smooth, fluent native phrasing",
        "tone.formal": "Formal Business",
        "tone.formal.desc": "Polished executive & client register",
        "tone.technical": "Technical & Precise",
        "tone.technical.desc": "Accurate engineering & domain terms",
        "tone.literal": "Faithful Literal",
        "tone.literal.desc": "Close to original wording & structure",

        "preset.engineering": "Engineering",
        "preset.business": "Business & Finance",
        "preset.legal": "Legal & Contracts",

        "menu.glossary.section": "Terminology Glossary",
        "menu.glossary.open": "Glossary Studio…",
        "menu.glossary.open_count": "Glossary Studio (%d active)…",
        "menu.glossary.retranslate": "Retranslate with Current Style & Glossary",

        "stream.progress": "%d/%d",
        "stream.progress.help": "Streaming translation: %d of %d segments received",
        "stream.stop": "Stop",
        "stream.stop.help": "Stop streaming translation",
        "stream.translating_placeholder": "Translating…",
        "stream.stopped_partial": "Streaming stopped (partial translation kept)",

        "sheet.title": "Translation Glossary Studio",
        "sheet.subtitle": "Enforce exact terminology and preserve brand names across AI streaming translations.",
        "sheet.active_badge": "%d active",
        "sheet.search.placeholder": "Filter terms, translations, or notes…",
        "sheet.presets.label": "Quick Presets:",
        "sheet.preset.added": "Added %1$d terms from %2$@ preset",
        "sheet.preset.all_present": "All terms from %@ preset are already in your glossary",
        "sheet.demo_badge": "Demo Glossary",
        "sheet.clear_all": "Clear All",

        "sheet.empty.title": "No Glossary Rules Yet",
        "sheet.empty.subtitle": "Add brand names to preserve verbatim or map domain acronyms to consistent translations, or load a preset above.",
        "sheet.empty_search.title": "No Matching Terms",
        "sheet.empty_search.subtitle": "Try a different keyword or clear the search filter.",

        "sheet.badge.preserve": "Keep Original",
        "sheet.badge.map": "Force Translation",
        "sheet.entry.delete": "Delete term",
        "sheet.entry.toggle": "Enable or disable term",

        "sheet.form.title": "Add Term Rule",
        "sheet.form.source.placeholder": "Source term (e.g. Plume Mail, SLA)",
        "sheet.form.target.placeholder": "Required translation (e.g. 服务级别协议)",
        "sheet.form.note.placeholder": "Optional context note…",
        "sheet.form.preserve_toggle": "Keep original",
        "sheet.form.add_button": "Add Rule",

        "sheet.footer.hint": "Up to 40 active rules are injected into AI streaming translation prompts.",
        "sheet.footer.close": "Done",
        "sheet.footer.apply_retranslate": "Apply & Retranslate",
    ]

    private static let zhHans: [String: String] = [
        "tone.section": "译文风格",
        "tone.natural": "自然地道",
        "tone.natural.desc": "流畅自然的母语级表达",
        "tone.formal": "正式商务",
        "tone.formal.desc": "得体严谨的客户与高管措辞",
        "tone.technical": "专业技术",
        "tone.technical.desc": "精准保留工程术语与接口名",
        "tone.literal": "忠实直译",
        "tone.literal.desc": "紧贴原文词句与段落结构",

        "preset.engineering": "技术研发",
        "preset.business": "商业财务",
        "preset.legal": "法务合同",

        "menu.glossary.section": "专业术语词库",
        "menu.glossary.open": "专业术语词库…",
        "menu.glossary.open_count": "术语词库（已启用 %d 条）…",
        "menu.glossary.retranslate": "按当前风格与词库重新翻译",

        "stream.progress": "%d/%d",
        "stream.progress.help": "流式翻译中：已完成 %d / %d 段",
        "stream.stop": "停止",
        "stream.stop.help": "停止流式翻译",
        "stream.translating_placeholder": "正在流式翻译…",
        "stream.stopped_partial": "已停止生成（已保留当前译文）",

        "sheet.title": "专业术语词库",
        "sheet.subtitle": "在 AI 流式翻译中强制统一专业译法，或锁定品牌与技术名词保留原文。",
        "sheet.active_badge": "已启用 %d 条",
        "sheet.search.placeholder": "搜索原词、指定译文或备注…",
        "sheet.presets.label": "一键预设：",
        "sheet.preset.added": "已从「%2$@」预设导入 %1$d 条术语",
        "sheet.preset.all_present": "「%@」预设中的术语已全部存在",
        "sheet.demo_badge": "演示词库",
        "sheet.clear_all": "清空",

        "sheet.empty.title": "尚未添加术语规则",
        "sheet.empty.subtitle": "添加需要保留原文的品牌名或强制映射的专业缩写，或点击上方一键导入行业预设。",
        "sheet.empty_search.title": "没有匹配的术语",
        "sheet.empty_search.subtitle": "请尝试其他关键词或清空搜索条件。",

        "sheet.badge.preserve": "保留原文",
        "sheet.badge.map": "强制译法",
        "sheet.entry.delete": "删除术语",
        "sheet.entry.toggle": "启用或停用该术语",

        "sheet.form.title": "新增术语规则",
        "sheet.form.source.placeholder": "原文术语（如 Plume Mail、SLA）",
        "sheet.form.target.placeholder": "指定译文（如 服务级别协议）",
        "sheet.form.note.placeholder": "语境备注（可选）…",
        "sheet.form.preserve_toggle": "保留原文",
        "sheet.form.add_button": "添加规则",

        "sheet.footer.hint": "AI 流式翻译时会自动注入最多 40 条已启用术语约束。",
        "sheet.footer.close": "完成",
        "sheet.footer.apply_retranslate": "应用并重新翻译",
    ]
}
