import Foundation
import PlumeModels

/// Deterministic cultural landmine detector, 4-rung diplomatic tone ladder prompt builder,
/// resilient JSON parser, Fact-Guard verifier, and `--demo` fixtures.
public enum ComposeDiplomaticLadderEngine: Sendable {
    private struct LandminePattern {
        let phrase: String
        let matchText: String
        let isWordBounded: Bool
        let severity: CulturalLandmineSeverity
        let enRisk: String
        let zhRisk: String
        let enSoftener: String
        let zhSoftener: String
    }

    private static let deterministicPatterns: [LandminePattern] = [
        .init(phrase: "you must", matchText: "you must", isWordBounded: true, severity: .high,
              enRisk: "Direct imperative sounds commanding across Keigo, UK, and executive threads.",
              zhRisk: "强硬命令句式（you must），在日语敬语、英式外交与高层沟通中极易引发抵触。",
              enSoftener: "We kindly ask that / Would you be able to", zhSoftener: "烦请协助 / 是否方便考虑（恐れ入りますが）"),
        .init(phrase: "you need to", matchText: "you need to", isWordBounded: true, severity: .medium,
              enRisk: "Assigns unilateral obligation without collaborative framing.",
              zhRisk: "单向施压式表达（you need to），缺少协商缓冲语。",
              enSoftener: "It would help us move forward if / Could we align on", zhSoftener: "为便于双方推进，能否请贵方协助"),
        .init(phrase: "asap", matchText: "asap", isWordBounded: true, severity: .medium,
              enRisk: "Urgency acronym feels brusque in German Sie, French Soutenu, and Japanese email.",
              zhRisk: "缩写催促（ASAP）在德语 Sie、法语书面语及日语商务邮件中显得粗鲁仓促。",
              enSoftener: "At your earliest convenience by [date]", zhSoftener: "如能在 [具体日期] 前回复，将不胜感激"),
        .init(phrase: "why didn't you", matchText: "why didn't you", isWordBounded: true, severity: .high,
              enRisk: "Accusatory 'why' question puts the counterpart on trial and damages rapport.",
              zhRisk: "质问式句型（why didn't you），带有强烈指责感，易破坏合作信任。",
              enSoftener: "Could you share an update on the status of", zhSoftener: "想跟进确认一下该事项目前的推进情况"),
        .init(phrase: "why haven't you", matchText: "why haven't you", isWordBounded: true, severity: .high,
              enRisk: "Confrontational tone escalates friction before confirming context.",
              zhRisk: "带指责意味的追问，容易激化情绪对立。",
              enSoftener: "Following up gently on", zhSoftener: "谨此礼貌跟进该事项的最新进展"),
        .init(phrase: "unacceptable", matchText: "unacceptable", isWordBounded: true, severity: .high,
              enRisk: "Hard moral condemnation closes negotiation room unless formally escalating.",
              zhRisk: "强烈否定词（unacceptable），除非进入正式法务升级，否则会直接关闭谈判空间。",
              enSoftener: "Falls outside our agreed SLA / poses a material challenge", zhSoftener: "目前条件暂超出双方既定 SLA / 存在较大挑战"),
        .init(phrase: "impossible", matchText: "impossible", isWordBounded: true, severity: .medium,
              enRisk: "Flat refusal clashes with Japanese face-saving and UK indirect diplomacy.",
              zhRisk: "生硬绝对否定（impossible），与日语顾全颜面及英式委婉原则冲突。",
              enSoftener: "Unfortunately we are unable to accommodate ... within current constraints", zhSoftener: "受限于当前资源与条款，实在抱歉暂无法直接承接"),
        .init(phrase: "per my last email", matchText: "per my last email", isWordBounded: true, severity: .high,
              enRisk: "Widely perceived as passive-aggressive in US/UK business culture.",
              zhRisk: "欧美职场典型被动攻击表达（per my last email），暗含讽刺对方未读邮件。",
              enSoftener: "To help keep all details in one place, I'm resharing", zhSoftener: "为方便查阅，以下为您重新附上此前同步的要点"),
        .init(phrase: "we refuse", matchText: "we refuse", isWordBounded: true, severity: .high,
              enRisk: "Combative phrasing creates avoidable adversarial posture.",
              zhRisk: "对抗性拒绝措辞，易让商业分歧演变为情绪对抗。",
              enSoftener: "We must respectfully decline", zhSoftener: "经慎重评估，很遗憾此次暂无法接受该提议"),
        .init(phrase: "必须", matchText: "必须", isWordBounded: false, severity: .high,
              enRisk: "Direct Chinese imperative ('必须') translates harshly into Japanese/English/German.",
              zhRisk: "「必须」属于强指令词，直译为外语时会显得居高临下且缺乏缓冲。",
              enSoftener: "Kindly ensure / We would appreciate it if", zhSoftener: "还望协助确认 / 烦请于 [时间] 前配合"),
        .init(phrase: "马上", matchText: "马上", isWordBounded: false, severity: .medium,
              enRisk: "Demanding immediacy ('马上') without context feels abrupt cross-culturally.",
              zhRisk: "「马上」缺乏礼貌缓冲与明确节点，跨文化沟通中易被视为无理催促。",
              enSoftener: "By [specific date/time] if feasible", zhSoftener: "如方便请尽量于 [具体时间节点] 前反馈"),
        .init(phrase: "为什么还没", matchText: "为什么还没", isWordBounded: false, severity: .high,
              enRisk: "Blame-oriented phrasing ('为什么还没') triggers defensive escalation.",
              zhRisk: "「为什么还没」带有质问语气，容易引起跨国对接方防御心理。",
              enSoftener: "Checking in on the latest progress for", zhSoftener: "想向您礼貌确认一下目前的进度安排"),
        .init(phrase: "不可能", matchText: "不可能", isWordBounded: false, severity: .high,
              enRisk: "Blunt rejection ('不可能') leaves no face-saving bridge.",
              zhRisk: "「不可能」过于生硬，缺少过渡与替代方案。",
              enSoftener: "Difficult to support under current terms; alternatively", zhSoftener: "按当前方案确实较难落地，建议探讨以下替代方式"),
        .init(phrase: "无法接受", matchText: "无法接受", isWordBounded: false, severity: .high,
              enRisk: "Sharp rejection ('无法接受') sounds adversarial in commercial talks.",
              zhRisk: "「无法接受」情绪对抗感偏强，建议改为条款/成本客观陈述。",
              enSoftener: "Not aligned with our current scope/budget framework", zhSoftener: "暂未能匹配我方当前的预算/范围框架"),
    ]

    public static func detectDeterministicLandmines(
        subject: String,
        body: String,
        profile: DiplomaticCulturalProfile,
        localeCode: String
    ) -> [CulturalLandmineFinding] {
        let combined = "\(subject)\n\(body)"
        let trimmed = combined.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let lowered = combined.lowercased()
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        var results: [CulturalLandmineFinding] = []
        var seen: Set<String> = []

        for pattern in deterministicPatterns {
            let matched: Bool = if pattern.isWordBounded {
                lowered.range(of: "(?<![a-z])\(NSRegularExpression.escapedPattern(for: pattern.matchText))(?![a-z])", options: .regularExpression) != nil
            } else {
                lowered.contains(pattern.matchText)
            }
            guard matched, seen.insert(pattern.phrase.lowercased()).inserted else { continue }
            results.append(CulturalLandmineFinding(
                sourcePhrase: pattern.phrase,
                severity: pattern.severity,
                culturalRisk: isZh ? "（针对 \(profile.shortTag)）\(pattern.zhRisk)" : "[\(profile.shortTag)] \(pattern.enRisk)",
                suggestedSoftener: isZh ? pattern.zhSoftener : pattern.enSoftener,
                isDeterministic: true
            ))
        }

        if (profile == .jaKeigo || profile == .frSoutenu || profile == .deSie) &&
            (lowered.hasPrefix("no") || lowered.hasPrefix("we cannot") || lowered.hasPrefix("不能") || lowered.hasPrefix("不行")) {
            let phrase = String(trimmed.prefix(24))
            if seen.insert(phrase.lowercased()).inserted {
                results.append(CulturalLandmineFinding(
                    sourcePhrase: phrase, severity: .advisory,
                    culturalRisk: isZh
                        ? "[\(profile.shortTag)] 开篇直接否定缺少「クッション言葉」（缓冲开场语）与问候。"
                        : "[\(profile.shortTag)] Opening directly with a refusal lacks a cushion phrase and courteous greeting.",
                    suggestedSoftener: isZh ? "先致谢或致以问候，再切入缓冲句" : "Lead with appreciation/greeting before the refusal",
                    isDeterministic: true
                ))
            }
        }
        return results.sorted { $0.severity.sortRank < $1.severity.sortRank }
    }

    // MARK: - Smart Defaults

    public static func inferDefaultScenario(subject: String, body: String) -> DiplomaticScenario {
        let sample = "\(subject)\n\(body)".lowercased()
        if containsAny(sample, ["overdue", "invoice", "unpaid", "past due", "payment", "催款", "逾期", "发票", "账款", "还没付"]) { return .overdueChase }
        if containsAny(sample, ["sorry", "apolog", "mistake", "outage", "incident", "delay on our side", "抱歉", "致歉", "失误", "故障"]) { return .accountableApology }
        if containsAny(sample, ["delay", "extend", "extension", "push back", "postpone", "extra time", "延期", "推迟", "缓冲", "顺延"]) { return .deadlineExtension }
        if containsAny(sample, ["discount", "price", "pricing", "budget", "scope", "out of scope", "fee", "报价", "折扣", "加价", "范围", "预算"]) { return .scopePricePushback }
        if containsAny(sample, ["policy", "sla", "contract", "compliance", "boundary", "non-negotiable", "底线", "合同", "合规", "条款"]) { return .firmBoundary }
        if containsAny(sample, ["decline", "cannot", "unable", "no,", "impossible", "婉拒", "拒绝", "不便", "无法"]) { return .politeDecline }
        return .scopePricePushback
    }

    public static func inferDefaultProfile(
        suggestedLanguage: TranslationTargetLanguage?,
        recipientAddresses: [String],
        fallbackLocale: String
    ) -> DiplomaticCulturalProfile {
        let joined = recipientAddresses.joined(separator: " ").lowercased()
        if joined.contains(".jp") { return .jaKeigo }
        if joined.contains(".de") || joined.contains(".at") || joined.contains(".ch") { return .deSie }
        if joined.contains(".uk") || joined.contains(".co.uk") { return .enUK }
        if joined.contains(".fr") { return .frSoutenu }
        if joined.contains(".kr") { return .koHonorific }
        if joined.contains(".cn") || joined.contains(".hk") || joined.contains(".tw") { return .zhHans }
        if let suggested = suggestedLanguage {
            switch suggested {
            case .ja: return .jaKeigo
            case .de: return .deSie
            case .fr: return .frSoutenu
            case .ko: return .koHonorific
            case .zhHans: return .zhHans
            case .en, .es: return .enUS
            }
        }
        return AppLanguage.from(code: fallbackLocale) == .zhHans ? .enUS : .enUK
    }

    private static func containsAny(_ text: String, _ needles: [String]) -> Bool {
        needles.contains { text.contains($0) }
    }

    // MARK: - Prompt Builder

    public static func buildPrompt(
        subject: String,
        body: String,
        userIntent: String,
        scenario: DiplomaticScenario,
        profile: DiplomaticCulturalProfile,
        backTranslationLocale: String,
        uiLocale: String,
        glossaryEntries: [TranslationGlossaryEntry] = []
    ) -> (system: String, user: String) {
        let backLang = TranslationTargetLanguage.from(code: backTranslationLocale)
        let uiLangName = AppLanguage.from(code: uiLocale) == .zhHans ? "Simplified Chinese (zh-Hans)" : "English (en)"
        let culturalSpec: String = switch profile {
        case .enUS: "US Business English: constructive, clear, solution-oriented warmth, concrete alternative."
        case .enUK: "UK Diplomatic English: understated hedging ('I'm afraid...', 'Would it be possible...'), polished courtesy."
        case .jaKeigo: "Japanese Business Keigo: mandatory クッション言葉 (恐れ入りますが, 誠に心苦しいのですが), proper 尊敬語/謙譲語, face-saving indirectness."
        case .deSie: "Formal German ('Sie'): consistent capitalized 'Sie/Ihnen/Ihr', objective Sachlichkeit, 'Mit freundlichen Grüßen'."
        case .frSoutenu: "Formal French ('Vous'): conditional mood softening, formal epistolary closings."
        case .koHonorific: "Korean Business Honorifics (합쇼체): respectful openings, indirect softening (죄송하지만, 양해 부탁드립니다)."
        case .zhHans: "High-EQ Simplified Chinese Business: 委婉缓冲敬辞（承蒙关照、实在抱歉、烦请理解、顺颂商祺）, preserving face while stating terms cleanly."
        }
        let glossaryText = glossaryEntries.isEmpty ? "None" : glossaryEntries.map { entry in
            entry.effectivePreserveOriginal ? "- Keep \"\(entry.source)\" verbatim" : "- \"\(entry.source)\" -> \"\(entry.target)\""
        }.joined(separator: "\n")

        let system = """
        You are an elite cross-cultural executive negotiation & diplomatic communications advisor inside Plume Mail.
        Inspect the user's draft for cultural friction, then synthesize ALL 4 calibrated firmness rungs simultaneously (1 = Warm & Cushioning, 2 = Balanced Diplomatic, 3 = Firm & Principled, 4 = Formal Executive Escalation).
        Output ONLY a single valid JSON object with no markdown fences and no commentary outside JSON.
        """
        let user = """
        Scenario: \(scenario.rawValue) — \(scenario.localizedTitle(localeCode: "en"))
        Target Language & Cultural Profile: \(profile.nativeLabel) (\(profile.aiLanguageCode))
        Cultural Etiquette Standard: \(culturalSpec)
        Back-Translation Language (`back_translation`): \(backLang.nativeName) (\(backLang.aiLanguageCode))
        UI Explanation Language (`landmines` & `cultural_rationale` & `etiquette_markers`): \(uiLangName)
        User Negotiation Guardrail: \(userIntent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "(None)" : userIntent)

        Locked Glossary Terms (MUST preserve/apply verbatim):
        \(glossaryText)

        STRICT FACT-GUARD RULES:
        - Preserve EVERY number, currency amount, date, time, percentage, email address, URL, and order/ticket/invoice ID verbatim across ALL 4 rungs.
        - Produce all 4 rungs (1, 2, 3, 4) with distinct, progressive firmness calibration and faithful `back_translation` in \(backLang.nativeName).

        Required JSON Schema:
        {"recommended_rung":2,"landmines":[{"source_phrase":"...","severity":"high|medium|advisory","cultural_risk":"...","suggested_softener":"..."}],"rungs":[{"rung":1,"subject":"...","body":"...","back_translation":"...","cultural_rationale":"...","etiquette_markers":["..."]}]}

        Source Draft Subject: \(subject.isEmpty ? "(No subject)" : subject)
        Source Draft Body:
        \(body.prefix(3800))
        """
        return (system, user)
    }

    // MARK: - Parser & Fact-Guard

    public static func parseReport(
        rawResponse: String,
        sourceSubject: String,
        sourceBody: String,
        scenario: DiplomaticScenario,
        profile: DiplomaticCulturalProfile,
        backTranslationLocale: String,
        glossaryCount: Int,
        uiLocale: String
    ) -> DiplomaticLadderReport {
        struct RawLandmine: Decodable { let source_phrase, severity, cultural_risk, suggested_softener: String? }
        struct RawRung: Decodable {
            let rung: Int?
            let subject, body, back_translation, cultural_rationale: String?
            let etiquette_markers: [String]?
        }
        struct RawPayload: Decodable {
            let recommended_rung: Int?
            let landmines: [RawLandmine]?
            let rungs: [RawRung]?
        }

        let backLang = TranslationTargetLanguage.from(code: backTranslationLocale)
        let deterministicMines = detectDeterministicLandmines(subject: sourceSubject, body: sourceBody, profile: profile, localeCode: uiLocale)
        let sourceCombined = "\(sourceSubject)\n\(sourceBody)"

        if let jsonStr = extractJsonObjectString(from: rawResponse),
           let data = jsonStr.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawPayload.self, from: data),
           let rawRungs = decoded.rungs, !rawRungs.isEmpty {

            var mergedMines = deterministicMines
            var seenPhrases = Set(deterministicMines.map { $0.sourcePhrase.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
            for item in decoded.landmines ?? [] {
                let phrase = (item.source_phrase ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !phrase.isEmpty, seenPhrases.insert(phrase.lowercased()).inserted else { continue }
                mergedMines.append(CulturalLandmineFinding(
                    sourcePhrase: phrase,
                    severity: CulturalLandmineSeverity(rawValue: (item.severity ?? "").lowercased()) ?? .medium,
                    culturalRisk: (item.cultural_risk ?? "").trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "-",
                    suggestedSoftener: (item.suggested_softener ?? "").trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "-",
                    isDeterministic: false
                ))
            }
            mergedMines.sort { $0.severity.sortRank < $1.severity.sortRank }

            var parsedByRung: [DiplomaticFirmnessRung: DiplomaticLadderRungDraft] = [:]
            for raw in rawRungs {
                guard let rungVal = raw.rung, let rung = DiplomaticFirmnessRung(rawValue: rungVal) else { continue }
                let bodyText = (raw.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                guard !bodyText.isEmpty else { continue }
                let finalSubject = (raw.subject ?? "").trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? sourceSubject
                let backText = (raw.back_translation ?? "").trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? bodyText
                let rationale = (raw.cultural_rationale ?? "").trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? profile.etiquetteHallmark(localeCode: uiLocale)
                let markers = (raw.etiquette_markers ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                parsedByRung[rung] = DiplomaticLadderRungDraft(
                    rung: rung, subject: finalSubject, body: bodyText, backTranslation: backText, culturalRationale: rationale,
                    etiquetteMarkers: markers.isEmpty ? [profile.shortTag, rung.localizedTitle(localeCode: uiLocale)] : markers,
                    factGuard: verifyFactGuard(sourceText: sourceCombined, targetText: "\(finalSubject)\n\(bodyText)")
                )
            }

            if !parsedByRung.isEmpty {
                let fallbackDemo = demoReport(
                    subject: sourceSubject, body: sourceBody, userIntent: "", scenario: scenario,
                    profile: profile, backTranslationLocale: backTranslationLocale, glossaryCount: glossaryCount, uiLocale: uiLocale
                )
                let completeRungs = DiplomaticFirmnessRung.allCases.compactMap { parsedByRung[$0] ?? fallbackDemo.draft(for: $0) }
                let rec = decoded.recommended_rung.flatMap(DiplomaticFirmnessRung.init(rawValue:)) ?? scenario.defaultRecommendedRung
                return DiplomaticLadderReport(
                    scenario: scenario, profile: profile, backTranslationLanguage: backLang, landmines: mergedMines,
                    rungs: completeRungs, recommendedRung: rec, glossaryAppliedCount: glossaryCount, isDemoFallback: false
                )
            }
        }

        return demoReport(
            subject: sourceSubject, body: sourceBody, userIntent: "", scenario: scenario,
            profile: profile, backTranslationLocale: backTranslationLocale, glossaryCount: glossaryCount, uiLocale: uiLocale
        )
    }

    public static func verifyFactGuard(sourceText: String, targetText: String) -> DiplomaticFactGuardSummary {
        let patterns = [
            #"(?:USD|EUR|GBP|JPY|CNY)?\s*[$€£¥₩]\s*\d+(?:[.,]\d+)*"#,
            #"\b\d+(?:[.,]\d+)?%"#,
            #"\b20\d{2}[-/]\d{1,2}[-/]\d{1,2}\b"#,
            #"\b[A-Z]{2,6}-\d{2,}(?:-\d+)?\b"#,
            #"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}"#,
            #"\b\d+(?:[.,]\d+)*\b"#
        ]
        var checked: [String] = []
        var seenNorm: Set<String> = []
        for pattern in patterns {
            for token in extractMatches(in: sourceText, pattern: pattern) {
                let norm = normalizeToken(token)
                guard !norm.isEmpty, seenNorm.insert(norm).inserted else { continue }
                if norm.count == 1 && token.rangeOfCharacter(from: CharacterSet(charactersIn: "$€£¥₩%")) == nil { continue }
                checked.append(token)
            }
        }
        let normalizedTarget = normalizeToken(targetText)
        let missing = checked.filter { token in
            let norm = normalizeToken(token)
            return !normalizedTarget.contains(norm) && !normalizedTarget.contains(norm.replacingOccurrences(of: ",", with: ""))
        }
        return DiplomaticFactGuardSummary(checkedTokens: checked, missingTokens: missing)
    }

    private static func normalizeToken(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(of: " ", with: "")
    }

    private static func extractMatches(in text: String, pattern: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]).trimmingCharacters(in: .whitespacesAndNewlines) }
        }
    }

    private static func extractJsonObjectString(from rawText: String) -> String? {
        var text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") { text = String(text[text.index(after: firstNewline)...]) }
            if let lastFence = text.range(of: "```", options: .backwards) { text = String(text[..<lastFence.lowerBound]) }
        }
        guard let first = text.firstIndex(of: "{"), let last = text.lastIndex(of: "}"), first <= last else { return nil }
        return String(text[first...last])
    }

    public static func formatBilingualReference(
        rung: DiplomaticLadderRungDraft,
        profile: DiplomaticCulturalProfile,
        backTranslationLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let targetHeader = ComposeDiplomaticLadderL10n.string("diplomatic.bilingual_ref.header_target", localeCode: localeCode)
        let backHeader = ComposeDiplomaticLadderL10n.string("diplomatic.bilingual_ref.header_back", localeCode: localeCode)
        return "---\n[\(targetHeader) · \(profile.shortTag) · \(rung.rung.localizedTitle(localeCode: localeCode))]\n\(rung.body)\n\n[\(backHeader) · \(backTranslationLanguage.nativeName)]\n\(rung.backTranslation)"
    }

    // MARK: - Demo Presets & Rich 4-Rung Fixtures

    public static func demoPresets(localeCode: String) -> [DiplomaticLadderDemoPreset] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        return [
            DiplomaticLadderDemoPreset(
                id: "tokyo-price-pushback",
                title: isZh ? "东京供应商涨价婉拒（日语敬语）" : "Tokyo Vendor Price Pushback (Japanese Keigo)",
                to: "田中健二 <tanaka@tokyo-parts.co.jp>",
                subject: "RE: Q3 2027 Renewal Pricing ($64,000 / 15% Cap)",
                body: "Tanaka-san,\n\nWhy didn't you notify us earlier? The 22% increase to $64,000 is unacceptable and impossible for our Q3 budget. You must keep the 15% discount cap before 2027-05-15 or we cannot renew INV-2027-09.",
                userIntent: isZh ? "守住 15% 折扣上限，保住 2027-05-15 节点与长期合作" : "Hold 15% discount cap & 2027-05-15 cutoff while preserving long-term partnership",
                scenario: .scopePricePushback,
                profile: .jaKeigo
            ),
            DiplomaticLadderDemoPreset(
                id: "berlin-deadline-extension",
                title: isZh ? "柏林企业客户延期协商（德语 Sie）" : "Berlin Enterprise Deadline Extension (German Sie)",
                to: "Dr. Lukas Weber <weber@berlin-systems.de>",
                subject: "Deployment Window Adjustment — Ticket #SLA-408 (2027-06-12)",
                body: "Hello Dr. Weber,\n\nWe must push back the 2027-06-01 rollout to 2027-06-12 due to final security audit checks. Please confirm ASAP.",
                userIntent: isZh ? "主动争取 11 天安全审计缓冲，维持 99.95% SLA 信心" : "Request 11-day buffer for security audit while reassuring 99.95% SLA",
                scenario: .deadlineExtension,
                profile: .deSie
            ),
            DiplomaticLadderDemoPreset(
                id: "london-scope-decline",
                title: isZh ? "伦敦客户免费加需求婉拒（英式外交）" : "London Out-of-Scope Decline (UK Diplomatic)",
                to: "Claire Martin <claire@london-advisory.co.uk>",
                subject: "Additional Custom SSO Scope — Phase 2 Estimate (£14,500)",
                body: "Hi Claire,\n\nPer my last email, custom SAML SSO is out of scope and we refuse to absorb £14,500 in extra work for free. Let us know if you want to pay for Phase 2.",
                userIntent: isZh ? "礼貌拒绝免费增加 SAML SSO，引导走 £14,500 二期立项" : "Decline unpaid SAML SSO creep gracefully and offer £14,500 Phase 2 option",
                scenario: .politeDecline,
                profile: .enUK
            ),
        ]
    }

    public static func demoReport(
        subject: String,
        body: String,
        userIntent: String,
        scenario: DiplomaticScenario,
        profile: DiplomaticCulturalProfile,
        backTranslationLocale: String,
        glossaryCount: Int,
        uiLocale: String
    ) -> DiplomaticLadderReport {
        let backLang = TranslationTargetLanguage.from(code: backTranslationLocale)
        let isZhBack = backLang == .zhHans
        let isZhUi = AppLanguage.from(code: uiLocale) == .zhHans
        let landmines = detectDeterministicLandmines(subject: subject, body: body, profile: profile, localeCode: uiLocale)
        let sourceCombined = "\(subject)\n\(body)"
        let factTokensNote = verifyFactGuard(sourceText: sourceCombined, targetText: "").checkedTokens.prefix(5).joined(separator: " · ")

        let rungs = DiplomaticFirmnessRung.allCases.map { rung in
            let generated = buildDemoRungContent(
                rung: rung, scenario: scenario, profile: profile,
                sourceSubject: subject, sourceBody: body,
                factSnippet: factTokensNote, isZhBack: isZhBack, isZhUi: isZhUi
            )
            return DiplomaticLadderRungDraft(
                rung: rung, subject: generated.subject, body: generated.body,
                backTranslation: generated.backTranslation, culturalRationale: generated.rationale,
                etiquetteMarkers: generated.markers,
                factGuard: verifyFactGuard(sourceText: sourceCombined, targetText: "\(generated.subject)\n\(generated.body)")
            )
        }
        return DiplomaticLadderReport(
            scenario: scenario, profile: profile, backTranslationLanguage: backLang,
            landmines: landmines, rungs: rungs, recommendedRung: scenario.defaultRecommendedRung,
            glossaryAppliedCount: glossaryCount, isDemoFallback: true
        )
    }

    private static func buildDemoRungContent(
        rung: DiplomaticFirmnessRung, scenario: DiplomaticScenario, profile: DiplomaticCulturalProfile,
        sourceSubject: String, sourceBody: String, factSnippet: String, isZhBack: Bool, isZhUi: Bool
    ) -> (subject: String, body: String, backTranslation: String, rationale: String, markers: [String]) {
        let cleanSubject = sourceSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let fallbackSubj = cleanSubject.isEmpty ? scenario.localizedTitle(localeCode: "en") : cleanSubject
        let factsLine = factSnippet.isEmpty ? "" : "\n\n[\(factSnippet)]"

        if profile == .jaKeigo && (sourceBody.contains("64,000") || scenario == .scopePricePushback) {
            return japaneseKeigoPriceDemo(rung: rung, fallbackSubject: fallbackSubj, isZhBack: isZhBack, isZhUi: isZhUi)
        }
        if profile == .deSie && (sourceBody.contains("SLA-408") || scenario == .deadlineExtension) {
            return germanSieDeadlineDemo(rung: rung, fallbackSubject: fallbackSubj, isZhBack: isZhBack, isZhUi: isZhUi)
        }
        if profile == .enUK && (sourceBody.contains("14,500") || scenario == .politeDecline) {
            return ukDiplomaticDeclineDemo(rung: rung, fallbackSubject: fallbackSubj, isZhBack: isZhBack, isZhUi: isZhUi)
        }

        let subj = cleanSubject.isEmpty ? "[\(profile.shortTag)] \(scenario.localizedTitle(localeCode: profile.targetLanguage.rawValue))" : cleanSubject
        let coreNote = sourceBody.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? scenario.localizedSubtitle(localeCode: "en")
        let body: String
        let back: String

        switch profile {
        case .jaKeigo:
            let cushion = rung == .warmCushioning ? "平素より大変お世話になっております。誠に恐れ入りますが、" : (rung == .formalEscalation ? "平素より格別のご高配を賜り厚く御礼申し上げます。契約条件に基づき、下記の通り正式にご連絡申し上げます。" : "いつもお世話になっております。恐れ入りますが、")
            body = "田中様\n\n\(cushion)\(scenario.localizedTitle(localeCode: "en"))の件につきましてご連絡いたしました。\n\n\(coreNote)\(factsLine)\n\n何卒ご理解・ご検討賜れますと幸いです。よろしくお願いいたします。"
            back = isZhBack ? "致 田中先生：\n\n\(rung == .warmCushioning ? "承蒙平日关照，实在抱歉冒昧打扰，" : "感谢一贯支持，谨此正式沟通：")关于本事宜，经慎重确认，恳请贵方予以理解并协助推进。\(factsLine)\n\n敬请惠复。" : "Dear Tanaka-san, Thank you for your continued partnership. Regarding this matter (\(rung.localizedTitle(localeCode: "en"))): \(coreNote)\(factsLine)"
        case .deSie:
            let opener = rung == .warmCushioning ? "vielen Dank für die bisherige konstruktive Zusammenarbeit. Wir möchten Sie höflich um Abstimmung zu folgendem Punkt bitten:" : (rung == .formalEscalation ? "unter Bezugnahme auf unsere vertraglichen Vereinbarungen teilen wir Ihnen Folgendes verbindlich mit:" : "vielen Dank für Ihre Nachricht. Gerne möchten wir hierzu transparent Stellung nehmen:")
            body = "Sehr geehrte Damen und Herren,\n\n\(opener)\n\n\(coreNote)\(factsLine)\n\nWir danken Ihnen für Ihr Verständnis und freuen uns auf Ihre Rückmeldung.\n\nMit freundlichen Grüßen"
            back = isZhBack ? "尊敬的各位：\n\n感谢贵方一贯的建设性合作。现以「\(rung.localizedTitle(localeCode: "zh-Hans"))」语气同步我方立场与节点：\(factsLine)\n\n谨祝商祺。" : "Dear Partners, Thank you for your cooperation. In a \(rung.localizedTitle(localeCode: "en")) register: \(coreNote)\(factsLine)"
        case .frSoutenu:
            body = "Madame, Monsieur,\n\nNous vous remercions sincèrement de votre confiance. Dans un esprit de transparence, nous souhaitons porter à votre attention les éléments suivants :\n\n\(coreNote)\(factsLine)\n\nNous restons à votre entière disposition pour en échanger.\n\nBien cordialement,"
            back = isZhBack ? "尊敬的先生/女士：\n\n衷心感谢您的信任。本着坦诚协作原则，谨此以「\(rung.localizedTitle(localeCode: "zh-Hans"))」分寸同步如下安排：\(factsLine)\n\n顺颂商祺。" : "Dear Sir/Madam, Thank you for your trust. With \(rung.localizedTitle(localeCode: "en")) framing: \(coreNote)\(factsLine)"
        case .koHonorific:
            body = "안녕하세요,\n\n항상 협력해 주셔서 진심으로 감사드립니다. 죄송하지만 아래 사항에 대해 너그러운 양해와 검토 부탁드립니다.\n\n\(coreNote)\(factsLine)\n\n감사합니다."
            back = isZhBack ? "您好：\n\n衷心感谢贵方一直以来的配合。非常抱歉，就以下事宜恳请贵方理解并协助确认：\(factsLine)\n\n谢谢。" : "Hello, Thank you for your continued cooperation. We kindly ask for your understanding regarding: \(coreNote)\(factsLine)"
        case .zhHans:
            let toneOpener = rung == .warmCushioning ? "感谢贵方一直以来的支持与信任！非常抱歉，关于以下事项还望您多多海涵与协助：" : (rung == .formalEscalation ? "承蒙贵方长期合作。依据双方既定协议与 SLA 约定，现正式致函确认如下事项：" : "感谢您同步相关情况！经内部慎重评估，谨此就以下要点与贵方坦诚沟通：")
            body = "您好：\n\n\(toneOpener)\n\n\(coreNote)\(factsLine)\n\n如方便请随时告知您的想法，期待共同稳妥推进。顺颂商祺！"
            back = isZhBack ? body : "Dear Partner, Thank you for your support. Using \(rung.localizedTitle(localeCode: "en")) calibration: \(coreNote)\(factsLine)"
        case .enUK, .enUS:
            let opener = rung == .warmCushioning ? "Thank you very much for reaching out and for your partnership. I'm afraid we have a small constraint on our side:" : (rung == .formalEscalation ? "Further to our contractual terms, we are writing to formally place on record our position on the following:" : "Thank you for sharing these details. To keep our collaboration aligned, here is where things stand:")
            body = "Dear Team,\n\n\(opener)\n\n\(coreNote)\(factsLine)\n\nWe genuinely appreciate your flexibility and look forward to agreeing on next steps.\n\nKind regards,"
            back = isZhBack ? "尊敬的团队：\n\n非常感谢贵方的沟通与合作。关于本事项，谨以「\(rung.localizedTitle(localeCode: "zh-Hans"))」立场说明如下：\(factsLine)\n\n期待尽快达成共识，顺颂商祺。" : body
        }
        let rationale = isZhUi
            ? "已按 \(profile.shortTag) 规范移除直白命令词，采用「\(rung.localizedTitle(localeCode: "zh-Hans"))」语气并保留全部关键事实。"
            : "Removed blunt triggers per \(profile.shortTag) norms, calibrated to \(rung.localizedTitle(localeCode: "en")) while locking all facts."
        let markers = isZhUi ? [profile.shortTag, rung.localizedTitle(localeCode: "zh-Hans"), "零事实漂移"] : [profile.shortTag, rung.localizedTitle(localeCode: "en"), "Fact-Locked"]
        return (subj, body, back, rationale, markers)
    }

    private static func japaneseKeigoPriceDemo(
        rung: DiplomaticFirmnessRung, fallbackSubject: String, isZhBack: Bool, isZhUi: Bool
    ) -> (subject: String, body: String, backTranslation: String, rationale: String, markers: [String]) {
        switch rung {
        case .warmCushioning:
            let body = "田中様\n\n平素より大変お世話になっております。Q3 2027 の更新条件につきまして丁寧にご提案いただき誠にありがとうございます。\n\n誠に心苦しいお願いではございますが、弊社 Q3 予算枠の都合上、$64,000（22% 増）への改定をそのまま承ることが難しい状況でございます。恐れ入りますが、2027-05-15 までに現行の 15% 割引上限（INV-2027-09）にて再調整いただくことは可能でしょうか。\n\n長年の信頼関係を大切にいたしたく、何卒ご検討賜れますと幸いです。"
            let back = isZhBack ? "致 田中先生：\n\n承蒙平日多方关照，非常感谢贵方就 2027 年 Q3 续约条件提出的细致方案。\n\n实在深感抱歉提出此请求，受限于我方 Q3 预算额度，难以直接承接上调 22% 至 $64,000 的方案。冒昧请问，能否请在 2027-05-15 前按现行 15% 折扣上限（INV-2027-09）重新协调？\n\n我们非常珍惜双方长期信任，恳请惠予斟酌。" : "Dear Tanaka-san, Thank you for your Q3 2027 proposal. Reluctantly, due to Q3 budget limits we cannot absorb the 22% increase to $64,000. Would you consider adjusting INV-2027-09 within the 15% cap by 2027-05-15?"
            return ("【ご相談】\(fallbackSubject)", body, back, isZhUi ? "使用「誠に心苦しいお願いではございますが」超柔和缓冲词，化解质问语气。" : "Leads with gratitude and soft cushion phrase (誠に心苦しい) to protect long-term harmony.", isZhUi ? ["クッション言葉", "謙譲語", "顔面保全"] : ["Cushion Phrase", "Kenjougo", "Face-Saving"])
        case .balancedDiplomatic:
            let body = "田中様\n\nいつも大変お世話になっております。Q3 2027 のご更新見積もり（INV-2027-09）をご共有いただき御礼申し上げます。\n\n恐れ入りますが、今回ご提示の 22% 増・$64,000 の価格改定は弊社の承認済み 15% 割引上限を超えており、社内稟議を通すことが困難でございます。つきましては、2027-05-15 を目処に 15% 上限枠内での再見積もりをご相談させていただけますでしょうか。\n\n何卒よろしくお願い申し上げます。"
            let back = isZhBack ? "致 田中先生：\n\n感谢发来 2027 年 Q3 续约报价（INV-2027-09）。\n\n抱歉打扰，贵方此次提出的 22% 涨幅（$64,000）已超出我方 15% 折扣上限，内部审批较难通过。能否请双方以 2027-05-15 为节点，在 15% 上限范围内重新商定报价？\n\n敬请协助。" : "Dear Tanaka-san, Thank you for INV-2027-09. Excuse us for raising this, but the 22% increase to $64,000 exceeds our approved 15% cap. Could we align on a revised quote by 2027-05-15?"
            return ("【再調整のご相談】\(fallbackSubject)", body, back, isZhUi ? "以「恐れ入りますが」引入内部审批客观限制，不卑不亢守住 15% 折扣与 2027-05-15 节点。" : "Balances '恐れ入りますが' courtesy with clear internal budget constraint at 15% cap & 2027-05-15.", isZhUi ? ["恐れ入りますが", "客観根拠", "推奨"] : ["Osorerimasuga", "Budget Anchor", "Recommended"])
        case .firmPrincipled:
            let body = "田中様\n\n平素よりお世話になっております。INV-2027-09（Q3 2027 更新）の価格条件についてご連絡申し上げます。\n\n結論から申し上げますと、22% 増となる $64,000 の条件は弊社予算規定上お受けいたしかねます。継続発注の前提として既存の 15% 割引上限の維持が必要です。2027-05-15 までに修正版をお送りいただけない場合、代替案の検討を進めざるを得ません。\n\nご回答をお待ちしております。"
            let back = isZhBack ? "致 田中先生：\n\n现就 INV-2027-09（2027 年 Q3 续约）价格条件正式沟通。受预算制度限制，我方无法接受涨幅 22%、总额 $64,000 的方案，续约须维持 15% 折扣上限。若 2027-05-15 前未收到修正版，我方将启动替代方案评估。" : "Dear Tanaka-san, Under our budget policy we cannot accept the 22% increase to $64,000 on INV-2027-09. Maintaining the 15% cap is required; without a revised quote by 2027-05-15, we must evaluate alternatives."
            return ("【重要】\(fallbackSubject)", body, back, isZhUi ? "保留敬语壳层（「お受けいたしかねます」），明确告知 2027-05-15 后将启动备选方案。" : "Maintains Keigo politeness while stating a clear walk-away threshold after 2027-05-15.", isZhUi ? ["敬語維持", "期限明示", "代替案示唆"] : ["Keigo Maintained", "Hard Cutoff", "Walk-Away"])
        case .formalEscalation:
            let body = "田中様（CC: ご関係部門責任者各位）\n\n平素より格別のご高配を賜り厚く御礼申し上げます。契約番号 INV-2027-09 の Q3 2027 更新に関し、書面にてご連絡いたします。\n\n事前合意のある 15% 割引上限を上回る 22% 増（$64,000）のご提示は、現行取引条件に照らし承諾いたしかねます。2027-05-15 までに 15% 上限準拠の見積書をご提出いただけない場合、本件更新は見送らせていただきます。"
            let back = isZhBack ? "田中先生（抄送相关部门负责人）：\n\n现就合同编号 INV-2027-09 的 2027 年 Q3 续约正式书面致函。贵方提出的 22% 涨价（$64,000）超出 15% 折扣上限约定，依据现行条款不予批准。若 2027-05-15 前未能收到合规报价，我方将中止本次续约。" : "Dear Tanaka-san (CC: Management), We formally place on record regarding INV-2027-09 that the 22% increase to $64,000 breaches our 15% cap agreement and is declined unless revised by 2027-05-15."
            return ("【正式通知】\(fallbackSubject)", body, back, isZhUi ? "最高正式书面敬语体，锚定合同编号并适合抄送双方管理层留痕。" : "Formal written escalation posture suitable for CC'd executive records.", isZhUi ? ["正式書面体", "経営層CC", "契約留痕"] : ["Formal Record", "Executive CC", "Contractual"])
        }
    }

    private static func germanSieDeadlineDemo(
        rung: DiplomaticFirmnessRung, fallbackSubject: String, isZhBack: Bool, isZhUi: Bool
    ) -> (subject: String, body: String, backTranslation: String, rationale: String, markers: [String]) {
        let body: String
        let back: String
        switch rung {
        case .warmCushioning:
            body = "Sehr geehrter Herr Dr. Weber,\n\nvielen Dank für Ihr Vertrauen bei Ticket #SLA-408. Um Ihnen die gewohnte Sicherheitsqualität zu liefern, möchten wir Sie herzlich um eine kurze Verschiebung vom 2027-06-01 auf den 2027-06-12 bitten.\n\nMit freundlichen Grüßen"
            back = isZhBack ? "尊敬的 Weber 博士：\n\n感谢您对工单 #SLA-408 的信任。为确保安全品质，诚挚恳请将上线窗口从 2027-06-01 微调至 2027-06-12。\n\n谨致问候" : "Dear Dr. Weber, Thank you for your trust on #SLA-408. To guarantee security quality, we kindly ask to shift 2027-06-01 to 2027-06-12."
        case .balancedDiplomatic:
            body = "Sehr geehrter Herr Dr. Weber,\n\nim Rahmen unserer abschließenden Sicherheitsprüfung für Ticket #SLA-408 schlagen wir vor, das Rollout-Fenster vom 2027-06-01 auf den 2027-06-12 zu verlegen. Unsere 99.95% SLA-Verfügbarkeit bleibt davon unberührt.\n\nMit freundlichen Grüßen"
            back = isZhBack ? "尊敬的 Weber 博士：\n\n在工单 #SLA-408 的最终安全审计中，我们建议将上线窗口由 2027-06-01 调整至 2027-06-12，99.95% SLA 承诺不受影响。\n\n顺颂商祺" : "Dear Dr. Weber, For the final security audit on #SLA-408, we propose moving rollout from 2027-06-01 to 2027-06-12 while keeping 99.95% SLA intact."
        case .firmPrincipled:
            body = "Sehr geehrter Herr Dr. Weber,\n\nfür Ticket #SLA-408 ist eine Freigabe am 2027-06-01 vor Abschluss der Sicherheitsprüfung nicht zu verantworten. Der neue verbindliche Zieltermin ist der 2027-06-12.\n\nMit freundlichen Grüßen"
            back = isZhBack ? "尊敬的 Weber 博士：\n\n安全审计完成前，工单 #SLA-408 无法于 2027-06-01 贸然上线，新的确定目标日期为 2027-06-12。\n\n此致" : "Dear Dr. Weber, Releasing #SLA-408 on 2027-06-01 prior to audit completion is not responsible; our firm target is 2027-06-12."
        case .formalEscalation:
            body = "Sehr geehrter Herr Dr. Weber,\n\nhiermit zeigen wir für Ticket #SLA-408 formell die Terminanpassung vom 2027-06-01 auf den 2027-06-12 gemäß Compliance-Vorgabe an. Sämtliche 99.95% SLA-Zusagen gelten unverändert fort.\n\nMit freundlichen Grüßen"
            back = isZhBack ? "尊敬的 Weber 博士：\n\n特此依据合规要求，正式通知将工单 #SLA-408 交付时间由 2027-06-01 调整为 2027-06-12，99.95% SLA 承诺不变。\n\n谨上" : "Dear Dr. Weber, We formally notify the compliance-mandated schedule adjustment for #SLA-408 from 2027-06-01 to 2027-06-12."
        }
        return (fallbackSubject, body, back, isZhUi ? "德语区严谨使用「Herr Dr. Weber」尊称与「Sie」，以安全审计客观事实替代催促口吻。" : "Uses 'Herr Dr. Weber' + formal 'Sie' with factual Sachlichkeit around the security audit.", isZhUi ? ["Sie 敬称", "Sachlichkeit", "SLA 锚定"] : ["Formal Sie", "Sachlichkeit", "SLA-Anchored"])
    }

    private static func ukDiplomaticDeclineDemo(
        rung: DiplomaticFirmnessRung, fallbackSubject: String, isZhBack: Bool, isZhUi: Bool
    ) -> (subject: String, body: String, backTranslation: String, rationale: String, markers: [String]) {
        let body: String
        let back: String
        switch rung {
        case .warmCushioning:
            body = "Dear Claire,\n\nThank you ever so much for thinking of us for the custom SAML SSO addition. I'm afraid our current Phase 1 allocation wouldn't quite stretch to absorb the £14,500 engineering effort without impacting your existing milestones.\n\nWould you like me to put together a concise Phase 2 option at £14,500 for your review?\n\nWarmest regards,"
            back = isZhBack ? "亲爱的 Claire：\n\n非常感谢贵方提出定制 SAML SSO 需求。实在抱歉，现有第一期资源难以在不影响既定里程碑的前提下消化 £14,500 的额外研发投入。是否需要我为您整理一份 £14,500 的二期方案供参考？\n\n谨致诚挚问候" : body
        case .balancedDiplomatic:
            body = "Dear Claire,\n\nThank you for your note. While we'd love to support custom SAML SSO, it sits outside the agreed Phase 1 scope, and we're unable to absorb the £14,500 cost within the current contract.\n\nIf helpful, we can schedule this cleanly as a £14,500 Phase 2 workstream.\n\nKind regards,"
            back = isZhBack ? "亲爱的 Claire：\n\n感谢来信。定制 SAML SSO 超出已约定的一期范围，现有合同难以承担 £14,500 的额外成本。如有需要，我们可将其规划为 £14,500 的独立二期工作包。\n\n顺颂商祺" : body
        case .firmPrincipled:
            body = "Dear Claire,\n\nTo clarify our contract boundary, custom SAML SSO is out of scope for Phase 1 and cannot be delivered at no charge. Proceeding requires a £14,500 Phase 2 change order.\n\nBest regards,"
            back = isZhBack ? "亲爱的 Claire：\n\n谨此明确合同边界：定制 SAML SSO 不属于一期范围，无法免费交付。如需推进，须签署 £14,500 的二期变更单。\n\n谨上" : body
        case .formalEscalation:
            body = "Dear Claire,\n\nFor the project record, custom SAML SSO falls outside our executed Phase 1 Statement of Work. Delivery is contingent on an approved £14,500 Phase 2 SOW addendum prior to engineering start.\n\nYours sincerely,"
            back = isZhBack ? "亲爱的 Claire：\n\n谨作项目正式留痕：定制 SAML SSO 不在已签署的一期 SOW 范围内，须先获批 £14,500 的二期补充协议后方可启动开发。\n\n此致敬礼" : body
        }
        return (fallbackSubject, body, back, isZhUi ? "移除「Per my last email」与「we refuse」，改用英式克制缓冲（I'm afraid / would you like）。" : "Replaces 'Per my last email' and 'we refuse' with classic UK understated diplomacy.", isZhUi ? ["英式缓冲", "无冲突边界", "£14,500 留痕"] : ["UK Hedging", "Graceful No", "£14,500 Locked"])
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
