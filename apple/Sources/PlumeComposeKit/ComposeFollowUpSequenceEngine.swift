import Foundation
import PlumeModels

/// Deterministic prompt architect, progressive streaming JSON parser, numerical/date fact guard,
/// recipient address parser, signature-safe draft applier, Markdown exporter, and `--demo` fixture
/// engine for Compose AI Multi-Touch Cross-Language Follow-Up Sequence Architect Studio.
public enum ComposeFollowUpSequenceEngine: Sendable {
    // MARK: - Target Language & Delivery Window Inference

    public static func resolveTargetLanguage(
        suggested: TranslationTargetLanguage?,
        draftSubject: String,
        draftBody: String,
        recipients: String,
        threadDetail: MessageDetail?,
        localeCode: String
    ) -> FollowUpTargetLanguage {
        if let suggested {
            return FollowUpTargetLanguage.from(translationLanguage: suggested)
        }
        let draftSample = "\(draftSubject)\n\(draftBody)".trimmingCharacters(in: .whitespacesAndNewlines)
        if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: draftSample) {
            let lang = TranslationTargetLanguage.from(code: detected)
            if lang != .zhHans || AppLanguage.from(code: localeCode) != .zhHans {
                return FollowUpTargetLanguage.from(translationLanguage: lang)
            }
        }
        if let domainLang = inferLanguageFromRecipientDomains(recipients) {
            return domainLang
        }
        if let detail = threadDetail {
            let threadSample = "\(detail.summary.subject)\n\(detail.textBody)"
            if let detected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: threadSample) {
                return FollowUpTargetLanguage.from(translationLanguage: TranslationTargetLanguage.from(code: detected))
            }
        }
        return AppLanguage.from(code: localeCode) == .zhHans ? .en : .en
    }

    private static func inferLanguageFromRecipientDomains(_ recipients: String) -> FollowUpTargetLanguage? {
        let addresses = parseEmailAddresses(from: recipients)
        for item in addresses {
            let lower = item.address.lowercased()
            if lower.hasSuffix(".jp") { return .ja }
            if lower.hasSuffix(".kr") { return .ko }
            if lower.hasSuffix(".de") || lower.hasSuffix(".at") { return .de }
            if lower.hasSuffix(".fr") { return .fr }
            if lower.hasSuffix(".es") { return .es }
        }
        return nil
    }

    public static func inferRecommendedDeliverySummary(
        recipients: String,
        targetLanguage: FollowUpTargetLanguage,
        localeCode: String
    ) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let addresses = parseEmailAddresses(from: recipients)
        let domains = addresses.compactMap { $0.address.lowercased().split(separator: "@").last.map(String.init) }

        if domains.contains(where: { $0.hasSuffix(".jp") }) || targetLanguage == .ja {
            return isZh
                ? "周二–周四 09:30–11:00 JST（东京商务晨间）"
                : "Tue–Thu 09:30–11:00 JST (Tokyo business morning)"
        }
        if domains.contains(where: { $0.hasSuffix(".kr") }) || targetLanguage == .ko {
            return isZh
                ? "周二–周四 09:30–11:00 KST（首尔办公黄金段）"
                : "Tue–Thu 09:30–11:00 KST (Seoul morning window)"
        }
        if domains.contains(where: { $0.hasSuffix(".de") || $0.hasSuffix(".fr") || $0.hasSuffix(".es") })
            || targetLanguage == .de || targetLanguage == .fr || targetLanguage == .es {
            return isZh
                ? "周二–周四 09:00–11:30 CET（欧洲上午办公段）"
                : "Tue–Thu 09:00–11:30 CET (European morning window)"
        }
        if targetLanguage == .zhHans {
            return isZh
                ? "周二–周四 09:30–11:00 CST（北京时间工作日上午）"
                : "Tue–Thu 09:30–11:00 CST (Beijing business morning)"
        }
        return isZh
            ? "周二–周四 09:00–10:30 收件人当地晨间"
            : "Tue–Thu 09:00–10:30 recipient local morning"
    }

    // MARK: - Recipient & Editable Draft Helpers

    public static func parseEmailAddresses(from rawList: String) -> [EmailAddress] {
        AccountOnboardingHelper.parseRecipientAddresses(rawList)
            .filter { !$0.address.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    }

    public static func applyStepToBody(
        _ stepBody: String,
        currentFullBody: String,
        activeSignature: String?
    ) -> String {
        let context = ComposeBilingualCowriterEngine.extractEditableDraftContext(
            currentFullBody,
            activeSignature: activeSignature
        )
        let cleanStep = stepBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanStep.isEmpty else { return currentFullBody }
        if context.trailingSuffix.isEmpty {
            return cleanStep
        }
        return "\(cleanStep)\n\n\(context.trailingSuffix)"
    }

    public static func draftPlanningSubject(for step: FollowUpSequenceStep) -> String {
        let cleanSubject = step.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let prefix = step.dayOffset <= 0 ? "[Day 0]" : "[Day +\(step.dayOffset)]"
        if cleanSubject.hasPrefix("[Day ") {
            return cleanSubject
        }
        return "\(prefix) \(cleanSubject)"
    }

    public static func draftPlanningBody(for step: FollowUpSequenceStep, localeCode: String) -> String {
        let header = ComposeFollowUpSequenceL10n.format(
            "compose_seq.draft_banner.title_fmt",
            localeCode: localeCode,
            Int64(step.stepIndex),
            Int64(step.dayOffset),
            step.recommendedWindow
        )
        return "\(header)\n\n\(step.body.trimmingCharacters(in: .whitespacesAndNewlines))"
    }

    // MARK: - Prompt Builder

    public static func buildStreamingSequencePrompt(
        subject: String,
        body: String,
        recipients: String,
        goal: FollowUpSequenceGoal,
        curve: FollowUpEscalationCurve,
        targetLanguage: FollowUpTargetLanguage,
        nativeLocaleCode: String,
        stepCount: FollowUpStepCountOption,
        activeSignature: String? = nil,
        threadDetail: MessageDetail? = nil
    ) -> (system: String, prompt: String) {
        let isZhNative = AppLanguage.from(code: nativeLocaleCode) == .zhHans
        let backTranslationLang = isZhNative ? "Simplified Chinese (简体中文)" : "English"
        let editableBody = ComposeBilingualCowriterEngine.extractEditableDraftContext(
            body,
            activeSignature: activeSignature
        ).editable.trimmingCharacters(in: .whitespacesAndNewlines)
        let bodyExcerpt = editableBody.count > 2200 ? String(editableBody.prefix(2200)) : editableBody
        let anchors = extractFactAnchors(from: "\(subject)\n\(editableBody)")
        let anchorLine = anchors.isEmpty ? "(none detected)" : anchors.joined(separator: ", ")
        let deliveryHint = inferRecommendedDeliverySummary(
            recipients: recipients,
            targetLanguage: targetLanguage,
            localeCode: nativeLocaleCode
        )

        let threadContext: String
        if let detail = threadDetail {
            let excerpt = detail.textBody
                .replacingOccurrences(of: "\r\n", with: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            let clipped = excerpt.count > 700 ? String(excerpt.prefix(700)) : excerpt
            threadContext = """
            Replied-To Thread Subject: \(detail.summary.subject)
            Replied-To Sender: \(detail.summary.from.displayLabel) <\(detail.summary.from.address)>
            Replied-To Excerpt:
            \(clipped.isEmpty ? detail.summary.snippet : clipped)
            """
        } else {
            threadContext = "(Standalone outbound compose — no replied-to thread)"
        }

        let cadenceString = stepCount.dayOffsets
            .enumerated()
            .map { idx, offset in "Step \(idx + 1): Day +\(offset)" }
            .joined(separator: ", ")

        let system = """
        You are Plume Mail's Cross-Language Multi-Touch Follow-Up Sequence Architect.
        You design realistic, culturally fluent multi-touch business email follow-up sequences that maximize reply rates without sounding pushy or robotic.
        CRITICAL RULES:
        1. Output ONLY valid JSON (no markdown code fences, no commentary outside JSON).
        2. Write each step's `subject` and `body` in \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode)).
        3. Write `back_translation` and `cultural_tip` and `role_label` in \(backTranslationLang) so the sender can verify nuance immediately.
        4. NEVER alter, round, omit, or invent prices, amounts, dates, percentages, SLA metrics, or PO/reference IDs from the Day 0 draft.
        5. Respect the cultural etiquette baseline: \(targetLanguage.culturalBaseline)
        6. Do NOT include email signature blocks inside `body` (the app preserves the sender's signature automatically).
        """

        let prompt = """
        Build a \(stepCount.stepCount)-step follow-up sequence (\(cadenceString)).

        Business Scenario: \(goal.promptDirective)
        Escalation Curve: \(curve.promptDirective)
        Target Language: \(targetLanguage.nativeName) (\(targetLanguage.aiLanguageCode))
        Back-Translation & Tip Language: \(backTranslationLang)
        Recommended Delivery Baseline: \(deliveryHint)
        Recipients: \(recipients.isEmpty ? "(unspecified)" : recipients)
        Preserved Fact Anchors (must stay verbatim where referenced): \(anchorLine)

        Current Day 0 Draft Subject: \(subject.isEmpty ? "(empty)" : subject)
        Current Day 0 Draft Body:
        \(bodyExcerpt.isEmpty ? "(empty draft — synthesize a sharp, realistic outreach sequence matching the scenario)" : bodyExcerpt)

        \(threadContext)

        Return JSON matching this exact schema:
        {
          "delivery_window_summary": "\(deliveryHint)",
          "steps": [
            {
              "step_index": 1,
              "day_offset": 0,
              "role_label": "short role label in \(backTranslationLang)",
              "recommended_window": "specific best send window e.g. Tue 09:30 JST",
              "subject": "email subject in \(targetLanguage.aiLanguageCode)",
              "body": "full email body in \(targetLanguage.aiLanguageCode) without signature",
              "back_translation": "accurate natural translation of subject + body into \(backTranslationLang)",
              "cultural_tip": "concise cultural etiquette & phrasing note in \(backTranslationLang)",
              "pressure_level": "low | moderate | firm"
            }
          ]
        }
        """
        return (system, prompt)
    }

    // MARK: - Progressive JSON Sequence Parser

    private struct RawPlanPayload: Decodable {
        let delivery_window_summary: String?
        let steps: [RawStepPayload]?
    }

    private struct RawStepPayload: Decodable {
        let step_index: Int?
        let day_offset: Int?
        let role_label: String?
        let recommended_window: String?
        let subject: String?
        let body: String?
        let back_translation: String?
        let cultural_tip: String?
        let pressure_level: String?
    }

    public static func parseSequencePlan(
        rawText: String,
        reasoningTrace: String,
        sourceBody: String,
        goal: FollowUpSequenceGoal,
        curve: FollowUpEscalationCurve,
        targetLanguage: FollowUpTargetLanguage,
        stepCount: FollowUpStepCountOption,
        sourceSubject: String = "",
        recipients: String = "",
        localeCode: String = "en"
    ) -> FollowUpSequencePlan {
        let cleaned = stripMarkdownFences(rawText)
        let defaultWindow = inferRecommendedDeliverySummary(
            recipients: recipients,
            targetLanguage: targetLanguage,
            localeCode: localeCode
        )
        let combinedSource = "\(sourceSubject)\n\(sourceBody)"

        // Attempt full JSON object decode first, then progressive partial step objects.
        if let jsonSlice = extractOuterJsonObject(from: cleaned),
           let data = jsonSlice.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawPlanPayload.self, from: data),
           let rawSteps = decoded.steps, !rawSteps.isEmpty {
            let steps = normalizeSteps(rawSteps, expectedOffsets: stepCount.dayOffsets, defaultWindow: defaultWindow)
            return FollowUpSequencePlan(
                goal: goal, curve: curve, targetLanguage: targetLanguage, stepCountOption: stepCount,
                steps: steps, reasoningTrace: reasoningTrace,
                factGuard: evaluateFactGuard(sourceText: combinedSource, steps: steps),
                deliveryWindowSummary: nonEmpty(decoded.delivery_window_summary) ?? defaultWindow,
                isPartial: steps.count < stepCount.stepCount
            )
        }

        let partialSteps = extractCompleteStepObjects(from: cleaned)
        let steps = partialSteps.isEmpty ? [] : normalizeSteps(partialSteps, expectedOffsets: stepCount.dayOffsets, defaultWindow: defaultWindow)
        return FollowUpSequencePlan(
            goal: goal, curve: curve, targetLanguage: targetLanguage, stepCountOption: stepCount,
            steps: steps, reasoningTrace: reasoningTrace,
            factGuard: evaluateFactGuard(sourceText: combinedSource, steps: steps),
            deliveryWindowSummary: defaultWindow,
            isPartial: true
        )
    }

    private static func normalizeSteps(
        _ rawSteps: [RawStepPayload],
        expectedOffsets: [Int],
        defaultWindow: String
    ) -> [FollowUpSequenceStep] {
        rawSteps.enumerated().compactMap { idx, raw in
            let body = (raw.body ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let subject = (raw.subject ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            guard !body.isEmpty || !subject.isEmpty else { return nil }
            let stepIndex = raw.step_index ?? (idx + 1)
            let fallbackOffset = idx < expectedOffsets.count ? expectedOffsets[idx] : idx * 3
            let dayOffset = raw.day_offset ?? fallbackOffset
            let pressure = FollowUpPressureLevel.from(
                raw: raw.pressure_level ?? "",
                fallbackDayOffset: dayOffset
            )
            return FollowUpSequenceStep(
                stepIndex: stepIndex,
                dayOffset: dayOffset,
                roleLabel: nonEmpty(raw.role_label) ?? "Step \(stepIndex)",
                recommendedWindow: nonEmpty(raw.recommended_window) ?? defaultWindow,
                subject: subject,
                body: body,
                backTranslation: (raw.back_translation ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                culturalTip: (raw.cultural_tip ?? "").trimmingCharacters(in: .whitespacesAndNewlines),
                pressureLevel: pressure
            )
        }
    }

    private static func extractCompleteStepObjects(from text: String) -> [RawStepPayload] {
        guard let stepsRange = text.range(of: "\"steps\"") else { return [] }
        let suffix = String(text[stepsRange.upperBound...])
        guard let bracketIdx = suffix.firstIndex(of: "[") else { return [] }
        let scan = suffix[suffix.index(after: bracketIdx)...]

        var results: [RawStepPayload] = []
        var depth = 0
        var inString = false
        var escaped = false
        var objectStart: String.Index? = nil

        for idx in scan.indices {
            let ch = scan[idx]
            if escaped {
                escaped = false
                continue
            }
            if ch == "\\" && inString {
                escaped = true
                continue
            }
            if ch == "\"" {
                inString.toggle()
                continue
            }
            guard !inString else { continue }
            if ch == "{" {
                if depth == 0 {
                    objectStart = idx
                }
                depth += 1
            } else if ch == "}" {
                if depth > 0 {
                    depth -= 1
                    if depth == 0, let start = objectStart {
                        let candidate = String(scan[start...idx])
                        if let data = candidate.data(using: .utf8),
                           let decoded = try? JSONDecoder().decode(RawStepPayload.self, from: data) {
                            results.append(decoded)
                        }
                        objectStart = nil
                    }
                }
            }
        }
        return results
    }

    private static func stripMarkdownFences(_ text: String) -> String {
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

    private static func extractOuterJsonObject(from text: String) -> String? {
        guard let start = text.firstIndex(of: "{"),
              let end = text.lastIndex(of: "}"),
              start < end else {
            return nil
        }
        return String(text[start...end])
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    // MARK: - Fact Guard (Currency / Dates / Percentages / Reference IDs)

    public static func extractFactAnchors(from text: String) -> [String] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let patterns = [
            // Reference IDs like PO-2026-418, RFQ-902, INV-104
            #"\b[A-Z]{2,6}-\d{2,6}(?:-\d{1,6})?\b"#,
            // Currency with symbol or code
            #"(?:[$€£¥]|USD|EUR|JPY|RMB|CNY)\s?\d[\d,]*(?:\.\d+)?"#,
            #"\d[\d,]*(?:\.\d+)?\s?(?:USD|EUR|JPY|RMB|CNY|万円|万|元)"#,
            // Percentages
            #"\b\d+(?:\.\d+)?%"#,
            // ISO dates or Month Day
            #"\b\d{4}-\d{2}-\d{2}\b"#,
            #"\b(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)[a-z]*\s+\d{1,2}(?:st|nd|rd|th)?\b"#,
            #"\d{1,2}月\d{1,2}日"#,
            // Explicit time or SLA durations
            #"\b\d{1,2}:\d{2}\s?(?:AM|PM|am|pm|JST|CET|EST|PST|CST)?\b"#,
            #"\b\d+\s?(?:days|business days|hours|weeks|months|日|営業日|個工作日|工作日)\b"#
        ]

        var seen = Set<String>()
        var ordered: [String] = []
        let nsText = trimmed as NSString

        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { continue }
            let matches = regex.matches(in: trimmed, range: NSRange(location: 0, length: nsText.length))
            for match in matches {
                let token = nsText.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
                guard !token.isEmpty else { continue }
                let norm = normalizeAnchor(token)
                if !seen.contains(norm) {
                    seen.insert(norm)
                    ordered.append(token)
                }
                if ordered.count >= 10 {
                    return ordered
                }
            }
        }
        return ordered
    }

    public static func evaluateFactGuard(
        sourceText: String,
        steps: [FollowUpSequenceStep]
    ) -> FollowUpSequenceFactGuard {
        let anchors = extractFactAnchors(from: sourceText)
        guard !anchors.isEmpty else {
            return FollowUpSequenceFactGuard(sourceAnchors: [], preservedAnchors: [], missingAnchors: [], isConsistent: true)
        }
        let combinedStepsText = steps
            .map { "\($0.subject)\n\($0.body)" }
            .joined(separator: "\n")
        let normalizedTarget = normalizeAnchor(combinedStepsText)

        var preserved: [String] = []
        var missing: [String] = []
        for anchor in anchors {
            let normAnchor = normalizeAnchor(anchor)
            if normalizedTarget.contains(normAnchor) {
                preserved.append(anchor)
            } else {
                missing.append(anchor)
            }
        }
        return FollowUpSequenceFactGuard(
            sourceAnchors: anchors,
            preservedAnchors: preserved,
            missingAnchors: missing,
            isConsistent: missing.isEmpty
        )
    }

    private static func normalizeAnchor(_ input: String) -> String {
        input
            .lowercased()
            .replacingOccurrences(of: ",", with: "")
            .replacingOccurrences(of: " ", with: "")
    }

    // MARK: - Bilingual Markdown Export

    public static func exportMarkdown(plan: FollowUpSequencePlan, localeCode: String) -> String {
        func l(_ key: String) -> String {
            ComposeFollowUpSequenceL10n.string(key, localeCode: localeCode)
        }

        var lines: [String] = [
            "# \(l("compose_seq.markdown.header"))",
            "",
            "- **\(l("compose_seq.markdown.goal"))**: \(plan.goal.localizedTitle(localeCode: localeCode))",
            "- **\(l("compose_seq.markdown.language"))**: \(plan.targetLanguage.nativeName) (\(plan.targetLanguage.shortCode))",
            "- **\(l("compose_seq.markdown.curve"))**: \(plan.curve.localizedTitle(localeCode: localeCode))",
            "- **\(l("compose_seq.markdown.window"))**: \(plan.deliveryWindowSummary)",
        ]
        if !plan.factGuard.sourceAnchors.isEmpty {
            lines.append("- **\(l("compose_seq.markdown.facts"))**: \(plan.factGuard.sourceAnchors.joined(separator: ", "))")
        }
        lines.append("")

        for step in plan.steps {
            let dayBadge = step.dayOffset <= 0 ? "Day 0" : "Day +\(step.dayOffset)"
            lines.append("## Step \(step.stepIndex) · \(dayBadge) — \(step.roleLabel)")
            lines.append("- **\(l("compose_seq.markdown.window"))**: \(step.recommendedWindow)")
            lines.append("- **\(l("compose_seq.card.subject_label"))**: \(step.subject)")
            lines.append("")
            lines.append(step.body)
            if !step.backTranslation.isEmpty {
                lines.append("")
                lines.append("> **\(l("compose_seq.card.back_translation"))**: \(step.backTranslation)")
            }
            if !step.culturalTip.isEmpty {
                lines.append("> **\(l("compose_seq.card.cultural_tip"))**: \(step.culturalTip)")
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Demo Fixtures & Sample Draft

    public static func demoSampleDraft(
        targetLanguage: FollowUpTargetLanguage,
        localeCode: String
    ) -> (recipients: String, subject: String, body: String) {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        switch targetLanguage {
        case .ja:
            return (
                recipients: "kenji.takahashi@kuroda-systems.jp",
                subject: "【ご提案】PO-2026-418 エンタープライズ導入お見積り（¥6,800,000・SLA 99.9%）",
                body: """
                高橋様

                お世話になっております。先日お話しいたしました Plume Mail エンタープライズプラン（PO-2026-418）の正式お見積りをお送りいたします。
                年間契約金額は ¥6,800,000（税別）、稼働保証 SLA は 99.9% にてご提示しております。

                社内決裁のご確認につきまして、May 15 頃までにご見解をいただけますと幸いです。
                """
            )
        case .de:
            return (
                recipients: "l.mueller@nordwerk-gmbh.de",
                subject: "Angebot PO-2026-418: Plume Mail Enterprise (€44,500 / SLA 99.9%)",
                body: """
                Sehr geehrte Frau Müller,

                wie besprochen sende ich Ihnen das verbindliche Angebot zu PO-2026-418 über €44,500 netto inklusive garantiertem 99.9% SLA.
                Wir freuen uns über eine kurze Rückmeldung bis May 15 zur weiteren Terminplanung.
                """
            )
        default:
            return (
                recipients: "elena.vance@horizon-global.com",
                subject: isZh
                    ? "Proposal Follow-Up: PO-2026-418 Enterprise Rollout ($48,500 · 99.9% SLA)"
                    : "Proposal: PO-2026-418 Enterprise Rollout ($48,500 · 99.9% SLA)",
                body: """
                Hi Elena,

                Following our architecture review, attached is the updated commercial proposal for PO-2026-418 totaling $48,500 (tax-inclusive) with our 99.9% uptime SLA.
                If your procurement team can confirm alignment by May 15, we can lock the onboarding slot for Q2.
                """
            )
        }
    }

    public static func demoReasoningSteps(
        goal: FollowUpSequenceGoal,
        curve: FollowUpEscalationCurve,
        targetLanguage: FollowUpTargetLanguage,
        localeCode: String
    ) -> [String] {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh {
            return [
                "1. 解析 Day 0 草稿事实锚点：提取 PO-2026-418、核心报价金额、99.9% SLA 与截止日期 May 15。",
                "2. 匹配场景「\(goal.localizedTitle(localeCode: localeCode))」与曲线「\(curve.localizedTitle(localeCode: localeCode))」，校准 \(targetLanguage.nativeName) 敬语及商务分寸。",
                "3. 编排多触点节奏（Day 0 初次触达 → Day +3 补充价值轻推 → Day +7 换角度推进 → 收口），确保各步数据零漂移并生成中文回译核验。"
            ]
        }
        return [
            "1. Extracted Day 0 anchors: PO-2026-418, quoted price, 99.9% SLA, and May 15 milestone.",
            "2. Calibrating \(targetLanguage.nativeName) register for \(goal.localizedTitle(localeCode: localeCode)) under \(curve.localizedTitle(localeCode: localeCode)) curve.",
            "3. Architecting multi-touch progression with non-repetitive value angles, delivery windows, and native back-translations."
        ]
    }

    public static func demoSequencePlan(
        goal: FollowUpSequenceGoal,
        curve: FollowUpEscalationCurve,
        targetLanguage: FollowUpTargetLanguage,
        stepCount: FollowUpStepCountOption,
        sourceSubject: String = "",
        sourceBody: String = "",
        recipients: String = "",
        localeCode: String
    ) -> FollowUpSequencePlan {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        let deliveryWindow = inferRecommendedDeliverySummary(
            recipients: recipients,
            targetLanguage: targetLanguage,
            localeCode: localeCode
        )
        let steps = buildDemoSteps(
            goal: goal,
            curve: curve,
            targetLanguage: targetLanguage,
            stepCount: stepCount,
            isZh: isZh
        )
        let combinedSource = "\(sourceSubject)\n\(sourceBody)"
        let guardResult = evaluateFactGuard(
            sourceText: combinedSource.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? demoSampleDraft(targetLanguage: targetLanguage, localeCode: localeCode).body
                : combinedSource,
            steps: steps
        )
        return FollowUpSequencePlan(
            goal: goal,
            curve: curve,
            targetLanguage: targetLanguage,
            stepCountOption: stepCount,
            steps: steps,
            reasoningTrace: demoReasoningSteps(
                goal: goal,
                curve: curve,
                targetLanguage: targetLanguage,
                localeCode: localeCode
            ).joined(separator: "\n"),
            factGuard: guardResult,
            deliveryWindowSummary: deliveryWindow,
            isPartial: false
        )
    }

    private typealias DemoSeed = (
        index: Int, dayOffset: Int, roleZh: String, roleEn: String, window: String,
        subject: String, body: String, backZh: String, backEn: String,
        tipZh: String, tipEn: String, pressure: FollowUpPressureLevel
    )

    private static func buildDemoSteps(
        goal: FollowUpSequenceGoal, curve: FollowUpEscalationCurve,
        targetLanguage: FollowUpTargetLanguage, stepCount: FollowUpStepCountOption, isZh: Bool
    ) -> [FollowUpSequenceStep] {
        let finalPressure: FollowUpPressureLevel = curve == .gentleDeferential ? .moderate : .firm
        let seeds: [DemoSeed]
        switch targetLanguage {
        case .ja:
            seeds = [
                (1, 0, "Day 0 正式提案与锚点确认", "Day 0 Anchor Proposal", "Tue 09:30 JST",
                 "【ご提案】PO-2026-418 エンタープライズ導入お見積り（¥6,800,000・SLA 99.9%）",
                 "高橋様\n\nいつも大変お世話になっております。\n先日お話しいたしました Plume Mail エンタープライズ導入（PO-2026-418）の正式お見積りをお送りいたします。年間 ¥6,800,000（税別）、稼働保証 SLA 99.9% にてご案内しております。\n\n社内でのご検討状況につきまして、May 15 頃までにご見解を賜れますと幸いです。",
                 "高桥先生：感谢关照。随信附上此前沟通的 Plume Mail 企业版（PO-2026-418）正式报价：年费 680 万日元（不含税），99.9% SLA 保障。烦请贵司内部评估后于 May 15 前后反馈意见。",
                 "Dear Takahashi-san, attached is our formal quote for PO-2026-418 at ¥6,800,000/yr (excl. tax) with 99.9% SLA. We would appreciate your feedback around May 15.",
                 "采用标准日语商业敬语「お世話になっております」与缓冲结尾，避免首封施加期限压迫。",
                 "Opens with standard Keigo greeting and soft May 15 framing without pressing.", .low),
                (2, 3, "Day +3 礼貌轻推 + 补充安全合规资料", "Day +3 Polite Value Nudge", "Thu 10:00 JST",
                 "Re: 【ご提案】PO-2026-418 導入スケジュール補足のご案内",
                 "高橋様\n\n先日は PO-2026-418 のお見積り（¥6,800,000）をお送りし失礼いたしました。\n貴社情報システム部門様のご確認に役立てていただけるよう、SLA 99.9% の運用実績およびセキュリティ要件チェックリストを追記いたします。\n\nご不明点がございましたら、いつでもお気軽にお申し付けください。",
                 "高桥先生：前日发送了 PO-2026-418（680 万日元）报价。为方便贵司 IT 部门审核，特补充 99.9% SLA 运行实绩与安全合规清单供参考。如有任何疑问请随时告知。",
                 "Following up on PO-2026-418 (¥6,800,000) with our 99.9% SLA track record and security checklist for your IT team's review.",
                 "日语跟进切忌问「看了吗」，应以「补充对贵司评审有用的资料」为由头自然轻推。",
                 "Avoids asking 'did you read it'; offers IT review materials as a helpful pretext.", .moderate),
                (3, 7, "Day +7 排期窗口确认与决策桥接", "Day +7 Timeline Alignment", "Tue 09:45 JST",
                 "Re: PO-2026-418（May 15 目処）今後の進め方について",
                 "高橋様\n\nお忙しいところ度々のご連絡となり恐れ入ります。\nPO-2026-418（¥6,800,000・SLA 99.9%）につきまして、May 15 の導入枠確保にあたり、今週中に15分ほどオンラインで最終確認のお時間をいただくことは可能でしょうか。\n\nご多忙の折恐縮ですが、何卒よろしくお願い申し上げます。",
                 "高桥先生：百忙之中再次打扰深表歉意。关于 PO-2026-418（680 万日元 / 99.9% SLA），为锁定 May 15 档期，本周能否安排 15 分钟线上确认？敬请指教。",
                 "Apologies for reaching out again. To reserve the May 15 slot for PO-2026-418 (¥6,800,000, 99.9% SLA), could we hold a brief 15-min call this week?",
                 "使用「恐れ入ります」缓冲，将催促转化为「为贵司锁定 May 15 上线档期」的共同利益。",
                 "Softens the ask with '恐れ入ります' and frames the 15-min call around protecting their May 15 slot.", finalPressure),
                (4, 12, "Day +12 留有余地的优雅收口", "Day +12 Graceful Close", "Thu 10:15 JST",
                 "Re: PO-2026-418 ご検討状況のご確認（一区切りのご案内）",
                 "高橋様\n\n何度もお手数をおかけし誠に恐縮でございます。\nもし今期のご導入を見送られる場合は、PO-2026-418 のお見積り条件（¥6,800,000・SLA 99.9%）を来期向けに再調整いたしますので、一言お知らせいただけますと幸いです。\n\nまたお役に立てる機会がございましたら、いつでもご連絡ください。",
                 "高桥先生：多次打扰十分抱歉。若贵司本期暂缓导入，我们可将 PO-2026-418（680 万日元 / 99.9% SLA）方案调整至下期再议，仅需简短回复告知即可。期待后续有机会再合作。",
                 "If you decide to defer this quarter, just let us know and we can re-scope PO-2026-418 (¥6,800,000, 99.9% SLA) for next quarter. Always happy to help.",
                 "典型「退一步收口」策略，给对方体面台阶下，往往能激发高管简短回信说明真实进展。",
                 "Gives an honorable exit while preserving the relationship and often triggers a candid status reply.", .low)
            ]
        case .de:
            seeds = [
                (1, 0, "Day 0 德语正式报价与条款确认", "Day 0 Structured Proposal", "Tue 09:15 CET",
                 "Angebot PO-2026-418: Plume Mail Enterprise (€44,500 / SLA 99.9%)",
                 "Sehr geehrte Frau Müller,\n\nwie besprochen übersende ich Ihnen unser verbindliches Angebot zu PO-2026-418 über €44,500 netto inklusive garantiertem 99.9% SLA.\nÜber eine kurze Rückmeldung bis May 15 zur weiteren Terminabstimmung würde ich mich freuen.\n\nMit freundlichen Grüßen",
                 "尊敬的米勒女士：谨按此前沟通附上 PO-2026-418 正式报价，净价 €44,500 并含 99.9% SLA 保障。期待您在 May 15 前简短反馈以便安排后续日程。",
                 "Dear Ms. Müller, enclosed is our binding offer for PO-2026-418 at €44,500 net with 99.9% SLA. We look forward to your brief reply by May 15.",
                 "德语商务邮件强调结构精准与 Sie 敬称，直接明确净价与 SLA 指标更受信任。",
                 "Formal Sie-form with exact net pricing and SLA commitment aligns with German procurement expectations.", .low),
                (2, 3, "Day +3 补充合规细节轻推", "Day +3 Compliance Value Add", "Thu 10:00 CET",
                 "Aw: Angebot PO-2026-418 – Kurze Ergänzung zu SLA 99.9%",
                 "Sehr geehrte Frau Müller,\n\nergänzend zu PO-2026-418 (€44,500) möchte ich Ihnen kurz unsere DSGVO-Dokumentation zum 99.9% SLA nachreichen, falls Ihr Einkauf diese für die Freigabe benötigt.\nFür Rückfragen stehe ich Ihnen jederzeit gerne zur Verfügung.",
                 "尊敬的米勒女士：补充 PO-2026-418（€44,500）相关资料——随附 99.9% SLA 对应的 GDPR（DSGVO）合规文件，供贵司采购审批使用。如有疑问随时沟通。",
                 "Following up on PO-2026-418 (€44,500) with our GDPR/DSGVO annex for the 99.9% SLA in case procurement needs it for sign-off.",
                 "以「DSGVO（GDPR）合规附件」作为第 2 封价值增量，贴合德国采购审批文化。",
                 "Adding DSGVO/GDPR proof gives procurement a concrete reason to reply.", .moderate),
                (3, 7, "Day +7 明确里程碑推进", "Day +7 Milestone Check", "Tue 09:30 CET",
                 "Aw: PO-2026-418 (€44,500) – Abstimmung vor May 15",
                 "Sehr geehrte Frau Müller,\n\num das Startfenster bis May 15 für PO-2026-418 (€44,500, SLA 99.9%) einhalten zu können, wollte ich kurz nachfragen, ob intern noch Punkte offen sind.\nGerne klären wir offene Fragen in einem 15-minütigen Gespräch diese Woche.",
                 "尊敬的米勒女士：为确保赶上 May 15 启动窗口，想确认 PO-2026-418（€44,500，99.9% SLA）内部是否仍有待澄清项？本周可随时约 15 分钟短会对齐。",
                 "Checking in so we can meet the May 15 launch window for PO-2026-418 (€44,500, 99.9% SLA). Happy to jump on a 15-min call this week.",
                 "语气克制务实，不兜圈子但保持礼貌，明确 15 分钟短会选项。",
                 "Factual, respectful, and crisp—proposes a 15-minute resolution call.", finalPressure),
                (4, 12, "Day +12 尊重边界的收尾", "Day +12 Respectful Closure", "Thu 10:30 CET",
                 "Aw: PO-2026-418 – Aktueller Stand & weiteres Vorgehen",
                 "Sehr geehrte Frau Müller,\n\nfalls sich der Zeitplan für PO-2026-418 (€44,500 / SLA 99.9%) verschoben hat, geben Sie mir gerne einen kurzen Hinweis, damit ich die Reservierung entsprechend anpassen kann.\nVielen Dank im Voraus und beste Grüße",
                 "尊敬的米勒女士：若 PO-2026-418（€44,500 / 99.9% SLA）排期有调整，欢迎简短告知以便我方同步调整资源预留。提前感谢！",
                 "If timelines for PO-2026-418 (€44,500 / 99.9% SLA) have shifted, a quick note will help us adjust our resource hold. Thank you in advance.",
                 "以「调整资源预留」作为温和收尾理由，体面且专业。",
                 "Frames closure around resource scheduling rather than impatience.", .low)
            ]
        default:
            let goalHook = goal == .vendorEscalation
                ? "confirm vendor delivery milestones"
                : (goal == .executiveDecision ? "share a 2-bullet decision brief" : "lock Q2 onboarding")
            seeds = [
                (1, 0, "Day 0 核心价值与锚点首信", "Day 0 Core Value & Anchor", "Tue 09:30 Local",
                 "Proposal: PO-2026-418 Enterprise Rollout ($48,500 · 99.9% SLA)",
                 "Hi Elena,\n\nFollowing our architecture review, here is the finalized proposal for PO-2026-418 at $48,500 (tax-inclusive) backed by our 99.9% uptime SLA.\nIf your team can confirm alignment by May 15, we can \(goalHook) without delay.",
                 "Elena 你好：继架构评审后，附上 PO-2026-418 最终方案，含税总价 $48,500 并提供 99.9% 可用性 SLA。若贵团队可在 May 15 前确认一致，我们即可顺利推进后续交付。",
                 "Outlines PO-2026-418 ($48,500 tax-inclusive, 99.9% SLA) with a clear May 15 alignment milestone.",
                 "首封控制核心数字与单一行动号召（May 15），英文商务开篇简洁利落。",
                 "Crisp opener anchoring exact figures and a single clear May 15 milestone.", .low),
                (2, 3, "Day +3 轻推 + 补充采购便利", "Day +3 Value-Add Light Nudge", "Thu 09:45 Local",
                 "Re: PO-2026-418 ($48,500) — Quick security & SLA summary",
                 "Hi Elena,\n\nFloating this back up with a one-page breakdown of how our 99.9% SLA credits work under PO-2026-418 ($48,500 tax-inclusive) so your finance reviewer has everything in one place.\nLet me know if any line item needs adjustment before May 15.",
                 "Elena 你好：将此邮件置顶，并补充一份针对 PO-2026-418（含税 $48,500）的 99.9% SLA 赔付摘要，方便贵司财务一次审完。May 15 前如有条款需微调请随时告知。",
                 "Surfaces the thread while adding a one-page SLA credit breakdown for finance ahead of May 15.",
                 "用「帮财务审阅省事」替换「请问有进展吗」，有效降低被催促感。",
                 "Replaces 'just checking in' with finance-ready SLA clarity.", .moderate),
                (3, 7, "Day +7 破局推进与 15 分钟对齐", "Day +7 Decision Bridge", "Tue 10:00 Local",
                 "Re: PO-2026-418 — Holding May 15 slot ($48,500 · 99.9% SLA)",
                 "Hi Elena,\n\nWith May 15 approaching, should we keep the implementation team reserved for PO-2026-418 ($48,500, 99.9% SLA), or would a quick 15-minute call this week help clear any remaining procurement questions?\nA one-line reply ('good for May 15' or 'let's talk') works great.",
                 "Elena 你好：May 15 临近，关于 PO-2026-418（$48,500 / 99.9% SLA），我们是否继续为您保留实施团队档期？或本周约 15 分钟短会解决采购疑问？直接回一句「May 15 可行」或「约个电话」即可。",
                 "Asks for a simple one-line confirmation on holding the May 15 slot for PO-2026-418 ($48,500, 99.9% SLA).",
                 "提供极低回复成本的二选一快捷回复话术，大幅提高高管在手机端的回复率。",
                 "Offers a low-friction one-line reply prompt ideal for busy executives.", finalPressure),
                (4, 12, "Day +12 体面退出与后续留口", "Day +12 Graceful Exit", "Thu 09:30 Local",
                 "Re: PO-2026-418 — Should we pause for this quarter?",
                 "Hi Elena,\n\nI haven't heard back since May 15 passed, so I will pause follow-ups on PO-2026-418 ($48,500, 99.9% SLA) for now to respect your inbox.\nIf priorities reopen next month, just reply here and we will honor the same SLA terms.",
                 "Elena 你好：鉴于 May 15 节点已过且暂未收到回复，为不打扰您的收件箱，我将先暂停 PO-2026-418（$48,500 / 99.9% SLA）的跟进。若下月重启优先级，直接回复本邮件即可沿用同款 SLA 条件。",
                 "Politely pauses follow-ups on PO-2026-418 ($48,500, 99.9% SLA) while leaving the door open under the same terms.",
                 "礼貌暂停而非持续施压，既保留专业印象，也常能唤醒静默客户。",
                 "Polite break-up email that preserves goodwill and often revives stalled threads.", .low)
            ]
        }

        return seeds.prefix(stepCount.stepCount).map {
            FollowUpSequenceStep(
                stepIndex: $0.index, dayOffset: $0.dayOffset,
                roleLabel: isZh ? $0.roleZh : $0.roleEn, recommendedWindow: $0.window,
                subject: $0.subject, body: $0.body,
                backTranslation: isZh ? $0.backZh : $0.backEn,
                culturalTip: isZh ? $0.tipZh : $0.tipEn, pressureLevel: $0.pressure
            )
        }
    }
}
