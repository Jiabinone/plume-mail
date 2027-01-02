import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift AI prompt builder, resilient JSON parser, cross-language breakthrough pre-scanner,
/// deterministic Time-Fact Guard, and `--demo` bilingual fixtures for Focus Mode Policy Studio.
public enum FocusPolicyAiEngine: Sendable {
    public static let maxAuditedMessages = 20

    // MARK: - Policy Architect (Prompt + Parser + Heuristic)

    public static func buildPolicyPrompt(
        naturalLanguageGoal: String,
        currentConfig: FocusModeConfig,
        localeCode: String
    ) -> (system: String, user: String) {
        let isZh = FocusPolicyAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let langLabel = isZh ? "Simplified Chinese (zh-Hans) with clear English terms" : "English"
        let system = """
        You are Plume Mail's Focus Mode Bilingual Policy Architect.
        Compile natural-language focus intent (any language) into strict JSON FocusModeConfig + semantic breakthrough/suppression rules. Return ONLY valid JSON.
        """
        let quietWindow = "\(FocusModeConfig.formatMinute(currentConfig.quietStartMinute))-\(FocusModeConfig.formatMinute(currentConfig.quietEndMinute))"
        let goal = naturalLanguageGoal.trimmingCharacters(in: .whitespacesAndNewlines)
        let user = """
        Current config: quiet_hours_enabled=\(currentConfig.quietHoursEnabled), window=\(quietWindow) (\(currentConfig.quietStartMinute)..\(currentConfig.quietEndMinute)), weekends=\(currentConfig.quietWeekendsAllDay), allow_vip=\(currentConfig.allowVipBreakthrough), allow_otp=\(currentConfig.allowOtpBreakthrough), hide_badges=\(currentConfig.hideUnreadBadgesInFocus).
        User Goal: \(goal.isEmpty ? "Balanced deep focus policy with cross-language urgent breakthrough protection." : goal)
        Output language: \(langLabel).
        Return JSON schema:
        {"summary_bilingual":"...","recommended_preset":"minutes_25|minutes_50|minutes_90|until_tomorrow_morning","quiet_hours_enabled":true,"quiet_start_minute":1200,"quiet_end_minute":480,"quiet_weekends_all_day":false,"allow_vip_breakthrough":true,"allow_otp_breakthrough":true,"hide_unread_badges_in_focus":true,"semantic_rules":[{"id":"rule-1","kind":"breakthrough|suppress","topic_title_en":"...","topic_title_zh":"...","matched_keywords":["..."],"rationale":"..."}],"risk_warnings":["..."]}
        Clamp quiet_start_minute and quiet_end_minute to 0...1439.
        """
        return (system, user)
    }

    public static func parsePolicyResponse(
        rawText: String,
        naturalLanguageGoal: String,
        currentConfig: FocusModeConfig,
        localeCode: String
    ) -> FocusAiPolicyBlueprint {
        let fallback = localHeuristicPolicyBlueprint(goal: naturalLanguageGoal, currentConfig: currentConfig, localeCode: localeCode)
        guard let obj = extractJSONObject(from: rawText) else { return fallback }

        let parsedRules: [FocusAiSemanticRule] = ((obj["semantic_rules"] as? [[String: Any]]) ?? []).prefix(8).enumerated().map { idx, item in
            let kindRaw = (str(item["kind"]) ?? "breakthrough").lowercased()
            let kind: FocusAiSemanticRuleKind = containsAny(kindRaw, ["suppress", "mute", "hold"]) ? .suppress : .breakthrough
            let titleEn = str(item["topic_title_en"]) ?? str(item["topic"]) ?? "Focus Rule \(idx + 1)"
            return FocusAiSemanticRule(
                id: str(item["id"]) ?? "ai-rule-\(idx + 1)",
                kind: kind,
                topicTitleEn: titleEn,
                topicTitleZh: str(item["topic_title_zh"]) ?? titleEn,
                matchedKeywords: Array(strArray(item["matched_keywords"]).prefix(6)),
                rationale: str(item["rationale"]) ?? ""
            )
        }
        let warnings = Array(strArray(obj["risk_warnings"]).prefix(4))
        return FocusAiPolicyBlueprint(
            summaryBilingual: str(obj["summary_bilingual"]) ?? fallback.summaryBilingual,
            recommendedPreset: parseSessionPreset(str(obj["recommended_preset"])) ?? fallback.recommendedPreset,
            quietHoursEnabled: bool(obj["quiet_hours_enabled"]) ?? fallback.quietHoursEnabled,
            quietStartMinute: FocusModeConfig.clampedMinute(int(obj["quiet_start_minute"]) ?? fallback.quietStartMinute),
            quietEndMinute: FocusModeConfig.clampedMinute(int(obj["quiet_end_minute"]) ?? fallback.quietEndMinute),
            quietWeekendsAllDay: bool(obj["quiet_weekends_all_day"]) ?? fallback.quietWeekendsAllDay,
            allowVipBreakthrough: bool(obj["allow_vip_breakthrough"]) ?? fallback.allowVipBreakthrough,
            allowOtpBreakthrough: bool(obj["allow_otp_breakthrough"]) ?? fallback.allowOtpBreakthrough,
            hideUnreadBadgesInFocus: bool(obj["hide_unread_badges_in_focus"]) ?? fallback.hideUnreadBadgesInFocus,
            semanticRules: parsedRules.isEmpty ? fallback.semanticRules : parsedRules,
            riskWarnings: warnings.isEmpty ? fallback.riskWarnings : warnings,
            source: .ai
        )
    }

    public static func localHeuristicPolicyBlueprint(
        goal: String,
        currentConfig: FocusModeConfig,
        localeCode: String,
        persona: FocusAiPersonaPreset? = nil
    ) -> FocusAiPolicyBlueprint {
        if let persona {
            var blueprint = demoPolicyBlueprint(for: persona, localeCode: localeCode)
            blueprint.source = .localHeuristic
            return blueprint
        }
        let isZh = FocusPolicyAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let trimmed = goal.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let times = extractMinutePairs(from: trimmed)

        let quietEnabled = !times.isEmpty
            || containsAny(lower, ["quiet", "after ", "evening", "night", "免打扰", "静默", "晚间", "夜间"])
            || currentConfig.quietHoursEnabled
        let quietStart = times.first ?? (containsAny(lower, ["20:00", "8pm", "晚上8点", "20点"]) ? 1200 : currentConfig.quietStartMinute)
        let quietEnd = times.count >= 2 ? times[1] : currentConfig.quietEndMinute
        let weekends = containsAny(lower, ["weekend", "saturday", "sunday", "周末", "週末"]) ? true : currentConfig.quietWeekendsAllDay
        let allowVip = !containsAny(lower, ["block vip", "no vip", "屏蔽vip", "关闭vip", "不放行vip"])
        let allowOtp = !containsAny(lower, ["block otp", "no otp", "屏蔽验证码", "关闭验证码"])
        let hideBadges = !containsAny(lower, ["keep badge", "show badge", "显示角标", "保留角标"])

        let preset: FocusSessionPreset = if containsAny(lower, ["tomorrow", "overnight", "明早", "次日", "8:00"]) {
            .untilTomorrowMorning
        } else if containsAny(lower, ["90", "deep coding", "深度编码", "1.5"]) {
            .minutes90
        } else if containsAny(lower, ["25", "pomodoro", "番茄"]) {
            .minutes25
        } else {
            .minutes50
        }

        var rules: [FocusAiSemanticRule] = []
        if containsAny(lower, ["outage", "incident", "sev", "prod", "故障", "告警", "障害", "störung"]) {
            rules.append(FocusAiSemanticRule(
                id: "rule-outage", kind: .breakthrough,
                topicTitleEn: "Production Outages & Sev-1 Alerts", topicTitleZh: "线上故障与 Sev-1 紧急告警",
                matchedKeywords: ["outage", "Sev-1", "故障", "障害", "Störung"],
                rationale: isZh ? "跨语种生产事故必须即时穿透，避免延误 SLA 响应。" : "Cross-language production incidents must break through immediately."
            ))
        }
        if containsAny(lower, ["contract", "deadline", "tokyo", "berlin", "finance", "approval", "wire", "合同", "截止", "审批", "契約", "期限"]) {
            rules.append(FocusAiSemanticRule(
                id: "rule-deal", kind: .breakthrough,
                topicTitleEn: "Cross-Border Contracts & Finance Approvals", topicTitleZh: "跨境合同截止与紧急财务审批",
                matchedKeywords: ["contract", "deadline", "审批", "契約", "Frist"],
                rationale: isZh ? "外部律所与财务审批常来自非 VIP 发件人，需重点预警。" : "External counsel and finance approvers are often non-VIP senders."
            ))
        }
        if rules.isEmpty {
            rules.append(FocusAiSemanticRule(
                id: "rule-urgent-general", kind: .breakthrough,
                topicTitleEn: "Urgent Escalations & Time-Sensitive Approvals", topicTitleZh: "紧急升级与时效性审批",
                matchedKeywords: ["urgent", "ASAP", "紧急", "至急", "dringend"],
                rationale: isZh ? "保留高紧迫度多语种主题的穿透感知。" : "Preserves visibility on high-urgency multilingual escalations."
            ))
        }
        rules.append(FocusAiSemanticRule(
            id: "rule-suppress-noise", kind: .suppress,
            topicTitleEn: "Newsletters, Digests & FYI Threads", topicTitleZh: "行业周刊、自动汇总与普通抄送",
            matchedKeywords: ["newsletter", "digest", "FYI", "周刊", "抄送"],
            rationale: isZh ? "静默暂存至专注结束后的待处理摘要中统一清理。" : "Silently held for post-focus catch-up without interrupting deep work."
        ))

        var warnings: [String] = []
        if !allowVip {
            warnings.append(isZh ? "已关闭 VIP 放行：关键联系人邮件也会被暂存。" : "VIP breakthrough is off: even starred executive contacts will be held.")
        }
        warnings.append(isZh
            ? "静态开关仅按 VIP/OTP 放行，建议切到「穿透模拟器」将关键外语发件人一键提升为 VIP。"
            : "Static switches only allow VIP/OTP — run Breakthrough Simulator to promote urgent external senders to VIP.")

        let windowLabel = quietEnabled
            ? "\(FocusModeConfig.formatMinute(quietStart))–\(FocusModeConfig.formatMinute(quietEnd))"
            : (isZh ? "仅手动专注" : "manual sessions only")
        let summary = isZh
            ? "已编译专注策略：\(windowLabel)\(weekends ? " + 周末全天静默" : "")，\(allowVip ? "放行 VIP" : "静音 VIP")/\(allowOtp ? "放行 OTP" : "静音 OTP")，含 \(rules.count) 条语义规则。"
            : "Compiled Focus policy: \(windowLabel)\(weekends ? " + quiet weekends" : ""), VIP \(allowVip ? "on" : "off") / OTP \(allowOtp ? "on" : "off"), with \(rules.count) semantic rules."

        return FocusAiPolicyBlueprint(
            summaryBilingual: summary, recommendedPreset: preset, quietHoursEnabled: quietEnabled,
            quietStartMinute: FocusModeConfig.clampedMinute(quietStart), quietEndMinute: FocusModeConfig.clampedMinute(quietEnd),
            quietWeekendsAllDay: weekends, allowVipBreakthrough: allowVip, allowOtpBreakthrough: allowOtp,
            hideUnreadBadgesInFocus: hideBadges, semanticRules: rules, riskWarnings: warnings, source: .localHeuristic
        )
    }

    // MARK: - Cross-Language Breakthrough Simulator

    public static func localHeuristicSimulation(
        messages: [MessageSummary],
        blueprint: FocusAiPolicyBlueprint?,
        currentConfig: FocusModeConfig,
        vipEmails: Set<String>,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> FocusBreakthroughSimulationReport {
        let isZh = targetLanguage == .zhHans || (targetLanguage != .en && FocusPolicyAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans")
        let effectiveConfig = blueprint?.asFocusModeConfig() ?? currentConfig
        let normalizedVips = Set(vipEmails.map { SenderPreference.normalizedAddress($0) })
        let extraKeywords = (blueprint?.semanticRules ?? []).filter { $0.kind == .breakthrough }.flatMap(\.matchedKeywords).map { $0.lowercased() }

        var simItems: [FocusBreakthroughSimItem] = prioritizeMessagesForAudit(messages).map { msg in
            let isVip = msg.isVip || normalizedVips.contains(SenderPreference.normalizedAddress(msg.from.address))
            let isOtp = (msg.otpCode?.isEmpty == false) || containsOtpCue(subject: msg.subject, snippet: msg.snippet)
            let lang = detectLanguageCode(text: "\(msg.subject) \(msg.snippet)")
            let staticAllows = (isOtp && effectiveConfig.allowOtpBreakthrough) || (isVip && effectiveConfig.allowVipBreakthrough)
            let urgency = computeHeuristicUrgency(msg: msg, isVip: isVip, isOtp: isOtp, extraBreakthroughKeywords: extraKeywords)

            let decision: FocusBreakthroughDecision
            let wouldStaticMiss: Bool
            let reason: String
            if staticAllows {
                decision = .breakThrough
                wouldStaticMiss = false
                reason = isOtp
                    ? (isZh ? "验证码邮件，命中 OTP 自动穿透规则。" : "Verification code — breaks through via OTP rule.")
                    : (isZh ? "VIP 发件人，专注期间自动穿透提醒。" : "VIP sender — automatically breaks through during Focus.")
            } else if urgency >= 65 {
                decision = .edgeCaseAlert
                wouldStaticMiss = true
                reason = isZh
                    ? "高紧急度\(languageBadgeName(lang, isZh: true))邮件，但发件人非 VIP，静态开关将误拦截。建议提升为 VIP。"
                    : "High-urgency \(languageBadgeName(lang, isZh: false)) thread from a non-VIP sender — static Focus switches would suppress it."
            } else {
                decision = .holdSafely
                wouldStaticMiss = false
                reason = isZh ? "常规/低紧迫度邮件，适合在专注期间静默暂存。" : "Routine or low-urgency message — safe to hold until Focus ends."
            }

            return FocusBreakthroughSimItem(
                id: msg.id, senderName: msg.from.displayLabel, senderAddress: msg.from.address,
                originalSubject: msg.subject, detectedLanguage: lang,
                translatedSubject: heuristicSubjectGloss(subject: msg.subject, detectedLang: lang, targetLanguage: targetLanguage),
                decision: decision, urgencyScore: urgency, reasonBilingual: reason, wouldStaticRulesMissIt: wouldStaticMiss
            )
        }
        simItems.sort { (decisionSortRank($0.decision), -$0.urgencyScore) < (decisionSortRank($1.decision), -$1.urgencyScore) }
        return assembleSimulationReport(items: simItems, executiveBrief: nil, isZh: isZh, source: .localHeuristic)
    }

    public static func buildSimulationPrompt(
        messages: [MessageSummary],
        blueprint: FocusAiPolicyBlueprint?,
        currentConfig: FocusModeConfig,
        vipEmails: Set<String>,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> (system: String, user: String) {
        let cfg = blueprint?.asFocusModeConfig() ?? currentConfig
        let normalizedVips = Set(vipEmails.map { SenderPreference.normalizedAddress($0) })
        let system = """
        You are Plume Mail's Cross-Language Focus Breakthrough Simulator.
        Classify each message as "break_through" (VIP/OTP), "edge_case_alert" (urgent/deadline/legal/finance/outage non-VIP mail that static switches would dangerously hold), or "hold_safely". Return ONLY valid JSON.
        """
        let ruleLines = (blueprint?.semanticRules ?? []).map { "- [\($0.kind.rawValue)] \($0.topicTitleEn)/\($0.topicTitleZh): \($0.matchedKeywords.joined(separator: ", "))" }.joined(separator: "\n")
        let msgLines = prioritizeMessagesForAudit(messages).map { msg in
            let isVip = msg.isVip || normalizedVips.contains(SenderPreference.normalizedAddress(msg.from.address))
            let snip = String(msg.snippet.prefix(120)).replacingOccurrences(of: "\n", with: " ")
            return "- id=\"\(msg.id)\" | from=\"\(msg.from.displayLabel) <\(msg.from.address)>\" | vip=\(isVip) | otp=\(msg.otpCode != nil) | unread=\(!msg.isRead) | cat=\(msg.category.rawValue) | subject=\"\(msg.subject)\" | snippet=\"\(snip)\""
        }.joined(separator: "\n")
        let user = """
        Switches: allow_vip=\(cfg.allowVipBreakthrough), allow_otp=\(cfg.allowOtpBreakthrough), quiet=\(cfg.quietHoursEnabled) (\(FocusModeConfig.formatMinute(cfg.quietStartMinute))-\(FocusModeConfig.formatMinute(cfg.quietEndMinute))), weekends=\(cfg.quietWeekendsAllDay).
        Semantic rules:\n\(ruleLines.isEmpty ? "(Default: urgent deadlines, outages, legal/finance approvals)" : ruleLines)
        Briefing language: \(targetLanguage.nativeName) (\(targetLanguage.rawValue)), UI locale: \(localeCode).
        Messages:\n\(msgLines)
        Return JSON: {"executive_brief":"...","items":[{"id":"...","detected_language":"en|zh-Hans|ja|ko|de|fr|es","translated_subject":"...","decision":"break_through|edge_case_alert|hold_safely","urgency_score":0,"reason_bilingual":"...","would_static_rules_miss_it":true}]}
        """
        return (system, user)
    }

    public static func parseSimulationResponse(
        rawText: String,
        messages: [MessageSummary],
        blueprint: FocusAiPolicyBlueprint?,
        currentConfig: FocusModeConfig,
        vipEmails: Set<String>,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> FocusBreakthroughSimulationReport {
        let fallback = localHeuristicSimulation(messages: messages, blueprint: blueprint, currentConfig: currentConfig, vipEmails: vipEmails, targetLanguage: targetLanguage, localeCode: localeCode)
        guard let obj = extractJSONObject(from: rawText), let rawItems = obj["items"] as? [[String: Any]], !rawItems.isEmpty else {
            return fallback
        }
        let isZh = targetLanguage == .zhHans || (targetLanguage != .en && FocusPolicyAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans")
        let byId = Dictionary(fallback.items.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var parsed: [FocusBreakthroughSimItem] = []
        var seen: Set<String> = []
        for entry in rawItems {
            guard let id = str(entry["id"]), let base = byId[id], seen.insert(id).inserted else { continue }
            let decision = parseDecision(str(entry["decision"])) ?? base.decision
            parsed.append(FocusBreakthroughSimItem(
                id: id, senderName: base.senderName, senderAddress: base.senderAddress, originalSubject: base.originalSubject,
                detectedLanguage: str(entry["detected_language"]) ?? base.detectedLanguage,
                translatedSubject: str(entry["translated_subject"]) ?? base.translatedSubject,
                decision: decision, urgencyScore: int(entry["urgency_score"]) ?? base.urgencyScore,
                reasonBilingual: str(entry["reason_bilingual"]) ?? base.reasonBilingual,
                wouldStaticRulesMissIt: bool(entry["would_static_rules_miss_it"]) ?? (decision == .edgeCaseAlert)
            ))
        }
        for base in fallback.items where !seen.contains(base.id) { parsed.append(base) }
        parsed.sort { (decisionSortRank($0.decision), -$0.urgencyScore) < (decisionSortRank($1.decision), -$1.urgencyScore) }
        return assembleSimulationReport(items: parsed, executiveBrief: str(obj["executive_brief"]), isZh: isZh, source: .ai)
    }

    // MARK: - Bilingual Focus Status Composer & Time-Fact Guard

    public static func suggestedReturnWindowLabel(
        for preset: FocusSessionPreset,
        now: Date = Date(),
        timeZone: TimeZone = .current
    ) -> String {
        var cal = Calendar.current
        cal.timeZone = timeZone
        let end = preset.endDate(from: now, calendar: cal)
        let fmt = DateFormatter()
        fmt.calendar = cal
        fmt.timeZone = timeZone
        fmt.locale = Locale(identifier: "en_US_POSIX")
        fmt.dateFormat = "HH:mm"
        return "\(fmt.string(from: end)) \(shortTimezoneTag(for: timeZone, at: end))"
    }

    public static func extractTimeFactTokens(from text: String) -> [String] {
        let pattern = #"(?i)\b(?:\d{1,2}:\d{2}(?:\s?(?:AM|PM))?|(?:UTC|GMT)[+-]\d{1,2}(?::\d{2})?|JST|PST|PDT|EST|EDT|CET|CEST|CST|KST|SGT|IST|BST|HKT)\b"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var seen: Set<String> = []
        var ordered: [String] = []
        for match in regex.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)) {
            guard let range = Range(match.range, in: text) else { continue }
            let token = String(text[range]).trimmingCharacters(in: .whitespacesAndNewlines)
            if !token.isEmpty && seen.insert(token.uppercased()).inserted { ordered.append(token) }
        }
        return ordered
    }

    public static func verifyTimeFactGuard(
        sourceWindowLabel: String,
        outputs: [String]
    ) -> (passed: Bool, preservedTokens: [String]) {
        let required = extractTimeFactTokens(from: sourceWindowLabel)
        guard !required.isEmpty else { return (true, []) }
        let normalized = outputs.map { $0.uppercased() }.filter { !$0.isEmpty }
        guard !normalized.isEmpty else { return (false, []) }
        let preserved = required.filter { token in normalized.allSatisfy { $0.contains(token.uppercased()) } }
        return (preserved.count == required.count, preserved)
    }

    public static func buildStatusComposerPrompt(
        sessionPreset: FocusSessionPreset,
        returnWindowLabel: String,
        targetLanguage: TranslationTargetLanguage,
        userLocaleCode: String,
        customNote: String
    ) -> (system: String, user: String) {
        let userLang = FocusPolicyAiL10n.resolvedLocaleCode(from: userLocaleCode) == "zh-Hans" ? "Simplified Chinese (zh-Hans)" : "English"
        let note = customNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let tokens = extractTimeFactTokens(from: returnWindowLabel).joined(separator: ", ")
        let system = """
        You are Plume Mail's Bilingual Focus Status Composer.
        Generate a polite Focus auto-hold email notice + concise 1-line chat status in the target language, plus exact back-translations in the user's language.
        TIME-FACT GUARD: Preserve EVERY time & timezone token verbatim (\(tokens)) in ALL four fields. Return ONLY valid JSON.
        """
        let user = """
        Preset: \(sessionPreset.rawValue) | Return window: \(returnWindowLabel)
        Target language: \(targetLanguage.nativeName) (\(targetLanguage.rawValue)) | Back-translation language: \(userLang)
        Optional note: \(note.isEmpty ? "(None)" : note)
        Return JSON: {"email_auto_hold_target":"...","email_auto_hold_back_translation":"...","chat_status_target":"...","chat_status_back_translation":"..."}
        """
        return (system, user)
    }

    public static func parseStatusResponse(
        rawText: String,
        sessionPreset: FocusSessionPreset,
        returnWindowLabel: String,
        targetLanguage: TranslationTargetLanguage,
        userLocaleCode: String,
        customNote: String
    ) -> FocusBilingualStatusNotice {
        let fallback = localHeuristicStatusNotice(sessionPreset: sessionPreset, returnWindowLabel: returnWindowLabel, targetLanguage: targetLanguage, userLocaleCode: userLocaleCode, customNote: customNote)
        guard let obj = extractJSONObject(from: rawText) else { return fallback }
        let emailTarget = str(obj["email_auto_hold_target"]) ?? fallback.emailAutoHoldTarget
        let emailBack = str(obj["email_auto_hold_back_translation"]) ?? fallback.emailAutoHoldBackTranslation
        let chatTarget = str(obj["chat_status_target"]) ?? fallback.chatStatusTarget
        let chatBack = str(obj["chat_status_back_translation"]) ?? fallback.chatStatusBackTranslation
        let guardRes = verifyTimeFactGuard(sourceWindowLabel: returnWindowLabel, outputs: [emailTarget, emailBack, chatTarget, chatBack])
        return FocusBilingualStatusNotice(
            targetLanguage: targetLanguage, returnWindowLabel: returnWindowLabel,
            emailAutoHoldTarget: emailTarget, emailAutoHoldBackTranslation: emailBack,
            chatStatusTarget: chatTarget, chatStatusBackTranslation: chatBack,
            timeFactGuardPassed: guardRes.passed, preservedTimeTokens: guardRes.preservedTokens, source: .ai
        )
    }

    public static func localHeuristicStatusNotice(
        sessionPreset: FocusSessionPreset,
        returnWindowLabel: String,
        targetLanguage: TranslationTargetLanguage,
        userLocaleCode: String,
        customNote: String
    ) -> FocusBilingualStatusNotice {
        let window = returnWindowLabel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? suggestedReturnWindowLabel(for: sessionPreset)
            : returnWindowLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let note = customNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let isUserZh = FocusPolicyAiL10n.resolvedLocaleCode(from: userLocaleCode) == "zh-Hans"

        let (emailTarget, chatTarget): (String, String) = switch targetLanguage {
        case .zhHans:
            ("您好，我目前正处于专注工作时段，常规邮件通知已暂缓。我将在 \(window) 恢复查收并优先回复。\(note.isEmpty ? "如涉及紧急事项，请直接致电或在标题注明 [URGENT]。" : note)",
             "专注时段中（预计 \(window) 恢复回复）")
        case .ja:
            ("ご連絡ありがとうございます。現在フォーカスモード中のため通常通知を一時停止しております。\(window) 以降に順次返信いたします。\(note.isEmpty ? "緊急のご用件はお電話または件名に [URGENT] をご記載ください。" : note)",
             "フォーカス中（\(window) 以降に返信予定）")
        case .ko:
            ("안녕하세요. 현재 집중 업무 시간으로 일반 이메일 알림이 보류되어 있습니다. \(window) 이후 확인하여 회신드리겠습니다. \(note.isEmpty ? "긴급한 사안은 전화로 연락 부탁드립니다." : note)",
             "집중 모드 중 (\(window) 이후 회신 예정)")
        case .de:
            ("Vielen Dank für Ihre Nachricht. Ich bin derzeit im Fokusmodus und prüfe reguläre E-Mails wieder ab \(window). \(note.isEmpty ? "Bei dringenden Vorfällen erreichen Sie mich telefonisch." : note)",
             "Im Fokusmodus — zurück ab \(window)")
        case .fr:
            ("Merci pour votre message. Je suis actuellement en mode concentration et je consulterai mes e-mails à partir de \(window). \(note.isEmpty ? "En cas d'urgence, merci de m'appeler directement." : note)",
             "En mode concentration — de retour à \(window)")
        case .es:
            ("Gracias por su mensaje. Estoy en modo concentración y revisaré el correo a partir de las \(window). \(note.isEmpty ? "Para asuntos urgentes, por favor llámeme directamente." : note)",
             "En modo concentración — regreso a las \(window)")
        case .en:
            ("Thanks for reaching out. I am currently in a Focus block with routine notifications held, and I will reply starting at \(window). \(note.isEmpty ? "For urgent escalations, please call me directly." : note)",
             "In Focus Mode — checking messages at \(window)")
        }

        let emailBack = isUserZh
            ? "感谢来信。我当前处于专注时段，常规邮件通知已暂存，将于 \(window) 起查阅并回复。\(note.isEmpty ? "如有紧急事项请直接致电。" : "补充：\(note)")"
            : "Thank you for your message. I am in a Focus block with routine mail held and will reply starting at \(window). \(note.isEmpty ? "For urgent matters, please call directly." : "Note: \(note)")"
        let chatBack = isUserZh ? "专注模式中 — 将于 \(window) 恢复查收" : "In Focus Mode — back at \(window)"
        let guardRes = verifyTimeFactGuard(sourceWindowLabel: window, outputs: [emailTarget, emailBack, chatTarget, chatBack])
        return FocusBilingualStatusNotice(
            targetLanguage: targetLanguage, returnWindowLabel: window,
            emailAutoHoldTarget: emailTarget, emailAutoHoldBackTranslation: emailBack,
            chatStatusTarget: chatTarget, chatStatusBackTranslation: chatBack,
            timeFactGuardPassed: guardRes.passed, preservedTimeTokens: guardRes.preservedTokens, source: .localHeuristic
        )
    }

    // MARK: - Rich `--demo` Bilingual Fixtures

    public static func demoPolicyBlueprint(
        for persona: FocusAiPersonaPreset = .crossBorderDealSprint,
        localeCode: String
    ) -> FocusAiPolicyBlueprint {
        let isZh = FocusPolicyAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        switch persona {
        case .deepCoding:
            return FocusAiPolicyBlueprint(
                summaryBilingual: isZh
                    ? "深度编码护盾：90 分钟无打扰 + 21:30–08:30 夜间免打扰，仅保留 VIP、验证码及线上 Sev-1 故障穿透。"
                    : "Deep Coding shield: 90m zero-noise + 21:30–08:30 quiet hours, allowing VIP, OTP, and Sev-1 outage alerts.",
                recommendedPreset: .minutes90, quietHoursEnabled: true, quietStartMinute: 21 * 60 + 30, quietEndMinute: 8 * 60 + 30,
                quietWeekendsAllDay: false, allowVipBreakthrough: true, allowOtpBreakthrough: true, hideUnreadBadgesInFocus: true,
                semanticRules: [
                    FocusAiSemanticRule(id: "demo-code-outage", kind: .breakthrough, topicTitleEn: "Production Outages & Pager Escalations", topicTitleZh: "生产环境故障与 Pager 告警", matchedKeywords: ["Sev-1", "outage", "故障", "障害", "Störung"], rationale: isZh ? "任何语种的线上故障都应立即打断专注。" : "Multilingual production incidents must interrupt Focus immediately."),
                    FocusAiSemanticRule(id: "demo-code-noise", kind: .suppress, topicTitleEn: "PR Digests & Newsletters", topicTitleZh: "代码周报与行业简讯", matchedKeywords: ["digest", "newsletter", "周报"], rationale: isZh ? "非阻塞通知延后到 90 分钟专注结束后统一处理。" : "Non-blocking digests are batched until the 90m block ends.")
                ],
                riskWarnings: [isZh ? "云服务商告警发件人若未设为 VIP，静态规则将拦截——请到穿透模拟器确认。" : "Cloud incident senders not marked VIP will be held — verify in Breakthrough Simulator."],
                source: .demo
            )
        case .crossBorderDealSprint:
            return FocusAiPolicyBlueprint(
                summaryBilingual: isZh
                    ? "跨境签约冲刺：20:00–08:00 免打扰且周末全天静默，隐藏未读角标，放行 VIP/OTP，并预警东京/柏林合同截止与财务审批。"
                    : "Cross-Border Deal Sprint: 20:00–08:00 + quiet weekends, hidden badges, VIP/OTP breakthrough, plus EN/JA/DE/ZH contract & wire alerts.",
                recommendedPreset: .minutes50, quietHoursEnabled: true, quietStartMinute: 20 * 60, quietEndMinute: 8 * 60,
                quietWeekendsAllDay: true, allowVipBreakthrough: true, allowOtpBreakthrough: true, hideUnreadBadgesInFocus: true,
                semanticRules: [
                    FocusAiSemanticRule(id: "demo-deal-contract", kind: .breakthrough, topicTitleEn: "Tokyo / EU Contract Redlines & Deadlines", topicTitleZh: "东京 / 欧洲合同修订与签约截止", matchedKeywords: ["契約", "至急", "redline", "Frist", "合同"], rationale: isZh ? "跨时区外部律所常在非工作时间发来最终签字版，需避免静默延误。" : "External counsel across timezones often send final execution copies off-hours."),
                    FocusAiSemanticRule(id: "demo-deal-finance", kind: .breakthrough, topicTitleEn: "Treasury Wire & Finance Sign-Off", topicTitleZh: "财务打款与高管放行审批", matchedKeywords: ["wire", "approval", "审批", "振込", "Freigabe"], rationale: isZh ? "银行截单窗口极短，错过将导致跨境结算顺延 T+1。" : "Bank cutoff windows are strict; missed sign-offs slip settlement by T+1."),
                    FocusAiSemanticRule(id: "demo-deal-mute", kind: .suppress, topicTitleEn: "Marketing Blasts & Weekly Digests", topicTitleZh: "营销推送与周期性简报", matchedKeywords: ["newsletter", "promo", "周刊"], rationale: isZh ? "签约窗口内全部静默，专注结束后集中归档。" : "Muted during the sprint and batched for post-focus cleanup.")
                ],
                riskWarnings: [isZh ? "检测到 2 位外部法务/运维发件人（日/德语）当前不在 VIP 列表，静态开关会静默暂存其紧急邮件。" : "2 urgent external legal/ops senders (JA/DE) are not yet VIP — static switches would silently hold their escalations."],
                source: .demo
            )
        case .afterHoursTimezoneShield:
            return FocusAiPolicyBlueprint(
                summaryBilingual: isZh
                    ? "跨时区晚间护盾：每晚 20:00 至次日 08:00 及周末全天免打扰，隐藏未读角标，仅放行 VIP 与安全验证码。"
                    : "After-Hours Timezone Shield: 20:00–08:00 nightly & all weekend quiet hours with hidden badges, allowing only VIPs and OTPs.",
                recommendedPreset: .untilTomorrowMorning, quietHoursEnabled: true, quietStartMinute: 20 * 60, quietEndMinute: 8 * 60,
                quietWeekendsAllDay: true, allowVipBreakthrough: true, allowOtpBreakthrough: true, hideUnreadBadgesInFocus: true,
                semanticRules: [
                    FocusAiSemanticRule(id: "demo-after-exec", kind: .breakthrough, topicTitleEn: "Executive & Incident Escalations", topicTitleZh: "高管直达与重大事故升级", matchedKeywords: ["urgent", "incident", "CEO", "紧急", "緊急"], rationale: isZh ? "仅在真正影响次日交付或线上可用性时打破晚间静默。" : "Interrupts evening quiet only for genuine operational or executive blockers."),
                    FocusAiSemanticRule(id: "demo-after-fyi", kind: .suppress, topicTitleEn: "Cross-Timezone Routine CC & Updates", topicTitleZh: "跨时区常规抄送与状态同步", matchedKeywords: ["FYI", "update", "纪要"], rationale: isZh ? "保留至次日 08:00 晨间集中处理。" : "Held cleanly until 08:00 morning triage.")
                ],
                riskWarnings: [isZh ? "周末全天免打扰已启用，若周末有海外客户值守请确认已将其加入 VIP。" : "Weekend all-day quiet is enabled — verify weekend on-call contacts are marked VIP."],
                source: .demo
            )
        case .travelLowBandwidth:
            return FocusAiPolicyBlueprint(
                summaryBilingual: isZh
                    ? "差旅低带宽护盾：22:00–07:30 免打扰，隐藏未读角标，放行 OTP 与 VIP，优先保障登机口变更与入住凭证。"
                    : "Travel Shield: 22:00–07:30 quiet hours, hidden badges, VIP & OTP breakthrough, prioritizing flight gate and hotel alerts.",
                recommendedPreset: .minutes50, quietHoursEnabled: true, quietStartMinute: 22 * 60, quietEndMinute: 7 * 60 + 30,
                quietWeekendsAllDay: false, allowVipBreakthrough: true, allowOtpBreakthrough: true, hideUnreadBadgesInFocus: true,
                semanticRules: [
                    FocusAiSemanticRule(id: "demo-travel-flight", kind: .breakthrough, topicTitleEn: "Flight Gate Changes & Check-In Codes", topicTitleZh: "航班登机口变更与入住凭证", matchedKeywords: ["gate", "boarding", "flight", "登机口", "搭乗"], rationale: isZh ? "行程实时变动需立即送达，避免误机。" : "Real-time itinerary disruptions must surface immediately."),
                    FocusAiSemanticRule(id: "demo-travel-bulk", kind: .suppress, topicTitleEn: "Heavy Media Newsletters & Promotions", topicTitleZh: "富媒体周刊与促销推广", matchedKeywords: ["sale", "newsletter", "优惠"], rationale: isZh ? "在弱网差旅期间屏蔽高噪音推广。" : "Muted on low-bandwidth travel links to reduce noise.")
                ],
                riskWarnings: [isZh ? "航空公司通知邮箱通常不在 VIP 列表中，可按需在模拟列表快速提升。" : "Airline alert senders are typically non-VIP — promote them if expecting schedule changes."],
                source: .demo
            )
        }
    }

    public static func demoSimulationReport(
        localeCode: String,
        targetLanguage: TranslationTargetLanguage = .en,
        existingMessages: [MessageSummary] = []
    ) -> FocusBreakthroughSimulationReport {
        let isZh = targetLanguage == .zhHans || (targetLanguage != .en && FocusPolicyAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans")
        let ids = existingMessages.map(\.id)
        func idOr(_ idx: Int, _ fallback: String) -> String { idx < ids.count ? ids[idx] : fallback }
        let items: [FocusBreakthroughSimItem] = [
            FocusBreakthroughSimItem(
                id: idOr(0, "demo:focus:ja-contract"), senderName: "Kenji Sato (Kuroda Legal)", senderAddress: "kenji.sato@kuroda-legal.jp",
                originalSubject: "【至急】東京MSA契約書の最終修正・本日18:00 JST締切", detectedLanguage: "ja",
                translatedSubject: isZh ? "【加急】东京 MSA 合同最终修订版 — 今日 18:00 JST 截稿" : "[Urgent] Tokyo MSA Contract Final Redline — Due Today 18:00 JST",
                decision: .edgeCaseAlert, urgencyScore: 94,
                reasonBilingual: isZh ? "日语加急合同截止邮件，但发件人尚未设为 VIP，静态开关会误拦截。建议一键提升为 VIP。" : "Urgent Japanese contract deadline from a non-VIP sender — static switches would silently hold it. Promote to VIP.",
                wouldStaticRulesMissIt: true
            ),
            FocusBreakthroughSimItem(
                id: idOr(1, "demo:focus:de-outage"), senderName: "Hannah Weber (EU Infra)", senderAddress: "h.weber@eu-infra-ops.de",
                originalSubject: "DRINGEND: Sev-1 Zahlungs-Gateway Störung in Frankfurt", detectedLanguage: "de",
                translatedSubject: isZh ? "紧急：法兰克福支付网关发生 Sev-1 生产故障" : "URGENT: Sev-1 Payment Gateway Outage in Frankfurt",
                decision: .edgeCaseAlert, urgencyScore: 91,
                reasonBilingual: isZh ? "德语 Sev-1 生产故障告警，发件人非 VIP 且无 OTP 标识，静态规则将误拦截。" : "German Sev-1 production outage alert from a non-VIP sender — static rules would miss it.",
                wouldStaticRulesMissIt: true
            ),
            FocusBreakthroughSimItem(
                id: idOr(2, "demo:focus:vip-cfo"), senderName: "Elena Lin (CFO)", senderAddress: "elena.lin@plume-corp.com",
                originalSubject: "Q3 Board Deck & Wire Sign-Off before 17:00", detectedLanguage: "en",
                translatedSubject: isZh ? "Q3 董事会材料与 17:00 前打款审批确认" : "Q3 Board Deck & Wire Sign-Off before 17:00",
                decision: .breakThrough, urgencyScore: 86,
                reasonBilingual: isZh ? "已标记 VIP 发件人，专注期间正常穿透提醒。" : "Marked VIP sender — safely breaks through during Focus.",
                wouldStaticRulesMissIt: false
            ),
            FocusBreakthroughSimItem(
                id: idOr(3, "demo:focus:otp-bank"), senderName: "GlobalBank Security", senderAddress: "alerts@globalbank.example",
                originalSubject: "Your verification code is 492817", detectedLanguage: "en",
                translatedSubject: isZh ? "您的登录安全验证码为 492817" : "Your verification code is 492817",
                decision: .breakThrough, urgencyScore: 80,
                reasonBilingual: isZh ? "命中 OTP 验证码穿透开关，即时送达。" : "Matched OTP verification rule — delivered immediately.",
                wouldStaticRulesMissIt: false
            ),
            FocusBreakthroughSimItem(
                id: idOr(4, "demo:focus:newsletter"), senderName: "Design Systems Weekly", senderAddress: "digest@designweekly.io",
                originalSubject: "Issue #142: Token Architecture at Scale", detectedLanguage: "en",
                translatedSubject: isZh ? "第 142 期：大规模设计系统 Token 架构实践" : "Issue #142: Token Architecture at Scale",
                decision: .holdSafely, urgencyScore: 14,
                reasonBilingual: isZh ? "周期性订阅周刊，静默暂存至专注结束后查阅。" : "Periodic newsletter digest — safely held until Focus finishes.",
                wouldStaticRulesMissIt: false
            )
        ]
        let brief = isZh
            ? "已审计 5 封多语种邮件：2 封正常穿透（VIP/OTP），1 封安全暂存，预警 2 封高紧急度外语非 VIP 邮件（日/德语）漏放风险。"
            : "Audited 5 multilingual threads: 2 break through (VIP/OTP), 1 safely held, and 2 urgent non-VIP foreign threads (JA/DE) flagged."
        return FocusBreakthroughSimulationReport(totalAudited: 5, breakThroughCount: 2, heldCount: 1, edgeCaseRiskCount: 2, executiveBrief: brief, items: items, source: .demo)
    }

    public static func demoStatusNotice(
        sessionPreset: FocusSessionPreset,
        returnWindowLabel: String,
        targetLanguage: TranslationTargetLanguage,
        userLocaleCode: String
    ) -> FocusBilingualStatusNotice {
        var notice = localHeuristicStatusNotice(sessionPreset: sessionPreset, returnWindowLabel: returnWindowLabel, targetLanguage: targetLanguage, userLocaleCode: userLocaleCode, customNote: "")
        notice.source = .demo
        return notice
    }

    // MARK: - Language Detection & Utilities

    public static func detectLanguageCode(text: String) -> String {
        let sample = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return "en" }
        if containsScalar(sample, in: [(0x3040, 0x309F), (0x30A0, 0x30FF)]) { return "ja" }
        if containsScalar(sample, in: [(0xAC00, 0xD7AF), (0x1100, 0x11FF)]) { return "ko" }
        if containsScalar(sample, in: [(0x4E00, 0x9FFF)]) { return "zh-Hans" }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        return switch recognizer.dominantLanguage {
        case .simplifiedChinese, .traditionalChinese: "zh-Hans"
        case .japanese: "ja"
        case .korean: "ko"
        case .german: "de"
        case .french: "fr"
        case .spanish: "es"
        default: "en"
        }
    }

    private static func prioritizeMessagesForAudit(_ messages: [MessageSummary]) -> [MessageSummary] {
        Array((messages.filter { !$0.isRead } + messages.filter(\.isRead)).prefix(maxAuditedMessages))
    }

    private static func assembleSimulationReport(
        items: [FocusBreakthroughSimItem],
        executiveBrief: String?,
        isZh: Bool,
        source: FocusPolicyAiSource
    ) -> FocusBreakthroughSimulationReport {
        let breakCount = items.filter { $0.decision == .breakThrough }.count
        let edgeCount = items.filter { $0.decision == .edgeCaseAlert }.count
        let heldCount = items.filter { $0.decision == .holdSafely }.count
        let brief: String = if let provided = executiveBrief?.trimmingCharacters(in: .whitespacesAndNewlines), !provided.isEmpty {
            provided
        } else if edgeCount > 0 {
            isZh ? "已审计 \(items.count) 封邮件：\(breakCount) 封放行，\(heldCount) 封暂存，预警 \(edgeCount) 封非 VIP 紧急邮件可能被误拦截。"
                 : "Audited \(items.count) messages: \(breakCount) break through, \(heldCount) held safely, and \(edgeCount) urgent non-VIP alert(s)."
        } else {
            isZh ? "已审计 \(items.count) 封邮件：\(breakCount) 封放行，\(heldCount) 封暂存，未发现高危漏放风险。"
                 : "Audited \(items.count) messages: \(breakCount) break through, \(heldCount) held safely, with no missed urgent alerts."
        }
        return FocusBreakthroughSimulationReport(totalAudited: items.count, breakThroughCount: breakCount, heldCount: heldCount, edgeCaseRiskCount: edgeCount, executiveBrief: brief, items: items, source: source)
    }

    private static func computeHeuristicUrgency(msg: MessageSummary, isVip: Bool, isOtp: Bool, extraBreakthroughKeywords: [String]) -> Int {
        var score = 20
        let combined = "\(msg.subject) \(msg.snippet)".lowercased()
        if isOtp { score = max(score, 82) }
        if isVip { score += 35 }
        if !msg.isRead { score += 8 }
        if msg.needsReply { score += 16 }
        if msg.isStarred || msg.isPinned { score += 15 }
        let cues = ["sev-1", "sev1", "outage", "incident", "urgent", "asap", "deadline", "contract", "redline", "wire", "approval", "action required", "紧急", "加急", "故障", "告警", "合同", "截止", "审批", "至急", "緊急", "障害", "契約", "締切", "期限", "dringend", "störung", "frist", "genehmigung", "urgente", "échéance"]
        let hits = cues.filter { combined.contains($0) }.count
        if hits >= 2 { score += 58 } else if hits == 1 { score += 44 }
        if extraBreakthroughKeywords.contains(where: { $0.count >= 2 && combined.contains($0) }) { score += 18 }
        if msg.category == .newsletters || msg.category == .promotions || msg.hasUnsubscribeAction { score -= 28 }
        return min(max(score, 5), 99)
    }

    private static func containsOtpCue(subject: String, snippet: String) -> Bool {
        containsAny("\(subject) \(snippet)".lowercased(), ["verification code", "one-time", "otp", "2fa", "验证码", "認証コード", "bestätigungscode"])
    }

    private static func heuristicSubjectGloss(subject: String, detectedLang: String, targetLanguage: TranslationTargetLanguage) -> String {
        let trimmed = subject.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "(No Subject)" }
        return detectedLang == targetLanguage.rawValue ? trimmed : "[\(detectedLang.uppercased())] \(trimmed)"
    }

    private static func languageBadgeName(_ code: String, isZh: Bool) -> String {
        switch code {
        case "ja": return isZh ? "日语" : "Japanese"
        case "de": return isZh ? "德语" : "German"
        case "fr": return isZh ? "法语" : "French"
        case "es": return isZh ? "西语" : "Spanish"
        case "ko": return isZh ? "韩语" : "Korean"
        case "zh-Hans": return isZh ? "中文" : "Chinese"
        default: return isZh ? "英语" : "English"
        }
    }

    private static func shortTimezoneTag(for timeZone: TimeZone, at date: Date) -> String {
        if let abbr = timeZone.abbreviation(for: date), !abbr.isEmpty, abbr.count <= 6, !abbr.contains(" ") { return abbr }
        let offset = timeZone.secondsFromGMT(for: date)
        let h = offset / 3600
        let m = abs((offset % 3600) / 60)
        return m == 0 ? String(format: "UTC%+d", h) : String(format: "UTC%+d:%02d", h, m)
    }

    private static func decisionSortRank(_ decision: FocusBreakthroughDecision) -> Int {
        switch decision { case .edgeCaseAlert: 0; case .breakThrough: 1; case .holdSafely: 2 }
    }

    private static func extractMinutePairs(from text: String) -> [Int] {
        guard let regex = try? NSRegularExpression(pattern: #"\b([01]?\d|2[0-3]):([0-5]\d)\b"#) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)).compactMap { m in
            guard m.numberOfRanges >= 3, let hrR = Range(m.range(at: 1), in: text), let minR = Range(m.range(at: 2), in: text),
                  let hr = Int(text[hrR]), let min = Int(text[minR]) else { return nil }
            return FocusModeConfig.clampedMinute(hr * 60 + min)
        }
    }

    private static func parseSessionPreset(_ raw: String?) -> FocusSessionPreset? {
        guard let norm = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return nil }
        if let exact = FocusSessionPreset(rawValue: norm) { return exact }
        if norm.contains("25") { return .minutes25 }
        if norm.contains("50") { return .minutes50 }
        if norm.contains("90") { return .minutes90 }
        if norm.contains("tomorrow") || norm.contains("morning") { return .untilTomorrowMorning }
        return nil
    }

    private static func parseDecision(_ raw: String?) -> FocusBreakthroughDecision? {
        guard let norm = raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() else { return nil }
        if let exact = FocusBreakthroughDecision(rawValue: norm) { return exact }
        if containsAny(norm, ["edge", "risk", "alert"]) { return .edgeCaseAlert }
        if containsAny(norm, ["break", "allow"]) { return .breakThrough }
        if containsAny(norm, ["hold", "suppress"]) { return .holdSafely }
        return nil
    }

    private static func extractJSONObject(from raw: String) -> [String: Any]? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            if let nl = cleaned.firstIndex(of: "\n") { cleaned = String(cleaned[cleaned.index(after: nl)...]) }
            if let end = cleaned.range(of: "```", options: .backwards) { cleaned = String(cleaned[..<end.lowerBound]) }
            cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let d = cleaned.data(using: .utf8), let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] { return obj }
        guard let s = cleaned.firstIndex(of: "{"), let e = cleaned.lastIndex(of: "}"), s < e,
              let d = String(cleaned[s...e]).data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
        return obj
    }

    private static func str(_ v: Any?) -> String? {
        guard let s = (v as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return nil }
        return s
    }

    private static func bool(_ v: Any?) -> Bool? {
        if let b = v as? Bool { return b }
        if let n = v as? NSNumber { return n.boolValue }
        if let s = str(v)?.lowercased() { return s == "true" || s == "yes" || s == "1" ? true : (s == "false" || s == "no" || s == "0" ? false : nil) }
        return nil
    }

    private static func int(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let n = v as? NSNumber { return n.intValue }
        return str(v).flatMap(Int.init)
    }

    private static func strArray(_ v: Any?) -> [String] { (v as? [Any])?.compactMap(str) ?? [] }
    private static func containsAny(_ haystack: String, _ needles: [String]) -> Bool { needles.contains { haystack.contains($0) } }
    private static func containsScalar(_ text: String, in ranges: [(UInt32, UInt32)]) -> Bool {
        text.unicodeScalars.contains { s in ranges.contains { s.value >= $0.0 && s.value <= $0.1 } }
    }
}
