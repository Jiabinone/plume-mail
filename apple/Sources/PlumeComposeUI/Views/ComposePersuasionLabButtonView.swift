import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact Atelier capsule trigger mounted in the compose body studio header row,
/// providing ambient ask-clarity signaling and launching the Bilingual Persuasion Lab Sheet.
package struct ComposePersuasionLabButtonView: View {
    package let store: AppStore
    package let onApplyDraft: (_ newSubject: String?, _ newEditableBody: String) -> Void
    package let onRestoreSnapshot: (_ subject: String, _ body: String) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showStudio: Bool = false
    @State private var undoSnapshot: ComposePersuasionApplyUndoSnapshot? = nil

    package init(
        store: AppStore,
        onApplyDraft: @escaping (_ newSubject: String?, _ newEditableBody: String) -> Void,
        onRestoreSnapshot: @escaping (_ subject: String, _ body: String) -> Void
    ) {
        self.store = store
        self.onApplyDraft = onApplyDraft
        self.onRestoreSnapshot = onRestoreSnapshot
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var editableDraftBody: String {
        ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        ).editableBody
    }

    private var localMetrics: ComposePersuasionLocalMetrics {
        ComposePersuasionLabEngine.analyzeLocally(
            subject: store.composeState.subject,
            editableBody: editableDraftBody,
            localeCode: localeCode
        )
    }

    private func l(_ key: String) -> String {
        ComposePersuasionLabL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        let showAskAlert = localMetrics.askBuriedWarning && localMetrics.wordCount >= 12
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showStudio = true
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "person.wave.2.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(showAskAlert ? l("persuasion.trigger.cta_warn") : l("persuasion.trigger.cta"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                if showAskAlert {
                    Circle()
                        .fill(palette.accentWarning)
                        .frame(width: 5.5, height: 5.5)
                        .accessibilityHidden(true)
                }
            }
            .foregroundStyle(showAskAlert ? palette.accentWarning : palette.accentPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(showAskAlert ? palette.accentWarningSoft : palette.accentPrimarySoft)
            )
            .overlay(
                Capsule().strokeBorder(
                    (showAskAlert ? palette.accentWarning : palette.accentPrimary)
                        .opacity(palette.isDark ? 0.36 : 0.24),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .fixedSize()
        .help(l("persuasion.trigger.help"))
        .sheet(isPresented: $showStudio) {
            ComposePersuasionLabStudioSheetView(
                store: store,
                undoSnapshot: $undoSnapshot,
                onApplyDraft: onApplyDraft,
                onRestoreSnapshot: onRestoreSnapshot
            )
            .plumeThemeScope()
        }
    }
}
