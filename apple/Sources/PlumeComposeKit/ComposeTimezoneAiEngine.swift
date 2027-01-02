import Foundation
import PlumeModels

/// Deterministic cross-cultural etiquette advisor, send-window optimizer,
/// glossary builder, and timezone/clock Fact-Guard engine.
public enum ComposeTimezoneAiEngine: Sendable {
    private static let urgentKeywords: [String] = [
        "urgent", "asap", "sev1", "sev-1", "p0", "outage", "incident",
        "escalation", "deadline today", "eod today", "time-sensitive",
        "immediate attention", "紧急", "加急", "今天截止", "今日截止",
        "火急", "故障", "线上告警", "请尽快"
    ]

    // MARK: - Language & Urgency Inference

    public static func inferRecipientLanguage(from evaluation: RecipientTimezoneEvaluation) -> ComposeTimezoneAiLanguage {
        guard !evaluation.entries.isEmpty else { return .en }

        var scores: [ComposeTimezoneAiLanguage: Int] = [:]
        for entry in evaluation.entries {
            let lang = languageForEntry(entry)
            let weight = entry.needsHint ? 3 : 2
            scores[lang, default: 0] += weight
        }

        if let best = scores.max(by: { lhs, rhs in
            if lhs.value != rhs.value { return lhs.value < rhs.value }
            return lhs.key.rawValue > rhs.key.rawValue
        }) {
            return best.key
        }
        return .en
    }

    public static func languageForEntry(_ entry: RecipientTimezoneEntry) -> ComposeTimezoneAiLanguage {
        let domain = entry.domain.lowercased()
        let tzId = entry.timeZone.identifier

        if domain.hasSuffix(".jp") || domain.hasSuffix(".co.jp") || tzId == "Asia/Tokyo" {
            return .ja
        }
        if domain.hasSuffix(".kr") || domain.hasSuffix(".co.kr") || tzId == "Asia/Seoul" {
            return .ko
        }
        if domain.hasSuffix(".de") || domain.hasSuffix(".at") || tzId == "Europe/Berlin" || tzId == "Europe/Vienna" {
            return .de
        }
        if domain.hasSuffix(".fr") || tzId == "Europe/Paris" {
            return .fr
        }
        if domain.hasSuffix(".es") || domain.hasSuffix(".mx") || tzId == "Europe/Madrid" {
            return .es
        }
        if domain.hasSuffix(".cn") || domain.hasSuffix(".tw") || domain.hasSuffix(".hk")
            || tzId == "Asia/Shanghai" || tzId == "Asia/Taipei" || tzId == "Asia/Hong_Kong" {
            return .zhHans
        }
        return .en
    }

    public static func detectUrgencyHint(subject: String, body: String) -> Bool {
        let combined = "\(subject)\n\(body)".lowercased()
        guard !combined.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        return urgentKeywords.contains { combined.contains($0) }
    }

    // MARK: - Recommended Send Windows

    public static func computeRecommendedWindows(
        from evaluation: RecipientTimezoneEvaluation,
        referenceDate: Date = Date(),
        localeCode: String = "en"
    ) -> [ComposeTimezoneWindowOption] {
        let entries = evaluation.entries
        guard !entries.isEmpty else { return [] }

        let total = entries.count
        let nowWorking = entries.filter {
            RecipientTimezoneEngine.courtesyStatus(at: referenceDate, in: $0.timeZone).status == .workingHours
        }.count
        let allWorkingNow = (nowWorking == total)

        var options: [ComposeTimezoneWindowOption] = []

        // 1. Immediate send option
        let nowSummaryEn = allWorkingNow
            ? "All \(total) cross-timezone recipients are in 09:00–18:00 business hours right now."
            : "\(nowWorking)/\(total) recipients are in business hours; attach a brief cross-timezone courtesy line."
        let nowSummaryZh = allWorkingNow
            ? "当前全部 \(total) 位跨时区收件人均处于 09:00–18:00 工作时段，适合直接发送。"
            : "当前仅 \(nowWorking)/\(total) 位处于工作时段；若需立即发出建议附带跨时区致歉说明。"

        options.append(
            ComposeTimezoneWindowOption(
                id: "immediate_now",
                titleEn: "Send Now",
                titleZh: "立即发送",
                targetDate: referenceDate,
                coveredWorkingCount: nowWorking,
                totalRecipientCount: total,
                rationaleEn: nowSummaryEn,
                rationaleZh: nowSummaryZh,
                isRecommended: allWorkingNow,
                isImmediate: true
            )
        )

        if !allWorkingNow {
            let step: TimeInterval = 1800
            let minStart = ceilToHalfHour(referenceDate.addingTimeInterval(step))
            let horizon = referenceDate.addingTimeInterval(72 * 3600)

            // 2. Simultaneous all-working overlap window (within 72h)
            var overlapDate: Date?
            var cursor = minStart
            while cursor <= horizon {
                let workingCount = entries.filter {
                    RecipientTimezoneEngine.courtesyStatus(at: cursor, in: $0.timeZone).status == .workingHours
                }.count
                if workingCount == total {
                    overlapDate = cursor
                    break
                }
                cursor = cursor.addingTimeInterval(step)
            }

            if let overlapDate {
                let fmtEn = RecipientTimezoneL10n.formatSuggestedDate(overlapDate, localeCode: "en")
                let fmtZh = RecipientTimezoneL10n.formatSuggestedDate(overlapDate, localeCode: "zh-Hans")
                options.append(
                    ComposeTimezoneWindowOption(
                        id: "all_working_overlap",
                        titleEn: "Golden Overlap · \(fmtEn)",
                        titleZh: "全员黄金重叠窗 · \(fmtZh)",
                        targetDate: overlapDate,
                        coveredWorkingCount: total,
                        totalRecipientCount: total,
                        rationaleEn: "All \(total) recipients are simultaneously inside 09:00–18:00 workday hours.",
                        rationaleZh: "该时刻全部 \(total) 位收件人均同时处于工作日 09:00–18:00，兼顾各区响应效率。",
                        isRecommended: true
                    )
                )
            }

            // 3. Best peak-coverage or earliest quiet-hours 09:00 morning opening
            let impacted = entries.filter { $0.courtesyStatus.needsCourtesyHint }
            if let earliestMorning = nextMorningOpeningDate(for: impacted.isEmpty ? entries : impacted, after: referenceDate) {
                let morningWorking = entries.filter {
                    RecipientTimezoneEngine.courtesyStatus(at: earliestMorning, in: $0.timeZone).status == .workingHours
                }.count
                let alreadyCovered = options.contains { abs($0.targetDate.timeIntervalSince(earliestMorning)) < 1500 }
                if !alreadyCovered {
                    let targetEntry = (impacted.first ?? entries[0])
                    let cityEn = RecipientTimezoneEngine.shortCityName(for: targetEntry.timeZone, localeCode: "en")
                    let cityZh = RecipientTimezoneEngine.shortCityName(for: targetEntry.timeZone, localeCode: "zh-Hans")
                    let fmtEn = RecipientTimezoneL10n.formatSuggestedDate(earliestMorning, localeCode: "en")
                    let fmtZh = RecipientTimezoneL10n.formatSuggestedDate(earliestMorning, localeCode: "zh-Hans")
                    options.append(
                        ComposeTimezoneWindowOption(
                            id: "earliest_local_morning",
                            titleEn: "\(cityEn) 09:00 · \(fmtEn)",
                            titleZh: "\(cityZh) 明早 09:00 · \(fmtZh)",
                            targetDate: earliestMorning,
                            coveredWorkingCount: morningWorking,
                            totalRecipientCount: total,
                            rationaleEn: "Lands cleanly at 09:00 local workday start for quiet-hours recipients (\(morningWorking)/\(total) active).",
                            rationaleZh: "精准落于静默区收件人工作日 09:00 上班伊始（覆盖 \(morningWorking)/\(total) 位工作时段）。",
                            isRecommended: overlapDate == nil
                        )
                    )
                }
            }

            // 4. Max-coverage fallback if neither overlap nor morning hit peak
            if options.count < 3, let peak = bestCoverageSlot(for: entries, from: minStart, to: horizon) {
                let alreadyCovered = options.contains { abs($0.targetDate.timeIntervalSince(peak.date)) < 1500 }
                if !alreadyCovered && peak.workingCount > nowWorking {
                    let fmtEn = RecipientTimezoneL10n.formatSuggestedDate(peak.date, localeCode: "en")
                    let fmtZh = RecipientTimezoneL10n.formatSuggestedDate(peak.date, localeCode: "zh-Hans")
                    options.append(
                        ComposeTimezoneWindowOption(
                            id: "peak_coverage_slot",
                            titleEn: "Peak Overlap · \(fmtEn)",
                            titleZh: "最高覆盖窗口 · \(fmtZh)",
                            targetDate: peak.date,
                            coveredWorkingCount: peak.workingCount,
                            totalRecipientCount: total,
                            rationaleEn: "Maximizes active recipient overlap (\(peak.workingCount)/\(total) in workday hours).",
                            rationaleZh: "多时区跨度下的最大化工作时段重叠（同时覆盖 \(peak.workingCount)/\(total) 位）。",
                            isRecommended: !options.contains(where: \.isRecommended)
                        )
                    )
                }
            }
        }

        return Array(options.prefix(3))
    }

    // MARK: - Cultural Briefs

    public static func buildCulturalNotes(
        from evaluation: RecipientTimezoneEvaluation,
        localeCode: String = "en"
    ) -> [ComposeTimezoneCulturalNote] {
        var seenTzIds: Set<String> = []
        var notes: [ComposeTimezoneCulturalNote] = []

        for entry in evaluation.entries {
            let tzId = entry.timeZone.identifier
            guard seenTzIds.insert(tzId).inserted else { continue }

            let cityEn = RecipientTimezoneEngine.shortCityName(for: entry.timeZone, localeCode: "en")
            let cityZh = RecipientTimezoneEngine.shortCityName(for: entry.timeZone, localeCode: "zh-Hans")
            let lang = languageForEntry(entry)
            let guidance = regionalEtiquette(for: tzId, lang: lang)

            notes.append(
                ComposeTimezoneCulturalNote(
                    id: tzId,
                    regionLabelEn: cityEn,
                    regionLabelZh: cityZh,
                    timeZoneId: tzId,
                    localTimeFormatted: entry.localTimeFormatted,
                    inferredLanguage: lang,
                    typicalWorkWindow: guidance.window,
                    etiquetteAdviceEn: guidance.en,
                    etiquetteAdviceZh: guidance.zh,
                    courtesyStatus: entry.courtesyStatus
                )
            )
        }
        return notes
    }

    // MARK: - Heuristic Advisory Builder

    public static func buildHeuristicAdvisory(
        evaluation: RecipientTimezoneEvaluation,
        subject: String,
        body: String,
        preferredLanguage: ComposeTimezoneAiLanguage = .auto,
        tone: ComposeTimezoneEtiquetteTone = .warmRespectful,
        placement: ComposeTimezonePlacement = .prependOpening,
        referenceDate: Date = Date(),
        userLocaleCode: String = "en"
    ) -> ComposeTimezoneAiAdvisory {
        let inferredLang = inferRecipientLanguage(from: evaluation)
        let effectiveLang = preferredLanguage == .auto ? inferredLang : preferredLanguage
        let isUrgent = detectUrgencyHint(subject: subject, body: body)
        let windows = computeRecommendedWindows(
            from: evaluation,
            referenceDate: referenceDate,
            localeCode: userLocaleCode
        )
        let culturalNotes = buildCulturalNotes(from: evaluation, localeCode: userLocaleCode)
        let verdict = resolveVerdict(entries: evaluation.entries, isUrgent: isUrgent)

        let backLangCode = AppLanguage.from(code: userLocaleCode) == .zhHans ? "zh-Hans" : "en"
        let anchorSummary = formatClockAnchorSummary(from: evaluation, referenceDate: referenceDate)

        let courtesyTarget = composeHeuristicCourtesyNote(
            language: effectiveLang,
            tone: tone,
            placement: placement,
            verdict: verdict,
            anchorSummary: anchorSummary
        )
        let backTranslation = composeHeuristicCourtesyNote(
            language: backLangCode == "zh-Hans" ? .zhHans : .en,
            tone: tone,
            placement: placement,
            verdict: verdict,
            anchorSummary: anchorSummary
        )

        let anchors = requiredAnchors(from: evaluation, referenceDate: referenceDate)
        let factGuard = evaluateFactGuard(anchors: anchors, against: [courtesyTarget, backTranslation])

        let summary = buildStrategySummary(
            verdict: verdict,
            entries: evaluation.entries,
            windows: windows,
            effectiveLang: effectiveLang,
            isUrgent: isUrgent
        )

        return ComposeTimezoneAiAdvisory(
            verdict: verdict,
            inferredPrimaryLanguage: inferredLang,
            effectiveTargetLanguage: effectiveLang,
            strategySummaryEn: summary.en,
            strategySummaryZh: summary.zh,
            windowOptions: windows,
            culturalNotes: culturalNotes,
            courtesyNoteTarget: courtesyTarget,
            courtesyNoteBackTranslation: backTranslation,
            backTranslationLocaleCode: backLangCode,
            factGuard: factGuard,
            isOfflineHeuristic: true,
            isUrgentDetected: isUrgent,
            placement: placement,
            tone: tone,
            generatedAt: referenceDate
        )
    }

    // MARK: - Glossary & Fact-Guard

    public static func buildTranslationGlossary(
        from evaluation: RecipientTimezoneEvaluation,
        referenceDate: Date = Date()
    ) -> [TranslationGlossaryParam] {
        var seen: Set<String> = []
        var params: [TranslationGlossaryParam] = []

        for entry in evaluation.entries {
            let abbr = timeZoneShortCode(for: entry.timeZone, at: referenceDate)
            if seen.insert(abbr).inserted {
                params.append(
                    TranslationGlossaryParam(
                        source: abbr,
                        target: abbr,
                        preserveOriginal: true,
                        note: "Keep timezone abbreviation unchanged"
                    )
                )
            }
            if seen.insert(entry.localTimeFormatted).inserted {
                params.append(
                    TranslationGlossaryParam(
                        source: entry.localTimeFormatted,
                        target: entry.localTimeFormatted,
                        preserveOriginal: true,
                        note: "Keep exact 24h local recipient clock time unchanged"
                    )
                )
            }
            let cityEn = RecipientTimezoneEngine.shortCityName(for: entry.timeZone, localeCode: "en")
            if seen.insert(cityEn).inserted {
                params.append(
                    TranslationGlossaryParam(
                        source: cityEn,
                        target: nil,
                        preserveOriginal: false,
                        note: "Recipient timezone city anchor"
                    )
                )
            }
        }
        return params
    }

    public static func evaluateFactGuard(
        anchors: [String],
        against texts: [String]
    ) -> ComposeTimezoneFactGuardReport {
        let corpus = texts.joined(separator: "\n")
        let lowerCorpus = corpus.lowercased()
        var matched: [String] = []
        var missing: [String] = []

        for anchor in anchors {
            if corpus.contains(anchor) || lowerCorpus.contains(anchor.lowercased()) {
                matched.append(anchor)
            } else {
                missing.append(anchor)
            }
        }
        return ComposeTimezoneFactGuardReport(
            requiredAnchors: anchors,
            matchedAnchors: matched,
            missingAnchors: missing
        )
    }

    public static func cacheKey(
        evaluation: RecipientTimezoneEvaluation,
        targetLanguage: ComposeTimezoneAiLanguage,
        tone: ComposeTimezoneEtiquetteTone,
        placement: ComposeTimezonePlacement,
        subject: String,
        body: String,
        userLocaleCode: String
    ) -> String {
        let tzSignature = evaluation.entries
            .map { "\($0.timeZoneId)=\($0.localTimeFormatted)=\($0.courtesyStatus.rawValue)" }
            .joined(separator: "|")
        let payload = [
            tzSignature,
            targetLanguage.rawValue,
            tone.rawValue,
            placement.rawValue,
            userLocaleCode,
            String(subject.prefix(120)),
            String(body.prefix(200))
        ].joined(separator: "::")
        return String(format: "compose_tz_ai_v1:%016llx", fnv1a64(payload))
    }

    public static func makeDemoRecipientsLine(localeCode: String = "en") -> String {
        RecipientTimezoneEngine.demoRecipientLine(localeCode: localeCode)
    }

    // MARK: - Private Helpers

    private static func resolveVerdict(
        entries: [RecipientTimezoneEntry],
        isUrgent: Bool
    ) -> ComposeTimezoneTimingVerdict {
        guard !entries.isEmpty else { return .sendNowFriendly }
        if entries.allSatisfy({ $0.courtesyStatus == .workingHours }) {
            return .sendNowFriendly
        }
        if entries.contains(where: { $0.courtesyStatus == .weekend }) && !isUrgent {
            return .weekendCaution
        }
        let distinctTzCount = Set(entries.map(\.timeZoneId)).count
        if distinctTzCount >= 2 {
            return .multiRegionOverlap
        }
        return .scheduleLocalMorning
    }

    private static func buildStrategySummary(
        verdict: ComposeTimezoneTimingVerdict,
        entries: [RecipientTimezoneEntry],
        windows: [ComposeTimezoneWindowOption],
        effectiveLang: ComposeTimezoneAiLanguage,
        isUrgent: Bool
    ) -> (en: String, zh: String) {
        let total = entries.count
        let quietCount = entries.filter { $0.courtesyStatus.needsCourtesyHint }.count
        let preferred = windows.first(where: \.isRecommended) ?? windows.first
        let langLabel = effectiveLang.nativeName

        if isUrgent && quietCount > 0 {
            return (
                en: "Urgency detected with \(quietCount)/\(total) recipients outside workday hours. Send now with an explicit \(langLabel) courtesy acknowledgment.",
                zh: "检测到加急信号，且有 \(quietCount)/\(total) 位处于非工作时段；建议附带 \(langLabel) 跨时区致歉说明后立即发送。"
            )
        }

        switch verdict {
        case .sendNowFriendly:
            return (
                en: "All \(total) recipients are in active business hours. Send immediately with light \(langLabel) regional polish.",
                zh: "全部 \(total) 位收件人均处于当地工作日活跃时段，可立即发送并附简明 \(langLabel) 礼貌致意。"
            )
        case .weekendCaution:
            let timeStr = preferred.map { RecipientTimezoneL10n.formatSuggestedDate($0.targetDate, localeCode: "en") } ?? "next workday 09:00"
            let timeStrZh = preferred.map { RecipientTimezoneL10n.formatSuggestedDate($0.targetDate, localeCode: "zh-Hans") } ?? "下个工作日 09:00"
            return (
                en: "Weekend rest detected for \(quietCount)/\(total) recipients. Prefer scheduling for \(timeStr), or insert a zero-pressure \(langLabel) note.",
                zh: "检测到 \(quietCount)/\(total) 位收件人正值周末，推荐定时至 \(timeStrZh)，或插入「不急于回复」\(langLabel) 礼貌缓冲。"
            )
        case .multiRegionOverlap:
            let timeStr = preferred.map { RecipientTimezoneL10n.formatSuggestedDate($0.targetDate, localeCode: "en") } ?? "overlap window"
            let timeStrZh = preferred.map { RecipientTimezoneL10n.formatSuggestedDate($0.targetDate, localeCode: "zh-Hans") } ?? "重叠窗口"
            return (
                en: "Cross-region split (\(quietCount)/\(total) off-hours). Best compromise: schedule for \(timeStr) or prepend a \(langLabel) timezone note.",
                zh: "多时区分布存在作息错位（\(quietCount)/\(total) 位非工作时段），建议优先排程至 \(timeStrZh) 或在段首附 \(langLabel) 跨时区说明。"
            )
        case .scheduleLocalMorning:
            let timeStr = preferred.map { RecipientTimezoneL10n.formatSuggestedDate($0.targetDate, localeCode: "en") } ?? "09:00 local"
            let timeStrZh = preferred.map { RecipientTimezoneL10n.formatSuggestedDate($0.targetDate, localeCode: "zh-Hans") } ?? "明早 09:00"
            return (
                en: "\(quietCount)/\(total) recipients are in quiet hours. Scheduling for \(timeStr) maximizes morning open rate.",
                zh: "有 \(quietCount)/\(total) 位收件人处于静默深夜时段，推荐定时于 \(timeStrZh) 对方上班后送达。"
            )
        }
    }

    private static func formatClockAnchorSummary(
        from evaluation: RecipientTimezoneEvaluation,
        referenceDate: Date
    ) -> String {
        guard !evaluation.entries.isEmpty else { return "UTC" }
        var seen: Set<String> = []
        var parts: [String] = []
        for entry in evaluation.entries {
            let abbr = timeZoneShortCode(for: entry.timeZone, at: referenceDate)
            let token = "\(entry.localTimeFormatted) \(abbr)"
            if seen.insert(entry.timeZoneId).inserted {
                parts.append(token)
            }
            if parts.count >= 3 { break }
        }
        return parts.joined(separator: " / ")
    }

    private static func requiredAnchors(
        from evaluation: RecipientTimezoneEvaluation,
        referenceDate: Date
    ) -> [String] {
        var seen: Set<String> = []
        var anchors: [String] = []
        for entry in evaluation.entries {
            let abbr = timeZoneShortCode(for: entry.timeZone, at: referenceDate)
            if seen.insert(abbr).inserted {
                anchors.append(abbr)
            }
            if seen.insert(entry.localTimeFormatted).inserted {
                anchors.append(entry.localTimeFormatted)
            }
            if anchors.count >= 6 { break }
        }
        return anchors
    }

    private static func timeZoneShortCode(for timeZone: TimeZone, at date: Date) -> String {
        if let abbr = timeZone.abbreviation(for: date), !abbr.isEmpty {
            return abbr
        }
        let secs = timeZone.secondsFromGMT(for: date)
        let hours = secs / 3600
        return hours >= 0 ? "UTC+\(hours)" : "UTC\(hours)"
    }

    private static func composeHeuristicCourtesyNote(
        language: ComposeTimezoneAiLanguage,
        tone: ComposeTimezoneEtiquetteTone,
        placement: ComposeTimezonePlacement,
        verdict: ComposeTimezoneTimingVerdict,
        anchorSummary: String
    ) -> String {
        let isUrgent = (tone == .urgentEscalation)
        let isBrief = (tone == .executiveBrief)
        let isOpening = (placement == .prependOpening)
        let isWeekend = (verdict == .weekendCaution)

        switch language {
        case .ja:
            if isUrgent {
                return isOpening
                    ? "お疲れ様です。現地時間（\(anchorSummary)）の夜間・時間外のご連絡となり恐縮ですが、至急確認が必要なためご連絡いたしました。"
                    : "現地時間（\(anchorSummary)）の時間外に恐れ入りますが、緊急度が高いためお手数をおかけします。ご対応のほどよろしくお願いいたします。"
            }
            if isBrief {
                return isOpening
                    ? "お世話になっております。時差（現在 \(anchorSummary)）がございますので、翌営業日のご都合のよいタイミングでご確認いただければ幸いです。"
                    : "現地時間（\(anchorSummary)）を踏まえ、ご返信は翌営業日のご都合のよい際で問題ございません。"
            }
            return isOpening
                ? "いつも大変お世話になっております。貴地の現在時刻（\(anchorSummary)）\(isWeekend ? "・週末" : "")の時間外に失礼いたします。お時間のある際にご確認いただけますと幸いです。"
                : "なお、時差（\(anchorSummary)）の関係上、ご返信は翌営業日のご都合のよいタイミングで全く問題ございません。よろしくお願いいたします。"

        case .ko:
            if isUrgent {
                return isOpening
                    ? "안녕하세요. 현지 시각(\(anchorSummary)) 기준 업무 시간 외 연락드려 송구합니다만, 긴급 확인이 필요하여 먼저 말씀드립니다."
                    : "현지 시각(\(anchorSummary)) 기준 늦은 시간 연락드려 죄송합니다. 긴급 사안인 점 양해 부탁드립니다."
            }
            if isBrief {
                return isOpening
                    ? "안녕하세요. 시차(\(anchorSummary))를 고려하여 다음 영업일 편하신 시간에 확인해 주시면 감사하겠습니다."
                    : "시차(\(anchorSummary))가 있으므로 업무 시간에 맞추어 편히 회신 주시면 됩니다."
            }
            return isOpening
                ? "안녕하세요, 평안한 하루 보내고 계신가요. 현지 시각(\(anchorSummary))\(isWeekend ? " 주말" : "") 업무 외 시간에 연락드려 죄송합니다. 편하신 시간에 천천히 확인 부탁드립니다."
                : "현지 시각(\(anchorSummary))을 고려해 급히 회신하지 않으셔도 되며, 다음 영업일 편하신 때에 답변 부탁드립니다."

        case .de:
            if isUrgent {
                return isOpening
                    ? "Guten Tag, bitte entschuldigen Sie die Nachricht außerhalb Ihrer Geschäftszeiten (\(anchorSummary)) – aufgrund der Dringlichkeit sende ich Ihnen dies vorab."
                    : "Vielen Dank für Ihr Verständnis trotz der späten Ortszeit (\(anchorSummary)); eine kurze Rückmeldung bei nächster Gelegenheit wäre sehr hilfreich."
            }
            if isBrief {
                return isOpening
                    ? "Hinweis zur Zeitzone (\(anchorSummary)): Eine Antwort am nächsten Arbeitstag genügt vollkommen."
                    : "Mit Blick auf die Ortszeit (\(anchorSummary)) ist keine sofortige Rückmeldung erforderlich."
            }
            return isOpening
                ? "Guten Tag, ich hoffe, Sie hatten eine angenehme Woche. Bitte beachten Sie angesichts der Ortszeit (\(anchorSummary))\(isWeekend ? " am Wochenende" : ""), dass Sie ganz entspannt zu Ihren regulären Geschäftszeiten antworten können."
                : "Angesichts der aktuellen Ortszeit (\(anchorSummary)) besteht keinerlei Eile – melden Sie sich gerne am nächsten Werktag."

        case .fr:
            if isUrgent {
                return isOpening
                    ? "Bonjour, veuillez m'excuser de vous écrire en dehors de vos horaires habituels (\(anchorSummary)), mais ce sujet requiert votre attention prioritaire."
                    : "Merci par avance pour votre compréhension malgré l'heure locale (\(anchorSummary)), compte tenu de l'urgence de ce point."
            }
            if isBrief {
                return isOpening
                    ? "Compte tenu du décalage horaire (\(anchorSummary)), merci de répondre uniquement lors de votre prochaine journée ouvrée."
                    : "Au vu de l'heure locale (\(anchorSummary)), aucune réponse immédiate n'est attendue."
            }
            return isOpening
                ? "Bonjour, j'espère que vous passez un agréable moment. En tenant compte de l'heure locale (\(anchorSummary))\(isWeekend ? " en ce week-end" : ""), n'hésitez pas à me répondre uniquement lorsque vous serez disponible."
                : "Avec le décalage horaire (\(anchorSummary)), il n'y a aucune urgence à répondre avant votre reprise de poste."

        case .es:
            if isUrgent {
                return isOpening
                    ? "Hola, disculpa el contacto fuera de tu horario laboral (\(anchorSummary)), pero este asunto requiere atención prioritaria."
                    : "Agradezco mucho tu comprensión por escribir fuera de horario (\(anchorSummary)) dada la urgencia del tema."
            }
            if isBrief {
                return isOpening
                    ? "Nota de zona horaria (\(anchorSummary)): puedes responder en tu próximo horario laboral sin problema."
                    : "Considerando tu hora local (\(anchorSummary)), no hace falta respuesta inmediata."
            }
            return isOpening
                ? "Hola, espero que estés teniendo una excelente semana. Teniendo en cuenta tu hora local (\(anchorSummary))\(isWeekend ? " durante el fin de semana" : ""), responde con total tranquilidad cuando estés en tu jornada laboral."
                : "Dada la diferencia horaria (\(anchorSummary)), no hay prisa por responder hasta tu próximo día hábil."

        case .zhHans:
            if isUrgent {
                return isOpening
                    ? "您好，抱歉在当地非工作时段（\(anchorSummary)）打扰，因事项较为紧急，先行同步供您优先阅知。"
                    : "再次抱歉于当地时间（\(anchorSummary)）休息时段发出此信，烦请您在方便时优先留意，感谢理解。"
            }
            if isBrief {
                return isOpening
                    ? "【跨时区说明 · \(anchorSummary)】请您在当地工作日方便时回复即可，无需即时响应。"
                    : "注：考虑到目前当地时间（\(anchorSummary)），本邮件无需急复，顺祝工作顺利。"
            }
            return isOpening
                ? "您好，考虑到您当地目前时间（\(anchorSummary)）\(isWeekend ? "正值周末" : "")，特意说明本邮件无需立即回复，待您工作日上线后从容处理即可。"
                : "考虑到跨时区作息差异（\(anchorSummary)），请完全无需在休息时间回复，待下个工作日方便时再沟通即可。"

        case .en, .auto:
            if isUrgent {
                return isOpening
                    ? "Apologies for reaching out outside your local business hours (\(anchorSummary))—sharing this now due to its time-sensitive priority."
                    : "Thank you for understanding the off-hours reach-out (\(anchorSummary)) given the urgent timeline."
            }
            if isBrief {
                return isOpening
                    ? "Quick timezone note (\(anchorSummary)): please reply whenever you're back during your normal workday."
                    : "Mindful of your local time (\(anchorSummary))—no immediate response needed until your next workday."
            }
            return isOpening
                ? "Hope you're having a great week. Since it's currently \(anchorSummary)\(isWeekend ? " over the weekend" : "") where you are, there's zero rush to reply until your next workday."
                : "Since it's currently \(anchorSummary) on your end, please feel no pressure to respond until you're back in business hours."
        }
    }

    private static func regionalEtiquette(
        for timeZoneId: String,
        lang: ComposeTimezoneAiLanguage
    ) -> (window: String, en: String, zh: String) {
        switch timeZoneId {
        case "Asia/Tokyo":
            return (
                "09:00–18:00 JST",
                "Japan etiquette values explicit Cushion Words (クッション言葉) and avoiding late-night or weekend reply pressure.",
                "日本商务重视「缓冲敬语（クッション言葉）」，深夜或周末发信务必明确注明「无需休息时间回复」。"
            )
        case "Asia/Seoul":
            return (
                "09:00–18:00 KST",
                "Korea etiquette favors clear honorific openings and avoiding unannounced evening or weekend follow-ups.",
                "韩国职场注重敬语开场与明确的主题摘要，非紧急事项应避开晚间及周末时段催促。"
            )
        case "Europe/Berlin", "Europe/Zurich", "Europe/Vienna":
            return (
                "08:30–17:30 CET",
                "DACH business culture respects strict Feierabend boundaries after 18:00; keep tone structured and concise.",
                "德语区严守下班边界（Feierabend），结构化简明表达并注明「下个工作日回复即可」最受认可。"
            )
        case "Europe/Paris":
            return (
                "09:00–18:00 CET",
                "French norms value a courteous greeting and respect the right to disconnect (droit à la déconnexion) off-hours.",
                "法国职场重视礼貌寒暄开场，并有明确的离线权文化，非工作时段需避免施加即时回复压力。"
            )
        case "Europe/Madrid":
            return (
                "09:00–18:30 CET",
                "Spanish business tone is warm and relational; start with a friendly greeting and respect mid-afternoon breaks.",
                "西班牙商务沟通偏重亲和礼貌，建议先暖场致意，并留意午后 14:00–16:00 常见休整时段。"
            )
        case "Europe/London":
            return (
                "09:00–17:30 GMT/BST",
                "UK phrasing favors understated courtesy ('whenever convenient', 'no rush at all') rather than hard deadlines.",
                "英国职场偏好克制委婉的表达（如「方便时再处理」「完全不急」），避免生硬的即时催办语气。"
            )
        case "America/Los_Angeles", "America/New_York", "America/Chicago", "America/Denver", "America/Toronto":
            return (
                "09:00–17:30 Local",
                "North American teams appreciate crisp executive framing paired with a light 'reply when you're online' note.",
                "北美团队偏爱直奔主题的高管式表达，搭配一句轻松的「上线后再回复」即可兼顾边界。"
            )
        case "Asia/Shanghai", "Asia/Hong_Kong", "Asia/Taipei", "Asia/Singapore":
            return (
                "09:30–18:30 Local",
                "APAC teams appreciate clarifying FYI vs. action-needed and respecting lunch (12:00–13:30) and late evening rest.",
                "亚太华语/新加坡区域建议明确标注「供阅知」或「需反馈」，并避开午休（12:00–13:30）与深夜打扰。"
            )
        default:
            let fallbackWindow = lang == .en ? "09:00–18:00 Local" : "09:00–18:00 当地时间"
            return (
                fallbackWindow,
                "Respect local 09:00–18:00 business hours and state clearly when no immediate off-hours reply is expected.",
                "遵循当地 09:00–18:00 工作时段惯例，非工作时间发送时明确告知无需立即回复。"
            )
        }
    }

    private static func nextMorningOpeningDate(
        for entries: [RecipientTimezoneEntry],
        after referenceDate: Date
    ) -> Date? {
        guard let primary = entries.first else { return nil }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = primary.timeZone

        for dayOffset in 0...4 {
            guard let day = cal.date(byAdding: .day, value: dayOffset, to: referenceDate) else { continue }
            var comps = cal.dateComponents([.year, .month, .day, .weekday], from: day)
            let weekday = comps.weekday ?? 2
            if weekday == 1 || weekday == 7 { continue }
            comps.hour = 9
            comps.minute = 0
            comps.second = 0
            if let candidate = cal.date(from: comps), candidate.timeIntervalSince(referenceDate) >= 1800 {
                return candidate
            }
        }
        return nil
    }

    private static func bestCoverageSlot(
        for entries: [RecipientTimezoneEntry],
        from start: Date,
        to end: Date
    ) -> (date: Date, workingCount: Int)? {
        var bestDate: Date?
        var bestCount = -1
        var cursor = start
        let step: TimeInterval = 1800
        while cursor <= end {
            let count = entries.filter {
                RecipientTimezoneEngine.courtesyStatus(at: cursor, in: $0.timeZone).status == .workingHours
            }.count
            if count > bestCount {
                bestCount = count
                bestDate = cursor
            }
            cursor = cursor.addingTimeInterval(step)
        }
        guard let bestDate else { return nil }
        return (bestDate, bestCount)
    }

    private static func ceilToHalfHour(_ date: Date) -> Date {
        let step: TimeInterval = 1800
        return Date(timeIntervalSince1970: ceil(date.timeIntervalSince1970 / step) * step)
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
