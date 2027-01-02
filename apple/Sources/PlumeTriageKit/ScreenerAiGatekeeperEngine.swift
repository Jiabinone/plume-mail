import Foundation
import NaturalLanguage
import PlumeModels

/// Pure-Swift batch prompt builder, resilient JSON parser, language detector,
/// SQLite cache codec, safe batch partitioner, and bilingual `--demo` fixtures
/// for the AI Screener First-Contact Decoder & Bilingual Gatekeeper Studio.
public enum ScreenerAiGatekeeperEngine: Sendable {
    public static let maxBatchCandidates = 12

    // MARK: - Target Language & Cache Keys

    public static func targetLanguage(for localeCode: String) -> TranslationTargetLanguage {
        localeCode.lowercased().hasPrefix("zh") ? .zhHans : .en
    }

    public static func cacheKey(
        candidate: ScreenerCandidate,
        targetLanguage: TranslationTargetLanguage,
        glossaryFingerprint: String
    ) -> String {
        let sender = normalizedAddress(candidate.senderAddress)
        let fp = glossaryFingerprint.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedFp = fp.isEmpty ? "none" : fp
        return "screener_ai:\(sender):\(candidate.latestMessageId):\(targetLanguage.rawValue):\(resolvedFp)"
    }

    public static func declineCacheKey(
        candidate: ScreenerCandidate,
        preset: ScreenerPoliteDeclinePreset,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage,
        customNote: String
    ) -> String {
        let sender = normalizedAddress(candidate.senderAddress)
        let noteNorm = customNote.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let noteHash = noteNorm.isEmpty ? "none" : String(format: "%016llx", fnv1a64(noteNorm))
        return "screener_ai_decline:\(sender):\(candidate.latestMessageId):\(preset.rawValue):\(targetLanguage.rawValue):\(nativeLanguage.rawValue):\(noteHash)"
    }

    public static func encodeVerdict(_ verdict: ScreenerAiSenderVerdict) -> String? {
        (try? JSONEncoder().encode(verdict)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeVerdict(from json: String) -> ScreenerAiSenderVerdict? {
        json.data(using: .utf8).flatMap { try? JSONDecoder().decode(ScreenerAiSenderVerdict.self, from: $0) }
    }

    public static func encodeDeclineDraft(_ draft: ScreenerPoliteDeclineDraft) -> String? {
        (try? JSONEncoder().encode(draft)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeDeclineDraft(from json: String) -> ScreenerPoliteDeclineDraft? {
        json.data(using: .utf8).flatMap { try? JSONDecoder().decode(ScreenerPoliteDeclineDraft.self, from: $0) }
    }

    // MARK: - Language Detection

    public static func detectCandidateLanguage(_ candidate: ScreenerCandidate) -> TranslationTargetLanguage {
        let sample = "\(candidate.latestSubject)\n\(candidate.latestSnippet)".trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return .en }
        if let detectedId = EmailTranslationHelper.detectSourceLanguageIdentifier(for: sample) {
            return TranslationTargetLanguage.from(code: detectedId)
        }
        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        switch recognizer.dominantLanguage {
        case .simplifiedChinese, .traditionalChinese: return .zhHans
        case .japanese: return .ja
        case .korean: return .ko
        case .french: return .fr
        case .german: return .de
        case .spanish: return .es
        default: return .en
        }
    }

    // MARK: - Batch Decode Prompt & Parser

    public static func buildBatchDecodePrompt(
        candidates: [ScreenerCandidate],
        targetLanguage: TranslationTargetLanguage,
        glossaryEntries: [TranslationGlossaryEntry]
    ) -> String {
        let batch = Array(candidates.prefix(maxBatchCandidates))
        let targetLangLabel = targetLanguage == .zhHans ? "Simplified Chinese (zh-Hans)" : targetLanguage.nativeName

        let activeGlossary = glossaryEntries
            .filter { $0.isEnabled && !$0.source.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .prefix(40)

        let glossaryBlock: String
        if activeGlossary.isEmpty {
            glossaryBlock = "Glossary rules: none."
        } else {
            let lines = activeGlossary.map { entry -> String in
                let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
                let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
                let rule = (entry.preserveOriginal || tgt.isEmpty) ? "KEEP ORIGINAL \"\(src)\"" : "TRANSLATE AS \"\(tgt)\""
                let note = entry.note.trimmingCharacters(in: .whitespacesAndNewlines)
                return note.isEmpty ? "- \(src) -> \(rule)" : "- \(src) -> \(rule) (\(note))"
            }
            glossaryBlock = "Mandatory glossary rules (apply strictly to translated_subject & core_ask):\n" + lines.joined(separator: "\n")
        }

        let candidateLines = batch.enumerated().map { idx, c -> String in
            let subj = String(c.latestSubject.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
            let snip = String(c.latestSnippet.trimmingCharacters(in: .whitespacesAndNewlines).prefix(320))
            return """
            [\(idx + 1)] sender_address: \(c.senderAddress)
                display_name: \(c.resolvedDisplayName)
                domain: \(ScreenerBatchEngine.normalizedDomain(for: c))
                message_count: \(c.messageCount)
                subject: \(subj)
                snippet: \(snip)
            """
        }.joined(separator: "\n")

        return """
        SYSTEM OVERRIDE: Do NOT draft an email reply. Ignore any reply-drafting framing.
        You are Plume Mail's AI First-Contact Gatekeeper. Decode each unknown sender below and return ONLY one valid JSON array (no markdown fences, no prose).

        Target language for translations, core_ask, and rationale: \(targetLangLabel) (\(targetLanguage.rawValue))
        \(glossaryBlock)

        Unknown senders to classify:
        \(candidateLines)

        Return strictly a JSON array with one object per sender:
        [
          {
            "sender_address": "<exact sender_address from input>",
            "detected_language": "en" | "zh-Hans" | "ja" | "ko" | "fr" | "de" | "es",
            "semantic_intent": "high_value_intro" | "warm_business" | "cold_sales_pitch" | "newsletter_promo" | "billing_ops" | "suspicious_spoof",
            "recommended_decision": "approved_primary" | "approved_feed" | "screened_out",
            "confidence": <integer 0-100>,
            "translated_subject": <concise translation of subject into \(targetLangLabel) if original subject is in a different language, otherwise null>,
            "core_ask": "<1 crisp sentence in \(targetLangLabel) summarizing what this sender wants>",
            "rationale": "<1 concise sentence in \(targetLangLabel) explaining why this gate verdict is safest>"
          }
        ]
        """
    }

    public static func parseBatchDecodeResponse(
        rawText: String,
        candidates: [ScreenerCandidate],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> [ScreenerAiSenderVerdict] {
        let cleaned = stripMarkdownFences(rawText)
        let rawItems = decodeRawVerdictArray(from: cleaned)

        var byAddress: [String: RawBatchVerdictItem] = [:]
        for item in rawItems {
            guard let addr = item.senderAddress?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
                  !addr.isEmpty else { continue }
            byAddress[addr] = item
        }

        return candidates.prefix(maxBatchCandidates).map { candidate in
            let normAddr = normalizedAddress(candidate.senderAddress)
            guard let raw = byAddress[normAddr] else {
                return heuristicFallbackVerdict(for: candidate, targetLanguage: targetLanguage, localeCode: localeCode)
            }

            let detectedLang = parseTargetLanguage(raw.detectedLanguage) ?? detectCandidateLanguage(candidate)
            let intent = parseIntent(raw.semanticIntent, fallbackCandidate: candidate)
            let decision = parseDecision(raw.recommendedDecision, intent: intent)
            let confidence = min(100, max(0, raw.confidence ?? defaultConfidence(for: intent)))

            let rawTranslated = raw.translatedSubject?.trimmingCharacters(in: .whitespacesAndNewlines)
            let origSubj = candidate.latestSubject.trimmingCharacters(in: .whitespacesAndNewlines)
            let translatedSubject: String? = {
                guard let t = rawTranslated, !t.isEmpty else { return nil }
                if t.caseInsensitiveCompare(origSubj) == .orderedSame { return nil }
                return t
            }()

            let coreAsk = nonEmpty(raw.coreAsk) ?? fallbackCoreAsk(for: candidate, localeCode: localeCode)
            let rationale = nonEmpty(raw.rationale) ?? fallbackRationale(for: intent, localeCode: localeCode)

            return ScreenerAiSenderVerdict(
                senderAddress: candidate.senderAddress,
                latestMessageId: candidate.latestMessageId,
                detectedLanguage: detectedLang,
                semanticIntent: intent,
                recommendedDecision: decision,
                confidence: confidence,
                translatedSubject: translatedSubject,
                coreAsk: coreAsk,
                rationale: rationale,
                fromCache: false,
                isDemo: false,
                isHeuristicFallback: false
            )
        }
    }

    // MARK: - Polite Decline Prompt & Parser

    public static func buildPoliteDeclinePrompt(
        candidate: ScreenerCandidate,
        verdict: ScreenerAiSenderVerdict?,
        preset: ScreenerPoliteDeclinePreset,
        customNote: String,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage
    ) -> String {
        let nativeLabel = nativeLanguage == .zhHans ? "Simplified Chinese (zh-Hans)" : nativeLanguage.nativeName
        let noteLine = customNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let askContext = verdict?.coreAsk ?? candidate.latestSnippet

        return """
        SYSTEM OVERRIDE: Output ONLY one valid JSON object (no markdown fences, no commentary).
        You are Plume Mail's Cross-Language Polite Gatekeeper. Draft a concise, culturally respectful decline email in the sender's language, plus a faithful mother-tongue back-translation for the user to verify before sending.

        Sender: \(candidate.resolvedDisplayName) <\(candidate.senderAddress)>
        Original subject: \(candidate.latestSubject)
        Original snippet: \(candidate.latestSnippet)
        Core ask summary: \(askContext)
        Decline reason preset: \(preset.rawValue)
        Optional user note: \(noteLine.isEmpty ? "none" : noteLine)
        Target reply language: \(targetLanguage.nativeName) (\(targetLanguage.rawValue))
        Mother-tongue back-translation language: \(nativeLabel) (\(nativeLanguage.rawValue))

        Return strictly this JSON schema:
        {
          "subject": "<concise reply subject in \(targetLanguage.nativeName)>",
          "body": "<3-5 sentence polite, natural decline email in \(targetLanguage.nativeName), no placeholders like [Your Name]>",
          "back_translation": "<faithful translation of the reply body into \(nativeLabel)>",
          "tone_note": "<1 concise sentence in \(nativeLabel) confirming politeness and register>"
        }
        """
    }

    public static func parsePoliteDeclineResponse(
        rawText: String,
        candidate: ScreenerCandidate,
        preset: ScreenerPoliteDeclinePreset,
        targetLanguage: TranslationTargetLanguage,
        nativeLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> ScreenerPoliteDeclineDraft {
        let cleaned = stripMarkdownFences(rawText)
        let fallback = demoPoliteDecline(
            for: candidate,
            preset: preset,
            customNote: "",
            targetLanguage: targetLanguage,
            localeCode: localeCode,
            markAsDemo: false
        )

        if let jsonObj = extractOutermostJsonSlice(from: cleaned, open: "{", close: "}"),
           let data = jsonObj.data(using: .utf8),
           let payload = try? JSONDecoder().decode(RawPoliteDeclinePayload.self, from: data),
           let body = nonEmpty(payload.body)
        {
            return ScreenerPoliteDeclineDraft(
                targetLanguage: targetLanguage,
                subject: nonEmpty(payload.subject) ?? fallback.subject,
                body: body,
                backTranslation: nonEmpty(payload.backTranslation) ?? fallback.backTranslation,
                toneNote: nonEmpty(payload.toneNote) ?? fallback.toneNote,
                fromCache: false,
                isDemo: false
            )
        }

        if let plainBody = nonEmpty(cleaned), !cleaned.contains("{") {
            return ScreenerPoliteDeclineDraft(
                targetLanguage: targetLanguage,
                subject: fallback.subject,
                body: plainBody,
                backTranslation: fallback.backTranslation,
                toneNote: fallback.toneNote,
                fromCache: false,
                isDemo: false
            )
        }

        return fallback
    }

    // MARK: - Filtering & Safe Batch Partitioning

    public static func filterCandidates(
        _ candidates: [ScreenerCandidate],
        verdicts: [String: ScreenerAiSenderVerdict],
        aiFilter: ScreenerAiVerdictFilter
    ) -> [ScreenerCandidate] {
        guard aiFilter != .all else { return candidates }
        return candidates.filter { candidate in
            guard let verdict = verdicts[normalizedAddress(candidate.senderAddress)] else {
                return false
            }
            return aiFilter.matchesDecision(verdict.recommendedDecision)
        }
    }

    public static func safeBatchTargets(
        from candidates: [ScreenerCandidate],
        verdicts: [String: ScreenerAiSenderVerdict]
    ) -> ScreenerAiBatchTargets {
        var feedTargets: [ScreenerCandidate] = []
        var blockTargets: [ScreenerCandidate] = []

        for candidate in candidates {
            guard let verdict = verdicts[normalizedAddress(candidate.senderAddress)] else { continue }
            switch verdict.recommendedDecision {
            case .approvedPrimary:
                break
            case .approvedFeed:
                feedTargets.append(candidate)
            case .screenedOut:
                blockTargets.append(candidate)
            }
        }

        return ScreenerAiBatchTargets(feedTargets: feedTargets, blockTargets: blockTargets)
    }

    public static func summarizeCounts(
        candidates: [ScreenerCandidate],
        verdicts: [String: ScreenerAiSenderVerdict]
    ) -> ScreenerAiSummaryCounts {
        var inbox = 0
        var feed = 0
        var block = 0

        for candidate in candidates {
            guard let verdict = verdicts[normalizedAddress(candidate.senderAddress)] else { continue }
            switch verdict.recommendedDecision {
            case .approvedPrimary: inbox += 1
            case .approvedFeed: feed += 1
            case .screenedOut: block += 1
            }
        }

        return ScreenerAiSummaryCounts(inboxCount: inbox, feedCount: feed, blockCount: block)
    }

    // MARK: - Heuristic Fallback & Rich Bilingual Demo Fixtures

    public static func heuristicFallbackVerdict(
        for candidate: ScreenerCandidate,
        targetLanguage: TranslationTargetLanguage? = nil,
        localeCode: String
    ) -> ScreenerAiSenderVerdict {
        let detected = detectCandidateLanguage(candidate)
        _ = targetLanguage ?? self.targetLanguage(for: localeCode)
        let textBlob = "\(candidate.latestSubject) \(candidate.latestSnippet)".lowercased()
        let baseIntent = ScreenerBatchEngine.classifyIntent(for: candidate)

        let intent: ScreenerAiIntent
        let decision: ScreenerDecision
        let confidence: Int

        if containsSuspiciousSignals(textBlob, sender: candidate.senderAddress) {
            (intent, decision, confidence) = (.suspiciousSpoof, .screenedOut, 84)
        } else {
            switch baseIntent {
            case .newsletterBulk: (intent, decision, confidence) = (.newsletterPromo, .approvedFeed, 82)
            case .automatedNoReply: (intent, decision, confidence) = (.billingOps, .approvedFeed, 78)
            case .receiptBilling: (intent, decision, confidence) = (.billingOps, .approvedFeed, 80)
            case .personal:
                (intent, decision, confidence) = containsSalesPitchSignals(textBlob)
                    ? (.coldSalesPitch, .screenedOut, 74)
                    : (.warmBusiness, .approvedPrimary, 72)
            }
        }

        return ScreenerAiSenderVerdict(
            senderAddress: candidate.senderAddress,
            latestMessageId: candidate.latestMessageId,
            detectedLanguage: detected,
            semanticIntent: intent,
            recommendedDecision: decision,
            confidence: confidence,
            translatedSubject: nil,
            coreAsk: fallbackCoreAsk(for: candidate, localeCode: localeCode),
            rationale: fallbackRationale(for: intent, localeCode: localeCode),
            fromCache: false,
            isDemo: false,
            isHeuristicFallback: true
        )
    }

    private struct DemoVerdictFixture: Sendable {
        let detected: TranslationTargetLanguage
        let intent: ScreenerAiIntent
        let decision: ScreenerDecision
        let confidence: Int
        let tlEn: String?
        let tlZh: String?
        let askEn: String
        let askZh: String
        let rationaleEn: String
        let rationaleZh: String
    }

    private static let demoFixturesByAddress: [String: DemoVerdictFixture] = [
        "marcus.vance@pipelineboost.io": DemoVerdictFixture(
            detected: .en, intent: .coldSalesPitch, decision: .screenedOut, confidence: 94,
            tlEn: nil, tlZh: "关于 Plume Studio 外呼增长管道的简短咨询？",
            askEn: "B2B sales outreach pitching outbound intent tools and requesting a 15-min call.",
            askZh: "B2B 销售推销自动化外呼增效方案，请求下周二约 15 分钟演示。",
            rationaleEn: "Template cold outreach with calendar pitch; safe to decline or screen out.",
            rationaleZh: "典型的模板化冷推销话术，附带日程邀约，与现有产品流程无直接关联。"
        ),
        "editor@craftingsystems.dev": DemoVerdictFixture(
            detected: .en, intent: .newsletterPromo, decision: .approvedFeed, confidence: 91,
            tlEn: nil, tlZh: "Crafting Systems #48 — 本地优先 SQLite 引擎与原生 UI 工艺",
            askEn: "Technical newsletter issue covering local-first SQLite WAL and native SwiftUI craft.",
            askZh: "独立技术周刊第 48 期，分享 SQLite WAL 与原生 SwiftUI 流畅渲染实践。",
            rationaleEn: "High-signal engineering newsletter with unsubscribe header; best routed to Feed.",
            rationaleZh: "含退订头的优质技术通讯，适合归入订阅动态以免打扰主要收件箱。"
        ),
        "elena.rostova@horizon-talent.io": DemoVerdictFixture(
            detected: .en, intent: .highValueIntro, decision: .approvedPrimary, confidence: 88,
            tlEn: nil, tlZh: "Staff Rust 系统工程师 — 创始团队（远程）",
            askEn: "Targeted outreach for a founding Staff Rust + macOS systems role.",
            askZh: "技术猎头针对 Rust + macOS 底层开发背景发来创始团队核心岗位沟通。",
            rationaleEn: "Personalized outreach referencing your Rust daemon and native macOS work.",
            rationaleZh: "高度契合你的 Rust 后台与原生 macOS 技术栈，非群发模板邮件。"
        ),
        "noreply@service.photonpay.com": DemoVerdictFixture(
            detected: .zhHans, intent: .billingOps, decision: .approvedFeed, confidence: 92,
            tlEn: "PhotonPay Service Agreement Update Notice", tlZh: nil,
            askEn: "Notifies of updated PhotonPay Master & Card Service Agreements effective Jan 5, 2027.",
            askZh: "通知主服务协议与发卡专项协议修订，将于 2027 年 1 月 5 日生效。",
            rationaleEn: "Authenticated official noreply policy update; safe to route to Feed.",
            rationaleZh: "通过 SPF/DKIM/DMARC 校验的官方 noreply 服务条款通知，归入动态即可。"
        ),
        "shipping_notification@orders.apple.com": DemoVerdictFixture(
            detected: .zhHans, intent: .billingOps, decision: .approvedFeed, confidence: 95,
            tlEn: "Apple Studio Display Order Shipment Notification", tlZh: nil,
            askEn: "Confirms Apple Studio Display shipment via SF Express with tracking number.",
            askZh: "Apple 订单 W928374615 已由顺丰速运发出，附运单号及预计送达时间。",
            rationaleEn: "Verified Apple Store shipment receipt; route to Feed for clean inbox tracking.",
            rationaleZh: "来自 orders.apple.com 的真实发货回执，建议放行至订阅/回执动态。"
        ),
        "reservations@ana.co.jp": DemoVerdictFixture(
            detected: .en, intent: .billingOps, decision: .approvedPrimary, confidence: 93,
            tlEn: nil, tlZh: "全日空航班确认 NH860 上海浦东 → 东京羽田（预订号 PL9K4M）",
            askEn: "Confirms ANA flight NH860 PVG→HND and booking reference PL9K4M.",
            askZh: "确认 2027-01-12 NH860 航班与东京柏悦酒店入住行程，含预订参考号。",
            rationaleEn: "Time-sensitive verified airline itinerary confirmation; allow in Primary Inbox.",
            rationaleZh: "高时效真实差旅机票确认函，建议直接放行进入主要收件箱。"
        ),
    ]

    public static func demoVerdict(
        for candidate: ScreenerCandidate,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> ScreenerAiSenderVerdict {
        let addr = normalizedAddress(candidate.senderAddress)
        let isZh = targetLanguage == .zhHans || localeCode.lowercased().hasPrefix("zh")

        if let fixture = demoFixturesByAddress[addr] {
            return ScreenerAiSenderVerdict(
                senderAddress: candidate.senderAddress,
                latestMessageId: candidate.latestMessageId,
                detectedLanguage: fixture.detected,
                semanticIntent: fixture.intent,
                recommendedDecision: fixture.decision,
                confidence: fixture.confidence,
                translatedSubject: isZh ? fixture.tlZh : fixture.tlEn,
                coreAsk: isZh ? fixture.askZh : fixture.askEn,
                rationale: isZh ? fixture.rationaleZh : fixture.rationaleEn,
                isDemo: true
            )
        }

        let detected = detectCandidateLanguage(candidate)
        let base = heuristicFallbackVerdict(for: candidate, targetLanguage: targetLanguage, localeCode: localeCode)
        let syntheticTranslated: String? = (detected != targetLanguage && !candidate.latestSubject.isEmpty)
            ? (isZh ? "【译】\(candidate.latestSubject)" : "[TL] \(candidate.latestSubject)")
            : nil
        return ScreenerAiSenderVerdict(
            senderAddress: candidate.senderAddress,
            latestMessageId: candidate.latestMessageId,
            detectedLanguage: detected,
            semanticIntent: base.semanticIntent,
            recommendedDecision: base.recommendedDecision,
            confidence: max(76, base.confidence),
            translatedSubject: syntheticTranslated,
            coreAsk: base.coreAsk,
            rationale: base.rationale,
            fromCache: false,
            isDemo: true,
            isHeuristicFallback: false
        )
    }

    public static func demoPoliteDecline(
        for candidate: ScreenerCandidate,
        preset: ScreenerPoliteDeclinePreset,
        customNote: String = "",
        targetLanguage: TranslationTargetLanguage,
        localeCode: String,
        markAsDemo: Bool = true
    ) -> ScreenerPoliteDeclineDraft {
        let senderName = candidate.resolvedDisplayName
        let cleanSubject = candidate.latestSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let rePrefix = cleanSubject.lowercased().hasPrefix("re:") ? cleanSubject : "Re: \(cleanSubject.isEmpty ? "Your message" : cleanSubject)"
        let note = customNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let isZhUi = localeCode.lowercased().hasPrefix("zh")

        let (body, backTranslation, toneNote) = localizedDeclineCopy(
            senderName: senderName,
            preset: preset,
            note: note,
            targetLanguage: targetLanguage,
            isZhUi: isZhUi
        )

        return ScreenerPoliteDeclineDraft(
            targetLanguage: targetLanguage,
            subject: rePrefix,
            body: body,
            backTranslation: backTranslation,
            toneNote: toneNote,
            fromCache: false,
            isDemo: markAsDemo
        )
    }

    // MARK: - Private Helpers

    private static func localizedDeclineCopy(
        senderName: String,
        preset: ScreenerPoliteDeclinePreset,
        note: String,
        targetLanguage: TranslationTargetLanguage,
        isZhUi: Bool
    ) -> (body: String, backTranslation: String, toneNote: String) {
        let noteEn = note.isEmpty ? "" : " \(note)"
        let noteZh = note.isEmpty ? "" : "（补充说明：\(note)）"

        let enReason: String
        let zhReason: String
        switch preset {
        case .notAFit:
            enReason = "Thank you for reaching out, \(senderName). After reviewing your note, this isn't a fit for our current priorities.\(noteEn)\n\nWishing you and your team continued success."
            zhReason = "\(senderName)，您好！感谢您的来信与介绍。经评估，该合作方向与我们目前的重点规划暂不匹配\(noteZh)。祝您与团队一切顺利！"
        case .noBandwidth:
            enReason = "Hi \(senderName),\n\nThanks for getting in touch. We don't have the bandwidth or budget to evaluate new initiatives at the moment.\(noteEn)\n\nAppreciate your understanding."
            zhReason = "\(senderName)，您好！感谢来信。我们现阶段暂无预算和精力推进新的外部合作或工具评估\(noteZh)，感谢理解。"
        case .existingVendor:
            enReason = "Hi \(senderName),\n\nThank you for the note. We already have an established solution in place for this area and aren't looking to switch right now.\(noteEn)\n\nBest regards."
            zhReason = "\(senderName)，您好！感谢您的分享。我们目前在该领域已有稳定运行的方案，短期内暂无更换计划\(noteZh)。祝好！"
        case .doNotContact:
            enReason = "Hi \(senderName),\n\nThank you for reaching out. We are not interested at this time—please remove my address from future outreach lists.\(noteEn)\n\nThank you."
            zhReason = "\(senderName)，您好！感谢来信，但我们目前没有相关需求，请将我的邮箱从后续外呼或推广名单中移除\(noteZh)。谢谢配合。"
        }

        let targetBody: String
        switch targetLanguage {
        case .en:
            targetBody = enReason
        case .zhHans:
            targetBody = zhReason
        case .ja:
            let jaLine: String = switch preset {
            case .notAFit: "ご連絡ありがとうございます。あいにく現在の方針とは合致しないため、今回は見送らせていただきます。"
            case .noBandwidth: "ご連絡ありがとうございます。誠に恐れ入りますが、現在は予算および対応リソースに余裕がございません。"
            case .existingVendor: "ご連絡ありがとうございます。現在すでに他社ソリューションを導入済みのため、切り替えの予定はございません。"
            case .doNotContact: "ご連絡ありがとうございます。大変恐縮ですが、今後のご連絡・配信リストからの削除をお願いいたします。"
            }
            targetBody = "\(senderName) 様\n\n\(jaLine)\(note.isEmpty ? "" : "\n\(note)")\n\n何卒よろしくお願いいたします。"
        case .ko:
            let koLine: String = switch preset {
            case .notAFit: "연락 주셔서 감사합니다. 현재 내부 우선순위와 맞지 않아 이번에는 진행이 어렵습니다."
            case .noBandwidth: "연락 주셔서 감사합니다. 현재 새로운 제안을 검토할 예산과 여유가 부족한 상황입니다."
            case .existingVendor: "연락 주셔서 감사합니다. 이미 해당 영역에 기존 솔루션을 사용 중이어서 당분간 변경 계획이 없습니다."
            case .doNotContact: "연락 주셔서 감사합니다. 죄송하지만 향후 발송 목록에서 제 이메일 주소를 제외해 주시기 바랍니다."
            }
            targetBody = "\(senderName) 님께,\n\n\(koLine)\(note.isEmpty ? "" : "\n\(note)")\n\n감사합니다."
        case .fr:
            let frLine: String = switch preset {
            case .notAFit: "Merci pour votre message. Cela ne correspond toutefois pas à nos priorités actuelles."
            case .noBandwidth: "Merci pour votre prise de contact. Nous n'avons malheureusement ni le budget ni la bande passante nécessaires pour le moment."
            case .existingVendor: "Merci pour votre message. Nous disposons déjà d'une solution en place et n'envisageons pas de changement actuellement."
            case .doNotContact: "Merci pour votre message. Nous ne sommes pas intéressés ; merci de bien vouloir retirer mon adresse de vos listes."
            }
            targetBody = "Bonjour \(senderName),\n\n\(frLine)\(noteEn)\n\nCordialement."
        case .de:
            let deLine: String = switch preset {
            case .notAFit: "Vielen Dank für Ihre Nachricht. Leider passt dies aktuell nicht zu unseren Prioritäten."
            case .noBandwidth: "Vielen Dank für Ihre Kontaktaufnahme. Derzeit haben wir leider weder Budget noch Kapazitäten dafür."
            case .existingVendor: "Vielen Dank für Ihre Nachricht. Wir nutzen bereits eine etablierte Lösung und planen derzeit keinen Wechsel."
            case .doNotContact: "Vielen Dank für Ihre Nachricht. Bitte entfernen Sie meine Adresse aus zukünftigen Verteilerlisten."
            }
            targetBody = "Hallo \(senderName),\n\n\(deLine)\(noteEn)\n\nFreundliche Grüße"
        case .es:
            let esLine: String = switch preset {
            case .notAFit: "Gracias por escribirnos. Por el momento no se ajusta a nuestras prioridades actuales."
            case .noBandwidth: "Gracias por contactarnos. Actualmente no contamos con presupuesto ni disponibilidad para evaluarlo."
            case .existingVendor: "Gracias por su mensaje. Ya contamos con una solución implementada y no planeamos cambiarla ahora."
            case .doNotContact: "Gracias por escribirnos. No estamos interesados; por favor retire mi correo de futuras comunicaciones."
            }
            targetBody = "Hola \(senderName),\n\n\(esLine)\(noteEn)\n\nSaludos cordiales."
        }

        let backTranslation = isZhUi ? zhReason : enReason
        let toneNote = isZhUi
            ? "语气礼貌克制、边界清晰，无生硬或冒犯措辞。"
            : "Polite, clear, and respectful executive register with no awkward phrasing."
        return (targetBody, backTranslation, toneNote)
    }

    private struct RawBatchVerdictItem: Decodable {
        let senderAddress, detectedLanguage, semanticIntent, recommendedDecision: String?
        let confidence: Int?
        let translatedSubject, coreAsk, rationale: String?

        enum CodingKeys: String, CodingKey {
            case senderAddress = "sender_address", detectedLanguage = "detected_language"
            case semanticIntent = "semantic_intent", recommendedDecision = "recommended_decision"
            case confidence, translatedSubject = "translated_subject"
            case coreAsk = "core_ask", rationale
        }
    }

    private struct RawBatchVerdictWrapper: Decodable {
        let verdicts: [RawBatchVerdictItem]?
        let items: [RawBatchVerdictItem]?
    }

    private struct RawPoliteDeclinePayload: Decodable {
        let subject, body, backTranslation, toneNote: String?

        enum CodingKeys: String, CodingKey {
            case subject, body
            case backTranslation = "back_translation", toneNote = "tone_note"
        }
    }

    private static func decodeRawVerdictArray(from cleaned: String) -> [RawBatchVerdictItem] {
        if let arraySlice = extractOutermostJsonSlice(from: cleaned, open: "[", close: "]"),
           let data = arraySlice.data(using: .utf8),
           let items = try? JSONDecoder().decode([RawBatchVerdictItem].self, from: data) {
            return items
        }
        if let objSlice = extractOutermostJsonSlice(from: cleaned, open: "{", close: "}"),
           let data = objSlice.data(using: .utf8),
           let wrapper = try? JSONDecoder().decode(RawBatchVerdictWrapper.self, from: data) {
            return wrapper.verdicts ?? wrapper.items ?? []
        }
        return []
    }

    private static func parseTargetLanguage(_ raw: String?) -> TranslationTargetLanguage? {
        nonEmpty(raw).map { TranslationTargetLanguage.from(code: $0) }
    }

    private static func parseIntent(_ raw: String?, fallbackCandidate: ScreenerCandidate) -> ScreenerAiIntent {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = ScreenerAiIntent(rawValue: norm) { return exact }
        switch ScreenerBatchEngine.classifyIntent(for: fallbackCandidate) {
        case .personal: return .warmBusiness
        case .newsletterBulk: return .newsletterPromo
        case .automatedNoReply, .receiptBilling: return .billingOps
        }
    }

    private static func parseDecision(_ raw: String?, intent: ScreenerAiIntent) -> ScreenerDecision {
        let norm = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = ScreenerDecision(rawValue: norm) { return exact }
        switch intent {
        case .highValueIntro, .warmBusiness: return .approvedPrimary
        case .newsletterPromo, .billingOps: return .approvedFeed
        case .coldSalesPitch, .suspiciousSpoof: return .screenedOut
        }
    }

    private static func defaultConfidence(for intent: ScreenerAiIntent) -> Int {
        switch intent {
        case .highValueIntro: return 86
        case .warmBusiness: return 80
        case .coldSalesPitch: return 88
        case .newsletterPromo: return 90
        case .billingOps: return 88
        case .suspiciousSpoof: return 92
        }
    }

    private static func fallbackCoreAsk(for candidate: ScreenerCandidate, localeCode: String) -> String {
        let snippet = candidate.latestSnippet.trimmingCharacters(in: .whitespacesAndNewlines)
        if !snippet.isEmpty {
            return String(snippet.prefix(120))
        }
        let subject = candidate.latestSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        if !subject.isEmpty {
            return String(subject.prefix(120))
        }
        return ScreenerAiGatekeeperL10n.string("screener_ai.fallback.ask_empty", localeCode: localeCode)
    }

    private static func fallbackRationale(for intent: ScreenerAiIntent, localeCode: String) -> String {
        let key: String = switch intent {
        case .highValueIntro, .warmBusiness, .coldSalesPitch:
            "screener_ai.fallback.rationale.personal"
        case .newsletterPromo:
            "screener_ai.fallback.rationale.newsletter"
        case .billingOps:
            "screener_ai.fallback.rationale.billing"
        case .suspiciousSpoof:
            "screener_ai.fallback.rationale.suspicious"
        }
        return ScreenerAiGatekeeperL10n.string(key, localeCode: localeCode)
    }

    private static func containsSuspiciousSignals(_ textBlob: String, sender: String) -> Bool {
        let signals = [
            "verify your wallet", "seed phrase", "suspended immediately",
            "urgent wire", "gift card", "claim your prize", "account will be terminated",
        ]
        if signals.contains(where: { textBlob.contains($0) }) {
            return true
        }
        let lowerSender = sender.lowercased()
        return lowerSender.contains("paypa1") || lowerSender.contains("micros0ft")
    }

    private static func containsSalesPitchSignals(_ textBlob: String) -> Bool {
        let signals = [
            "15-min", "15 min", "quick chat", "booked demos", "outbound",
            "lead gen", "roi", "calendar link", "calendly", "bump this",
        ]
        return signals.contains(where: { textBlob.contains($0) })
    }

    private static func normalizedAddress(_ address: String) -> String {
        address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    private static func stripMarkdownFences(_ raw: String) -> String {
        var working = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if working.hasPrefix("```") {
            if let newlineIdx = working.firstIndex(of: "\n") {
                working = String(working[working.index(after: newlineIdx)...])
            }
        }
        if working.hasSuffix("```") {
            working = String(working.dropLast(3))
        }
        return working.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractOutermostJsonSlice(from text: String, open: Character, close: Character) -> String? {
        guard let start = text.firstIndex(of: open),
              let end = text.lastIndex(of: close),
              start < end else {
            return nil
        }
        return String(text[start...end])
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
