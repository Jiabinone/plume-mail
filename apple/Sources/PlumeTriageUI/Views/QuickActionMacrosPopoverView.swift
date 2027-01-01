import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

package extension QuickActionAccentToken {
    func foregroundColor(in palette: PlumePalette) -> Color {
        switch self {
        case .primary: palette.accentPrimary
        case .success: palette.accentSuccess
        case .warning: palette.accentWarning
        case .ai: palette.accentAi
        case .star: palette.accentStar
        case .danger: palette.accentDanger
        }
    }

    func softBackground(in palette: PlumePalette) -> Color {
        switch self {
        case .primary: palette.accentPrimarySoft
        case .success: palette.accentSuccessSoft
        case .warning: palette.accentWarningSoft
        case .ai: palette.accentAiSoft
        case .star: palette.accentStarSoft
        case .danger: palette.accentDangerSoft
        }
    }
}

package struct QuickActionMacrosToolbarButton: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var isPresented: Bool = false
    @State private var showStudioSheet: Bool = false

    private var helpText: String {
        QuickActionMacroL10n.string("macro.toolbar.help", localeCode: store.effectiveLocaleCode)
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        let isActive = isPresented || store.isRunningQuickMacro
        Button {
            isPresented.toggle()
        } label: {
            Image(systemName: "bolt.horizontal")
                .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
                .frame(width: 24, height: 22)
                .background(
                    Capsule().fill(isActive ? palette.accentPrimarySoft : palette.surfaceSubtle)
                )
                .overlay(
                    Capsule().strokeBorder(
                        isActive
                            ? palette.accentPrimary.opacity(palette.isDark ? 0.38 : 0.26)
                            : (palette.increasedContrast ? palette.borderStrong : palette.borderSubtle),
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(helpText)
        .accessibilityLabel(helpText)
        .popover(isPresented: $isPresented, arrowEdge: .bottom) {
            QuickActionMacrosPopoverView(
                store: store,
                isPresented: $isPresented,
                showStudioSheet: $showStudioSheet
            )
            .presentationBackground(palette.surfaceCard)
        }
        .sheet(isPresented: $showStudioSheet) {
            QuickActionMacrosStudioSheetView(store: store)
        }
    }
}

struct QuickActionMacrosPopoverView: View {
    @Bindable var store: AppStore
    @Binding var isPresented: Bool
    @Binding var showStudioSheet: Bool

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var hoveredMacroId: String? = nil
    @State private var confirmingDestructiveMacroId: String? = nil

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private var targets: [MessageSummary] {
        store.quickMacroTargetMessages
    }

    private var targetBadgeText: String {
        switch targets.count {
        case 0:
            QuickActionMacroL10n.string("macro.popover.target_none", localeCode: localeCode)
        case 1:
            QuickActionMacroL10n.string("macro.popover.target_one", localeCode: localeCode)
        default:
            QuickActionMacroL10n.format("macro.popover.target_many", localeCode: localeCode, Int64(targets.count))
        }
    }

    var body: some View {
        let macros = store.quickActionMacros
        VStack(alignment: .leading, spacing: 10) {
            headerRow

            if macros.isEmpty {
                Text(QuickActionMacroL10n.string("macro.popover.empty", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(macros) { macro in
                            macroCard(macro)
                        }
                    }
                }
                .frame(maxHeight: 280)
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            footerRow
        }
        .padding(12)
        .frame(width: 332)
        .background(palette.surfaceCard)
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            Text(QuickActionMacroL10n.string("macro.popover.title", localeCode: localeCode))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)

            Spacer()

            let hasTargets = !targets.isEmpty
            Text(targetBadgeText)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(hasTargets ? palette.accentPrimary : palette.inkTertiary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(hasTargets ? palette.accentPrimarySoft : palette.surfaceSubtle)
                )
                .overlay(
                    Capsule().strokeBorder(
                        hasTargets
                            ? palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22)
                            : palette.borderSubtle,
                        lineWidth: 0.75
                    )
                )
        }
    }

    private func macroCard(_ macro: QuickActionMacro) -> some View {
        let isHovered = hoveredMacroId == macro.id
        let isConfirming = confirmingDestructiveMacroId == macro.id
        let isRunningThis = store.quickActionMacroRuntime.runningMacroId == macro.id
        let orderedSteps = QuickActionMacroEngine.executionOrder(for: macro.steps)
        let accent = macro.accentToken.foregroundColor(in: palette)
        let accentSoft = macro.accentToken.softBackground(in: palette)
        let canExecute = !targets.isEmpty && !store.isRunningQuickMacro

        return VStack(alignment: .leading, spacing: 6) {
            Button {
                guard canExecute else { return }
                if macro.hasDestructiveStep {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        confirmingDestructiveMacroId = isConfirming ? nil : macro.id
                    }
                } else {
                    isPresented = false
                    Task { await store.runQuickMacro(macro) }
                }
            } label: {
                HStack(spacing: 9) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(accentSoft)
                        Image(systemName: macro.systemImage)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                    .frame(width: 28, height: 28)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 5) {
                            Text(macro.name)
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .foregroundStyle(canExecute ? palette.inkPrimary : palette.inkSecondary)
                                .lineLimit(1)

                            if macro.hasDestructiveStep {
                                Text(QuickActionMacroL10n.string("macro.popover.destructive_badge", localeCode: localeCode))
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(palette.accentDanger)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(palette.accentDangerSoft))
                            }
                        }

                        HStack(spacing: 4) {
                            ForEach(Array(orderedSteps.enumerated()), id: \.element.id) { idx, step in
                                Image(systemName: step.kind.systemImage)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(
                                        step.kind.isDestructive ? palette.accentDanger : palette.inkSecondary
                                    )
                                if idx < orderedSteps.count - 1 {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 7.5, weight: .semibold))
                                        .foregroundStyle(palette.inkTertiary)
                                }
                            }

                            Text("·")
                                .foregroundStyle(palette.inkTertiary)

                            Text(
                                QuickActionMacroL10n.format(
                                    "macro.popover.steps_count",
                                    localeCode: localeCode,
                                    Int64(orderedSteps.count)
                                )
                            )
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        }
                    }

                    Spacer(minLength: 4)

                    if isRunningThis {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.65)
                    } else {
                        Image(systemName: macro.hasDestructiveStep ? "exclamationmark.shield" : "play.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(
                                canExecute
                                    ? (isHovered ? accent : palette.inkTertiary)
                                    : palette.inkTertiary.opacity(0.5)
                            )
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canExecute)

            if isConfirming {
                HStack(spacing: 6) {
                    Spacer()

                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            confirmingDestructiveMacroId = nil
                        }
                    } label: {
                        Text(QuickActionMacroL10n.string("macro.popover.destructive_cancel", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.surfaceSubtle))
                    }
                    .buttonStyle(PlumePressButtonStyle())

                    Button(role: .destructive) {
                        confirmingDestructiveMacroId = nil
                        isPresented = false
                        Task { await store.runQuickMacro(macro) }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "trash")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(QuickActionMacroL10n.string("macro.popover.destructive_confirm", localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(palette.accentDanger))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                }
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(isHovered && canExecute ? palette.surfaceHover : palette.surfaceCardElevated)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(
                    isConfirming
                        ? palette.accentDanger.opacity(palette.isDark ? 0.50 : 0.36)
                        : (isHovered && canExecute ? accent.opacity(0.32) : palette.borderSubtle),
                    lineWidth: 1
                )
        )
        .onHover { hovering in
            hoveredMacroId = hovering ? macro.id : (hoveredMacroId == macro.id ? nil : hoveredMacroId)
        }
    }

    private var footerRow: some View {
        Button {
            isPresented = false
            showStudioSheet = true
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 11, weight: .medium))
                Text(QuickActionMacroL10n.string("macro.popover.manage", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentPrimarySoft.opacity(0.65))
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }
}
