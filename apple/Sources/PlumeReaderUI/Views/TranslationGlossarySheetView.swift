import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Native Plume Atelier sheet for managing user-defined terminology rules ("keep original"
/// or "force target translation") injected into streaming AI email translation prompts,
/// enhanced with the AI Glossary Architect drawer, Live Fidelity Sandbox, inline editing,
/// and JSON import/export.
package struct TranslationGlossarySheetView: View {
    package let localeCode: String
    package let isDemoMode: Bool
    package let canRetranslate: Bool
    package let store: AppStore?
    package let activeMessageContext: GlossaryMessageContext?
    package let onApplyAndRetranslate: () -> Void

    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var glossaryStore = TranslationGlossaryStore.shared
    @State private var searchQuery: String = ""
    @State private var newSourceTerm: String = ""
    @State private var newTargetTerm: String = ""
    @State private var newNote: String = ""
    @State private var newPreserveOriginal: Bool = true
    @State private var presetFeedback: String? = nil
    @State private var feedbackResetTask: Task<Void, Never>? = nil

    // Inline Row Editing
    @State var editingEntryId: UUID? = nil
    @State var editSourceTerm: String = ""
    @State var editTargetTerm: String = ""
    @State var editPreserveOriginal: Bool = false
    @State var editNote: String = ""

    // AI Glossary Architect & Live Fidelity Sandbox
    @State var showAiDrawer: Bool = false
    @State var aiDrawerTab: GlossaryArchitectTab = .mine
    @State var aiMiningScope: GlossaryMiningScope = .currentEmail
    @State var aiTargetLanguage: TranslationTargetLanguage = .zhHans
    @State var didInitLanguage: Bool = false
    @State var aiDomainBrief: String = ""
    @State var aiMinedResult: GlossaryMiningResult? = nil
    @State var aiDomainPackResult: GlossaryMiningResult? = nil
    @State var selectedCandidateIds: Set<String> = []
    @State var aiAuditReport: GlossaryAuditReport? = nil
    @State var isRunningAiMine: Bool = false
    @State var isRunningAiPack: Bool = false
    @State var isRunningAiAudit: Bool = false
    @State var aiErrorMessage: String? = nil
    @State var showSandboxSheet: Bool = false
    @State var aiTask: Task<Void, Never>? = nil

    package init(
        localeCode: String,
        isDemoMode: Bool,
        canRetranslate: Bool,
        store: AppStore? = nil,
        activeMessageContext: GlossaryMessageContext? = nil,
        onApplyAndRetranslate: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self.canRetranslate = canRetranslate
        self.store = store
        self.activeMessageContext = activeMessageContext
        self.onApplyAndRetranslate = onApplyAndRetranslate
    }

    private func l(_ key: String) -> String {
        TranslationGlossaryL10n.string(key, localeCode: localeCode)
    }

    private var filteredEntries: [TranslationGlossaryEntry] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return glossaryStore.entries }
        return glossaryStore.entries.filter { entry in
            entry.source.lowercased().contains(q)
                || entry.target.lowercased().contains(q)
                || entry.note.lowercased().contains(q)
        }
    }

    private var canSubmitNewRule: Bool {
        let src = newSourceTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !src.isEmpty else { return false }
        if newPreserveOriginal { return true }
        return !newTargetTerm.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            TranslationGlossarySyncBarView(
                store: store,
                glossaryStore: glossaryStore,
                activeMessageContext: activeMessageContext,
                localeCode: localeCode,
                isDemoMode: effectiveDemoMode,
                onSyncFeedback: { message in
                    syncCandidateExistingFlags()
                    refreshAuditIfVisible()
                    showTransientFeedback(message)
                }
            )
            Divider().overlay(palette.borderSubtle)

            HStack(spacing: 0) {
                VStack(spacing: 0) {
                    searchAndPresetsBar
                    Divider().overlay(palette.borderSubtle)

                    if filteredEntries.isEmpty {
                        emptyStateView
                    } else {
                        entriesListView
                    }

                    Divider().overlay(palette.borderSubtle)
                    addRuleComposer
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                aiDrawerPane
            }

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: showAiDrawer ? 1080 : 760, height: 600)
        .background(palette.canvasDetail)
        .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: showAiDrawer)
        .sheet(isPresented: $showSandboxSheet) {
            sandboxSheetContent
        }
        .onAppear {
            glossaryStore.configureForDemoIfNeeded(isDemo: effectiveDemoMode, localeCode: localeCode)
            initializeDefaultAiTargetLanguage()
        }
        .onDisappear {
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
            aiTask?.cancel()
            aiTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(
                        palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24),
                        lineWidth: 1
                    )
                Image(systemName: "character.book.closed.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text(l("sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    Text(
                        TranslationGlossaryL10n.format(
                            "sheet.active_badge",
                            localeCode: localeCode,
                            glossaryStore.enabledCount
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .monospacedDigit()
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentPrimarySoft))

                    if glossaryStore.isDemoIsolated {
                        Text(l("sheet.demo_badge"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAiSoft))
                    }
                }

                Text(l("sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer()

            architectHeaderControls

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("sheet.footer.close"),
                accessibilityLabelText: l("sheet.footer.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3 + 2)
        .background(palette.surfaceCard)
    }

    // MARK: - Search & Preset Chips

    private var searchAndPresetsBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 7) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    TextField(l("sheet.search.placeholder"), text: $searchQuery)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.body)
                        .foregroundStyle(palette.inkPrimary)
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )

                if !glossaryStore.entries.isEmpty {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            glossaryStore.clearAll()
                        }
                        syncCandidateExistingFlags()
                        refreshAuditIfVisible()
                    } label: {
                        Text(l("sheet.clear_all"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.surfaceSubtle)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(l("sheet.presets.label"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)

                ForEach(TranslationGlossaryPreset.allCases) { preset in
                    Button {
                        let added = glossaryStore.applyPreset(preset, localeCode: localeCode)
                        syncCandidateExistingFlags()
                        refreshAuditIfVisible()
                        let presetName = preset.localizedTitle(localeCode: localeCode)
                        if added > 0 {
                            showPresetFeedback(
                                TranslationGlossaryL10n.format(
                                    "sheet.preset.added",
                                    localeCode: localeCode,
                                    added,
                                    presetName
                                )
                            )
                        } else {
                            showPresetFeedback(
                                TranslationGlossaryL10n.format(
                                    "sheet.preset.all_present",
                                    localeCode: localeCode,
                                    presetName
                                )
                            )
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: preset.systemImage)
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(preset.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                            Image(systemName: "plus")
                                .font(.system(size: 9, weight: .bold))
                                .foregroundStyle(palette.accentPrimary.opacity(0.8))
                        }
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule().fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                }

                Spacer()

                if let presetFeedback {
                    Text(presetFeedback)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentSuccess)
                        .lineLimit(1)
                        .transition(.opacity)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - Glossary Entries List

    private var entriesListView: some View {
        ScrollView {
            LazyVStack(spacing: PlumeMetrics.space2) {
                ForEach(filteredEntries) { entry in
                    if editingEntryId == entry.id {
                        inlineEditRow(entry)
                    } else {
                        entryRow(entry)
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space5)
            .padding(.vertical, PlumeMetrics.space3)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func entryRow(_ entry: TranslationGlossaryEntry) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            Toggle(
                "",
                isOn: Binding(
                    get: { entry.isEnabled },
                    set: { _ in
                        glossaryStore.toggleEntry(id: entry.id)
                        refreshAuditIfVisible()
                    }
                )
            )
            .toggleStyle(.switch)
            .controlSize(.mini)
            .labelsHidden()
            .help(l("sheet.entry.toggle"))

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(entry.source)
                        .font(.system(size: 12.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(entry.isEnabled ? palette.inkPrimary : palette.inkTertiary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm - 1)
                                .fill(palette.surfaceSubtle)
                        )

                    Image(systemName: "arrow.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)

                    if entry.effectivePreserveOriginal {
                        HStack(spacing: 4) {
                            Image(systemName: "lock.fill")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(l("sheet.badge.preserve"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(entry.isEnabled ? palette.accentPrimary : palette.inkTertiary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule().fill(
                                entry.isEnabled ? palette.accentPrimarySoft : palette.surfaceSubtle
                            )
                        )
                    } else {
                        Text(entry.target)
                            .plumeFont(PlumeTypography.body)
                            .fontWeight(.medium)
                            .foregroundStyle(entry.isEnabled ? palette.inkPrimary : palette.inkTertiary)
                            .lineLimit(1)

                        Text(l("sheet.badge.map"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(entry.isEnabled ? palette.accentAi : palette.inkTertiary)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(
                                    entry.isEnabled ? palette.accentAiSoft : palette.surfaceSubtle
                                )
                            )
                    }
                }

                if !entry.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(entry.note)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 8)

            PlumeIconButton(
                systemImage: "pencil",
                size: 24,
                iconSize: 11,
                helpText: GlossaryAiL10n.string("glossary_ai.row.edit", localeCode: localeCode),
                accessibilityLabelText: GlossaryAiL10n.string("glossary_ai.row.edit", localeCode: localeCode)
            ) {
                beginEditing(entry)
            }

            PlumeIconButton(
                systemImage: "trash",
                isDestructive: true,
                size: 24,
                iconSize: 11,
                helpText: l("sheet.entry.delete"),
                accessibilityLabelText: l("sheet.entry.delete")
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    glossaryStore.deleteEntry(id: entry.id)
                }
                syncCandidateExistingFlags()
                refreshAuditIfVisible()
            }
        }
        .padding(.horizontal, PlumeMetrics.space3 + 2)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
        .opacity(entry.isEnabled ? 1.0 : 0.65)
    }

    private var emptyStateView: some View {
        let isFilteredEmpty = !searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: isFilteredEmpty ? "magnifyingglass" : "character.book.closed")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(palette.inkTertiary)

            Text(l(isFilteredEmpty ? "sheet.empty_search.title" : "sheet.empty.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)

            Text(l(isFilteredEmpty ? "sheet.empty_search.subtitle" : "sheet.empty.subtitle"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    // MARK: - Add Rule Form

    private var addRuleComposer: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(l("sheet.form.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                Toggle(l("sheet.form.preserve_toggle"), isOn: $newPreserveOriginal)
                    .toggleStyle(.checkbox)
                    .controlSize(.small)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }

            HStack(spacing: PlumeMetrics.space2) {
                styledTextField(
                    placeholder: l("sheet.form.source.placeholder"),
                    text: $newSourceTerm
                )
                .frame(minWidth: 170)

                if !newPreserveOriginal {
                    Image(systemName: "arrow.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)

                    styledTextField(
                        placeholder: l("sheet.form.target.placeholder"),
                        text: $newTargetTerm
                    )
                    .frame(minWidth: 180)
                }

                styledTextField(
                    placeholder: l("sheet.form.note.placeholder"),
                    text: $newNote
                )
                .frame(minWidth: 130)

                Button {
                    submitNewRule()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 11, weight: .bold))
                        Text(l("sheet.form.add_button"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(canSubmitNewRule ? palette.inkOnAccent : palette.inkTertiary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(canSubmitNewRule ? palette.accentPrimary : palette.surfaceSubtle)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .disabled(!canSubmitNewRule)
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private func styledTextField(placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkPrimary)
            .onSubmit {
                if canSubmitNewRule {
                    submitNewRule()
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentAi)
            Text(l("sheet.footer.hint"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)

            Spacer()

            Button {
                dismiss()
            } label: {
                Text(l("sheet.footer.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(PlumePressButtonStyle())

            if canRetranslate {
                Button {
                    dismiss()
                    onApplyAndRetranslate()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 11, weight: .semibold))
                        Text(l("sheet.footer.apply_retranslate"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimary)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Actions

    private func submitNewRule() {
        let added = glossaryStore.addEntry(
            source: newSourceTerm,
            target: newTargetTerm,
            preserveOriginal: newPreserveOriginal,
            note: newNote
        )
        if added {
            newSourceTerm = ""
            newTargetTerm = ""
            newNote = ""
            syncCandidateExistingFlags()
            refreshAuditIfVisible()
        }
    }

    func showTransientFeedback(_ message: String) {
        showPresetFeedback(message)
    }

    private func showPresetFeedback(_ message: String) {
        feedbackResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            presetFeedback = message
        }
        feedbackResetTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_800_000_000)
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                presetFeedback = nil
            }
        }
    }
}
