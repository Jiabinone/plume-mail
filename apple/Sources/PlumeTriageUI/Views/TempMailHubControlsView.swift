import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

@Observable
@MainActor
final class TempMailDemoShowcaseState {
    static let shared = TempMailDemoShowcaseState()

    var dismissedDemoAliasIds: Set<String> = []

    func mergedAliases(
        realAliases: [TempAlias],
        isDemo: Bool,
        nowTs: Int64
    ) -> [TempAlias] {
        guard isDemo else { return realAliases }
        let realIds = Set(realAliases.map(\.id))
        let showcase = TempMailHubOrganizer.demoShowcaseAliases(nowTs: nowTs).filter {
            !dismissedDemoAliasIds.contains($0.id) && !realIds.contains($0.id)
        }
        return realAliases + showcase
    }

    func resolvedMessages(
        realMessages: [TempMessage],
        for alias: TempAlias,
        isDemo: Bool,
        nowTs: Int64
    ) -> [TempMessage] {
        let messages = TempAliasVisibility.messages(realMessages, for: alias.id)
        guard messages.isEmpty, isDemo, isSyntheticDemoAlias(alias.id) else { return messages }
        return TempMailHubOrganizer.demoShowcaseMessages(for: alias.id, nowTs: nowTs)
    }

    func isSyntheticDemoAlias(_ aliasId: String) -> Bool {
        aliasId == TempMailHubOrganizer.demoExpiringAliasId
            || aliasId == TempMailHubOrganizer.demoExpiredAliasId
    }

    func deleteAlias(
        _ aliasId: String,
        store: AppStore,
        isDemo: Bool,
        nowTs: Int64
    ) async {
        if isSyntheticDemoAlias(aliasId) {
            dismissedDemoAliasIds.insert(aliasId)
            if store.selectedTempAliasId == aliasId {
                let remaining = mergedAliases(
                    realAliases: store.tempAliases,
                    isDemo: isDemo,
                    nowTs: nowTs
                )
                store.selectedTempAliasId = remaining.first?.id
                store.tempMessages = []
                if let nextId = store.selectedTempAliasId {
                    await store.selectTempAlias(nextId)
                }
            }
            store.showActionToast(store.l("toast.alias_deleted"))
            return
        }
        await store.deleteTempAlias(aliasId)
    }
}

struct TempMailAutoCopyToggle: View {
    @Binding var isEnabled: Bool
    let localeCode: String
    let onToggle: (Bool) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            let next = !isEnabled
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isEnabled = next
            }
            onToggle(next)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: isEnabled ? "checkmark.circle.fill" : "doc.on.clipboard")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isEnabled ? palette.accentPrimary : palette.inkTertiary)
                Text(TempMailHubL10n.string("tempmail.hub.auto_copy.toggle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isEnabled ? .semibold : .medium)
                    .foregroundStyle(isEnabled ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isEnabled ? palette.accentPrimarySoft : palette.surfaceCard)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        isEnabled ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.25) : palette.borderSubtle,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(TempMailHubL10n.string("tempmail.hub.auto_copy.help", localeCode: localeCode))
        .accessibilityLabel(TempMailHubL10n.string("tempmail.hub.auto_copy.toggle", localeCode: localeCode))
        .accessibilityValue(
            TempMailHubL10n.string(
                isEnabled ? "tempmail.hub.auto_copy.enabled" : "tempmail.hub.auto_copy.disabled",
                localeCode: localeCode
            )
        )
    }
}

struct TempMailCopiedConfirmationPill: View {
    let address: String
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentSuccess)
            Text(TempMailHubL10n.string("tempmail.hub.auto_copy.copied_pill", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentSuccess)
                .lineLimit(1)
            Text(address)
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentSuccessSoft)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.accentSuccess.opacity(palette.isDark ? 0.35 : 0.24), lineWidth: 1)
        )
    }
}

struct TempMailSearchAndFilterBar: View {
    @Binding var query: String
    @Binding var activeFilter: TempAliasFilter
    let counts: TempAliasLifecycleCounts
    let purgeableCount: Int
    let localeCode: String
    let isPurgingExpired: Bool
    let onPurgeExpired: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(query.isEmpty ? palette.inkTertiary : palette.accentPrimary)

                TextField(
                    TempMailHubL10n.string("tempmail.hub.search.placeholder", localeCode: localeCode),
                    text: $query
                )
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)

                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(TempMailHubL10n.string("tempmail.hub.search.clear", localeCode: localeCode))
                    .accessibilityLabel(TempMailHubL10n.string("tempmail.hub.search.clear", localeCode: localeCode))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
            )

            AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(TempAliasFilter.allCases) { filter in
                    lifecyclePill(filter)
                }

                if purgeableCount > 0 {
                    purgeExpiredButton
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private func lifecyclePill(_ filter: TempAliasFilter) -> some View {
        let isActive = activeFilter == filter
        let count = counts.count(for: filter)
        let tint = pillTint(for: filter)

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                activeFilter = filter
            }
        } label: {
            HStack(spacing: 4) {
                if filter != .all {
                    Circle()
                        .fill(isActive ? tint : palette.inkTertiary.opacity(0.65))
                        .frame(width: 5.5, height: 5.5)
                }
                Text(filter.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
                Text("\(count)")
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(isActive ? tint : palette.inkTertiary)
            }
            .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(isActive ? palette.surfaceSelection : palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(
                    isActive ? palette.surfaceSelectionBorder : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .accessibilityLabel(filter.localizedTitle(localeCode: localeCode))
        .accessibilityValue(count.formatted())
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var purgeExpiredButton: some View {
        Button(action: onPurgeExpired) {
            HStack(spacing: 4) {
                if isPurgingExpired {
                    ProgressView()
                        .controlSize(.small)
                        .scaleEffect(0.65)
                        .frame(width: 10, height: 10)
                } else {
                    Image(systemName: "trash")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                Text(
                    TempMailHubL10n.format(
                        "tempmail.hub.purge_expired",
                        localeCode: localeCode,
                        Int64(purgeableCount)
                    )
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
            }
            .foregroundStyle(palette.accentDanger)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(palette.accentDangerSoft)
            )
            .overlay(
                Capsule().strokeBorder(
                    palette.accentDanger.opacity(palette.isDark ? 0.36 : 0.24),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(isPurgingExpired)
        .fixedSize(horizontal: true, vertical: false)
        .help(TempMailHubL10n.string("tempmail.hub.purge_expired.help", localeCode: localeCode))
    }

    private func pillTint(for filter: TempAliasFilter) -> Color {
        switch filter {
        case .all: palette.accentPrimary
        case .active: palette.accentSuccess
        case .expiringSoon: palette.accentWarning
        case .expired: palette.accentDanger
        }
    }
}

struct TempMailLatestOtpBanner: View {
    let message: TempMessage
    let code: String
    let localeCode: String
    let onCopy: (String) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copied: Bool = false
    @State private var resetTask: Task<Void, Never>? = nil

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentOtp,
            tint: palette.accentOtp
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .fill(palette.accentOtpSoft)
                        .frame(width: 36, height: 36)
                    Image(systemName: "key.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.accentOtp)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(TempMailHubL10n.string("tempmail.hub.otp_hero.title", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentOtp)

                    Text(code)
                        .plumeFont(PlumeTypography.otpCode)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)

                    Text(
                        TempMailHubL10n.format(
                            "tempmail.hub.otp_hero.from_subject",
                            localeCode: localeCode,
                            message.fromAddr,
                            message.subject
                        )
                    )
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    onCopy(code)
                    triggerCopiedFeedback()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(
                            TempMailHubL10n.string(
                                copied ? "tempmail.hub.otp_hero.copied" : "tempmail.hub.otp_hero.copy",
                                localeCode: localeCode
                            )
                        )
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, 7)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(
                                copied
                                    ? palette.accentSuccess
                                    : (palette.isDark ? Color(red: 0.055, green: 0.580, blue: 0.518) : palette.accentOtp)
                            )
                    )
                    .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: copied)
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .onChange(of: code) { _, _ in
            resetTask?.cancel()
            copied = false
        }
        .onDisappear {
            resetTask?.cancel()
        }
    }

    private func triggerCopiedFeedback() {
        resetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copied = true
        }
        resetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.8))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copied = false
            }
        }
    }
}

struct TempMailLiveExpiryBadge: View {
    let expiresAtTs: Int64
    let nowTs: Int64
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    var body: some View {
        let state = TempMailHubOrganizer.lifecycleState(expiresAtTs: expiresAtTs, nowTs: nowTs)
        let label = TempMailHubOrganizer.countdownText(
            expiresAtTs: expiresAtTs,
            nowTs: nowTs,
            localeCode: localeCode
        )
        let tint: Color
        let bg: Color
        let iconName: String

        switch state {
        case .expired:
            tint = palette.accentDanger
            bg = palette.accentDangerSoft
            iconName = "clock.badge.exclamationmark"
        case .expiringSoon:
            tint = palette.accentWarning
            bg = palette.accentWarningSoft
            iconName = "clock.badge.exclamationmark"
        case .active:
            tint = palette.inkSecondary
            bg = palette.surfaceSubtle
            iconName = "clock"
        }

        return HStack(spacing: 3) {
            Image(systemName: iconName)
                .font(.system(size: 9, weight: .semibold))
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct TempMailEmptyState: View {
    let icon: String
    let title: String
    let subtitle: String
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle()
                    .fill(palette.accentAiSoft)
                    .frame(width: 56, height: 56)
                Circle()
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.30 : 0.18), lineWidth: 1)
                    .frame(width: 56, height: 56)
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(palette.accentAi)
            }

            VStack(spacing: 4) {
                Text(title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(subtitle)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 280)
            }

            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, PlumeMetrics.space3)
                        .padding(.vertical, 6)
                        .background(
                            Capsule().fill(palette.accentPrimarySoft)
                        )
                        .overlay(
                            Capsule().strokeBorder(palette.accentPrimary.opacity(0.25), lineWidth: 1)
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }
}
