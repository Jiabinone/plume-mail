import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 840x620 Plume Atelier studio for paragraph-level bilingual segment auditing,
/// selective single-paragraph AI re-translation, one-click glossary locking,
/// inline diff/revert, and live cache override persistence.
package struct TranslationSegmentRefinerSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var glossaryStore = TranslationGlossaryStore.shared
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var initialSubject: String = ""
    @State private var translatedSubject: String = ""
    @State private var showSubjectEditor: Bool = false
    @State private var segments: [EditableTranslationSegment] = []
    @State private var selectedSegmentId: Int? = nil
    @State private var filterMode: SegmentFilterMode = .all
    @State private var diffSegmentIds: Set<Int> = []
    @State private var selectedPreset: SegmentRefinementPreset? = .executivePolish
    @State private var customInstruction: String = ""
    @State private var quickGlossarySource: String = ""
    @State private var quickGlossaryTarget: String = ""
    @State private var quickGlossaryPreserveOriginal: Bool = true
    @State private var isSavingToCache: Bool = false
    @State private var errorMessage: String? = nil
    @State private var feedbackMessage: String? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil
    @State private var activeRefineTasks: [Int: Task<Void, Never>] = [:]

    package init(store: AppStore, detail: MessageDetail) {
        self.store = store
        self.detail = detail
        _targetLanguage = State(initialValue: store.activeTranslationTarget)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func l(_ key: String) -> String {
        TranslationSegmentRefinerL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = TranslationSegmentRefinerL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var filteredSegments: [EditableTranslationSegment] {
        switch filterMode {
        case .all: segments
        case .driftWarnings: segments.filter { $0.factDrift.hasDrift }
        case .edited: segments.filter { $0.isEdited }
        }
    }

    private var driftSegmentCount: Int { segments.filter { $0.factDrift.hasDrift }.count }
    private var editedSegmentCount: Int { segments.filter { $0.isEdited }.count }
    private var activeSegment: EditableTranslationSegment? {
        selectedSegmentId.flatMap { id in segments.first(where: { $0.id == id }) }
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            toolbarBar
            if showSubjectEditor {
                Divider().overlay(palette.borderSubtle)
                subjectEditorBar
            }
            if !isAiEnabled && !isDemoActive {
                Divider().overlay(palette.borderSubtle)
                aiDisabledBanner
            }
            if let errorMessage {
                Divider().overlay(palette.borderSubtle)
                errorBanner(errorMessage)
            }
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 0) {
                segmentListPane.frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider().overlay(palette.borderSubtle)
                inspectorRail.frame(width: 312).frame(maxHeight: .infinity)
            }
            if let feedbackMessage {
                Divider().overlay(palette.borderSubtle)
                feedbackStrip(feedbackMessage)
            }
        }
        .frame(width: 840, height: 620)
        .background(palette.canvasDetail)
        .onAppear { loadInitialSegments() }
        .onDisappear {
            activeRefineTasks.values.forEach { $0.cancel() }
            activeRefineTasks.removeAll()
            feedbackTask?.cancel()
            feedbackTask = nil
        }
    }

    // MARK: - Header & Toolbar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentPrimary.opacity(0.30), lineWidth: 1)
                Image(systemName: "slider.horizontal.below.rectangle")
                    .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            }.frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("refiner.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if isDemoActive {
                        kpiBadge(l("refiner.demo_badge"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                    kpiBadge(lf("refiner.kpi.total", Int64(segments.count)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    if driftSegmentCount > 0 {
                        kpiBadge(lf("refiner.kpi.drift", Int64(driftSegmentCount)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    }
                    if editedSegmentCount > 0 {
                        kpiBadge(lf("refiner.kpi.edited", Int64(editedSegmentCount)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                }
                Text(l("refiner.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer()
            targetLanguageMenu
            PlumeIconButton(
                systemImage: "xmark", size: 26, iconSize: 11,
                helpText: l("refiner.close"), accessibilityLabelText: l("refiner.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var targetLanguageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                    loadInitialSegments()
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == targetLanguage { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe").font(.system(size: 11, weight: .semibold))
                Text("\(l("refiner.target_lang")): \(targetLanguage.nativeName)").plumeFont(PlumeTypography.caption).fontWeight(.medium)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }.menuStyle(.borderlessButton).fixedSize()
    }

    private var toolbarBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 4) {
                ForEach(SegmentFilterMode.allCases) { mode in
                    let isSelected = filterMode == mode
                    let count: Int = switch mode {
                    case .all: segments.count
                    case .driftWarnings: driftSegmentCount
                    case .edited: editedSegmentCount
                    }
                    Button {
                        PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { filterMode = mode }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: mode.systemImage).font(.system(size: 10.5, weight: .semibold))
                            Text(mode.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                            Text("\(count)")
                                .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).monospacedDigit()
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                        }
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                        .padding(.horizontal, 9).padding(.vertical, 4.5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentPrimarySoft.opacity(0.65) : Color.clear))
                    }.buttonStyle(PlumePressButtonStyle())
                }
            }
            Spacer()
            PlumeSubtlePillButton(
                title: l("refiner.subject.toggle_edit"),
                systemImage: showSubjectEditor ? "chevron.up" : "textformat",
                prominentTint: showSubjectEditor ? palette.accentPrimary.opacity(0.85) : nil,
                horizontalPadding: 9
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showSubjectEditor.toggle() }
            }
            PlumeSubtlePillButton(
                title: isSavingToCache ? l("refiner.saving_btn") : l("refiner.apply_save_btn"),
                systemImage: "checkmark.circle.fill",
                prominentTint: palette.accentPrimary,
                horizontalPadding: 12,
                isLoading: isSavingToCache,
                isDisabled: segments.isEmpty
            ) { Task { await applyAndSaveToCache() } }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard.opacity(0.65))
    }

    private var subjectEditorBar: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(l("refiner.subject.original_label")): \(detail.summary.subject)")
                .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
            HStack(spacing: 8) {
                Text(l("refiner.subject.label")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                styledInput(TextField(l("refiner.subject.placeholder"), text: $translatedSubject), bg: palette.surfaceCard, padding: 5)
                if translatedSubject != initialSubject {
                    PlumeSubtlePillButton(title: l("refiner.subject.revert"), systemImage: "arrow.uturn.backward", horizontalPadding: 8) {
                        translatedSubject = initialSubject
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 8)
        .background(palette.surfaceSubtle.opacity(0.5))
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(l("refiner.ai_disabled.banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer()
            PlumeSubtlePillButton(title: l("refiner.ai_disabled.open_settings"), prominentTint: palette.accentPrimary, horizontalPadding: 9) {
                store.selectedSettingsTab = .ai; dismiss(); openSettings()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 7)
        .background(palette.accentAiSoft.opacity(0.55))
    }

    private func errorBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12)).foregroundStyle(palette.accentWarning)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
            Spacer()
            PlumeIconButton(systemImage: "xmark", size: 20, iconSize: 9.5) { errorMessage = nil }
        }
        .padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 7)
        .background(palette.accentWarningSoft)
    }

    // MARK: - Left Master Segment List

    private var segmentListPane: some View {
        Group {
            if segments.isEmpty {
                AttachmentsHubEmptyState(icon: "text.alignleft", title: l("refiner.title"), subtitle: l("refiner.segment.empty_email"))
            } else if filteredSegments.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "checkmark.seal").font(.system(size: 24)).foregroundStyle(palette.accentSuccess)
                    Text(l("refiner.segment.empty_filter")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                    PlumeSubtlePillButton(title: l("refiner.segment.show_all"), horizontalPadding: 10) { filterMode = .all }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ForEach(filteredSegments) { segmentCard($0) }
                    }.padding(PlumeMetrics.space4)
                }
            }
        }
    }

    private func segmentCard(_ segment: EditableTranslationSegment) -> some View {
        let isSelected = selectedSegmentId == segment.id
        let isDiffOpen = diffSegmentIds.contains(segment.id)
        let accentBar: Color? = segment.factDrift.hasDrift ? palette.accentWarning : (segment.isEdited ? palette.accentPrimary : (isSelected ? palette.accentAi : nil))

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12),
            elevation: isSelected ? .floating : .card,
            accentBarColor: accentBar,
            borderColor: isSelected ? palette.accentPrimary.opacity(0.60) : nil
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(lf("refiner.segment.badge", Int64(segment.id + 1)))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                        .foregroundStyle(isSelected ? palette.inkOnAccent : palette.inkSecondary)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(Capsule().fill(isSelected ? palette.accentPrimary : palette.surfaceSubtle))
                    if segment.factDrift.hasDrift { kpiBadge(l("refiner.segment.drift_badge"), fg: palette.accentWarning, bg: palette.accentWarningSoft) }
                    if segment.isEdited { kpiBadge(l("refiner.segment.edited_badge"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft) }
                    ForEach(segment.glossaryHits.prefix(3), id: \.self) { kpiBadge($0, fg: palette.accentAi, bg: palette.accentAiSoft) }
                    if segment.isRefining { ProgressView().controlSize(.mini).scaleEffect(0.75) }
                    Spacer()
                    if segment.isEdited {
                        Button {
                            if isDiffOpen { diffSegmentIds.remove(segment.id) } else { diffSegmentIds.insert(segment.id) }
                        } label: {
                            kpiBadge(isDiffOpen ? l("refiner.segment.hide_diff") : l("refiner.segment.show_diff"), fg: palette.accentAi, bg: palette.accentAiSoft)
                        }.buttonStyle(PlumePressButtonStyle())
                        Button { revertSegment(id: segment.id) } label: {
                            HStack(spacing: 3) {
                                Image(systemName: "arrow.uturn.backward").font(.system(size: 9.5, weight: .semibold))
                                Text(l("refiner.segment.revert")).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
                            }
                            .foregroundStyle(palette.inkSecondary).padding(.horizontal, 7).padding(.vertical, 2)
                            .background(Capsule().fill(palette.surfaceSubtle))
                        }.buttonStyle(PlumePressButtonStyle())
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("refiner.segment.original_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                    Text(segment.original).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }

                if segment.factDrift.hasDrift {
                    VStack(alignment: .leading, spacing: 2) {
                        if !segment.factDrift.missingInTranslation.isEmpty {
                            Text(lf("refiner.drift.missing", segment.factDrift.missingInTranslation.joined(separator: ", ")))
                                .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
                        }
                        if !segment.factDrift.extraInTranslation.isEmpty {
                            Text(lf("refiner.drift.extra", segment.factDrift.extraInTranslation.joined(separator: ", ")))
                                .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
                        }
                    }
                    .padding(.horizontal, 8).padding(.vertical, 5).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft.opacity(0.65)))
                }

                if isDiffOpen && segment.isEdited {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(l("refiner.segment.before_label")): \(segment.initialTranslated)")
                            .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                        Text("\(l("refiner.segment.after_label")): \(segment.currentTranslated)")
                            .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentPrimary)
                    }
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("refiner.segment.translated_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                    TextField(l("refiner.segment.translated_placeholder"), text: translationBinding(for: segment.id), axis: .vertical)
                        .lineLimit(2...10).textFieldStyle(.plain).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                        .padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                        .onTapGesture { selectedSegmentId = segment.id }
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { selectedSegmentId = segment.id }
    }

    // MARK: - Right Segment AI Inspector Rail

    private var inspectorRail: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3 + 2) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(l("refiner.inspector.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Spacer()
                    if let activeSegment {
                        kpiBadge(lf("refiner.inspector.segment_heading", Int64(activeSegment.id + 1)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                }
                if let activeSegment {
                    inspectorRefinementCard(activeSegment)
                    inspectorNuanceCard(activeSegment)
                    inspectorGlossaryLockCard(activeSegment)
                } else {
                    PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
                        Text(l("refiner.inspector.select_prompt")).plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }.padding(PlumeMetrics.space4)
        }.background(palette.surfaceCard.opacity(0.45))
    }

    private func inspectorRefinementCard(_ segment: EditableTranslationSegment) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12), elevation: .card) {
            VStack(alignment: .leading, spacing: 9) {
                Text(l("refiner.inspector.presets_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(SegmentRefinementPreset.allCases) { preset in
                        let isChosen = selectedPreset == preset
                        Button { selectedPreset = (isChosen ? nil : preset) } label: {
                            HStack(spacing: 4) {
                                Image(systemName: preset.systemImage).font(.system(size: 10.5, weight: .semibold))
                                Text(preset.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption).fontWeight(isChosen ? .semibold : .medium)
                            }
                            .foregroundStyle(isChosen ? palette.inkOnAccent : palette.inkPrimary)
                            .padding(.horizontal, 8.5).padding(.vertical, 5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isChosen ? palette.accentAi : palette.surfaceSubtle))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isChosen ? Color.clear : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .help(preset.localizedDescription(localeCode: localeCode))
                    }
                }
                if let selectedPreset {
                    Text(selectedPreset.localizedDescription(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("refiner.inspector.instruction_label")).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkSecondary)
                    styledInput(TextField(l("refiner.inspector.instruction_placeholder"), text: $customInstruction, axis: .vertical).lineLimit(2...4))
                }
                PlumeSubtlePillButton(
                    title: segment.isRefining ? l("refiner.inspector.retranslating") : l("refiner.inspector.retranslate_btn"),
                    systemImage: "sparkles", prominentTint: palette.accentAi, horizontalPadding: 11, isLoading: segment.isRefining
                ) { refineSelectedSegment() }
            }
        }
    }

    private func inspectorNuanceCard(_ segment: EditableTranslationSegment) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12), elevation: .flat, accentBarColor: palette.accentAi) {
            VStack(alignment: .leading, spacing: 6) {
                Label(l("refiner.inspector.nuance_title"), systemImage: "lightbulb.fill")
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                Text((segment.culturalNote?.isEmpty == false) ? segment.culturalNote! : (segment.factDrift.hasDrift ? l("refiner.inspector.nuance_empty") : l("refiner.drift.clean_hint")))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle((segment.culturalNote?.isEmpty == false) ? palette.inkPrimary : palette.inkSecondary)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)

                if !segment.suggestedTerms.isEmpty {
                    Divider().overlay(palette.borderSubtle).padding(.vertical, 2)
                    Text(l("refiner.inspector.suggested_terms_title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        ForEach(segment.suggestedTerms) { term in
                            let alreadyLocked = isTermInGlossary(term.source)
                            Button {
                                if !alreadyLocked {
                                    lockTermIntoGlossary(source: term.source, target: term.target, preserveOriginal: term.preserveOriginal, note: term.note)
                                } else {
                                    quickGlossarySource = term.source
                                    quickGlossaryTarget = term.target
                                    quickGlossaryPreserveOriginal = term.preserveOriginal
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: alreadyLocked ? "checkmark.circle.fill" : "plus.circle").font(.system(size: 10, weight: .semibold))
                                    Text(term.source).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
                                }
                                .foregroundStyle(alreadyLocked ? palette.accentSuccess : palette.accentPrimary)
                                .padding(.horizontal, 7).padding(.vertical, 3)
                                .background(Capsule().fill(alreadyLocked ? palette.accentSuccessSoft : palette.accentPrimarySoft))
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .help(term.note.isEmpty ? term.source : term.note)
                        }
                    }
                }
            }
        }
    }

    private func inspectorGlossaryLockCard(_ segment: EditableTranslationSegment) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12), elevation: .card) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(l("refiner.glossary.title"), systemImage: "character.book.closed")
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Spacer()
                    kpiBadge(lf("refiner.kpi.glossary", Int64(glossaryStore.enabledCount)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
                Text(l("refiner.glossary.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                if !segment.glossaryHits.isEmpty {
                    Text("\(l("refiner.glossary.active_hits")): \(segment.glossaryHits.joined(separator: ", "))")
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentAi)
                }
                styledInput(TextField(l("refiner.glossary.source_placeholder"), text: $quickGlossarySource))
                Toggle(l("refiner.glossary.preserve_toggle"), isOn: $quickGlossaryPreserveOriginal)
                    .toggleStyle(.switch).controlSize(.small).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                if !quickGlossaryPreserveOriginal {
                    styledInput(TextField(l("refiner.glossary.target_placeholder"), text: $quickGlossaryTarget))
                }
                HStack(spacing: 6) {
                    PlumeSubtlePillButton(title: l("refiner.glossary.lock_btn"), systemImage: "lock.fill", horizontalPadding: 9) {
                        submitQuickGlossaryLock(andRetranslate: false)
                    }
                    PlumeSubtlePillButton(
                        title: l("refiner.glossary.lock_and_retranslate"),
                        systemImage: "arrow.triangle.2.circlepath", prominentTint: palette.accentPrimary, horizontalPadding: 9
                    ) { submitQuickGlossaryLock(andRetranslate: true) }
                }
            }
        }
    }

    // MARK: - Small Helpers & Actions

    private func styledInput<Field: View>(_ field: Field, bg: Color? = nil, padding: CGFloat = 7) -> some View {
        field.textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
            .padding(padding)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg ?? palette.canvasDetail))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func kpiBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).monospacedDigit()
            .foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(bg))
    }

    private func feedbackStrip(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentSuccess)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
            Spacer()
        }.padding(.horizontal, PlumeMetrics.space5).padding(.vertical, 8).background(palette.surfaceCard)
    }

    private func translationBinding(for segmentId: Int) -> Binding<String> {
        Binding(
            get: { segments.first(where: { $0.id == segmentId })?.currentTranslated ?? "" },
            set: { updateSegmentText(id: segmentId, newText: $0) }
        )
    }

    private func loadInitialSegments() {
        store.configureTranslationGlossaryForCurrentMode()
        let built = TranslationSegmentRefinerEngine.buildSegments(
            from: store.activeTranslation, detail: detail, target: targetLanguage,
            glossary: glossaryStore.entries, isDemo: isDemoActive, localeCode: localeCode
        )
        initialSubject = built.subject
        translatedSubject = built.subject
        segments = built.segments
        diffSegmentIds.removeAll()
        errorMessage = nil
        selectedSegmentId = built.segments.first(where: { $0.factDrift.hasDrift })?.id ?? built.segments.first?.id
    }

    private func updateSegmentText(id: Int, newText: String) {
        guard let idx = segments.firstIndex(where: { $0.id == id }) else { return }
        segments[idx].currentTranslated = newText
        segments[idx].isEdited = segments[idx].hasModifiedText
        segments[idx].factDrift = TranslationSegmentRefinerEngine.auditFactDrift(original: segments[idx].original, translated: newText)
        segments[idx].glossaryHits = TranslationSegmentRefinerEngine.detectGlossaryHits(
            original: segments[idx].original, translated: newText, glossary: glossaryStore.entries
        )
    }

    private func revertSegment(id: Int) {
        guard let idx = segments.firstIndex(where: { $0.id == id }) else { return }
        let initial = segments[idx].initialTranslated
        segments[idx].currentTranslated = initial
        segments[idx].isEdited = false
        segments[idx].culturalNote = nil
        segments[idx].lastAppliedPreset = nil
        segments[idx].factDrift = TranslationSegmentRefinerEngine.auditFactDrift(original: segments[idx].original, translated: initial)
        segments[idx].glossaryHits = TranslationSegmentRefinerEngine.detectGlossaryHits(
            original: segments[idx].original, translated: initial, glossary: glossaryStore.entries
        )
        diffSegmentIds.remove(id)
        showTransientFeedback(lf("refiner.toast.segment_reverted", Int64(id + 1)))
    }

    private func isTermInGlossary(_ source: String) -> Bool {
        let key = source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return glossaryStore.entries.contains { $0.source.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == key }
    }

    private func refreshAllGlossaryAudits() {
        for idx in segments.indices {
            segments[idx].glossaryHits = TranslationSegmentRefinerEngine.detectGlossaryHits(
                original: segments[idx].original, translated: segments[idx].currentTranslated, glossary: glossaryStore.entries
            )
        }
    }

    private func lockTermIntoGlossary(source: String, target: String, preserveOriginal: Bool, note: String) {
        guard glossaryStore.addEntry(source: source, target: preserveOriginal ? "" : target, preserveOriginal: preserveOriginal, note: note) else {
            errorMessage = l("refiner.glossary.invalid_source"); return
        }
        errorMessage = nil
        refreshAllGlossaryAudits()
        let msg = lf("refiner.glossary.locked_toast", source.trimmingCharacters(in: .whitespacesAndNewlines))
        showTransientFeedback(msg)
        store.showActionToast(msg)
    }

    private func submitQuickGlossaryLock(andRetranslate: Bool) {
        let trimmed = quickGlossarySource.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { errorMessage = l("refiner.glossary.invalid_source"); return }
        lockTermIntoGlossary(source: trimmed, target: quickGlossaryTarget, preserveOriginal: quickGlossaryPreserveOriginal, note: "")
        quickGlossarySource = ""
        quickGlossaryTarget = ""
        if andRetranslate { refineSelectedSegment() }
    }

    private func refineSelectedSegment() {
        guard let segId = selectedSegmentId, let idx = segments.firstIndex(where: { $0.id == segId }) else { return }
        let targetSeg = segments[idx]
        guard !targetSeg.original.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            errorMessage = l("refiner.error.empty_segment"); return
        }
        activeRefineTasks[segId]?.cancel()
        errorMessage = nil
        segments[idx].isRefining = true

        if !isAiEnabled || isDemoActive {
            let demoRes = TranslationSegmentRefinerEngine.demoRefineSegment(
                segment: targetSeg, allSegments: segments, preset: selectedPreset,
                customInstruction: customInstruction, target: targetLanguage,
                glossary: glossaryStore.entries, localeCode: localeCode
            )
            applyRefinementResult(demoRes, toSegmentId: segId, preset: selectedPreset)
            return
        }

        let snapshotSegments = segments, presetSnapshot = selectedPreset, targetSnapshot = targetLanguage
        let glossaryParams = glossaryStore.rpcGlossaryParams
        let sysPrompt = TranslationSegmentRefinerEngine.buildSegmentSystemPrompt(
            targetLanguage: targetSnapshot, tone: store.activeTranslationTone, glossary: glossaryParams, localeCode: localeCode
        )
        let userPrompt = TranslationSegmentRefinerEngine.buildSegmentUserPrompt(
            segments: snapshotSegments, targetIndex: idx, preset: presetSnapshot,
            customInstruction: customInstruction, targetLanguage: targetSnapshot, glossary: glossaryParams, localeCode: localeCode
        )
        let uiAiLang = localeCode.lowercased().hasPrefix("zh") ? "zh-CN" : "en"
        let client = store.client

        activeRefineTasks[segId] = Task {
            do {
                let res = try await client.aiCompleteText(
                    system: sysPrompt, prompt: userPrompt, scenario: "translation",
                    outputLanguage: uiAiLang, responseFormat: "json", glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }
                let parsed = TranslationSegmentRefinerEngine.parseSegmentRefinementResponse(res.text, fallbackOriginal: targetSeg.original)
                applyRefinementResult(parsed, toSegmentId: segId, preset: presetSnapshot)
            } catch {
                guard !Task.isCancelled else { return }
                if let currentIdx = segments.firstIndex(where: { $0.id == segId }) { segments[currentIdx].isRefining = false }
                errorMessage = lf("refiner.error.refine_failed", error.localizedDescription)
            }
            activeRefineTasks.removeValue(forKey: segId)
        }
    }

    private func applyRefinementResult(_ result: SegmentRefinementResult, toSegmentId segId: Int, preset: SegmentRefinementPreset?) {
        guard let idx = segments.firstIndex(where: { $0.id == segId }) else { return }
        segments[idx].currentTranslated = result.refinedText
        segments[idx].culturalNote = result.culturalNote
        if !result.suggestedTerms.isEmpty { segments[idx].suggestedTerms = result.suggestedTerms }
        segments[idx].lastAppliedPreset = preset
        segments[idx].isRefining = false
        segments[idx].isEdited = segments[idx].hasModifiedText
        segments[idx].factDrift = TranslationSegmentRefinerEngine.auditFactDrift(original: segments[idx].original, translated: result.refinedText)
        segments[idx].glossaryHits = TranslationSegmentRefinerEngine.detectGlossaryHits(
            original: segments[idx].original, translated: result.refinedText, glossary: glossaryStore.entries
        )
        if segments[idx].isEdited { diffSegmentIds.insert(segId) }
        showTransientFeedback(lf("refiner.toast.segment_refined", Int64(segId + 1)))
    }

    private func applyAndSaveToCache() async {
        guard !segments.isEmpty else { return }
        isSavingToCache = true
        defer { isSavingToCache = false }

        let effectiveEngine: TranslationEngine = store.activeTranslation?.engine ?? (isAiEnabled ? .ai : store.activeTranslationEngine)
        let updated = TranslationSegmentRefinerEngine.buildUpdatedTranslationResult(
            base: store.activeTranslation, detail: detail, subject: translatedSubject,
            segments: segments, target: targetLanguage, engine: effectiveEngine
        )
        let cacheKey = store.translationCacheKey(
            messageId: detail.summary.id, engine: effectiveEngine, target: targetLanguage, tone: store.activeTranslationTone
        )
        store.activeTranslationEngine = effectiveEngine
        store.activeTranslationTarget = targetLanguage
        store.activeTranslation = updated
        store.translationCache[cacheKey] = updated
        store.showTranslationBar = true
        store.translationLoading = false
        store.translationError = nil
        if store.translationDisplayMode == .original { store.translationDisplayMode = .bilingual }

        if let json = TranslationSegmentRefinerEngine.encodeTranslationResultJson(updated) {
            try? await store.client.setTranslationCache(key: cacheKey, contentJson: json)
        }
        store.showActionToast(l("refiner.toast.saved_cache"))
        dismiss()
    }

    private func showTransientFeedback(_ text: String) {
        feedbackTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { feedbackMessage = text }
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(3.2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { feedbackMessage = nil }
        }
    }
}
