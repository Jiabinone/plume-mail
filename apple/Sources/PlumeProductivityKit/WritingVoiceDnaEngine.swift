import Foundation
import PlumeModels

/// Async text completion bridge invoked by `WritingVoiceDnaEngine` (backed by
/// `PlumeAPIClient.aiCompleteText` in UI targets so `PlumeProductivityKit` stays decoupled).
package typealias WritingVoiceCompleteTextFn = @Sendable (
    _ system: String,
    _ prompt: String,
    _ scenario: String,
    _ outputLanguage: String?,
    _ responseFormat: String
) async throws -> String

/// Domain engine powering Sent-mail voice DNA extraction, deterministic prompt directive
/// compilation, and live bilingual draft calibration with back-translation verification.
package enum WritingVoiceDnaEngine: Sendable {
    // MARK: - Demo Sent Samples & Sandbox Presets

    package static func demoSentSamples(localeCode: String) -> [WritingVoiceExtractionSample] {
        let isZh = WritingVoiceDnaL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        return [
            WritingVoiceExtractionSample(
                subject: "Re: Q3 API Rate Limit Sign-off",
                snippet: "Hi Maya, We'll hold the 1,200 req/min burst cap for v2.4 and move the legacy deprecation banner to next Tuesday. Two owners to lock today: (1) Kenji on Redis token bucket metrics, (2) Laura on customer changelog. Best,",
                recipientHint: "maya.lin@acme-studio.io"
            ),
            WritingVoiceExtractionSample(
                subject: "Re: 华东区企业客户迁移窗口确认",
                snippet: "您好 陈总：结论先行——本周四 22:00 的灰度切换窗口可以按原计划推进。以下两项已完成压测验证：1. 双写一致性延迟稳定在 18ms 以内；2. 回滚脚本已由值班架构师复核。如有临时调整请在周三 16:00 前同步。顺祝商祺，",
                recipientHint: "chen.wei@partner-cloud.cn"
            ),
            WritingVoiceExtractionSample(
                subject: "Re: 東京パートナー向けSDKリリース日程について",
                snippet: "佐藤様 いつも大変お世話になっております。v2.5 の検証環境公開につきまして、セキュリティ監査の最終確認に1営業日追加で必要となったため、金曜17:00のリリースをご相談させてください。影響範囲は管理画面のみです。何卒よろしくお願いいたします。",
                recipientHint: "sato@tokyo-tech.jp"
            ),
            WritingVoiceExtractionSample(
                subject: "Quick update: Mobile Offline Queue Fix",
                snippet: "Hi team, Root cause isolated to stale SQLite WAL checkpoint during background wake. Patch #418 cuts retry jitter by 62%. Merging after CI green; no schema migration needed. Thanks,",
                recipientHint: "eng-core@plume.dev"
            ),
            WritingVoiceExtractionSample(
                subject: "项目复盘：多语种翻译记忆一期上线",
                snippet: "各位好，一期上线首周缓存命中率达到 74%，平均首字延迟下降 410ms。下阶段聚焦两件事：(1) 术语漂移自动锁词；(2) 发送前双语风格校验。感谢本周紧密配合！",
                recipientHint: "product-ai@plume.dev"
            ),
        ].map { sample in
            if isZh { return sample }
            return sample
        }
    }

    package static func sandboxPresets() -> [WritingVoiceSandboxPreset] {
        [
            WritingVoiceSandboxPreset(
                id: "robotic-en-followup",
                titleEn: "Robotic AI English Follow-Up",
                titleZh: "充满套话的英文 AI 跟进",
                sourceDraft: """
                Subject: Following up on our synergy discussion

                Dear Partner,

                I hope this email finds you well! I wanted to circle back and delve deeper into the exciting synergy opportunities from our previous conversation. Could you kindly revert at your earliest convenience with your team's availability so we can leverage our mutual roadmap?

                Warmest regards,
                """,
                defaultTarget: .en
            ),
            WritingVoiceSandboxPreset(
                id: "rough-zh-to-ja",
                titleEn: "Terse Chinese Notes -> Japanese Client",
                titleZh: "中文口语要点 -> 日方客户延期沟通",
                sourceDraft: """
                主题：下周 SDK 联调时间微调

                跟佐藤那边说一声，下周三的联调因为这边的加密签名测试还没跑完，需要推迟到周五下午两点。功能本身没问题，只是安全合规要再过一遍。顺便问下周五这个时间他们方不方便。
                """,
                defaultTarget: .ja
            ),
            WritingVoiceSandboxPreset(
                id: "stiff-escalation-zh",
                titleEn: "Stiff Notice -> Crisp Bilingual Chinese",
                titleZh: "生硬公文通知 -> 精炼商务中文",
                sourceDraft: """
                主题：关于本周服务器维护之事宜

                敬启者：谨此通知贵司，我方将于本周六凌晨 02:00 进行数据库索引升级，预计耗时 30 分钟，期间偶发只读延迟，望悉知并提前做好业务安排，由此带来的不便不胜感激。
                """,
                defaultTarget: .zhHans
            ),
        ]
    }

    // MARK: - Style Directive Compiler

    package static func compileStyleDirective(
        profile: WritingVoiceProfile,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let isZh = WritingVoiceDnaL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let persona = profile.persona(for: targetLanguage)
        let activeCliches = profile.activeCliches
        let openings = profile.preferredOpenings.prefix(4).joined(separator: " | ")
        let closings = profile.preferredClosings.prefix(4).joined(separator: " | ")
        let habits = profile.structuralHabits.map { "- \($0)" }.joined(separator: "\n")
        let clicheLines = activeCliches.map { rule in
            let alt = rule.replacementHint.isEmpty ? "avoid completely" : "replace with: \(rule.replacementHint)"
            return "- NEVER use \"\(rule.phrase)\" [\(rule.languageCode)] -> \(alt)"
        }.joined(separator: "\n")

        var lines: [String] = []
        if isZh {
            lines.append("# 个人写作声纹指令 (\(profile.profileName))")
            lines.append("风格摘要: \(profile.summary)")
            lines.append("四维参数: 直接 \(profile.traits.directness)/100 · 亲和 \(profile.traits.warmth)/100 · 精炼 \(profile.traits.conciseness)/100 · 正式 \(profile.traits.formality)/100")
            lines.append("目标输出语种: \(targetLanguage.nativeName) (\(targetLanguage.rawValue))")
        } else {
            lines.append("# Personal Writing Voice Directive (\(profile.profileName))")
            lines.append("Summary: \(profile.summary)")
            lines.append("Tone Matrix: Directness \(profile.traits.directness)/100 · Warmth \(profile.traits.warmth)/100 · Conciseness \(profile.traits.conciseness)/100 · Formality \(profile.traits.formality)/100")
            lines.append("Target Language: \(targetLanguage.nativeName) (\(targetLanguage.rawValue))")
        }

        if let persona {
            lines.append("")
            lines.append("## Target Language Persona (\(persona.languageCode))")
            lines.append("- Register: \(persona.registerLabel)")
            lines.append("- Preferred Greeting: \(persona.preferredGreeting)")
            lines.append("- Preferred Closing: \(persona.preferredClosing)")
            lines.append("- Cultural Calibration: \(persona.culturalRule)")
        }

        if !openings.isEmpty || !closings.isEmpty {
            lines.append("")
            lines.append("## Openings & Closings")
            if !openings.isEmpty { lines.append("- Openings: \(openings)") }
            if !closings.isEmpty { lines.append("- Closings: \(closings)") }
        }

        if !habits.isEmpty {
            lines.append("")
            lines.append("## Structural Habits")
            lines.append(habits)
        }

        if !clicheLines.isEmpty {
            lines.append("")
            lines.append("## Banned AI Clichés (Strict Blocklist)")
            lines.append(clicheLines)
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Sent-Mail Voice Extraction

    package static func extractVoiceDna(
        samples: [WritingVoiceExtractionSample],
        currentProfile: WritingVoiceProfile,
        aiEnabled: Bool,
        isDemo: Bool,
        localeCode: String,
        completeText: WritingVoiceCompleteTextFn? = nil
    ) async throws -> WritingVoiceProfile {
        let validSamples = samples.filter {
            !$0.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !$0.snippet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        guard !validSamples.isEmpty else {
            throw WritingVoiceEngineError.noSamples
        }

        let resolvedLocale = WritingVoiceDnaL10n.resolvedLocaleCode(from: localeCode)
        let isZh = resolvedLocale == "zh-Hans"

        if aiEnabled, let completeText {
            let sampleDigest = validSamples.prefix(12).enumerated().map { idx, sample in
                let rec = sample.recipientHint.isEmpty ? "unknown" : sample.recipientHint
                return "[\(idx + 1)] To: \(rec) | Subject: \(sample.subject)\nExcerpt: \(String(sample.snippet.prefix(380)))"
            }.joined(separator: "\n\n")

            let systemPrompt = """
            You are Plume Mail's Writing Voice DNA Miner.
            Analyze the user's real Sent email excerpts and extract their authentic personal writing voice.
            Output ONLY a strict JSON object (no markdown fences) matching this exact schema:
            {
              "profile_name": "short evocative style title in \(isZh ? "Simplified Chinese" : "English")",
              "summary": "1-2 sentence authentic style summary in \(isZh ? "Simplified Chinese" : "English")",
              "traits": {
                "directness": 0-100 integer,
                "warmth": 0-100 integer,
                "conciseness": 0-100 integer,
                "formality": 0-100 integer
              },
              "preferred_openings": ["up to 4 greetings observed in samples"],
              "preferred_closings": ["up to 4 closings observed in samples"],
              "structural_habits": ["3-5 concrete writing & formatting habits observed in \(isZh ? "Simplified Chinese" : "English")"],
              "suggested_banned_cliches": [
                {
                  "phrase": "AI cliché to block because user avoids it",
                  "language_code": "en" | "zh-Hans" | "ja",
                  "replacement_hint": "natural alternative matching user's samples"
                }
              ]
            }
            """

            let userPrompt = """
            Analyze these \(min(validSamples.count, 12)) outgoing Sent emails and distill the user's Writing Voice DNA:

            \(sampleDigest)
            """

            let raw = try await completeText(
                systemPrompt,
                userPrompt,
                "compose",
                resolvedLocale == "zh-Hans" ? "zh-CN" : "en",
                "json"
            )

            if let parsed = decodeExtractedProfile(
                raw: raw,
                sampleCount: validSamples.count,
                baseProfile: currentProfile
            ) {
                return parsed
            }
            if !isDemo {
                throw WritingVoiceEngineError.malformedPayload
            }
        } else if !isDemo {
            throw WritingVoiceEngineError.aiDisabled
        }

        return heuristicExtractProfile(
            samples: validSamples,
            baseProfile: currentProfile,
            isZh: isZh
        )
    }

    // MARK: - Live Draft Calibration

    package static func calibrateDraft(
        draft: String,
        targetLanguage: TranslationTargetLanguage,
        profile: WritingVoiceProfile,
        nativeLocaleCode: String,
        aiEnabled: Bool,
        isDemo: Bool,
        completeText: WritingVoiceCompleteTextFn? = nil
    ) async throws -> WritingVoiceCalibrationResult {
        let trimmedDraft = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedDraft.isEmpty else {
            throw WritingVoiceEngineError.emptyDraft
        }

        let resolvedNative = WritingVoiceDnaL10n.resolvedLocaleCode(from: nativeLocaleCode)
        let isNativeZh = resolvedNative == "zh-Hans"
        let directive = compileStyleDirective(
            profile: profile,
            targetLanguage: targetLanguage,
            localeCode: resolvedNative
        )

        if aiEnabled, let completeText {
            let backLangName = isNativeZh ? "Simplified Chinese (简体中文)" : "English"
            let systemPrompt = """
            You are Plume Mail's Personal Writing Voice Calibrator.
            Rewrite the user's draft into \(targetLanguage.nativeName) (\(targetLanguage.rawValue)) strictly following the Personal Writing Voice Directive below.
            Also provide a faithful back-translation into \(backLangName) so the user can verify zero semantic drift.
            Output ONLY a strict JSON object with this exact schema:
            {
              "rewritten_subject": "concise subject line in \(targetLanguage.nativeName)",
              "rewritten_body": "full email body in \(targetLanguage.nativeName) matching greeting, closing, traits, and zero banned clichés",
              "back_translation": "faithful back-translation of subject + body into \(backLangName)",
              "cliches_eliminated": ["phrases stripped from input or avoided"],
              "style_signals_applied": ["2-4 concise bullets of applied habits/persona rules in \(backLangName)"],
              "voice_match_score": 0-100 integer,
              "rationale": "1-sentence calibration rationale in \(backLangName)"
            }

            \(directive)
            """

            let raw = try await completeText(
                systemPrompt,
                "Source draft to calibrate:\n\n\(trimmedDraft)",
                "compose",
                targetLanguage.aiLanguageCode,
                "json"
            )

            if let parsed = decodeCalibrationResult(
                raw: raw,
                sourceDraft: trimmedDraft,
                profile: profile,
                targetLanguage: targetLanguage
            ) {
                return parsed
            }
            if !isDemo {
                throw WritingVoiceEngineError.malformedPayload
            }
        } else if !isDemo {
            throw WritingVoiceEngineError.aiDisabled
        }

        return demoCalibrateDraft(
            draft: trimmedDraft,
            targetLanguage: targetLanguage,
            profile: profile,
            isNativeZh: isNativeZh
        )
    }

    // MARK: - JSON Parsing Helpers

    private struct ExtractedJsonPayload: Decodable {
        struct SuggestedCliche: Decodable {
            let phrase: String
            let languageCode: String?
            let replacementHint: String?

            enum CodingKeys: String, CodingKey {
                case phrase
                case languageCode = "language_code"
                case replacementHint = "replacement_hint"
            }
        }

        struct TraitsPayload: Decodable {
            let directness: Int?
            let warmth: Int?
            let conciseness: Int?
            let formality: Int?
        }

        let profileName: String?
        let summary: String?
        let traits: TraitsPayload?
        let preferredOpenings: [String]?
        let preferredClosings: [String]?
        let structuralHabits: [String]?
        let suggestedBannedCliches: [SuggestedCliche]?

        enum CodingKeys: String, CodingKey {
            case profileName = "profile_name"
            case summary
            case traits
            case preferredOpenings = "preferred_openings"
            case preferredClosings = "preferred_closings"
            case structuralHabits = "structural_habits"
            case suggestedBannedCliches = "suggested_banned_cliches"
        }
    }

    private struct CalibrationJsonPayload: Decodable {
        let rewrittenSubject: String?
        let rewrittenBody: String?
        let backTranslation: String?
        let clichesEliminated: [String]?
        let styleSignalsApplied: [String]?
        let voiceMatchScore: Int?
        let rationale: String?

        enum CodingKeys: String, CodingKey {
            case rewrittenSubject = "rewritten_subject"
            case rewrittenBody = "rewritten_body"
            case backTranslation = "back_translation"
            case clichesEliminated = "cliches_eliminated"
            case styleSignalsApplied = "style_signals_applied"
            case voiceMatchScore = "voice_match_score"
            case rationale
        }
    }

    private static func decodeExtractedProfile(
        raw: String,
        sampleCount: Int,
        baseProfile: WritingVoiceProfile
    ) -> WritingVoiceProfile? {
        guard let data = extractJSONObjectData(from: raw),
              let decoded = try? JSONDecoder().decode(ExtractedJsonPayload.self, from: data)
        else {
            return nil
        }

        var mergedCliches = baseProfile.bannedCliches
        for suggested in decoded.suggestedBannedCliches ?? [] {
            let phrase = suggested.phrase.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !phrase.isEmpty else { continue }
            let exists = mergedCliches.contains { $0.phrase.caseInsensitiveCompare(phrase) == .orderedSame }
            if !exists {
                mergedCliches.append(
                    WritingVoiceClicheRule(
                        phrase: phrase,
                        languageCode: (suggested.languageCode?.isEmpty == false ? suggested.languageCode! : "en"),
                        replacementHint: suggested.replacementHint ?? "",
                        isEnabled: true
                    )
                )
            }
        }

        let newTraits = WritingVoiceTraitScores(
            directness: decoded.traits?.directness ?? baseProfile.traits.directness,
            warmth: decoded.traits?.warmth ?? baseProfile.traits.warmth,
            conciseness: decoded.traits?.conciseness ?? baseProfile.traits.conciseness,
            formality: decoded.traits?.formality ?? baseProfile.traits.formality
        )

        let cleanName = decoded.profileName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSummary = decoded.summary?.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanOpenings = (decoded.preferredOpenings ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let cleanClosings = (decoded.preferredClosings ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let cleanHabits = (decoded.structuralHabits ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

        return WritingVoiceProfile(
            isEnabled: baseProfile.isEnabled,
            profileName: (cleanName?.isEmpty == false) ? cleanName! : baseProfile.profileName,
            summary: (cleanSummary?.isEmpty == false) ? cleanSummary! : baseProfile.summary,
            traits: newTraits,
            preferredOpenings: cleanOpenings.isEmpty ? baseProfile.preferredOpenings : Array(cleanOpenings.prefix(6)),
            preferredClosings: cleanClosings.isEmpty ? baseProfile.preferredClosings : Array(cleanClosings.prefix(6)),
            structuralHabits: cleanHabits.isEmpty ? baseProfile.structuralHabits : Array(cleanHabits.prefix(6)),
            bannedCliches: mergedCliches,
            languagePersonas: baseProfile.languagePersonas,
            extractedSampleCount: sampleCount,
            updatedAtTs: Int64(Date().timeIntervalSince1970)
        )
    }

    private static func decodeCalibrationResult(
        raw: String,
        sourceDraft: String,
        profile: WritingVoiceProfile,
        targetLanguage: TranslationTargetLanguage
    ) -> WritingVoiceCalibrationResult? {
        guard let data = extractJSONObjectData(from: raw),
              let decoded = try? JSONDecoder().decode(CalibrationJsonPayload.self, from: data),
              let body = decoded.rewrittenBody?.trimmingCharacters(in: .whitespacesAndNewlines),
              !body.isEmpty
        else {
            return nil
        }

        let subject = decoded.rewrittenSubject?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let back = decoded.backTranslation?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var eliminated = (decoded.clichesEliminated ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

        for rule in profile.activeCliches {
            if sourceDraft.localizedCaseInsensitiveContains(rule.phrase),
               !body.localizedCaseInsensitiveContains(rule.phrase),
               !eliminated.contains(where: { $0.caseInsensitiveCompare(rule.phrase) == .orderedSame })
            {
                eliminated.append(rule.phrase)
            }
        }

        let signals = (decoded.styleSignalsApplied ?? []).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return WritingVoiceCalibrationResult(
            rewrittenSubject: subject,
            rewrittenBody: body,
            backTranslation: back,
            clichesEliminated: eliminated,
            styleSignalsApplied: signals,
            voiceMatchScore: decoded.voiceMatchScore ?? 90,
            rationale: decoded.rationale?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "",
            targetLanguage: targetLanguage,
            usedDemoFallback: false
        )
    }

    private static func extractJSONObjectData(from raw: String) -> Data? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.hasPrefix("```") {
            if let firstNewline = cleaned.firstIndex(of: "\n") {
                cleaned = String(cleaned[cleaned.index(after: firstNewline)...])
            }
            if let lastFence = cleaned.range(of: "```", options: .backwards) {
                cleaned = String(cleaned[..<lastFence.lowerBound])
            }
            cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = cleaned.firstIndex(of: "{"),
           let end = cleaned.lastIndex(of: "}"),
           start <= end
        {
            cleaned = String(cleaned[start...end])
        }
        return cleaned.data(using: .utf8)
    }

    // MARK: - Deterministic Demo Extraction & Calibration

    private static func heuristicExtractProfile(
        samples: [WritingVoiceExtractionSample],
        baseProfile: WritingVoiceProfile,
        isZh: Bool
    ) -> WritingVoiceProfile {
        let totalWords = samples.reduce(0) { acc, sample in
            acc + sample.snippet.split(whereSeparator: \.isWhitespace).count
        }
        let avgWords = max(18, totalWords / max(1, samples.count))
        let conciseness = min(96, max(58, 100 - max(0, avgWords - 28)))
        let hasStructuredList = samples.contains { $0.snippet.contains("(1)") || $0.snippet.contains("1.") }
        let directness = min(95, max(72, baseProfile.traits.directness + (hasStructuredList ? 4 : 0)))

        return WritingVoiceProfile(
            isEnabled: baseProfile.isEnabled,
            profileName: isZh ? "双语高管精炼声纹（已校准）" : "Executive Bilingual Voice (Mined)",
            summary: isZh
                ? "基于 \(samples.count) 封已发邮件提炼：结论先行、带编号要点推进，中英日切换自然零套话。"
                : "Distilled from \(samples.count) sent emails: decision-first opener, numbered owners, zero AI filler across EN/ZH/JA.",
            traits: WritingVoiceTraitScores(
                directness: directness,
                warmth: baseProfile.traits.warmth,
                conciseness: conciseness,
                formality: baseProfile.traits.formality
            ),
            preferredOpenings: baseProfile.preferredOpenings,
            preferredClosings: baseProfile.preferredClosings,
            structuralHabits: baseProfile.structuralHabits,
            bannedCliches: baseProfile.bannedCliches,
            languagePersonas: baseProfile.languagePersonas,
            extractedSampleCount: samples.count,
            updatedAtTs: Int64(Date().timeIntervalSince1970)
        )
    }

    private static func demoCalibrateDraft(
        draft: String,
        targetLanguage: TranslationTargetLanguage,
        profile: WritingVoiceProfile,
        isNativeZh: Bool
    ) -> WritingVoiceCalibrationResult {
        let hitCliches = profile.activeCliches
            .map(\.phrase)
            .filter { draft.localizedCaseInsensitiveContains($0) }
        let persona = profile.persona(for: targetLanguage)
        let greeting = persona?.preferredGreeting.replacingOccurrences(of: "<Name>", with: "Maya") ?? "Hi,"
        let closing = persona?.preferredClosing ?? "Best,"

        let (subject, body, back) = buildDemoTargetOutput(
            draft: draft,
            targetLanguage: targetLanguage,
            greeting: greeting,
            closing: closing,
            isNativeZh: isNativeZh
        )

        var signals: [String] = []
        if isNativeZh {
            signals.append("直接度 \(profile.traits.directness)%：首句直奔核心诉求")
            signals.append("精炼度 \(profile.traits.conciseness)%：去除无效寒暄")
            if let persona {
                signals.append("语种人格：\(persona.registerLabel)")
            }
        } else {
            signals.append("Directness \(profile.traits.directness)%: lead with clear ask")
            signals.append("Conciseness \(profile.traits.conciseness)%: zero filler phrasing")
            if let persona {
                signals.append("Persona: \(persona.registerLabel)")
            }
        }

        let score = min(98, 86 + min(8, hitCliches.count * 3) + (profile.traits.conciseness >= 80 ? 3 : 0))
        let rationale = isNativeZh
            ? "已按「\(profile.profileName)」重写为\(targetLanguage.nativeName)，剔除 \(hitCliches.count) 条套话并保留全部时间与动作要素。"
            : "Calibrated into \(targetLanguage.nativeName) matching \"\(profile.profileName)\", stripping \(hitCliches.count) cliché(s) while preserving every date and ask."

        return WritingVoiceCalibrationResult(
            rewrittenSubject: subject,
            rewrittenBody: body,
            backTranslation: back,
            clichesEliminated: hitCliches,
            styleSignalsApplied: signals,
            voiceMatchScore: score,
            rationale: rationale,
            targetLanguage: targetLanguage,
            usedDemoFallback: true
        )
    }

    private static func buildDemoTargetOutput(
        draft: String,
        targetLanguage: TranslationTargetLanguage,
        greeting: String,
        closing: String,
        isNativeZh: Bool
    ) -> (subject: String, body: String, backTranslation: String) {
        let lower = draft.lowercased()
        if lower.contains("synergy") || lower.contains("circle back") {
            switch targetLanguage {
            case .zhHans:
                return (
                    "跟进联合路线图与本周排期确认",
                    "您好，\n\n直接跟进我们上次沟通的联合路线图：请在本周四前同步贵团队下周可参会的时间窗口，以便确认两项共同交付的负责人。\n\n顺祝商祺，",
                    "Follow up on our joint roadmap and scheduling: please share your team's availability by Thursday so we can lock owners for the two shared deliverables."
                )
            case .ja:
                return (
                    "共同ロードマップの次回日程調整について",
                    "お世話になっております。\n\n先日の共同ロードマップの件につきまして、来週のご都合の良い時間帯を木曜日までにお知らせいただけますでしょうか。担当窓口を確定し、次のステップへ進めたく存じます。\n\n何卒よろしくお願いいたします。",
                    isNativeZh
                        ? "【回译】您好。关于上次沟通的共同路线图，请于周四前告知贵方下周方便的时间段，以便确认双方负责人并推进下一步。"
                        : "Back-translation: Following up on our joint roadmap, please share your team's availability by Thursday so we can confirm owners and move forward."
                )
            default:
                return (
                    "Next step on our joint roadmap",
                    "\(greeting)\n\nFollowing up on our roadmap discussion: please share your team's availability by Thursday so we can lock owners and next dates.\n\n\(closing)",
                    isNativeZh
                        ? "【回译】您好，跟进我们的路线图讨论：请在周四前发来贵团队可约时间，以便锁定负责人与后续节点。"
                        : "Following up on our roadmap discussion: please share your team's availability by Thursday so we can lock owners and next dates."
                )
            }
        }

        if lower.contains("sdk") || lower.contains("佐藤") {
            switch targetLanguage {
            case .ja:
                return (
                    "来週のSDK結合テスト日程変更のご相談",
                    "佐藤様\n\nいつも大変お世話になっております。\n来週水曜日に予定しておりましたSDK結合テストにつきまして、暗号署名モジュールの最終セキュリティ検証を完了させるため、金曜日14:00への変更をご相談させてください。\n機能実装自体は完了しており、最終確認のみとなります。金曜14:00でご都合いかがでしょうか。\n\n何卒よろしくお願いいたします。",
                    isNativeZh
                        ? "【回译】佐藤先生，您好。原定下周三的 SDK 联调，因加密签名模块需完成最终安全合规校验，想申请调整至周五 14:00。功能本身已就绪，仅剩最终复核，请问周五 14:00 是否方便？"
                        : "Back-translation: Dear Sato-san, to finish final security compliance verification on the cryptographic signing module, could we shift next Wednesday's SDK integration test to Friday at 14:00? Core functionality is ready."
                )
            default:
                return (
                    "Shift next week's SDK integration test to Friday 14:00",
                    "\(greeting)\n\nQuick schedule update: to wrap up final security compliance checks on the signing module, let's move Wednesday's SDK integration test to Friday at 14:00. Core functionality is ready—does Friday 14:00 work on your side?\n\n\(closing)",
                    isNativeZh
                        ? "【回译】您好，同步排期调整：为完成签名模块最终安全合规校验，建议将周三的 SDK 联调移至周五 14:00，核心功能已就绪，请问方便吗？"
                        : "Quick schedule update: moving Wednesday's SDK integration test to Friday at 14:00 to complete signing security checks. Core functionality is ready—does that slot work?"
                )
            }
        }

        if targetLanguage == .zhHans {
            return (
                "周六 02:00 数据库索引升级维护通知（预计 30 分钟）",
                "各位好，\n\n同步维护安排：本周六凌晨 02:00–02:30 将进行数据库索引升级，期间可能出现短暂只读延迟。请提前安排相关批处理任务，感谢配合！\n\n顺祝商祺，",
                isNativeZh
                    ? "【回译】各位好，周六 02:00–02:30 将执行数据库索引升级，期间可能有短暂只读延迟，请提前错峰安排任务。"
                    : "Heads up: database index upgrade runs Saturday 02:00–02:30 (30 mins) with brief read-only latency. Please schedule batch jobs accordingly."
            )
        }

        let cleanExcerpt = draft
            .replacingOccurrences(of: "I hope this email finds you well", with: "", options: .caseInsensitive)
            .replacingOccurrences(of: "敬启者：", with: "")
            .replacingOccurrences(of: "谨此通知", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        return (
            isNativeZh ? "行动确认与下一步" : "Action Items & Next Steps",
            "\(greeting)\n\n\(cleanExcerpt)\n\n\(closing)",
            isNativeZh
                ? "【回译】\(cleanExcerpt)"
                : cleanExcerpt
        )
    }
}
