import AppKit
import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import SwiftUI

/// Inline Atelier diagnostic card rendered at the top of `MessageDetailView`
/// exclusively when the currently selected message matches a bounce / DSN / NDR report.
package struct BounceDiagnosticCardView: View {
    @Bindable package var store: AppStore
    package let item: BounceDiagnosticItem

    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var hygieneSnapshot: BounceHygieneSnapshot = .empty
    @State private var justCopiedAddress: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    @State var showAiForensicsDrawer: Bool = false
    @State var aiTargetLanguage: TranslationTargetLanguage = .en
    @State var aiAudience: BounceAiAudience = .plainLanguageUser
    @State var aiReport: BounceAiForensicReport? = nil
    @State var aiIsRunning: Bool = false
    @State var aiErrorMessage: String? = nil
    @State var aiOutreachIntent: BounceAiOutreachIntent? = nil
    @State var showAiOutreachSheet: Bool = false
    @State var aiTask: Task<Void, Never>? = nil
    @State var hasInitializedAiPrefs: Bool = false

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var bounceStore: BounceRecoveryStore { BounceRecoveryStore.shared(isDemoMode: isDemoActive) }

    private var effectiveResolutionState: BounceResolutionState {
        if hygieneSnapshot.resolvedMessageIds.contains(item.messageId) {
            return .resolved
        }
        if !item.failedRecipient.isEmpty,
           hygieneSnapshot.suppressedRecipients.contains(BounceRecoveryStore.normalizeRecipient(item.failedRecipient)) {
            return .suppressed
        }
        return item.resolutionState
    }

    private var isSuppressed: Bool {
        effectiveResolutionState == .suppressed
    }

    private var isResolved: Bool {
        effectiveResolutionState == .resolved
    }

    private var kindTint: Color {
        switch item.failureKind {
        case .hardBounce, .policyBlock: palette.accentDanger
        case .mailboxFull, .softBounce: palette.accentWarning
        case .unknown: palette.inkSecondary
        }
    }

    private var kindSoftFill: Color {
        switch item.failureKind {
        case .hardBounce, .policyBlock: palette.accentDangerSoft
        case .mailboxFull, .softBounce: palette.accentWarningSoft
        case .unknown: palette.surfaceSubtle
        }
    }


    package init(
        store: AppStore,
        item: BounceDiagnosticItem
    ) {
        self.store = store
        self.item = item
    }
    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .card,
            accentBarColor: kindTint,
            tint: kindTint
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow
                metadataRow
                if !item.diagnosticReason.isEmpty {
                    Text(item.diagnosticReason)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(BounceRecoveryL10n.string(item.recommendedActionKey, localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                actionRow
                aiForensicDrawerSlot
            }
        }
        .onAppear {
            hygieneSnapshot = bounceStore.snapshot()
            initializeAiForensicsIfNeeded()
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
            aiTask?.cancel()
            aiTask = nil
        }
        .onReceive(NotificationCenter.default.publisher(for: BounceRecoveryStore.didChangeNotification)) { _ in
            hygieneSnapshot = bounceStore.snapshot()
        }
        .sheet(isPresented: $showAiOutreachSheet) {
            aiOutreachSheetContent
        }
    }

    // MARK: - Sections

    private var headerRow: some View {
        HStack(spacing: 7) {
            HStack(spacing: 4.5) {
                Image(systemName: item.failureKind.systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(item.failureKind.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(kindTint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(kindSoftFill))
            .fixedSize(horizontal: true, vertical: false)

            if let statusBadge = item.formattedStatusBadge {
                Text(statusBadge)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                    .fixedSize(horizontal: true, vertical: false)
            }

            if let mta = item.remoteMta, !mta.isEmpty {
                Text(mta)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: PlumeMetrics.space2)

            resolutionBadge
        }
    }

    @ViewBuilder
    private var resolutionBadge: some View {
        let state = effectiveResolutionState
        let (fg, bg): (Color, Color) = switch state {
        case .open: (kindTint, kindSoftFill)
        case .suppressed: (palette.accentAi, palette.accentAiSoft)
        case .resolved: (palette.accentSuccess, palette.accentSuccessSoft)
        }

        Text(state.localizedTitle(localeCode: localeCode))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private var metadataRow: some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 5) {
                Text(BounceRecoveryL10n.string("bounce.card.recipient_label", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                Text(
                    item.failedRecipient.isEmpty
                        ? BounceRecoveryL10n.string("bounce.card.unknown_recipient", localeCode: localeCode)
                        : item.failedRecipient
                )
                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)
            }

            if !item.originalSubject.isEmpty {
                HStack(spacing: 5) {
                    Text(BounceRecoveryL10n.string("bounce.card.original_subject_label", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    Text(item.originalSubject)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: 0)
        }
    }

    private var actionRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if !item.failedRecipient.isEmpty {
                PlumeSubtlePillButton(
                    title: BounceRecoveryL10n.string(
                        justCopiedAddress ? "bounce.card.action.copied" : "bounce.card.action.copy_address",
                        localeCode: localeCode
                    ),
                    systemImage: justCopiedAddress ? "checkmark" : "doc.on.doc",
                    prominentTint: justCopiedAddress ? palette.accentSuccess : nil
                ) {
                    copyRecipientAddress()
                }
                .fixedSize(horizontal: true, vertical: false)

                PlumeSubtlePillButton(
                    title: BounceRecoveryL10n.string(
                        isSuppressed ? "bounce.card.action.unsuppress" : "bounce.card.action.suppress",
                        localeCode: localeCode
                    ),
                    systemImage: isSuppressed ? "hand.raised.slash" : "hand.raised.fill",
                    prominentTint: isSuppressed ? palette.accentAi : palette.accentDanger
                ) {
                    toggleSuppression()
                }
                .fixedSize(horizontal: true, vertical: false)
            }

            PlumeSubtlePillButton(
                title: BounceRecoveryL10n.string(
                    isResolved ? "bounce.card.action.reopen" : "bounce.card.action.resolve",
                    localeCode: localeCode
                ),
                systemImage: isResolved ? "arrow.uturn.backward" : "checkmark.circle",
                prominentTint: isResolved ? palette.inkSecondary : palette.accentSuccess
            ) {
                toggleResolved()
            }
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: PlumeMetrics.space2)

            aiForensicActionButtons

            PlumeSubtlePillButton(
                title: BounceRecoveryL10n.string("bounce.card.action.fix_resend", localeCode: localeCode),
                systemImage: "paperplane.fill",
                prominentTint: palette.accentPrimary
            ) {
                openFixAndResendCompose()
            }
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    // MARK: - Actions

    private func copyRecipientAddress() {
        let addr = item.failedRecipient
        guard !addr.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(addr, forType: .string)
        store.showActionToast(BounceRecoveryL10n.format("bounce.card.toast.copied", localeCode: localeCode, addr))
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            justCopiedAddress = true
        }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                justCopiedAddress = false
            }
        }
    }

    private func toggleSuppression() {
        let addr = item.failedRecipient
        guard !addr.isEmpty else { return }
        let nextSuppressed = !isSuppressed
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            hygieneSnapshot = bounceStore.setSuppressed(addr, suppressed: nextSuppressed)
        }
        let toastKey = nextSuppressed ? "bounce.card.toast.suppressed" : "bounce.card.toast.unsuppressed"
        store.showActionToast(BounceRecoveryL10n.format(toastKey, localeCode: localeCode, addr))
    }

    private func toggleResolved() {
        let nextResolved = !isResolved
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            hygieneSnapshot = bounceStore.setResolved(messageId: item.messageId, resolved: nextResolved)
        }
        let toastKey = nextResolved ? "bounce.card.toast.resolved" : "bounce.card.toast.reopened"
        store.showActionToast(BounceRecoveryL10n.string(toastKey, localeCode: localeCode))
    }

    private func openFixAndResendCompose() {
        store.cancelActiveDraftStream()
        let draft = BounceRecoveryEngine.buildResendDraft(for: item, localeCode: localeCode)
        let accountId = store.accounts.contains(where: { $0.id == item.accountId })
            ? item.accountId
            : store.preferredAccountId
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: draft.body,
            signature: store.signatureForAccount(id: accountId)
        )
        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: draft.to,
            cc: "",
            bcc: "",
            subject: draft.subject,
            body: bodyWithSignature,
            inReplyTo: nil,
            references: []
        )
        store.lastComposeError = nil
        openWindow(id: "compose")
    }
}
