import Foundation
import PlumeModels

/// Curated bilingual preset identifiers for the Live Bilingual Streaming Workbench.
public enum AiStreamingWorkbenchPresetId: String, CaseIterable, Identifiable, Sendable {
    case bilingualGlossaryTranslate = "bilingual_glossary_translate"
    case executiveCrossCulturalRewrite = "executive_cross_cultural_rewrite"
    case contractPlainBreakdown = "contract_plain_breakdown"
    case structuredJsonExtract = "structured_json_extract"
    case responsesReasoningProbe = "responses_reasoning_probe"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .bilingualGlossaryTranslate: "character.book.closed.fill"
        case .executiveCrossCulturalRewrite: "text.quote"
        case .contractPlainBreakdown: "doc.text.magnifyingglass"
        case .structuredJsonExtract: "curlybraces"
        case .responsesReasoningProbe: "brain.head.profile"
        }
    }
}

/// Complete configuration for one clickable workbench preset.
public struct AiStreamingWorkbenchPreset: Identifiable, Sendable, Equatable {
    public let id: AiStreamingWorkbenchPresetId
    public let title: String
    public let subtitle: String
    public let systemImage: String
    public let scenario: AiStreamingScenarioOption
    public let responseFormat: String?
    public let defaultOutputLanguage: AiOutputLanguage
    public let systemPrompt: String
    public let userPrompt: String

    public init(
        id: AiStreamingWorkbenchPresetId,
        title: String,
        subtitle: String,
        systemImage: String,
        scenario: AiStreamingScenarioOption,
        responseFormat: String?,
        defaultOutputLanguage: AiOutputLanguage,
        systemPrompt: String,
        userPrompt: String
    ) {
        self.id = id
        self.title = title
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.scenario = scenario
        self.responseFormat = responseFormat
        self.defaultOutputLanguage = defaultOutputLanguage
        self.systemPrompt = systemPrompt
        self.userPrompt = userPrompt
    }
}

/// Preview record for a glossary term matched against the current workbench prompt.
public struct AiStreamingGlossaryMatchItem: Identifiable, Sendable, Equatable {
    public let id: String
    public let source: String
    public let target: String
    public let preserveOriginal: Bool
    public let note: String

    public init(
        id: String,
        source: String,
        target: String,
        preserveOriginal: Bool,
        note: String
    ) {
        self.id = id
        self.source = source
        self.target = target
        self.preserveOriginal = preserveOriginal
        self.note = note
    }
}

/// Pure logic engine powering the Live Bilingual Streaming Workbench presets,
/// SQLite/local glossary match previews, and live telemetry formatters.
public enum AiStreamingWorkbenchEngine {
    public static func presets(localeCode: String) -> [AiStreamingWorkbenchPreset] {
        AiStreamingWorkbenchPresetId.allCases.map { preset(id: $0, localeCode: localeCode) }
    }

    public static func preset(
        id: AiStreamingWorkbenchPresetId,
        localeCode: String
    ) -> AiStreamingWorkbenchPreset {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let title = AiStreamingWorkbenchL10n.string("preset.\(id.rawValue).title", localeCode: localeCode)
        let subtitle = AiStreamingWorkbenchL10n.string("preset.\(id.rawValue).subtitle", localeCode: localeCode)

        switch id {
        case .bilingualGlossaryTranslate:
            return AiStreamingWorkbenchPreset(
                id: id,
                title: title,
                subtitle: subtitle,
                systemImage: id.systemImage,
                scenario: .translation,
                responseFormat: nil,
                defaultOutputLanguage: isZh ? .zhHans : .en,
                systemPrompt: isZh
                    ? "你是专业双语商务翻译顾问。请精准翻译以下邮件片段，严格遵守注入的专业术语词库（保留品牌与协议原名），并在末尾用 2 条简短要点核对关键术语与日期。"
                    : "You are an expert bilingual business translator. Translate the excerpt faithfully while strictly honoring every injected glossary rule, then add 2 concise verification bullets for locked terms and deadlines.",
                userPrompt: isZh
                    ? "Hi team, Plume Mail has finished integrating the Responses API streaming pipeline. Please confirm our updated NDA and 99.95% SLA commitment by Thursday 17:00 UTC+8 so finance can issue the Q2 Invoice (#INV-2026-0418)."
                    : "团队各位：Plume Mail 已完成 Responses API 流式引擎集成。请在本周四 17:00 前确认更新后的 NDA 与 99.95% SLA 服务承诺，以便财务同步开具第二季度 Invoice（#INV-2026-0418）。"
            )

        case .executiveCrossCulturalRewrite:
            return AiStreamingWorkbenchPreset(
                id: id,
                title: title,
                subtitle: subtitle,
                systemImage: id.systemImage,
                scenario: .compose,
                responseFormat: nil,
                defaultOutputLanguage: isZh ? .en : .zhHans,
                systemPrompt: isZh
                    ? "你是跨文化高管沟通专家。请将下方中文口语要点润色为一封礼貌、清晰、可直接发送的英文商务邮件正文（不加主题行，保留全部时间与数据事实）。"
                    : "You are a cross-cultural executive communications specialist. Rewrite the rough notes below into a polished, diplomatic Simplified Chinese executive email body (no subject line, preserve every date and metric).",
                userPrompt: isZh
                    ? "跟 Alex 说一下：我们把 Plume Mail 下周二的上线评审改到周三上午 10:30 了，因为 Responses API 的压测报告还需要半天复核。另外麻烦他把 SLA 和 NDA 的最新法务批注今晚发我。"
                    : "Tell Alex we need to move Tuesday's Plume Mail launch review to Wednesday 10:30 AM because we need half a day to verify the Responses API load-test numbers. Also ask him to share legal's final NDA and SLA redlines tonight."
            )

        case .contractPlainBreakdown:
            return AiStreamingWorkbenchPreset(
                id: id,
                title: title,
                subtitle: subtitle,
                systemImage: id.systemImage,
                scenario: .analysis,
                responseFormat: nil,
                defaultOutputLanguage: isZh ? .zhHans : .en,
                systemPrompt: isZh
                    ? "你是商业合同与合规分析助手。请用通俗清晰的中文拆解下方条款：1) 核心义务；2) 潜在财务或续约风险；3) 建议在签署前提出的 2 条修改话术。"
                    : "You are a commercial contract analyst. Decode the clause below into plain language: 1) Core obligations; 2) Hidden renewal or liability risks; 3) Two concise redline talking points before signing.",
                userPrompt: "Section 8.2 (Auto-Renewal & SLA Credits): Unless either party delivers written notice at least forty-five (45) days prior to the end of the Initial Term, this Agreement and its attached NDA shall automatically renew for successive twelve (12) month periods at a 7% uplift. Service credits under the 99.95% SLA are capped at 10% of the affected monthly Invoice and must be claimed within 10 business days."
            )

        case .structuredJsonExtract:
            return AiStreamingWorkbenchPreset(
                id: id,
                title: title,
                subtitle: subtitle,
                systemImage: id.systemImage,
                scenario: .triage,
                responseFormat: "json",
                defaultOutputLanguage: isZh ? .zhHans : .en,
                systemPrompt: "Extract structured commercial metadata from the email excerpt. Return strict JSON matching {\"summary\": string, \"deadlines\": [{\"item\": string, \"due\": string}], \"risks\": [string], \"next_action\": string, \"locked_terms\": [string]}.",
                userPrompt: "From: Sarah Lin <sarah@northstar.io>\nSubject: Plume Mail Enterprise Renewal — NDA & Invoice #INV-2026-0418\n\nHi team, please return the countersigned NDA and confirm the 99.95% SLA addendum before Thursday 17:00 UTC+8. Finance will settle Invoice #INV-2026-0418 ($18,400) within 15 business days after the Responses API production cutover passes QA."
            )

        case .responsesReasoningProbe:
            return AiStreamingWorkbenchPreset(
                id: id,
                title: title,
                subtitle: subtitle,
                systemImage: id.systemImage,
                scenario: .general,
                responseFormat: nil,
                defaultOutputLanguage: isZh ? .zhHans : .en,
                systemPrompt: isZh
                    ? "请先进行严谨的多步骤对比分析，再给出简洁可执行结论。重点比较时延、术语一致性与故障降级策略。"
                    : "Think step-by-step and compare trade-offs concisely before giving an actionable recommendation covering latency, terminology fidelity, and fallback resilience.",
                userPrompt: isZh
                    ? "我们正在为 Plume Mail 设计跨语言邮件处理链路：在 Responses API 流式通道上同时开启思考轨迹与 SQLite 专业术语自动注入，如何在首字延迟（TTFT < 800ms）与长邮件翻译准确度之间做最优权衡？请给出 3 条具体工程建议。"
                    : "We are designing Plume Mail's bilingual email pipeline with Responses API streaming reasoning traces and automatic SQLite glossary injection. How should we balance sub-800ms TTFT against long-thread translation fidelity? Give 3 concrete engineering recommendations."
            )
        }
    }

    /// Previews which local `TranslationGlossaryEntry` rules match the current prompt.
    public static func previewMatchedGlossaryTerms(
        prompt: String,
        entries: [TranslationGlossaryEntry],
        maxItems: Int = 20
    ) -> [AiStreamingGlossaryMatchItem] {
        let records = entries.map { entry in
            (
                id: entry.id.uuidString,
                source: entry.source,
                target: entry.target,
                preserveOriginal: entry.effectivePreserveOriginal,
                note: entry.note,
                isEnabled: entry.isEnabled
            )
        }
        return previewMatchedGlossaryTerms(prompt: prompt, records: records, maxItems: maxItems)
    }

    /// Previews which stored glossary tuples (e.g. daemon SQLite records) match `prompt`.
    public static func previewMatchedGlossaryTerms(
        prompt: String,
        records: [(id: String, source: String, target: String, preserveOriginal: Bool, note: String, isEnabled: Bool)],
        maxItems: Int = 20
    ) -> [AiStreamingGlossaryMatchItem] {
        let normalizedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalizedPrompt.isEmpty else { return [] }

        var matched: [AiStreamingGlossaryMatchItem] = []
        var seen: Set<String> = []

        let sorted = records
            .filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .sorted { $0.source.count > $1.source.count }

        for item in sorted {
            let trimmedSource = item.source.trimmingCharacters(in: .whitespacesAndNewlines)
            let key = trimmedSource.lowercased()
            guard !seen.contains(key) else { continue }
            if normalizedPrompt.contains(key) {
                seen.insert(key)
                let trimmedTarget = item.target.trimmingCharacters(in: .whitespacesAndNewlines)
                matched.append(
                    AiStreamingGlossaryMatchItem(
                        id: item.id,
                        source: trimmedSource,
                        target: trimmedTarget,
                        preserveOriginal: item.preserveOriginal || trimmedTarget.isEmpty,
                        note: item.note.trimmingCharacters(in: .whitespacesAndNewlines)
                    )
                )
                if matched.count >= max(1, maxItems) {
                    break
                }
            }
        }
        return matched
    }

    public static func scenarioTitle(_ scenario: AiStreamingScenarioOption, localeCode: String) -> String {
        AiStreamingWorkbenchL10n.string("scenario.\(scenario.rawValue)", localeCode: localeCode)
    }

    public static func formatElapsed(_ elapsedMs: Int) -> String {
        guard elapsedMs > 0 else { return "0.00 s" }
        if elapsedMs < 1000 {
            return "\(elapsedMs) ms"
        }
        return String(format: "%.2f s", Double(elapsedMs) / 1000.0)
    }

    public static func formatCharsPerSecond(_ cps: Double) -> String {
        guard cps > 0.05 else { return "--" }
        if cps >= 100 {
            return String(format: "%.0f ch/s", cps)
        }
        return String(format: "%.1f ch/s", cps)
    }

    public static func composeSubjectSuggestion(
        presetId: AiStreamingWorkbenchPresetId,
        localeCode: String
    ) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        switch presetId {
        case .bilingualGlossaryTranslate:
            return isZh ? "双语译文草稿" : "Bilingual Translation Draft"
        case .executiveCrossCulturalRewrite:
            return isZh ? "项目评审与条款跟进" : "Launch Review & Terms Follow-Up"
        case .contractPlainBreakdown:
            return isZh ? "合同条款拆解与修订建议" : "Contract Clause Breakdown & Redline Notes"
        case .structuredJsonExtract:
            return isZh ? "邮件关键信息结构化摘要" : "Structured Email Fact Summary"
        case .responsesReasoningProbe:
            return isZh ? "AI 流式分析要点" : "AI Streaming Analysis Notes"
        }
    }
}
