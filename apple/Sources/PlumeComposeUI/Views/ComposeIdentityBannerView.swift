import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

package struct ComposeIdentityBannerView: View {
    package let currentAccountId: String
    package let to: String
    package let cc: String
    package let bcc: String
    package let accounts: [AccountInfo]
    package let localeCode: String
    package let isDemoMode: Bool
    package let onSwitchAccount: (String) -> Void
    package let onApplyDemoMismatch: (() -> Void)?
    package let store: AppStore?
    package let subject: String
    package let bodyText: String
    package let onPrependNote: ((String) -> Void)?
    package let onReplaceBody: ((String) -> Void)?

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @State private var dismissedKey: String? = nil
    @State private var showAudiencePopover: Bool = false
    @State private var hasAppliedDemoMismatch: Bool = false
    @State var showAiDrawer: Bool = false
    @State var showAiGuardSheet: Bool = false

    var evaluation: ComposeIdentityEvaluation {
        ComposeIdentityMatcher.evaluate(
            ComposeIdentityInput(
                currentAccountId: currentAccountId,
                to: to,
                cc: cc,
                bcc: bcc,
                accounts: accounts
            )
        )
    }

    private var activeRecommendation: IdentitySwitchRecommendation? {
        guard let rec = evaluation.recommendation,
              let key = evaluation.dismissKey,
              dismissedKey != key else {
            return nil
        }
        return rec
    }


    package init(
        currentAccountId: String,
        to: String,
        cc: String,
        bcc: String,
        accounts: [AccountInfo],
        localeCode: String,
        isDemoMode: Bool,
        onSwitchAccount: @escaping (String) -> Void,
        onApplyDemoMismatch: (() -> Void)?,
        store: AppStore? = nil,
        subject: String = "",
        bodyText: String = "",
        onPrependNote: ((String) -> Void)? = nil,
        onReplaceBody: ((String) -> Void)? = nil
    ) {
        self.currentAccountId = currentAccountId
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.accounts = accounts
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self.onSwitchAccount = onSwitchAccount
        self.onApplyDemoMismatch = onApplyDemoMismatch
        self.store = store
        self.subject = subject
        self.bodyText = bodyText
        self.onPrependNote = onPrependNote
        self.onReplaceBody = onReplaceBody
    }
    package var body: some View {
        let audit = localAuditReport
        Group {
            if let rec = activeRecommendation {
                VStack(alignment: .leading, spacing: 0) {
                    mismatchBanner(rec, dismissKey: evaluation.dismissKey, audit: audit)
                    aiGuardDrawerSection(audit: audit)
                }
                .padding(.bottom, PlumeMetrics.space2)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            } else if let audience = evaluation.audience {
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: PlumeMetrics.space2) {
                        audiencePill(audience)
                        aiGuardTriggerButton(audit: audit, compactOnWarningBanner: false)
                        Spacer(minLength: 0)
                    }
                    aiGuardDrawerSection(audit: audit)
                }
                .padding(.bottom, PlumeMetrics.space2)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .sheet(isPresented: $showAiGuardSheet) {
            aiGuardSheetContent(audit: audit)
        }
        .onAppear {
            triggerDemoMismatchIfNeeded()
        }
        .onChange(of: isDemoMode) { _, _ in
            triggerDemoMismatchIfNeeded()
        }
        .onChange(of: accounts.count) { _, _ in
            triggerDemoMismatchIfNeeded()
        }
    }

    private func triggerDemoMismatchIfNeeded() {
        let demoActive = isDemoMode || CommandLine.arguments.contains("--demo")
        guard demoActive,
              !hasAppliedDemoMismatch,
              !accounts.isEmpty,
              ProcessInfo.processInfo.environment["PLUME_DEMO_IDENTITY_MISMATCH"] == "1" else {
            return
        }
        hasAppliedDemoMismatch = true
        onApplyDemoMismatch?()
    }

    @ViewBuilder
    private func mismatchBanner(
        _ rec: IdentitySwitchRecommendation,
        dismissKey: String?,
        audit: ComposeAudienceAuditReport
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let prompt = ComposeIdentityMatcherL10n.format(
            "compose.identity.banner.prompt",
            localeCode: localeCode,
            rec.matchedDomain,
            rec.displayName
        )
        let detailHelp = ComposeIdentityMatcherL10n.matchDetailLabel(rec, localeCode: localeCode)

        HStack(spacing: PlumeMetrics.space2) {
            RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                .fill(palette.accentWarning)
                .frame(width: 3, height: 18)

            Image(systemName: "person.crop.circle.badge.exclamationmark")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentWarning)

            Text(prompt)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
                .help(detailHelp)

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        dismissedKey = nil
                        onSwitchAccount(rec.accountId)
                    }
                } label: {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(rec.accountColor.swiftUIColor)
                            .frame(width: 6.5, height: 6.5)
                            .overlay(
                                Circle()
                                    .strokeBorder(palette.inkOnAccent.opacity(0.65), lineWidth: 0.75)
                            )
                        Text(ComposeIdentityMatcherL10n.string("compose.identity.banner.switch", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkOnAccent)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimary)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .fixedSize()
                .help(ComposeIdentityMatcherL10n.format(
                    "compose.identity.banner.switch_help",
                    localeCode: localeCode,
                    rec.displayName,
                    rec.emailAddress
                ))

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        dismissedKey = dismissKey
                    }
                } label: {
                    Text(ComposeIdentityMatcherL10n.string("compose.identity.banner.keep", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceCard)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .fixedSize()
                .help(ComposeIdentityMatcherL10n.string("compose.identity.banner.keep_help", localeCode: localeCode))

                aiGuardTriggerButton(audit: audit, compactOnWarningBanner: true)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(shape.fill(palette.accentWarningSoft))
        .overlay(
            shape.strokeBorder(
                palette.accentWarning.opacity(palette.isDark ? 0.36 : 0.28),
                lineWidth: 1
            )
        )
    }

    @ViewBuilder
    private func audiencePill(_ audience: AudienceDomainBreakdown) -> some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
        Button {
            showAudiencePopover.toggle()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "building.2.crop.circle")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)

                Text(ComposeIdentityMatcherL10n.audiencePillLabel(audience, localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(pillShape.fill(palette.surfaceSubtle))
            .overlay(
                pillShape.strokeBorder(
                    palette.accentWarning.opacity(palette.isDark ? 0.30 : 0.24),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .fixedSize()
        .help(ComposeIdentityMatcherL10n.string("compose.identity.audience.pill_help", localeCode: localeCode))
        .popover(isPresented: $showAudiencePopover, arrowEdge: .bottom) {
            audiencePopoverContent(audience)
        }
    }

    @ViewBuilder
    private func audiencePopoverContent(_ audience: AudienceDomainBreakdown) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(ComposeIdentityMatcherL10n.string(
                "compose.identity.audience.popover.title",
                localeCode: localeCode
            ))
            .plumeFont(PlumeTypography.cardTitle)
            .foregroundStyle(palette.inkPrimary)

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label {
                        Text(ComposeIdentityMatcherL10n.format(
                            "compose.identity.audience.popover.internal",
                            localeCode: localeCode,
                            audience.internalDomain
                        ))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    } icon: {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.accentSuccess)
                    }
                    Spacer(minLength: PlumeMetrics.space2)
                    Text(ComposeIdentityMatcherL10n.recipientCountLabel(audience.internalCount, localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }

                if !audience.internalRecipients.isEmpty {
                    Text(audience.internalRecipients.joined(separator: ", "))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(2)
                }
            }
            .padding(8)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Label {
                        Text(ComposeIdentityMatcherL10n.string(
                            "compose.identity.audience.popover.external",
                            localeCode: localeCode
                        ))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    } icon: {
                        Image(systemName: "globe")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.accentWarning)
                    }
                    Spacer(minLength: PlumeMetrics.space2)
                    Text(ComposeIdentityMatcherL10n.recipientCountLabel(audience.externalCount, localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentWarning)
                }

                ForEach(audience.externalDomains, id: \.self) { domain in
                    let count = audience.recipientCount(forExternalDomain: domain)
                    HStack {
                        Text("@\(domain)")
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer(minLength: PlumeMetrics.space2)
                        Text(ComposeIdentityMatcherL10n.recipientCountLabel(count, localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
            }
            .padding(8)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentWarningSoft.opacity(0.65))
            )

            Text(ComposeIdentityMatcherL10n.format(
                "compose.identity.audience.popover.warning",
                localeCode: localeCode,
                audience.internalDomain
            ))
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkTertiary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space3)
        .frame(width: 300)
    }
}
