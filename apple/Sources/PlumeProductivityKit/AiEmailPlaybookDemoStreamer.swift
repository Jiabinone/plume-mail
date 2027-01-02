import Foundation
import PlumeModels

/// Deterministic bilingual streaming payload emitted by `AiEmailPlaybookDemoStreamer`
/// when running playbooks in `--demo` mode while offline or with AI disabled.
public struct AiPlaybookDemoStepStreamPayload: Sendable, Equatable {
    public let reasoningChunks: [String]
    public let outputChunks: [String]
    public let simulatedTtftMs: Int
    public let glossaryHitCount: Int

    public init(
        reasoningChunks: [String],
        outputChunks: [String],
        simulatedTtftMs: Int,
        glossaryHitCount: Int
    ) {
        self.reasoningChunks = reasoningChunks
        self.outputChunks = outputChunks
        self.simulatedTtftMs = simulatedTtftMs
        self.glossaryHitCount = glossaryHitCount
    }
}

/// Self-contained deterministic bilingual `--demo` streaming fallback engine for
/// Multi-Step AI Email Playbooks, preserving Human-in-the-Loop intermediate edits.
public enum AiEmailPlaybookDemoStreamer: Sendable {
    public static func buildPayload(
        playbook: AiEmailPlaybook,
        step: AiEmailPlaybookStep,
        stepIndex: Int,
        context: AiPlaybookEmailContext,
        priorOutputs: [String],
        localeCode: String,
        enabledGlossaryCount: Int
    ) -> AiPlaybookDemoStepStreamPayload {
        let uiLocale = AiEmailPlaybookL10n.resolvedLocaleCode(from: localeCode)
        let isZh = uiLocale == "zh-Hans"
        let senderLangName = AiEmailPlaybookEngine.languageDisplayName(
            for: context.detectedSenderLanguageCode,
            localeCode: uiLocale
        )
        let stepTitle = step.resolvedTitle(localeCode: uiLocale)
        let priorExcerpt = extractExcerpt(from: priorOutputs.last ?? "", limit: 140)
        let bodyExcerpt = extractExcerpt(from: context.body, limit: 120)
        let glossaryHits = (step.injectStoredGlossary && enabledGlossaryCount > 0)
            ? min(enabledGlossaryCount, 3)
            : 0

        let reasoning = buildReasoning(
            isZh: isZh,
            stepTitle: stepTitle,
            stepIndex: stepIndex,
            context: context,
            senderLangName: senderLangName,
            priorExcerpt: priorExcerpt,
            glossaryHits: glossaryHits
        )

        let output: String
        if step.isReplyDraftStep {
            output = buildReplyDraftOutput(
                isZh: isZh,
                step: step,
                context: context,
                senderLangName: senderLangName,
                priorExcerpt: priorExcerpt,
                uiLocale: uiLocale
            )
        } else {
            output = buildAnalysisOutput(
                isZh: isZh,
                playbook: playbook,
                step: step,
                stepIndex: stepIndex,
                stepTitle: stepTitle,
                context: context,
                senderLangName: senderLangName,
                bodyExcerpt: bodyExcerpt,
                priorExcerpt: priorExcerpt
            )
        }

        return AiPlaybookDemoStepStreamPayload(
            reasoningChunks: chunkText(reasoning, chunkSize: 18),
            outputChunks: chunkText(output, chunkSize: 16),
            simulatedTtftMs: 185 + (stepIndex * 35),
            glossaryHitCount: glossaryHits
        )
    }

    /// Streams a deterministic demo step payload into the supplied state callback,
    /// respecting `Task.isCancelled` and `reduceMotion`.
    @MainActor
    public static func streamStep(
        playbook: AiEmailPlaybook,
        step: AiEmailPlaybookStep,
        stepIndex: Int,
        context: AiPlaybookEmailContext,
        priorOutputs: [String],
        localeCode: String,
        enabledGlossaryCount: Int,
        reduceMotion: Bool,
        onUpdate: (AiPlaybookStepRunState) -> Void
    ) async -> Bool {
        let payload = buildPayload(
            playbook: playbook,
            step: step,
            stepIndex: stepIndex,
            context: context,
            priorOutputs: priorOutputs,
            localeCode: localeCode,
            enabledGlossaryCount: enabledGlossaryCount
        )
        var state = AiPlaybookStepRunState(
            stepId: step.id,
            status: .running,
            isReasoningActive: !payload.reasoningChunks.isEmpty,
            glossaryInjectedCount: payload.glossaryHitCount
        )
        onUpdate(state)

        let startedAt = Date()
        var firstToken = false

        let okReasoning = await streamChunks(
            payload.reasoningChunks,
            delayMs: 22,
            reduceMotion: reduceMotion,
            simulatedTtftMs: payload.simulatedTtftMs,
            startedAt: startedAt,
            firstToken: &firstToken,
            state: &state,
            isReasoning: true,
            onUpdate: onUpdate
        )
        guard okReasoning else { return false }

        state.isReasoningActive = false
        let okOutput = await streamChunks(
            payload.outputChunks,
            delayMs: 24,
            reduceMotion: reduceMotion,
            simulatedTtftMs: payload.simulatedTtftMs,
            startedAt: startedAt,
            firstToken: &firstToken,
            state: &state,
            isReasoning: false,
            onUpdate: onUpdate
        )
        guard okOutput else { return false }

        state.ttftMs = state.ttftMs ?? payload.simulatedTtftMs
        state.elapsedMs = max(state.elapsedMs, 1)
        state.status = .completed
        onUpdate(state)
        return true
    }

    @MainActor
    private static func streamChunks(
        _ chunks: [String],
        delayMs: Int,
        reduceMotion: Bool,
        simulatedTtftMs: Int,
        startedAt: Date,
        firstToken: inout Bool,
        state: inout AiPlaybookStepRunState,
        isReasoning: Bool,
        onUpdate: (AiPlaybookStepRunState) -> Void
    ) async -> Bool {
        for chunk in chunks {
            if Task.isCancelled {
                state.isReasoningActive = false
                state.status = .canceled
                onUpdate(state)
                return false
            }
            if !reduceMotion {
                try? await Task.sleep(for: .milliseconds(delayMs))
            }
            if Task.isCancelled {
                state.isReasoningActive = false
                state.status = .canceled
                onUpdate(state)
                return false
            }
            if !firstToken {
                firstToken = true
                state.ttftMs = simulatedTtftMs
            }
            if isReasoning {
                state.reasoningText.append(chunk)
            } else {
                state.outputText.append(chunk)
            }
            let secs = max(0.001, Date().timeIntervalSince(startedAt))
            state.elapsedMs = max(1, Int(secs * 1000.0))
            let charCount = isReasoning ? state.reasoningText.count : state.outputText.count
            state.charsPerSecond = Double(charCount) / secs
            onUpdate(state)
        }
        return true
    }

    // MARK: - Reasoning & Output Builders

    private static func buildReasoning(
        isZh: Bool,
        stepTitle: String,
        stepIndex: Int,
        context: AiPlaybookEmailContext,
        senderLangName: String,
        priorExcerpt: String,
        glossaryHits: Int
    ) -> String {
        if isZh {
            var lines = [
                "正在执行第 \(stepIndex + 1) 步「\(stepTitle)」，已读取主题「\(context.subject)」（发件人：\(context.senderDisplayLine)，语种：\(senderLangName)）。",
                glossaryHits > 0
                    ? "已锁定 SQLite 专业术语库 \(glossaryHits) 条规则，确保关键专有名词与合同数字严格对齐。"
                    : "当前步骤按通用上下文模式推理，保持事实与数字零漂移。"
            ]
            if !priorExcerpt.isEmpty {
                lines.append("已继承上一步输出（含任何人类在环修订）：「\(priorExcerpt)」。")
            }
            return lines.joined(separator: "\n")
        } else {
            var lines = [
                "Executing Step \(stepIndex + 1) (\"\(stepTitle)\") for \"\(context.subject)\" from \(context.senderDisplayLine) (\(senderLangName)).",
                glossaryHits > 0
                    ? "Applying \(glossaryHits) locked SQLite glossary rules to keep brand names, SLAs, and commercial figures exact."
                    : "Running context-grounded synthesis while preserving dates, amounts, and named entities."
            ]
            if !priorExcerpt.isEmpty {
                lines.append("Carrying forward prior step context (including any user edits): \"\(priorExcerpt)\".")
            }
            return lines.joined(separator: "\n")
        }
    }

    private static func buildAnalysisOutput(
        isZh: Bool,
        playbook: AiEmailPlaybook,
        step: AiEmailPlaybookStep,
        stepIndex: Int,
        stepTitle: String,
        context: AiPlaybookEmailContext,
        senderLangName: String,
        bodyExcerpt: String,
        priorExcerpt: String
    ) -> String {
        let sender = context.senderDisplayLine
        let subject = context.subject
        let priorBlockZh = priorExcerpt.isEmpty ? "" : "\n- **承接上一步修订要点**：\(priorExcerpt)"
        let priorBlockEn = priorExcerpt.isEmpty ? "" : "\n- **Carried Forward From Prior Step**: \(priorExcerpt)"

        if step.languageMode == .bilingual {
            if isZh {
                return """
                ### \(stepTitle)（双语对照）

                **[中文核对]**
                - **主题与对象**：\(subject)（来自 \(sender) · \(senderLangName)）
                - **核心事实摘录**：\(bodyExcerpt)\(priorBlockZh)
                - **待确认重点**：锁定交付周期、付款节点与违约/SLA 上限，再进入下一步风险审计。

                **[\(senderLangName) / Bilingual Reference]**
                - **Subject & Sender**: \(subject) — \(sender)
                - **Key Context**: \(bodyExcerpt)
                """
            } else {
                return """
                ### \(stepTitle) (Bilingual Side-by-Side)

                **[English Summary]**
                - **Subject & Sender**: \(subject) — \(sender) (\(senderLangName))
                - **Extracted Facts**: \(bodyExcerpt)\(priorBlockEn)
                - **Open Verification**: Confirm commercial milestones, renewal notice window, and SLA credit caps before drafting reply.

                **[Source-Aligned Digest (\(senderLangName))]**
                - **Reference**: \(subject) | \(sender)
                - **Alignment Anchor**: \(bodyExcerpt)
                """
            }
        }

        if playbook.id == "builtin-quote-negotiate" && stepIndex == 0 {
            if isZh {
                return """
                ### \(stepTitle)

                | 条款维度 | 当前提取值 | 备注 / 风险提示 |
                | :--- | :--- | :--- |
                | 邮件主题 | \(subject) | 来源：\(sender) |
                | 上下文摘要 | \(bodyExcerpt) | 建议核对单价、账期与自动续约窗口 |
                | 术语与口径 | 已对齐 | 需人工确认让步底线\(priorExcerpt.isEmpty ? "" : " · 已纳入：\(priorExcerpt)") |
                """
            } else {
                return """
                ### \(stepTitle)

                | Commercial Term | Extracted Value | Audit Note |
                | :--- | :--- | :--- |
                | Subject | \(subject) | From \(sender) |
                | Scope & Figures | \(bodyExcerpt) | Verify upfront billing & notice window |
                | Status | Needs Sign-off | Confirm fallback concession targets\(priorExcerpt.isEmpty ? "" : " · Carry-over: \(priorExcerpt)") |
                """
            }
        }

        if step.scenario == .triage {
            if isZh {
                return """
                ### \(stepTitle)

                - [ ] **P0 · 核心决策确认**：围绕「\(subject)」与 \(sender) 对齐关键条款与时间窗口\(priorBlockZh)
                - [ ] **P1 · 法务与商业复核**：核查原文要点「\(bodyExcerpt)」中的免责、续约或 SLA 约束
                - [ ] **P2 · 跨语种回复发送**：确认无误后进入下一步生成可发送草稿
                """
            } else {
                return """
                ### \(stepTitle)

                - [ ] **P0 · Decision Sign-Off**: Align with \(sender) on \"\(subject)\" milestones and deadline\(priorBlockEn)
                - [ ] **P1 · Commercial & Legal Check**: Validate clauses referenced in \"\(bodyExcerpt)\"
                - [ ] **P2 · Reply Handoff**: Proceed to draft and review tone before sending
                """
            }
        }

        if isZh {
            return """
            ### \(stepTitle)

            - **邮件上下文**：\(sender)（\(senderLangName)）—「\(subject)」
            - **关键洞察**：围绕「\(bodyExcerpt)」识别出明确的时间压力与条款不对称点，建议先锁定核心保障再给出正式承诺。\(priorBlockZh)
            - **推荐谈判定锚**：
              1. 明确分阶段付款或合理账期，避免单边预付风险；
              2. 删除或限制自动续约涨价条款，延长书面通知窗口；
              3. 确认 SLA 赔付比例与争议管辖地符合我方合规要求。
            """
        } else {
            return """
            ### \(stepTitle)

            - **Context**: \(sender) (\(senderLangName)) — \"\(subject)\"
            - **Risk & Leverage Audit**: Based on \"\(bodyExcerpt)\", there is clear deadline leverage alongside asymmetrical renewal/liability terms.\(priorBlockEn)
            - **Recommended Guardrails**:
              1. Propose balanced milestone billing instead of full upfront exposure;
              2. Remove automatic price-uplift renewal or widen the written opt-out window;
              3. Lock SLA credit caps and governing venue before final sign-off.
            """
        }
    }

    private static func buildReplyDraftOutput(
        isZh: Bool,
        step: AiEmailPlaybookStep,
        context: AiPlaybookEmailContext,
        senderLangName: String,
        priorExcerpt: String,
        uiLocale: String
    ) -> String {
        let targetCode = resolvedDraftLanguageCode(
            mode: step.languageMode,
            uiLocale: uiLocale,
            senderLangCode: context.detectedSenderLanguageCode
        )
        let recipientName = context.senderName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? context.senderDisplayLine
            : context.senderName.trimmingCharacters(in: .whitespacesAndNewlines)

        let draftBody: String
        switch targetCode {
        case "ja":
            let noteLine = priorExcerpt.isEmpty
                ? "ご提示いただいた主要条件につきまして、社内関係部門と最終確認を進めております。"
                : "前段の整理内容（「\(priorExcerpt)」）を踏まえ、条件の最終調整をご相談したく存じます。"
            draftBody = """
            \(recipientName) 様

            「\(context.subject)」につきまして、詳細な条件をお送りいただき誠にありがとうございます。
            \(noteLine)

            主要項目につきましては前向きに検討しておりますが、自動更新条項・お支払い条件・SLA 基準の詳細につきまして一部修正案（レッドライン）を共有させていただきたく存じます。木曜日の期限までに最終案をお送りいたしますので、何卒よろしくお願いいたします。

            よろしくお願いいたします。
            """
        case "zh-Hans":
            let noteLine = priorExcerpt.isEmpty
                ? "我们已完成内部跨部门对齐，整体方向积极可行。"
                : "结合前序评估要点（\(priorExcerpt)），我们希望就几项关键条款做最终确认。"
            draftBody = """
            您好 \(recipientName)：

            感谢您就「\(context.subject)」发来详细方案与时间安排。\(noteLine)

            目前我们正在加速推进内部审批，重点希望与您对齐付款节点、续约通知窗口及 SLA 保障口径。我们将在截止时间前发回具体修订建议（Redlines），期待尽快确认推进。

            祝好，
            """
        default:
            let noteLine = priorExcerpt.isEmpty
                ? "We have reviewed the proposal internally and are aligned on moving forward."
                : "Building on our review (\(priorExcerpt)), we would like to align on a few targeted commercial adjustments."
            draftBody = """
            Hi \(recipientName),

            Thank you for sending over the details regarding "\(context.subject)". \(noteLine)

            We are actively completing internal sign-off ahead of your deadline and would appreciate confirming payment milestones, renewal notice terms, and SLA/governing-law wording so we can finalize smoothly. I will share our concise redlines shortly.

            Best regards,
            """
        }

        let backTranslationNote = isZh
            ? "【回译与语气核对】以上草稿已按「\(senderLangName)」专业商务礼仪生成：礼貌致谢、明确表达积极推进意愿，并温和提出条款红线与回复时点。"
            : "[Back-Translation & Tone Check] Drafted in \(senderLangName) with polite executive etiquette: acknowledges the deadline, signals constructive intent, and anchors key redlines before final sign-off."

        return "\(draftBody)\n\n---\n\(backTranslationNote)"
    }

    // MARK: - Helpers

    private static func resolvedDraftLanguageCode(
        mode: AiPlaybookLanguageMode,
        uiLocale: String,
        senderLangCode: String
    ) -> String {
        switch mode {
        case .english:
            return "en"
        case .chinese:
            return "zh-Hans"
        case .japanese:
            return "ja"
        case .matchSender:
            let lower = senderLangCode.lowercased()
            if lower.hasPrefix("ja") { return "ja" }
            if lower.hasPrefix("zh") { return "zh-Hans" }
            return "en"
        case .followUi, .bilingual:
            return uiLocale
        }
    }

    private static func extractExcerpt(from text: String, limit: Int) -> String {
        let collapsed = text
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard collapsed.count > limit else { return collapsed }
        return String(collapsed.prefix(limit)) + "…"
    }

    private static func chunkText(_ text: String, chunkSize: Int) -> [String] {
        guard !text.isEmpty, chunkSize > 0 else { return [] }
        var chunks: [String] = []
        var idx = text.startIndex
        while idx < text.endIndex {
            let next = text.index(idx, offsetBy: chunkSize, limitedBy: text.endIndex) ?? text.endIndex
            chunks.append(String(text[idx..<next]))
            idx = next
        }
        return chunks
    }
}
