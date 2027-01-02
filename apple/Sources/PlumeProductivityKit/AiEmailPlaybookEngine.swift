import Foundation
import NaturalLanguage
import PlumeModels

/// Pure logic engine for Multi-Step AI Bilingual Email Playbooks:
/// built-in playbooks, email/thread context extraction, language detection,
/// chain variable interpolation, Markdown dossier compilation, and JSON portability.
public enum AiEmailPlaybookEngine {
    public static let maxPlaybookCount: Int = 30
    public static let minStepsPerPlaybook: Int = 1
    public static let maxStepsPerPlaybook: Int = 4
    public static let maxBodyChars: Int = 5_000
    public static let maxNameChars: Int = 80
    public static let maxSummaryChars: Int = 180
    public static let maxStepTitleChars: Int = 80
    public static let maxPromptChars: Int = 6_000
    public static let maxImportBytes: Int = 512 * 1024
    public static let exportSchemaVersion: Int = 1

    public static let iconChoices: [String] = [
        "globe.badge.chevron.backward",
        "doc.text.magnifyingglass",
        "exclamationmark.shield",
        "checklist",
        "flowchart",
        "sparkles",
        "character.book.closed",
        "briefcase",
        "handshake",
        "bolt.horizontal.circle",
    ]

    // MARK: - Built-in Playbooks

    public static func builtInPlaybooks() -> [AiEmailPlaybook] {
        [
            AiEmailPlaybook(
                id: "builtin-bilingual-reply",
                name: AiEmailPlaybookL10n.string("pb.bilingual_reply.name", localeCode: "en"),
                localizedNameKey: "pb.bilingual_reply.name",
                summary: AiEmailPlaybookL10n.string("pb.bilingual_reply.summary", localeCode: "en"),
                localizedSummaryKey: "pb.bilingual_reply.summary",
                icon: "globe.badge.chevron.backward",
                isBuiltIn: true,
                isPinned: true,
                steps: [
                    AiEmailPlaybookStep(
                        id: "builtin-bilingual-reply-s1",
                        title: AiEmailPlaybookL10n.string("pb.bilingual_reply.s1.title", localeCode: "en"),
                        localizedTitleKey: "pb.bilingual_reply.s1.title",
                        icon: "character.book.closed",
                        scenario: .translation,
                        languageMode: .bilingual,
                        injectStoredGlossary: true,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.bilingual_reply.s1.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.bilingual_reply.s1.prompt",
                        isReplyDraftStep: false
                    ),
                    AiEmailPlaybookStep(
                        id: "builtin-bilingual-reply-s2",
                        title: AiEmailPlaybookL10n.string("pb.bilingual_reply.s2.title", localeCode: "en"),
                        localizedTitleKey: "pb.bilingual_reply.s2.title",
                        icon: "exclamationmark.triangle",
                        scenario: .analysis,
                        languageMode: .followUi,
                        injectStoredGlossary: true,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.bilingual_reply.s2.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.bilingual_reply.s2.prompt",
                        isReplyDraftStep: false
                    ),
                    AiEmailPlaybookStep(
                        id: "builtin-bilingual-reply-s3",
                        title: AiEmailPlaybookL10n.string("pb.bilingual_reply.s3.title", localeCode: "en"),
                        localizedTitleKey: "pb.bilingual_reply.s3.title",
                        icon: "square.and.pencil",
                        scenario: .compose,
                        languageMode: .matchSender,
                        injectStoredGlossary: true,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.bilingual_reply.s3.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.bilingual_reply.s3.prompt",
                        isReplyDraftStep: true
                    ),
                ],
                updatedAtTs: 1_700_000_001
            ),
            AiEmailPlaybook(
                id: "builtin-quote-negotiate",
                name: AiEmailPlaybookL10n.string("pb.quote_negotiate.name", localeCode: "en"),
                localizedNameKey: "pb.quote_negotiate.name",
                summary: AiEmailPlaybookL10n.string("pb.quote_negotiate.summary", localeCode: "en"),
                localizedSummaryKey: "pb.quote_negotiate.summary",
                icon: "doc.text.magnifyingglass",
                isBuiltIn: true,
                isPinned: true,
                steps: [
                    AiEmailPlaybookStep(
                        id: "builtin-quote-negotiate-s1",
                        title: AiEmailPlaybookL10n.string("pb.quote_negotiate.s1.title", localeCode: "en"),
                        localizedTitleKey: "pb.quote_negotiate.s1.title",
                        icon: "tablecells",
                        scenario: .analysis,
                        languageMode: .followUi,
                        injectStoredGlossary: true,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.quote_negotiate.s1.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.quote_negotiate.s1.prompt",
                        isReplyDraftStep: false
                    ),
                    AiEmailPlaybookStep(
                        id: "builtin-quote-negotiate-s2",
                        title: AiEmailPlaybookL10n.string("pb.quote_negotiate.s2.title", localeCode: "en"),
                        localizedTitleKey: "pb.quote_negotiate.s2.title",
                        icon: "shield.lefthalf.filled",
                        scenario: .analysis,
                        languageMode: .followUi,
                        injectStoredGlossary: true,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.quote_negotiate.s2.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.quote_negotiate.s2.prompt",
                        isReplyDraftStep: false
                    ),
                    AiEmailPlaybookStep(
                        id: "builtin-quote-negotiate-s3",
                        title: AiEmailPlaybookL10n.string("pb.quote_negotiate.s3.title", localeCode: "en"),
                        localizedTitleKey: "pb.quote_negotiate.s3.title",
                        icon: "arrowshape.turn.up.left",
                        scenario: .compose,
                        languageMode: .matchSender,
                        injectStoredGlossary: true,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.quote_negotiate.s3.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.quote_negotiate.s3.prompt",
                        isReplyDraftStep: true
                    ),
                ],
                updatedAtTs: 1_700_000_002
            ),
            AiEmailPlaybook(
                id: "builtin-incident-comms",
                name: AiEmailPlaybookL10n.string("pb.incident_comms.name", localeCode: "en"),
                localizedNameKey: "pb.incident_comms.name",
                summary: AiEmailPlaybookL10n.string("pb.incident_comms.summary", localeCode: "en"),
                localizedSummaryKey: "pb.incident_comms.summary",
                icon: "exclamationmark.shield",
                isBuiltIn: true,
                isPinned: false,
                steps: [
                    AiEmailPlaybookStep(
                        id: "builtin-incident-comms-s1",
                        title: AiEmailPlaybookL10n.string("pb.incident_comms.s1.title", localeCode: "en"),
                        localizedTitleKey: "pb.incident_comms.s1.title",
                        icon: "clock.arrow.circlepath",
                        scenario: .analysis,
                        languageMode: .bilingual,
                        injectStoredGlossary: true,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.incident_comms.s1.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.incident_comms.s1.prompt",
                        isReplyDraftStep: false
                    ),
                    AiEmailPlaybookStep(
                        id: "builtin-incident-comms-s2",
                        title: AiEmailPlaybookL10n.string("pb.incident_comms.s2.title", localeCode: "en"),
                        localizedTitleKey: "pb.incident_comms.s2.title",
                        icon: "person.2.badge.gearshape",
                        scenario: .analysis,
                        languageMode: .followUi,
                        injectStoredGlossary: true,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.incident_comms.s2.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.incident_comms.s2.prompt",
                        isReplyDraftStep: false
                    ),
                    AiEmailPlaybookStep(
                        id: "builtin-incident-comms-s3",
                        title: AiEmailPlaybookL10n.string("pb.incident_comms.s3.title", localeCode: "en"),
                        localizedTitleKey: "pb.incident_comms.s3.title",
                        icon: "megaphone",
                        scenario: .compose,
                        languageMode: .matchSender,
                        injectStoredGlossary: true,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.incident_comms.s3.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.incident_comms.s3.prompt",
                        isReplyDraftStep: true
                    ),
                ],
                updatedAtTs: 1_700_000_003
            ),
            AiEmailPlaybook(
                id: "builtin-exec-delegate",
                name: AiEmailPlaybookL10n.string("pb.exec_delegate.name", localeCode: "en"),
                localizedNameKey: "pb.exec_delegate.name",
                summary: AiEmailPlaybookL10n.string("pb.exec_delegate.summary", localeCode: "en"),
                localizedSummaryKey: "pb.exec_delegate.summary",
                icon: "checklist",
                isBuiltIn: true,
                isPinned: false,
                steps: [
                    AiEmailPlaybookStep(
                        id: "builtin-exec-delegate-s1",
                        title: AiEmailPlaybookL10n.string("pb.exec_delegate.s1.title", localeCode: "en"),
                        localizedTitleKey: "pb.exec_delegate.s1.title",
                        icon: "text.alignleft",
                        scenario: .analysis,
                        languageMode: .followUi,
                        injectStoredGlossary: true,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.exec_delegate.s1.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.exec_delegate.s1.prompt",
                        isReplyDraftStep: false
                    ),
                    AiEmailPlaybookStep(
                        id: "builtin-exec-delegate-s2",
                        title: AiEmailPlaybookL10n.string("pb.exec_delegate.s2.title", localeCode: "en"),
                        localizedTitleKey: "pb.exec_delegate.s2.title",
                        icon: "list.bullet.rectangle",
                        scenario: .triage,
                        languageMode: .followUi,
                        injectStoredGlossary: false,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.exec_delegate.s2.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.exec_delegate.s2.prompt",
                        isReplyDraftStep: false
                    ),
                    AiEmailPlaybookStep(
                        id: "builtin-exec-delegate-s3",
                        title: AiEmailPlaybookL10n.string("pb.exec_delegate.s3.title", localeCode: "en"),
                        localizedTitleKey: "pb.exec_delegate.s3.title",
                        icon: "paperplane",
                        scenario: .compose,
                        languageMode: .followUi,
                        injectStoredGlossary: false,
                        promptTemplate: AiEmailPlaybookL10n.string("pb.exec_delegate.s3.prompt", localeCode: "en"),
                        localizedPromptKey: "pb.exec_delegate.s3.prompt",
                        isReplyDraftStep: true
                    ),
                ],
                updatedAtTs: 1_700_000_004
            ),
        ]
    }

    // MARK: - Context Extraction & Language Detection

    public static func makeContext(
        from detail: MessageDetail?,
        threadMessages: [MessageSummary],
        localeCode: String
    ) -> AiPlaybookEmailContext {
        guard let detail else {
            return sampleCrossBorderContext(localeCode: localeCode)
        }

        let rawBody: String
        if !detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            rawBody = detail.textBody
        } else if let html = detail.htmlBody, !html.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            rawBody = stripHtmlTags(html)
        } else {
            rawBody = detail.summary.snippet
        }

        let cleanedBody = truncateBody(cleanEmailBody(rawBody), limit: maxBodyChars)
        let subject = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveSubject = subject.isEmpty
            ? (AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? "（无主题）" : "(No subject)")
            : subject

        let digestLines = threadMessages
            .sorted { $0.dateTs < $1.dateTs }
            .suffix(6)
            .map { msg -> String in
                let who = msg.from.displayLabel
                let snip = sanitizeControlCharacters(msg.snippet, preserveNewlines: false)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                return "- \(who): \(String(snip.prefix(220)))"
            }

        let threadDigest = digestLines.isEmpty
            ? (AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? "（单封邮件，无历史会话）" : "(Single message, no prior thread)")
            : digestLines.joined(separator: "\n")

        let detectedLang = detectLanguageCode(for: effectiveSubject + "\n" + String(cleanedBody.prefix(1200)))

        return AiPlaybookEmailContext(
            messageId: detail.summary.id,
            subject: effectiveSubject,
            senderName: detail.summary.from.name ?? "",
            senderAddress: detail.summary.from.address,
            body: cleanedBody,
            threadDigest: threadDigest,
            detectedSenderLanguageCode: detectedLang,
            isSampleDemoContext: false
        )
    }

    public static func sampleCrossBorderContext(localeCode: String) -> AiPlaybookEmailContext {
        let isZh = AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        if isZh {
            return AiPlaybookEmailContext(
                messageId: "sample-playbook-quote-en",
                subject: "Re: Q3 Enterprise Seat Expansion Quote, 99.95% SLA & NDA Addendum (#QT-2026-0842)",
                senderName: "Hannah Lindqvist",
                senderAddress: "h.lindqvist@nordiccloud-supply.eu",
                body: """
                Hi Team,

                Following up on our call yesterday, here is the revised enterprise quote for Plume Mail's Q3 deployment:
                - 180 Annual Enterprise Seats: $24/seat/month ($51,840/year), billed 100% upfront Net 15.
                - Dedicated EU/APAC Relay Cluster: $1,200/month setup waived only if signed before Friday 17:00 CET.
                - Auto-Renewal Clause (Section 9.4): Renews automatically for 12 months with an 8% annual uplift unless written non-renewal notice is sent 60 days prior.
                - 99.95% SLA Credits: Capped at 10% of affected monthly fees; claims must be filed within 7 business days.
                - Mutual NDA & DPA: Attached v2.3 still lists Stockholm arbitration; let us know if legal requires Singapore venue.

                Could you confirm budget sign-off and redlines by Thursday afternoon so we can hold the waived cluster setup fee?

                Best regards,
                Hannah Lindqvist
                Enterprise Commercial Director, NordicCloud Supply AB
                """,
                threadDigest: "- Procurement Ops: Requested 180-seat quote with quarterly billing option and 99.95% SLA.\n- Hannah Lindqvist: Shared initial deck; moved to final commercial terms in this message.",
                detectedSenderLanguageCode: "en",
                isSampleDemoContext: true
            )
        } else {
            return AiPlaybookEmailContext(
                messageId: "sample-playbook-quote-ja",
                subject: "【最終見積・NDA改定案】Q3 エンタープライズ供給契約および SLA 条件のご確認 (#QT-2026-0842)",
                senderName: "Kenji Takahashi",
                senderAddress: "k.takahashi@kuroda-precision.co.jp",
                body: """
                関係各位

                先日のオンライン打ち合わせ、誠にありがとうございました。Q3 のエンタープライズ供給契約（180 ライセンス）に関する改定見積りと主要条件をお送りいたします。

                1. ライセンス費用：月額 $24/席（年額 $51,840）、契約締結後 15 営業日以内に年額一括前払い（Net 15）。
                2. 専用リレー基盤初期構築費：$1,200（今週金曜 17:00 JST までの正式発注に限り無償対応）。
                3. 自動更新条項（第 9.4 条）：期間満了の 60 日前までに書面通知がない場合、年率 8% 増額にて 12 ヶ月自動更新。
                4. 99.95% SLA クレジット：障害発生月の月額料金の 10% を上限とし、7 営業日以内の申請が必要。
                5. 秘密保持契約（NDA）および準拠法：現行ドラフトは東京地方裁判所を専属的合意管轄としています。

                無償構築枠を確保するため、木曜夕方までにご確認および修正要望（レッドライン）をご返信いただけますでしょうか。

                何卒よろしくお願い申し上げます。
                高橋 健司 / Kuroda Precision Systems Co., Ltd.
                """,
                threadDigest: "- Global Ops: Requested revised 180-seat enterprise quote with quarterly payment option and 99.95% SLA.\n- Kenji Takahashi: Submitted updated terms and Friday cut-off for waived onboarding fee.",
                detectedSenderLanguageCode: "ja",
                isSampleDemoContext: true
            )
        }
    }

    public static func detectLanguageCode(for text: String) -> String {
        let sample = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !sample.isEmpty else { return "en" }

        var kanaCount = 0
        var hangulCount = 0
        var hanCount = 0
        var latinCount = 0

        for scalar in sample.unicodeScalars {
            let v = scalar.value
            if (0x3040...0x309F).contains(v) || (0x30A0...0x30FF).contains(v) {
                kanaCount += 1
            } else if (0xAC00...0xD7AF).contains(v) {
                hangulCount += 1
            } else if (0x4E00...0x9FFF).contains(v) {
                hanCount += 1
            } else if (0x0041...0x005A).contains(v) || (0x0061...0x007A).contains(v) {
                latinCount += 1
            }
        }

        if kanaCount >= 3 { return "ja" }
        if hangulCount >= 4 { return "ko" }
        if hanCount >= 8 && hanCount * 2 >= latinCount { return "zh-Hans" }

        let recognizer = NLLanguageRecognizer()
        recognizer.processString(sample)
        if let dominant = recognizer.dominantLanguage {
            switch dominant {
            case .simplifiedChinese, .traditionalChinese:
                return "zh-Hans"
            case .japanese:
                return "ja"
            case .korean:
                return "ko"
            case .french:
                return "fr"
            case .german:
                return "de"
            case .spanish:
                return "es"
            case .english:
                return "en"
            default:
                break
            }
        }
        return hanCount >= 4 ? "zh-Hans" : "en"
    }

    public static func languageDisplayName(for code: String, localeCode: String) -> String {
        let isZh = AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let normalized = code.lowercased()
        if normalized.hasPrefix("zh") {
            return isZh ? "简体中文" : "Simplified Chinese"
        }
        if normalized.hasPrefix("ja") {
            return isZh ? "日文" : "Japanese"
        }
        if normalized.hasPrefix("ko") {
            return isZh ? "韩文" : "Korean"
        }
        if normalized.hasPrefix("fr") {
            return isZh ? "法文" : "French"
        }
        if normalized.hasPrefix("de") {
            return isZh ? "德文" : "German"
        }
        if normalized.hasPrefix("es") {
            return isZh ? "西班牙文" : "Spanish"
        }
        return isZh ? "英文" : "English"
    }

    // MARK: - Step Prompt Interpolation

    public static func interpolateStepPrompt(
        step: AiEmailPlaybookStep,
        stepIndex: Int,
        context: AiPlaybookEmailContext,
        priorOutputs: [String],
        localeCode: String
    ) -> (system: String, prompt: String, resolvedOutputLanguage: String?) {
        let uiLocale = AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode)
        let isZhUi = uiLocale == "zh-Hans"
        let uiLangName = languageDisplayName(for: uiLocale, localeCode: uiLocale)
        let senderLangName = languageDisplayName(for: context.detectedSenderLanguageCode, localeCode: uiLocale)

        let prevOutput = priorOutputs.last?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        func outputAt(_ idx: Int) -> String {
            guard idx >= 0 && idx < priorOutputs.count else { return "" }
            return priorOutputs[idx].trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let rawTemplate = step.resolvedPromptTemplate(localeCode: uiLocale)
        let referencesPriorStep = rawTemplate.contains("{{prev_output}}")
            || rawTemplate.contains("{{step_1_output}}")
            || rawTemplate.contains("{{step_2_output}}")
            || rawTemplate.contains("{{step_3_output}}")
            || rawTemplate.contains("{{step_4_output}}")

        let replacements: [(String, String)] = [
            ("{{subject}}", context.subject),
            ("{{sender}}", context.senderDisplayLine),
            ("{{body}}", context.body),
            ("{{thread_context}}", context.threadDigest),
            ("{{prev_output}}", prevOutput.isEmpty ? (isZhUi ? "（无前置步骤输出）" : "(No prior step output)") : prevOutput),
            ("{{step_1_output}}", outputAt(0)),
            ("{{step_2_output}}", outputAt(1)),
            ("{{step_3_output}}", outputAt(2)),
            ("{{step_4_output}}", outputAt(3)),
            ("{{ui_language}}", uiLangName),
            ("{{sender_language}}", senderLangName),
        ]

        var interpolated = rawTemplate
        for (token, value) in replacements {
            interpolated = interpolated.replacingOccurrences(of: token, with: value)
        }

        if stepIndex > 0 && !referencesPriorStep && !prevOutput.isEmpty {
            let header = isZhUi ? "\n\n---\n上一步骤输出（已纳入人工修订）：\n" : "\n\n---\nPrevious step output (including any user edits):\n"
            interpolated += header + prevOutput
        }

        let resolvedLang = step.languageMode.resolvedAiLanguageCode(
            uiLocaleCode: uiLocale,
            senderLanguageCode: context.detectedSenderLanguageCode
        )

        let languageDirective: String
        switch step.languageMode {
        case .bilingual:
            languageDirective = isZhUi
                ? "请严格以「\(uiLangName) + \(senderLangName)」双语对照结构输出，确保核心数字、条款、日期与专有名词在双语中完全一致。"
                : "Write in a clear bilingual side-by-side structure (\(uiLangName) + \(senderLangName)), keeping all numbers, dates, and proper nouns strictly aligned."
        case .matchSender:
            languageDirective = isZhUi
                ? "请使用发件人母语（\(senderLangName)）撰写核心输出，语气专业自然，符合商务邮件礼仪。"
                : "Write the primary output in the sender's language (\(senderLangName)) with natural, idiomatic business etiquette."
        case .followUi:
            languageDirective = isZhUi
                ? "请使用\(uiLangName)清晰、结构化地输出。"
                : "Write clearly and concisely in \(uiLangName)."
        case .english:
            languageDirective = "Write clearly and concisely in English."
        case .chinese:
            languageDirective = "请使用简体中文清晰、结构化地输出。"
        case .japanese:
            languageDirective = "自然で丁寧なビジネス日本語で明確に出力してください。"
        }

        let glossaryDirective: String = step.injectStoredGlossary
            ? (isZhUi
                ? "如系统注入了专业术语词库，请严格锁定对应术语译法或保留原词，切勿擅自意译。"
                : "Strictly obey any injected terminology glossary rules without altering locked brand or contract terms.")
            : ""

        let stepTitle = step.resolvedTitle(localeCode: uiLocale)
        let rolePrefix = isZhUi
            ? "你是 Plume Mail 多步双语邮件编排专家，当前正在执行第 \(stepIndex + 1) 步「\(stepTitle)」。请严格基于给定的邮件上下文与前置步骤结论（若用户已手工修订前置步骤，以修订内容为准）作答，绝不编造事实。"
            : "You are Plume Mail's bilingual email playbook specialist executing Step \(stepIndex + 1) (\"\(stepTitle)\"). Ground every claim in the supplied email context and prior step outputs (treat any user-edited prior step as authoritative). Never fabricate facts."

        let systemPrompt = [rolePrefix, languageDirective, glossaryDirective]
            .filter { !$0.isEmpty }
            .joined(separator: " ")

        return (system: systemPrompt, prompt: interpolated, resolvedOutputLanguage: resolvedLang)
    }

    // MARK: - Dossier & Reply Extraction

    public static func compileFullMarkdownDossier(
        playbook: AiEmailPlaybook,
        context: AiPlaybookEmailContext,
        stepStates: [AiPlaybookStepRunState],
        localeCode: String
    ) -> String {
        let isZh = AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let stateById = Dictionary(uniqueKeysWithValues: stepStates.map { ($0.stepId, $0) })

        var lines: [String] = []
        lines.append("# \(playbook.resolvedName(localeCode: localeCode))")
        lines.append("")
        lines.append(isZh ? "- **邮件主题**: \(context.subject)" : "- **Subject**: \(context.subject)")
        lines.append(isZh ? "- **发件人**: \(context.senderDisplayLine)" : "- **Sender**: \(context.senderDisplayLine)")
        let langLabel = languageDisplayName(for: context.detectedSenderLanguageCode, localeCode: localeCode)
        lines.append(isZh ? "- **识别语种**: \(langLabel)" : "- **Detected Language**: \(langLabel)")
        lines.append("")

        for (index, step) in playbook.steps.enumerated() {
            let state = stateById[step.id]
            let editedMark = (state?.isEditedByUser == true) ? (isZh ? "（已手动修订）" : " (User Edited)") : ""
            lines.append("## Step \(index + 1): \(step.resolvedTitle(localeCode: localeCode))\(editedMark)")
            lines.append("")
            let text = state?.outputText.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if text.isEmpty {
                lines.append(isZh ? "_（未执行或无输出）_" : "_(Not executed or empty output)_")
            } else {
                lines.append(text)
            }
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }

    public static func extractFinalReplyBody(
        playbook: AiEmailPlaybook,
        stepStates: [AiPlaybookStepRunState]
    ) -> String? {
        let stateById = Dictionary(uniqueKeysWithValues: stepStates.map { ($0.stepId, $0) })

        if let replyStep = playbook.steps.last(where: { step in
            guard step.isReplyDraftStep, let st = stateById[step.id] else { return false }
            return !st.outputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }), let text = stateById[replyStep.id]?.outputText.trimmingCharacters(in: .whitespacesAndNewlines) {
            return stripBackTranslationDividerIfPresent(text)
        }

        if let lastPopulated = playbook.steps.last(where: { step in
            guard let st = stateById[step.id] else { return false }
            return !st.outputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }), let text = stateById[lastPopulated.id]?.outputText.trimmingCharacters(in: .whitespacesAndNewlines) {
            return text
        }
        return nil
    }

    // MARK: - JSON Portability

    public static func exportJSON(playbooks: [AiEmailPlaybook]) throws -> Data {
        let payload = AiPlaybookExportPayload(
            schemaVersion: exportSchemaVersion,
            exportedAtTs: Int64(Date().timeIntervalSince1970),
            playbooks: playbooks
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(payload)
    }

    public static func importJSON(data: Data) throws -> AiPlaybookImportResult {
        if data.count > maxImportBytes {
            throw AiPlaybookStoreError.payloadTooLarge
        }
        let decoder = JSONDecoder()
        let rawList: [AiEmailPlaybook]
        if let envelope = try? decoder.decode(AiPlaybookExportPayload.self, from: data) {
            if envelope.schemaVersion != exportSchemaVersion {
                throw AiPlaybookStoreError.unsupportedSchema(envelope.schemaVersion)
            }
            rawList = envelope.playbooks
        } else if let direct = try? decoder.decode([AiEmailPlaybook].self, from: data) {
            rawList = direct
        } else {
            throw AiPlaybookStoreError.invalidJson
        }

        var valid: [AiEmailPlaybook] = []
        var skipped = 0
        for item in rawList {
            let cleanName = String(
                sanitizeControlCharacters(item.name, preserveNewlines: false)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .prefix(maxNameChars)
            )
            let validSteps = item.steps.prefix(maxStepsPerPlaybook).compactMap { step -> AiEmailPlaybookStep? in
                let title = String(
                    sanitizeControlCharacters(step.title, preserveNewlines: false)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .prefix(maxStepTitleChars)
                )
                let prompt = String(
                    sanitizeControlCharacters(step.promptTemplate, preserveNewlines: true)
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                        .prefix(maxPromptChars)
                )
                guard !title.isEmpty, !prompt.isEmpty else { return nil }
                var copy = step
                copy.title = title
                copy.promptTemplate = prompt
                return copy
            }
            guard !cleanName.isEmpty, !validSteps.isEmpty else {
                skipped += 1
                continue
            }
            var sanitized = item
            sanitized.name = cleanName
            sanitized.summary = String(
                sanitizeControlCharacters(item.summary, preserveNewlines: false)
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                    .prefix(maxSummaryChars)
            )
            sanitized.steps = validSteps
            valid.append(sanitized)
        }

        guard !valid.isEmpty else {
            throw AiPlaybookStoreError.noValidPlaybooks
        }
        return AiPlaybookImportResult(
            importedCount: valid.count,
            skippedCount: skipped,
            playbooks: valid
        )
    }

    public static func sanitizeControlCharacters(_ input: String, preserveNewlines: Bool) -> String {
        var result = ""
        result.reserveCapacity(input.count)
        for scalar in input.unicodeScalars {
            if scalar == "\n" || scalar == "\t" {
                result.unicodeScalars.append(preserveNewlines ? scalar : " ")
            } else if scalar == "\r" {
                continue
            } else if CharacterSet.controlCharacters.contains(scalar) {
                continue
            } else {
                result.unicodeScalars.append(scalar)
            }
        }
        return result
    }

    // MARK: - Private Helpers

    private static func cleanEmailBody(_ raw: String) -> String {
        let normalized = raw
            .replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let sanitized = sanitizeControlCharacters(normalized, preserveNewlines: true)
        var collapsed: [String] = []
        var blankRun = 0
        for line in sanitized.components(separatedBy: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty {
                blankRun += 1
                if blankRun <= 1 { collapsed.append("") }
            } else {
                blankRun = 0
                collapsed.append(line)
            }
        }
        return collapsed.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func truncateBody(_ body: String, limit: Int) -> String {
        guard body.count > limit else { return body }
        return String(body.prefix(limit)) + "\n…[truncated]"
    }

    private static func stripHtmlTags(_ html: String) -> String {
        var result = html
        let patterns: [(String, String)] = [
            ("(?is)<script[^>]*>.*?</script>", " "),
            ("(?is)<style[^>]*>.*?</style>", " "),
            ("(?i)<br\\s*/?>", "\n"),
            ("(?i)</(p|div|li|tr|h[1-6]|blockquote)>", "\n"),
            ("<[^>]+>", ""),
        ]
        for (pattern, replacement) in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let range = NSRange(result.startIndex..., in: result)
                result = regex.stringByReplacingMatches(in: result, range: range, withTemplate: replacement)
            }
        }
        return result
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
    }

    private static func stripBackTranslationDividerIfPresent(_ raw: String) -> String {
        let lines = raw.components(separatedBy: "\n")
        if let dividerIdx = lines.firstIndex(where: { $0.trimmingCharacters(in: .whitespaces) == "---" }),
           dividerIdx > 0 {
            let candidate = lines[..<dividerIdx].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            if !candidate.isEmpty {
                return candidate
            }
        }
        return raw
    }
}
