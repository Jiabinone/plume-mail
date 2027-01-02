import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Dedicated 820×580 Live Prompt Sandbox & AI Iterative Refine Sheet.
struct AiPromptSandboxSheetView: View {
    @Bindable var store: AppStore
    let templateName: String
    let templateMode: AiPromptActionMode
    @Binding var draftInstruction: String
    let isDemoActive: Bool
    let localeCode: String

    let onExecuteSandbox: (AiPromptSandboxSample) async throws -> AiPromptSandboxRunResult
    let onTranslateOutput: (String, TranslationTargetLanguage) async throws -> String
    let onRefinePrompt: (String, String, String) async throws -> AiPromptRefineProposal
    let onApplyRefined: (String) -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var samples: [AiPromptSandboxSample] = []
    @State private var selectedSampleId: String = ""
    @State private var loadedDetailBodyById: [String: MessageDetail] = [:]
    @State private var isLoadingSampleDetail: Bool = false

    @State private var runResult: AiPromptSandboxRunResult? = nil
    @State private var isRunning: Bool = false
    @State private var runError: String? = nil
    @State private var runTask: Task<Void, Never>? = nil

    @State private var showBilingualOutput: Bool = false
    @State private var translateTarget: TranslationTargetLanguage = .zhHans
    @State private var translatedOutputText: String? = nil
    @State private var isTranslatingOutput: Bool = false

    @State private var refineFeedback: String = ""
    @State private var refineProposal: AiPromptRefineProposal? = nil
    @State private var isRefining: Bool = false
    @State private var refineError: String? = nil
    @State private var refineTask: Task<Void, Never>? = nil
    @State private var showRenderedInstruction: Bool = false

    private func s(_ key: String) -> String {
        AiPromptArchitectL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: AiPromptArchitectL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    private var activeSample: AiPromptSandboxSample {
        if let found = samples.first(where: { $0.id == selectedSampleId }) {
            if let mid = found.messageId, let detail = loadedDetailBodyById[mid] {
                let rawBody = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
                return AiPromptSandboxSample(
                    id: found.id,
                    title: found.title,
                    sender: found.sender,
                    subject: found.subject,
                    dateText: found.dateText,
                    bodyText: rawBody.isEmpty ? detail.summary.snippet : detail.textBody,
                    messageId: mid,
                    isDemoSample: false
                )
            }
            return found
        }
        return AiPromptArchitectEngine.demoSamples(localeCode: localeCode).first!
    }

    private var renderedInstructionPreview: String {
        let context = AiPromptRenderContext(
            sender: activeSample.sender,
            subject: activeSample.subject,
            dateText: activeSample.dateText,
            outputLanguage: AiCustomPromptEngine.resolvedOutputLanguageLabel(
                rawSetting: store.settings.ai.outputLanguage,
                localeCode: localeCode
            ),
            bodyText: activeSample.bodyText
        )
        let previewTemplate = AiCustomPromptTemplate(
            id: "sandbox-preview",
            name: templateName,
            icon: "sparkles",
            category: .custom,
            mode: templateMode,
            instructionTemplate: draftInstruction
        )
        return AiCustomPromptEngine.renderInstruction(
            template: previewTemplate,
            context: context,
            localeCode: localeCode
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !store.settings.ai.enabled && !isDemoActive {
                        aiDisabledBanner
                    }
                    sampleControlCard
                    renderedInstructionCard
                    outputSectionCard
                    refineSectionCard
                }
                .padding(PlumeMetrics.space4)
            }

            SettingsFooterBar {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(templateName.isEmpty ? s("sandbox.title") : templateName)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Spacer(minLength: PlumeMetrics.space2)
                    Button(s("sandbox.done")) {
                        dismiss()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .keyboardShortcut(.escape, modifiers: [])
                }
            }
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            buildSampleList()
            translateTarget = AiCustomPromptsL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? .zhHans : .en
        }
        .onDisappear {
            runTask?.cancel()
            refineTask?.cancel()
        }
    }

    // MARK: - Header & Banners

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                Image(systemName: "play.rectangle.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(s("sandbox.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(s("sandbox.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let runResult {
                Text(sf("sandbox.metrics", Int64(runResult.elapsedMs), Int64(runResult.inputCharCount), Int64(runResult.outputCharCount)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.accentPrimarySoft))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 12))
                .foregroundStyle(palette.accentAi)
            Text(s("drawer.ai_disabled.subtitle"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 4)
            Button(s("drawer.ai_disabled.open_settings"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.65)))
    }

    // MARK: - Sample Picker & Run Trigger

    private var sampleControlCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .card
        ) {
            HStack(spacing: 10) {
                Text(s("sandbox.sample_label"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                Picker(s("sandbox.sample_label"), selection: $selectedSampleId) {
                    ForEach(samples) { sample in
                        Text(sample.title).tag(sample.id)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: .infinity, alignment: .leading)
                .onChange(of: selectedSampleId) { _, newId in
                    loadSampleBodyIfNeeded(sampleId: newId)
                }

                if isLoadingSampleDetail {
                    ProgressView().controlSize(.small)
                }

                Button {
                    triggerSandboxRun()
                } label: {
                    Label(s(runResult == nil ? "sandbox.run" : "sandbox.rerun"), systemImage: "play.fill")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
                .disabled(isRunning || draftInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    // MARK: - Rendered Instruction & Output Split

    private var renderedInstructionCard: some View {
        DisclosureGroup(
            isExpanded: $showRenderedInstruction,
            content: {
                Text(renderedInstructionPreview)
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .padding(.top, 4)
            },
            label: {
                HStack(spacing: 6) {
                    Text(s("sandbox.rendered_header"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)
                    Text("· \(activeSample.sender)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
            }
        )
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var outputSectionCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Text(s("sandbox.output_header"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)

                    if let runResult, runResult.isDemo {
                        Text(s("drawer.badge.demo"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentWarningSoft))
                    }

                    Spacer(minLength: 4)

                    if runResult != nil {
                        Toggle(s("sandbox.translate_toggle"), isOn: $showBilingualOutput)
                            .toggleStyle(.checkbox)
                            .controlSize(.small)
                            .plumeFont(PlumeTypography.timestamp)
                            .onChange(of: showBilingualOutput) { _, enabled in
                                if enabled { triggerOutputTranslation() }
                            }

                        if showBilingualOutput {
                            Picker(s("sandbox.translate_target"), selection: $translateTarget) {
                                ForEach(TranslationTargetLanguage.allCases) { lang in
                                    Text(lang.nativeName).tag(lang)
                                }
                            }
                            .labelsHidden()
                            .controlSize(.small)
                            .frame(width: 104)
                            .onChange(of: translateTarget) { _, _ in
                                if showBilingualOutput { triggerOutputTranslation() }
                            }
                        }

                        Button {
                            if let output = runResult?.outputText {
                                store.copyWithToast(value: output, label: s("toast.output_copied"))
                            }
                        } label: {
                            Label(s("sandbox.copy_output"), systemImage: "doc.on.doc")
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .focusEffectDisabled()
                    }
                }

                if let runError {
                    errorBanner(runError)
                }

                if isRunning {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(s("sandbox.running"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, 16)
                } else if let runResult {
                    if showBilingualOutput {
                        HStack(alignment: .top, spacing: 10) {
                            outputScrollBox(text: runResult.outputText, header: nil)
                            outputScrollBox(
                                text: isTranslatingOutput ? s("sandbox.translating") : (translatedOutputText ?? ""),
                                header: sf("sandbox.translated_header", translateTarget.nativeName)
                            )
                        }
                    } else {
                        outputScrollBox(text: runResult.outputText, header: nil)
                    }
                } else {
                    Text(s("sandbox.empty_output"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.vertical, 14)
                }
            }
        }
    }

    private func outputScrollBox(text: String, header: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            if let header {
                Text(header)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
            }
            ScrollView {
                Text(text)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 110, maxHeight: 170)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - AI Iterative Refine

    private var refineSectionCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentPrimary
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(s("sandbox.refine_header"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        refineChip("sandbox.refine_chip.concise", promptKey: "sandbox.refine_chip.concise.prompt")
                        refineChip("sandbox.refine_chip.table", promptKey: "sandbox.refine_chip.table.prompt")
                        refineChip("sandbox.refine_chip.preserve_terms", promptKey: "sandbox.refine_chip.preserve_terms.prompt")
                    }
                }

                HStack(spacing: 8) {
                    TextField(s("sandbox.refine_placeholder"), text: $refineFeedback)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))

                    Button {
                        triggerRefine()
                    } label: {
                        Label(s("sandbox.refine_run"), systemImage: "sparkles")
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isRefining)
                }

                if let refineError {
                    errorBanner(refineError)
                }

                if isRefining {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(s("sandbox.refining"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                } else if let refineProposal {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Text(s("sandbox.refine_diff_header"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkSecondary)
                            Spacer(minLength: 4)
                            let guardOk = refineProposal.placeholderGuard.missingTokens.isEmpty
                            Text(guardOk ? sf("localize.guard.exact", Int64(refineProposal.placeholderGuard.expectedTokens.count)) : sf("localize.guard.mismatch", refineProposal.placeholderGuard.missingTokens.joined(separator: ", ")))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(guardOk ? palette.accentSuccess : palette.accentWarning)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(guardOk ? palette.accentSuccessSoft : palette.accentWarningSoft))
                        }

                        if !refineProposal.changeSummary.isEmpty {
                            Text(refineProposal.changeSummary)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                        }

                        Text(refineProposal.refinedInstruction)
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(5)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                        HStack(spacing: 8) {
                            Button {
                                onApplyRefined(refineProposal.refinedInstruction)
                            } label: {
                                Label(s("sandbox.refine_apply"), systemImage: "checkmark.circle")
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .focusEffectDisabled()

                            Button {
                                onApplyRefined(refineProposal.refinedInstruction)
                                triggerSandboxRun()
                            } label: {
                                Label(s("sandbox.refine_apply_rerun"), systemImage: "play.circle.fill")
                                    .lineLimit(1)
                                    .fixedSize(horizontal: true, vertical: false)
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                            .focusEffectDisabled()
                        }
                    }
                    .padding(9)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }
            }
        }
    }

    private func refineChip(_ titleKey: String, promptKey: String) -> some View {
        let prompt = s(promptKey)
        let selected = refineFeedback == prompt
        return Button {
            refineFeedback = prompt
        } label: {
            Text(s(titleKey))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(selected ? .semibold : .medium)
                .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(selected ? palette.accentAiSoft : palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(selected ? palette.accentAi.opacity(0.38) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(palette.accentDanger)
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    // MARK: - Sample & Execution Actions

    private func buildSampleList() {
        var list: [AiPromptSandboxSample] = []
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: AiCustomPromptsL10n.resolvedLocaleCode(from: localeCode))
        formatter.dateFormat = "yyyy-MM-dd HH:mm"

        if let detail = store.selectedDetail {
            let subj = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let displaySubj = subj.isEmpty ? AiCustomPromptsL10n.string("fallback.no_subject", localeCode: localeCode) : subj
            let sender = formatSender(detail.summary.from)
            let dateStr = detail.summary.dateTs > 0 ? formatter.string(from: detail.summary.date) : ""
            let body = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? detail.summary.snippet : detail.textBody
            loadedDetailBodyById[detail.summary.id] = detail
            list.append(AiPromptSandboxSample(
                id: "selected",
                title: sf("sandbox.sample.selected", displaySubj),
                sender: sender,
                subject: detail.summary.subject,
                dateText: dateStr,
                bodyText: body,
                messageId: detail.summary.id,
                isDemoSample: false
            ))
        }

        for msg in store.messages.prefix(8) {
            if msg.id == store.selectedDetail?.summary.id { continue }
            let subj = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            let displaySubj = subj.isEmpty ? AiCustomPromptsL10n.string("fallback.no_subject", localeCode: localeCode) : subj
            let dateStr = msg.dateTs > 0 ? formatter.string(from: msg.date) : ""
            list.append(AiPromptSandboxSample(
                id: "msg:\(msg.id)",
                title: sf("sandbox.sample.recent_prefix", displaySubj),
                sender: formatSender(msg.from),
                subject: msg.subject,
                dateText: dateStr,
                bodyText: msg.snippet,
                messageId: msg.id,
                isDemoSample: false
            ))
        }

        list.append(contentsOf: AiPromptArchitectEngine.demoSamples(localeCode: localeCode))
        samples = list
        if selectedSampleId.isEmpty, let first = list.first {
            selectedSampleId = first.id
        }
    }

    private func formatSender(_ addr: EmailAddress) -> String {
        let name = addr.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let email = addr.address.trimmingCharacters(in: .whitespacesAndNewlines)
        if !name.isEmpty && !email.isEmpty && name.caseInsensitiveCompare(email) != .orderedSame {
            return "\(name) <\(email)>"
        }
        return name.isEmpty ? email : name
    }

    private func loadSampleBodyIfNeeded(sampleId: String) {
        guard let item = samples.first(where: { $0.id == sampleId }),
              let mid = item.messageId,
              loadedDetailBodyById[mid] == nil
        else { return }
        isLoadingSampleDetail = true
        Task { @MainActor in
            defer { isLoadingSampleDetail = false }
            if let detail = try? await store.client.readMessage(id: mid, allowRemote: false) {
                loadedDetailBodyById[mid] = detail
            }
        }
    }

    private func triggerSandboxRun() {
        runTask?.cancel()
        runError = nil
        let sample = activeSample
        isRunning = true
        runTask = Task { @MainActor in
            defer { isRunning = false }
            do {
                let res = try await onExecuteSandbox(sample)
                guard !Task.isCancelled else { return }
                runResult = res
                translatedOutputText = nil
                if showBilingualOutput {
                    triggerOutputTranslation()
                }
            } catch {
                guard !Task.isCancelled else { return }
                runError = AiPromptArchitectL10n.format("error.ai_failed", localeCode: localeCode, error.localizedDescription)
            }
        }
    }

    private func triggerOutputTranslation() {
        guard let text = runResult?.outputText, !text.isEmpty else { return }
        isTranslatingOutput = true
        let target = translateTarget
        Task { @MainActor in
            defer { isTranslatingOutput = false }
            do {
                let translated = try await onTranslateOutput(text, target)
                translatedOutputText = translated
            } catch {
                translatedOutputText = AiPromptArchitectL10n.format("error.ai_failed", localeCode: localeCode, error.localizedDescription)
            }
        }
    }

    private func triggerRefine() {
        let trimmed = refineFeedback.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            refineError = s("error.empty_feedback")
            return
        }
        refineTask?.cancel()
        refineError = nil
        isRefining = true
        let currentOutput = runResult?.outputText ?? ""
        let currentInst = draftInstruction
        refineTask = Task { @MainActor in
            defer { isRefining = false }
            do {
                let proposal = try await onRefinePrompt(currentInst, currentOutput, trimmed)
                guard !Task.isCancelled else { return }
                refineProposal = proposal
            } catch {
                guard !Task.isCancelled else { return }
                refineError = AiPromptArchitectL10n.format("error.ai_failed", localeCode: localeCode, error.localizedDescription)
            }
        }
    }
}
