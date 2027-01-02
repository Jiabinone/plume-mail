import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

struct QuickActionMacrosStudioSheetView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var selectedMacroId: String? = nil
    @State var isCreatingNew: Bool = false
    @State var draft: QuickActionMacro = QuickActionMacro(
        name: "",
        steps: [QuickActionStep(kind: .markRead)]
    )

    // AI Macro Architect & Safety Auditor State
    @State var showAiAuditDrawer: Bool = false
    @State var showAiArchitectSheet: Bool = false
    @State var aiAuditLanguage: TranslationTargetLanguage = .en
    @State var aiAuditReport: QuickMacroAuditReport? = nil
    @State var isRunningAiAudit: Bool = false
    @State var aiAuditError: String? = nil
    @State var aiAuditTask: Task<Void, Never>? = nil
    @State var showSecondaryAuditSummary: Bool = false
    @State var copiedPlaybookFeedback: Bool = false
    @State var playbookCopyTask: Task<Void, Never>? = nil

    var localeCode: String { store.effectiveLocaleCode }
    var macros: [QuickActionMacro] { store.quickActionMacros }

    private var validation: QuickActionMacroValidationResult {
        QuickActionMacroEngine.validate(draft, existingCount: macros.count, isNew: isCreatingNew)
    }

    private var orderedPreviewSteps: [QuickActionStep] {
        QuickActionMacroEngine.executionOrder(for: draft.steps)
    }

    private var dryRunSummaryText: String {
        let stepCount = Int64(orderedPreviewSteps.count)
        let targetCount = Int64(store.quickMacroTargetMessages.count)
        if targetCount == 0 {
            return QuickActionMacroL10n.format("macro.studio.dry_run_unselected", localeCode: localeCode, stepCount)
        }
        if targetCount == 1 {
            return QuickActionMacroL10n.format("macro.studio.dry_run_one", localeCode: localeCode, stepCount)
        }
        return QuickActionMacroL10n.format("macro.studio.dry_run_selected", localeCode: localeCode, stepCount, targetCount)
    }

    private func l(_ key: String) -> String {
        QuickActionMacroL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                sidebarList.frame(width: 214).background(palette.canvasList)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                editorPane.frame(maxWidth: .infinity, maxHeight: .infinity).background(palette.canvasDetail)
            }
        }
        .frame(width: 760, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            initializeAiAuditLanguage()
            syncInitialSelection()
        }
        .onDisappear {
            aiAuditTask?.cancel()
            playbookCopyTask?.cancel()
        }
        .onChange(of: draft) { _, _ in
            if showAiAuditDrawer {
                scheduleAiAudit(forceRefresh: false)
            }
        }
        .onChange(of: aiAuditLanguage) { _, _ in
            if showAiAuditDrawer {
                scheduleAiAudit(forceRefresh: true)
            }
        }
        .sheet(isPresented: $showAiArchitectSheet) {
            aiArchitectSheetContent
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                            .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                    )
                Image(systemName: "bolt.horizontal.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("macro.studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("macro.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }

            Spacer()

            aiHeaderPills

            headerPillButton(title: l("macro.studio.reset"), ink: palette.inkSecondary) {
                store.resetQuickMacrosToDefaults()
                isCreatingNew = false
                if let first = store.quickActionMacros.first { loadDraft(from: first) }
            }

            headerPillButton(title: l("macro.studio.close"), ink: palette.inkPrimary) {
                dismiss()
            }
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private func headerPillButton(title: String, ink: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(ink)
                .padding(.horizontal, 11)
                .padding(.vertical, 5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
    }

    // MARK: - Sidebar

    private var sidebarList: some View {
        VStack(spacing: 0) {
            Button {
                startNewDraft()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "plus.circle.fill").font(.system(size: 12, weight: .semibold))
                    Text(l("macro.studio.new")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    Spacer()
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
            }
            .buttonStyle(PlumePressButtonStyle())
            .disabled(macros.count >= QuickActionMacroEngine.maxSavedMacros)
            .padding(10)

            ScrollView {
                VStack(spacing: 4) {
                    ForEach(macros) { macro in sidebarRow(macro) }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
            }

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            HStack(spacing: 6) {
                Button {
                    if let selectedMacroId, let copy = store.duplicateQuickMacro(id: selectedMacroId) {
                        loadDraft(from: copy)
                    }
                } label: {
                    Label(l("macro.studio.duplicate"), systemImage: "doc.on.doc").plumeFont(PlumeTypography.caption)
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(isCreatingNew || selectedMacroId == nil || macros.count >= QuickActionMacroEngine.maxSavedMacros)

                Spacer()

                Button(role: .destructive) {
                    deleteSelectedMacro()
                } label: {
                    Label(l("macro.studio.delete"), systemImage: "trash")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentDanger)
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(isCreatingNew || selectedMacroId == nil)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
    }

    private func sidebarRow(_ macro: QuickActionMacro) -> some View {
        let isSelected = !isCreatingNew && selectedMacroId == macro.id
        let accent = macro.accentToken.foregroundColor(in: palette)
        return Button {
            loadDraft(from: macro)
        } label: {
            HStack(spacing: 8) {
                Image(systemName: macro.systemImage)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 20, height: 20)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(macro.accentToken.softBackground(in: palette))
                    )
                VStack(alignment: .leading, spacing: 1) {
                    Text(macro.name)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Text(QuickActionMacroL10n.format("macro.popover.steps_count", localeCode: localeCode, Int64(macro.steps.count)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        if macro.isBuiltIn {
                            Text("· \(l("macro.studio.builtin_tag"))")
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                        }
                    }
                }
                Spacer(minLength: 2)
                if macro.hasDestructiveStep {
                    Circle().fill(palette.accentDanger).frame(width: 6, height: 6)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.surfaceSelection : .clear))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.surfaceSelectionBorder : .clear, lineWidth: 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Editor Pane

    private var editorPane: some View {
        VStack(spacing: 0) {
            if showAiAuditDrawer {
                aiAuditorDrawerSection
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    identitySection
                    stepsSection
                    if !validation.isValid { validationBanner }
                    executionPreviewSection
                }
                .padding(16)
            }
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            editorFooter
        }
    }

    private var identitySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(l("macro.studio.name_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                if draft.isBuiltIn {
                    Text(l("macro.studio.builtin_tag"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceSubtle))
                }
            }

            TextField(l("macro.studio.name_placeholder"), text: $draft.name)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.callout)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderStrong, lineWidth: 1))

            VStack(alignment: .leading, spacing: 6) {
                Text(l("macro.studio.icon_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                HStack(spacing: 4) {
                    ForEach(QuickActionMacro.curatedIcons, id: \.self) { iconName in
                        let active = draft.systemImage == iconName
                        let fg = draft.accentToken.foregroundColor(in: palette)
                        Button { draft.systemImage = iconName } label: {
                            Image(systemName: iconName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(active ? fg : palette.inkSecondary)
                                .frame(width: 24, height: 24)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                        .fill(active ? draft.accentToken.softBackground(in: palette) : palette.surfaceCard)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                        .strokeBorder(active ? fg.opacity(0.45) : palette.borderSubtle, lineWidth: 1)
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                    }
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(l("macro.studio.accent_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                HStack(spacing: 6) {
                    ForEach(QuickActionAccentToken.allCases) { token in
                        let selected = draft.accentToken == token
                        let fg = token.foregroundColor(in: palette)
                        Button { draft.accentToken = token } label: {
                            HStack(spacing: 5) {
                                Circle().fill(fg).frame(width: 8, height: 8)
                                Text(token.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(selected ? .semibold : .medium)
                                    .foregroundStyle(selected ? fg : palette.inkSecondary)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(selected ? token.softBackground(in: palette) : palette.surfaceCard))
                            .overlay(Capsule().strokeBorder(selected ? fg.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                    }
                }
            }
        }
    }

    private var stepsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(
                    QuickActionMacroL10n.format(
                        "macro.studio.steps_header",
                        localeCode: localeCode,
                        Int64(draft.steps.count),
                        Int64(QuickActionMacroEngine.maxStepsPerMacro)
                    )
                )
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

                Spacer()

                Menu {
                    ForEach(Array(QuickActionStepKind.pickerTemplates.enumerated()), id: \.offset) { _, template in
                        Button {
                            guard draft.steps.count < QuickActionMacroEngine.maxStepsPerMacro else { return }
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                draft.steps.append(QuickActionStep(kind: template))
                            }
                        } label: {
                            Label(template.pickerLabel(localeCode: localeCode), systemImage: template.systemImage)
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus").font(.system(size: 10.5, weight: .semibold))
                        Text(l("macro.studio.add_step")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .disabled(draft.steps.count >= QuickActionMacroEngine.maxStepsPerMacro)
            }

            VStack(spacing: 6) {
                ForEach(Array(draft.steps.enumerated()), id: \.element.id) { index, step in
                    stepEditorRow(index: index, step: step)
                }
            }
        }
    }

    private func stepEditorRow(index: Int, step: QuickActionStep) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text("\(index + 1)")
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(width: 16)
                Image(systemName: step.kind.systemImage)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(step.kind.isDestructive ? palette.accentDanger : palette.accentPrimary)
                    .frame(width: 18)
                Text(step.kind.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(step.kind.isDestructive ? palette.accentDanger : palette.inkPrimary)

                Spacer()
                stepParameterControl(index: index, kind: step.kind)

                stepReorderButton(systemImage: "chevron.up", disabled: index == 0, help: l("macro.studio.move_up")) {
                    moveDraftStep(at: index, direction: -1)
                }
                stepReorderButton(
                    systemImage: "chevron.down",
                    disabled: index >= draft.steps.count - 1,
                    help: l("macro.studio.move_down")
                ) {
                    moveDraftStep(at: index, direction: 1)
                }

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        draft.steps.remove(at: index)
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .help(l("macro.studio.remove_step"))
            }

            if case .applyLabel(let labelName) = step.kind {
                labelStepInputRow(index: index, labelName: labelName)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(step.kind.isDestructive ? palette.accentDanger.opacity(0.28) : palette.borderSubtle, lineWidth: 1)
        )
    }

    private func stepReorderButton(systemImage: String, disabled: Bool, help: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(disabled ? palette.inkTertiary.opacity(0.4) : palette.inkSecondary)
                .frame(width: 22, height: 22)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(help)
    }

    @ViewBuilder
    private func stepParameterControl(index: Int, kind: QuickActionStepKind) -> some View {
        switch kind {
        case .snoozeHours(let hours):
            Stepper(
                value: Binding(
                    get: { hours },
                    set: { draft.steps[index].kind = QuickActionStepKind.snoozeHours(hours: $0).normalized() }
                ),
                in: QuickActionStepKind.snoozeHoursRange
            ) {
                Text("\(hours)h").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            }
            .controlSize(.small)
            .fixedSize()
        case .followUpDays(let days):
            Stepper(
                value: Binding(
                    get: { days },
                    set: { draft.steps[index].kind = QuickActionStepKind.followUpDays(days: $0).normalized() }
                ),
                in: QuickActionStepKind.followUpDaysRange
            ) {
                Text("+\(days)d").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            }
            .controlSize(.small)
            .fixedSize()
        default:
            EmptyView()
        }
    }

    private func labelStepInputRow(index: Int, labelName: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            TextField(
                l("macro.studio.param.label_placeholder"),
                text: Binding(
                    get: { labelName },
                    set: { draft.steps[index].kind = .applyLabel(labelName: $0) }
                )
            )
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.caption)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.canvasDetail))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))

            if !store.labels.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(store.labels.prefix(6)) { label in
                            Button { draft.steps[index].kind = .applyLabel(labelName: label.name) } label: {
                                Text(label.name)
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(palette.surfaceSubtle))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(.leading, 24)
    }

    private var validationBanner: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(validation.issues.enumerated()), id: \.offset) { _, issue in
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentDanger)
                    Text(issue.localizedMessage(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentDanger)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 1))
    }

    private var executionPreviewSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(l("macro.studio.order_preview"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(Array(orderedPreviewSteps.enumerated()), id: \.element.id) { idx, step in
                    HStack(spacing: 4) {
                        Image(systemName: step.kind.systemImage).font(.system(size: 10, weight: .medium))
                        Text(step.kind.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(step.kind.isDestructive ? palette.accentDanger : palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(step.kind.isDestructive ? palette.accentDangerSoft : palette.surfaceCard))
                    .overlay(Capsule().strokeBorder(step.kind.isDestructive ? palette.accentDanger.opacity(0.32) : palette.borderSubtle, lineWidth: 0.75))

                    if idx < orderedPreviewSteps.count - 1 {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(10)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var editorFooter: some View {
        HStack(spacing: 8) {
            Text(dryRunSummaryText)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)

            Spacer()

            Button { saveDraft(runAfter: false) } label: {
                Text(l("macro.studio.save"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(validation.isValid ? palette.accentPrimary : palette.inkTertiary.opacity(0.4))
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .disabled(!validation.isValid)

            if !store.quickMacroTargetMessages.isEmpty {
                Button { saveDraft(runAfter: true) } label: {
                    Text(l("macro.studio.save_and_run"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentPrimary.opacity(0.32), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(!validation.isValid || store.isRunningQuickMacro)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(palette.canvasDetail)
    }

    // MARK: - Actions

    private func syncInitialSelection() {
        if let first = macros.first { loadDraft(from: first) } else { startNewDraft() }
    }

    private func loadDraft(from macro: QuickActionMacro) {
        isCreatingNew = false
        selectedMacroId = macro.id
        draft = macro
    }

    private func startNewDraft() {
        isCreatingNew = true
        selectedMacroId = nil
        draft = QuickActionMacro(
            id: UUID().uuidString,
            name: "",
            systemImage: "bolt.fill",
            accentToken: .primary,
            steps: [QuickActionStep(kind: .markRead)],
            isBuiltIn: false
        )
    }

    private func moveDraftStep(at index: Int, direction: Int) {
        let target = index + direction
        guard draft.steps.indices.contains(index), draft.steps.indices.contains(target) else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            draft.steps.swapAt(index, target)
        }
    }

    private func deleteSelectedMacro() {
        guard let id = selectedMacroId else { return }
        store.deleteQuickMacro(id: id)
        if let first = store.quickActionMacros.first { loadDraft(from: first) } else { startNewDraft() }
    }

    private func saveDraft(runAfter: Bool) {
        let result = store.saveQuickMacro(draft)
        guard result.isValid else { return }
        isCreatingNew = false
        selectedMacroId = draft.id
        if let saved = store.quickActionMacros.first(where: { $0.id == draft.id }) {
            draft = saved
            if runAfter {
                dismiss()
                Task { await store.runQuickMacro(saved) }
            }
        }
    }
}
