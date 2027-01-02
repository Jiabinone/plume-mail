import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

/// Dedicated 760×560 Atelier modal sheet for drafting cross-language archive receipt,
/// missing-deliverables follow-up, unsafe-file rejection, or filename/version clarification
/// replies with live native back-translation, Manifest Fact Guard, and Compose handoff.
package struct ZipArchiveAiReplySheetView: View {
    @Bindable package var store: AppStore
    package let item: IndexedAttachmentItem
    package let report: ZipArchiveInspectionReport
    package let parentContext: ZipAiParentContext
    package let brief: ZipAiManifestBrief?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings

    @State private var intent: ZipAiReplyIntent
    @State private var tone: ZipAiReplyTone = .diplomatic
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var detectedLanguage: TranslationTargetLanguage
    @State private var selectedEntryIds: Set<Int>
    @State private var selectedCheckIds: Set<String>

    @State private var draft: ZipAiReplyDraft?
    @State private var isGenerating = false
    @State private var errorMessage: String?
    @State private var feedbackText: String?
    @State private var generationTask: Task<Void, Never>?

    private var localeCode: String { store.effectiveLocaleCode }
    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var fileEntries: [ZipEntryInfo] { report.entries.filter { !$0.isDirectory } }
    private var actionChecks: [ZipAiDeliverableCheck] {
        (brief?.deliverableChecks ?? []).filter { $0.status != .present }
    }

    @MainActor
    package init(
        store: AppStore,
        item: IndexedAttachmentItem,
        report: ZipArchiveInspectionReport,
        parentContext: ZipAiParentContext,
        brief: ZipAiManifestBrief?,
        preselectedEntryIds: Set<Int>,
        preselectedCheckIds: Set<String>
    ) {
        self.store = store
        self.item = item
        self.report = report
        self.parentContext = parentContext
        self.brief = brief

        let detected = brief.map { TranslationTargetLanguage.from(code: $0.detectedSourceLanguage) }
            ?? ZipArchiveAiEngine.detectSourceLanguage(report: report, parentContext: parentContext)
        let hasMissing = (brief?.deliverableChecks ?? []).contains { $0.status == .missingSuspected }
        let defaultIntent: ZipAiReplyIntent = if report.overallSeverity == .high || report.riskyEntryCount > 0 {
            .flagUnsafeReupload
        } else if hasMissing {
            .requestMissing
        } else {
            .confirmReceipt
        }

        let fallbackEntryIds = Set(
            report.entries
                .filter { !$0.findings.isEmpty }
                .prefix(4)
                .map(\.id)
        )
        let initialEntries = preselectedEntryIds.isEmpty
            ? (fallbackEntryIds.isEmpty ? Set(report.entries.filter { !$0.isDirectory }.prefix(3).map(\.id)) : fallbackEntryIds)
            : preselectedEntryIds
        let initialChecks = preselectedCheckIds.isEmpty
            ? Set((brief?.deliverableChecks ?? []).filter { $0.status != .present }.map(\.id))
            : preselectedCheckIds

        self._detectedLanguage = State(initialValue: detected)
        self._intent = State(initialValue: defaultIntent)
        self._targetLanguage = State(initialValue: detected)
        self._selectedEntryIds = State(initialValue: initialEntries)
        self._selectedCheckIds = State(initialValue: initialChecks)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 0) {
                leftConfigColumn.frame(width: 256)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightDraftColumn
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 760, height: 560)
        .background(palette.canvasDetail)
        .onAppear {
            if draft == nil { generateDraft() }
        }
        .onChange(of: selectedEntryIds) { _, _ in
            guard var current = draft else { return }
            current.factGuard = recomputeFactGuard(subject: current.subject, body: current.body)
            draft = current
        }
        .onDisappear {
            generationTask?.cancel()
            generationTask = nil
        }
        .onExitCommand { dismiss() }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("zip_ai.reply.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text("\(report.filename) · \(l("zip_ai.reply.subtitle"))")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10.5,
                helpText: l("zip_ai.reply.close"),
                accessibilityLabelText: l("zip_ai.reply.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Left Configuration Column

    private var leftConfigColumn: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    intentSection
                    Divider().overlay(palette.borderSubtle)
                    languageAndToneSection
                    Divider().overlay(palette.borderSubtle)
                    citedEntriesSection
                    if !actionChecks.isEmpty {
                        Divider().overlay(palette.borderSubtle)
                        deliverableChecksSection
                    }
                }
                .padding(PlumeMetrics.space3)
            }
            Divider().overlay(palette.borderSubtle)
            Button(action: generateDraft) {
                HStack(spacing: 6) {
                    if isGenerating {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold))
                    }
                    Text(draft == nil ? l("zip_ai.reply.generate") : l("zip_ai.reply.regenerate"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(isGenerating)
            .padding(PlumeMetrics.space3)
        }
        .background(palette.canvasList)
    }

    private var intentSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("zip_ai.reply.intent_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            ForEach(ZipAiReplyIntent.allCases) { option in
                let isSelected = intent == option
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                Button { intent = option } label: {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: option.sfSymbolName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                            .padding(.top, 1)
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(l(option.l10nKey))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Text(l(option.descL10nKey))
                                .font(.system(size: 10))
                                .foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(7)
                    .background(shape.fill(isSelected ? palette.accentAiSoft : palette.surfaceCard))
                    .overlay(shape.strokeBorder(isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var languageAndToneSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text(l("zip_ai.reply.language_heading"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                        .textCase(.uppercase)
                    Spacer()
                    Text(lf("zip_ai.reply.detected_hint", detectedLanguage.nativeName))
                        .font(.system(size: 10))
                        .foregroundStyle(palette.inkTertiary)
                }
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(maxWidth: .infinity)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(l("zip_ai.reply.tone_heading"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                    .textCase(.uppercase)

                AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(ZipAiReplyTone.allCases) { option in
                        let active = tone == option
                        Button { tone = option } label: {
                            Text(l(option.l10nKey))
                                .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                                .foregroundStyle(active ? palette.accentAi : palette.inkSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Capsule().fill(active ? palette.accentAiSoft : palette.surfaceCard))
                                .overlay(Capsule().strokeBorder(active ? palette.accentAi.opacity(0.4) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var citedEntriesSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(lf("zip_ai.reply.entries_heading", Int64(selectedEntryIds.count), Int64(fileEntries.count)))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                    .textCase(.uppercase)
                Spacer()
                if report.riskyEntryCount > 0 {
                    Button(l("zip_ai.reply.select_risky")) {
                        selectedEntryIds = Set(fileEntries.filter { !$0.findings.isEmpty }.map(\.id))
                    }
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                    .buttonStyle(.plain)
                }
                Button(l("zip_ai.reply.select_all")) {
                    selectedEntryIds = Set(fileEntries.prefix(10).map(\.id))
                }
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
                .buttonStyle(.plain)
                Button(l("zip_ai.reply.clear_all")) {
                    selectedEntryIds.removeAll()
                }
                .font(.system(size: 9.5))
                .foregroundStyle(palette.inkSecondary)
                .buttonStyle(.plain)
            }

            ForEach(fileEntries.prefix(12)) { entry in
                let isOn = selectedEntryIds.contains(entry.id)
                Toggle(isOn: Binding(
                    get: { isOn },
                    set: { checked in
                        if checked { selectedEntryIds.insert(entry.id) }
                        else { selectedEntryIds.remove(entry.id) }
                    }
                )) {
                    HStack(spacing: 4) {
                        if !entry.findings.isEmpty {
                            Circle()
                                .fill(entry.highestSeverity == .high ? palette.accentDanger : palette.accentWarning)
                                .frame(width: 5.5, height: 5.5)
                        }
                        Text(ZipArchiveInspectorEngine.sanitizeLeafFilename(entry.entryPath))
                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
                .toggleStyle(.checkbox)
                .controlSize(.small)
            }
        }
    }

    private var deliverableChecksSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(lf("zip_ai.reply.checks_heading", Int64(actionChecks.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            ForEach(actionChecks) { check in
                let isOn = selectedCheckIds.contains(check.id)
                Toggle(isOn: Binding(
                    get: { isOn },
                    set: { checked in
                        if checked { selectedCheckIds.insert(check.id) }
                        else { selectedCheckIds.remove(check.id) }
                    }
                )) {
                    Text(check.label)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }
                .toggleStyle(.checkbox)
                .controlSize(.small)
            }
        }
    }

    // MARK: - Right Draft & Verification Column

    @ViewBuilder
    private var rightDraftColumn: some View {
        if isGenerating {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("zip_ai.reply.generating"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 24))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 340)
                Button(l("zip_ai.drawer.retry"), action: generateDraft)
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if draft != nil {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !isDemoActive && !isAiLive {
                        HStack(spacing: 8) {
                            Image(systemName: "cpu").font(.system(size: 11.5)).foregroundStyle(palette.accentWarning)
                            Text(l("zip_ai.ai_disabled.banner")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
                            Spacer()
                            Button(l("zip_ai.ai_disabled.open_settings")) {
                                store.selectedSettingsTab = .ai
                                dismiss()
                                openSettings()
                            }
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                            .foregroundStyle(palette.accentPrimary).buttonStyle(.plain)
                        }
                        .padding(8)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
                    }

                    targetDraftCard
                    backTranslationCard
                    factGuardCard
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    private var targetDraftCard: some View {
        let recipientBinding = Binding<String>(
            get: { draft?.recipientEmail ?? "" },
            set: { newVal in draft?.recipientEmail = newVal }
        )
        let subjectBinding = Binding<String>(
            get: { draft?.subject ?? "" },
            set: { newVal in
                guard var current = draft else { return }
                current.subject = newVal
                current.factGuard = recomputeFactGuard(subject: newVal, body: current.body)
                draft = current
            }
        )
        let bodyBinding = Binding<String>(
            get: { draft?.body ?? "" },
            set: { newVal in
                guard var current = draft else { return }
                current.body = newVal
                current.factGuard = recomputeFactGuard(subject: current.subject, body: newVal)
                draft = current
            }
        )

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(lf("zip_ai.reply.draft_heading", targetLanguage.nativeName))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if let feedbackText {
                    Text(feedbackText)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentSuccess)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("zip_ai.reply.recipient_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                TextField(l("zip_ai.reply.recipient_placeholder"), text: recipientBinding)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("zip_ai.reply.subject_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                TextField("", text: subjectBinding)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(l("zip_ai.reply.body_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                TextEditor(text: bodyBinding)
                    .font(.system(size: 12.5))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 135)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var backTranslationCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "character.book.closed")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(lf("zip_ai.reply.back_heading", nativeLanguage.nativeName))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(l("zip_ai.reply.back_hint"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            if let draft {
                Text(draft.backTranslationSubject)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                Text(draft.backTranslationBody)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var factGuardCard: some View {
        let result = draft?.factGuard ?? ZipAiFactGuardResult()
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(result.isAllVerified ? palette.accentSuccess : palette.accentWarning)
                Text(l("zip_ai.reply.guard_heading"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if result.totalCount > 0 {
                    Text(lf("zip_ai.reply.guard_summary", Int64(result.verifiedTokens.count), Int64(result.totalCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(result.isAllVerified ? palette.accentSuccess : palette.accentWarning)
                        .monospacedDigit()
                }
            }

            if result.tokenItems.isEmpty {
                Text(l("zip_ai.reply.guard_empty"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            } else {
                AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(result.tokenItems) { item in
                        let fg = item.isVerified ? palette.accentSuccess : palette.accentWarning
                        let bg = item.isVerified ? palette.accentSuccessSoft : palette.accentWarningSoft
                        HStack(spacing: 4) {
                            Image(systemName: item.isVerified ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                .font(.system(size: 10))
                            Text(item.token)
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .lineLimit(1)
                            Text("· \(l(item.isVerified ? "zip_ai.reply.guard_ok" : "zip_ai.reply.guard_missing"))")
                                .font(.system(size: 9.5, weight: .medium))
                        }
                        .foregroundStyle(fg)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(bg))
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button(action: copyDraft) {
                Label(l("zip_ai.reply.copy_draft"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil)

            Spacer()

            Button(l("zip_ai.reply.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(action: openInCompose) {
                Label(l("zip_ai.reply.open_compose"), systemImage: "square.and.pencil")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Draft Generation & Compose Handoff

    private var chosenEntries: [ZipEntryInfo] {
        fileEntries.filter { selectedEntryIds.contains($0.id) }
    }

    private var chosenChecks: [ZipAiDeliverableCheck] {
        actionChecks.filter { selectedCheckIds.contains($0.id) }
    }

    private func recomputeFactGuard(subject: String, body: String) -> ZipAiFactGuardResult {
        ZipArchiveAiEngine.verifyManifestFactGuard(
            draftText: "\(subject)\n\(body)",
            archiveFilename: report.filename,
            selectedEntryPaths: chosenEntries.map(\.entryPath),
            totalEntryCount: report.entryCount
        )
    }

    private func generateDraft() {
        generationTask?.cancel()
        errorMessage = nil
        feedbackText = nil

        let entries = chosenEntries
        let checks = chosenChecks
        let curIntent = intent
        let curTone = tone
        let targetLang = targetLanguage
        let nativeLang = nativeLanguage

        if isDemoActive || !isAiLive {
            draft = ZipArchiveAiEngine.demoReplyDraft(
                report: report,
                brief: brief,
                parentContext: parentContext,
                selectedEntries: entries,
                selectedChecks: checks,
                intent: curIntent,
                tone: curTone,
                targetLanguage: targetLang,
                nativeLanguage: nativeLang
            )
            return
        }

        let prompt = ZipArchiveAiEngine.buildReplyPrompt(
            report: report,
            brief: brief,
            parentContext: parentContext,
            selectedEntries: entries,
            selectedChecks: checks,
            intent: curIntent,
            tone: curTone,
            targetLanguage: targetLang,
            nativeLanguage: nativeLang
        )
        let anchorId = !item.messageId.isEmpty ? item.messageId : (store.messages.first?.id ?? "")
        let fallbackSubj = "Re: \(parentContext.subject.isEmpty ? report.filename : parentContext.subject)"

        isGenerating = true
        generationTask = Task { @MainActor in
            defer {
                if !Task.isCancelled { isGenerating = false }
            }
            do {
                if !anchorId.isEmpty {
                    let res = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: targetLang.aiLanguageCode
                    )
                    guard !Task.isCancelled else { return }
                    if var parsed = ZipArchiveAiEngine.parseReplyDraft(
                        raw: res.body,
                        fallbackSubject: res.subject.isEmpty ? fallbackSubj : res.subject,
                        report: report,
                        parentContext: parentContext,
                        selectedEntries: entries,
                        intent: curIntent,
                        tone: curTone,
                        targetLanguage: targetLang,
                        nativeLanguage: nativeLang
                    ) {
                        if parsed.backTranslationBody == parsed.body && targetLang != nativeLang,
                           let bt = try? await store.client.aiTranslateText(
                               subject: parsed.subject,
                               body: parsed.body,
                               targetLanguage: nativeLang.aiLanguageCode
                           ) {
                            if !bt.translatedSubject.isEmpty { parsed.backTranslationSubject = bt.translatedSubject }
                            if !bt.translatedBody.isEmpty { parsed.backTranslationBody = bt.translatedBody }
                        }
                        guard !Task.isCancelled else { return }
                        draft = parsed
                        return
                    }
                }

                // Fallback: translate deterministic template into targetLanguage when JSON parsing fails.
                var fallback = ZipArchiveAiEngine.demoReplyDraft(
                    report: report,
                    brief: brief,
                    parentContext: parentContext,
                    selectedEntries: entries,
                    selectedChecks: checks,
                    intent: curIntent,
                    tone: curTone,
                    targetLanguage: targetLang,
                    nativeLanguage: nativeLang
                )
                if let tr = try? await store.client.aiTranslateText(
                    subject: fallback.subject,
                    body: fallback.body,
                    targetLanguage: targetLang.aiLanguageCode
                ) {
                    if !tr.translatedSubject.isEmpty { fallback.subject = tr.translatedSubject }
                    if !tr.translatedBody.isEmpty { fallback.body = tr.translatedBody }
                    fallback.factGuard = ZipArchiveAiEngine.verifyManifestFactGuard(
                        draftText: "\(fallback.subject)\n\(fallback.body)",
                        archiveFilename: report.filename,
                        selectedEntryPaths: entries.map(\.entryPath),
                        totalEntryCount: report.entryCount
                    )
                }
                guard !Task.isCancelled else { return }
                draft = fallback
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func copyDraft() {
        guard let draft else { return }
        let payload = "To: \(draft.recipientEmail)\nSubject: \(draft.subject)\n\n\(draft.body)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(payload, forType: .string)
        feedbackText = l("zip_ai.reply.copied")
    }

    private func openInCompose() {
        guard let activeDraft = draft else { return }
        store.prepareNewCompose()
        let acctId = store.composeState.accountId.isEmpty
            ? (store.accounts.first?.id ?? "")
            : store.composeState.accountId
        store.composeState.to = activeDraft.recipientEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        store.composeState.subject = activeDraft.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: activeDraft.body,
            signature: store.signatureForAccount(id: acctId, context: .reply)
        )
        store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
        store.lastComposeError = nil
        openWindow(id: "compose")
        dismiss()
        store.showActionToast(l("zip_ai.reply.toast_compose"))
    }

    private func l(_ key: String) -> String { ZipArchiveAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ZipArchiveAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
