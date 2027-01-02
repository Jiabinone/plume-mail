import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact trailing Subject-row AI trigger pill with inline one-click Undo and modal A/B Studio.
package struct ComposeSubjectAiButtonView: View {
    @Bindable package var store: AppStore
    @Binding package var subject: String
    package let bodyText: String
    package let recipientsSummary: String
    package let isDemoMode: Bool
    package let onSubjectApplied: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showStudio: Bool = false
    @State private var previousSubjectBackup: String? = nil

    package init(
        store: AppStore,
        subject: Binding<String>,
        bodyText: String,
        recipientsSummary: String,
        isDemoMode: Bool,
        onSubjectApplied: @escaping () -> Void
    ) {
        self.store = store
        self._subject = subject
        self.bodyText = bodyText
        self.recipientsSummary = recipientsSummary
        self.isDemoMode = isDemoMode
        self.onSubjectApplied = onSubjectApplied
    }

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private var canUndoSubject: Bool {
        guard let backup = previousSubjectBackup else { return false }
        return backup != subject
    }

    private func l(_ key: String) -> String {
        ComposeSubjectAiL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
        HStack(spacing: 5) {
            if canUndoSubject, let backup = previousSubjectBackup {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        subject = backup
                        previousSubjectBackup = nil
                    }
                    onSubjectApplied()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.uturn.backward")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(l("subj_ai.trigger.undo"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3.5)
                    .background(pillShape.fill(palette.surfaceSubtle))
                    .overlay(pillShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                    .contentShape(pillShape)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
                .fixedSize()
                .help(l("subj_ai.trigger.undo_help"))
            }

            Button {
                showStudio = true
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(l("subj_ai.trigger.label"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)
                        .lineLimit(1)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(pillShape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.85 : 0.72)))
                .overlay(
                    pillShape.strokeBorder(
                        palette.accentAi.opacity(palette.isDark ? 0.42 : 0.28),
                        lineWidth: 1
                    )
                )
                .contentShape(pillShape)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .fixedSize()
            .help(l("subj_ai.trigger.help"))
        }
        .sheet(isPresented: $showStudio) {
            ComposeSubjectAiStudioSheetView(
                store: store,
                currentSubject: subject,
                bodyText: bodyText,
                recipientsSummary: recipientsSummary,
                previousSubjectBackup: previousSubjectBackup,
                isDemoMode: isDemoMode,
                onApplySubject: { newSubject in
                    let trimmedNew = newSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmedNew.isEmpty else { return }
                    if subject != trimmedNew {
                        previousSubjectBackup = subject
                        subject = trimmedNew
                        onSubjectApplied()
                    }
                },
                onRestorePrevious: {
                    guard let backup = previousSubjectBackup else { return }
                    subject = backup
                    previousSubjectBackup = nil
                    onSubjectApplied()
                }
            )
            .plumeThemeScope()
        }
    }
}
