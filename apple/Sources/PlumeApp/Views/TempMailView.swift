import AppKit
import PlumeModels
import SwiftUI

struct TempMailAliasListView: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var note: String = ""
    @State private var ttlMinutes: Int = 60
    @State private var isCreating: Bool = false
    @FocusState private var noteFieldFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            creationHeader

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            if store.tempAliases.isEmpty {
                TempMailEmptyState(
                    icon: "envelope.badge.shield.half.filled",
                    title: store.l("tempmail.empty_detail.title"),
                    subtitle: store.l("tempmail.empty_detail.description")
                )
            } else {
                List(selection: $store.selectedTempAliasId) {
                    ForEach(store.tempAliases) { alias in
                        TempAliasRowView(
                            alias: alias,
                            isSelected: store.selectedTempAliasId == alias.id,
                            store: store
                        )
                        .tag(alias.id)
                        .listRowInsets(EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8))
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.canvasList)
                        .contextMenu {
                            Button(store.l("tempmail.copy_address")) {
                                store.copyTempAlias(alias.address)
                            }
                            Button(store.l("tempmail.delete_alias"), role: .destructive) {
                                Task { await store.deleteTempAlias(alias.id) }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(palette.canvasList)
                .onChange(of: store.selectedTempAliasId) { _, newId in
                    if let newId {
                        Task { await store.selectTempAlias(newId) }
                    }
                }
            }
        }
        .background(palette.canvasList)
        .navigationTitle(SmartFolder.tempMail.localizedTitle(localeCode: store.effectiveLocaleCode))
    }

    private var creationHeader: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentAiSoft)
                    Image(systemName: "envelope.badge.shield.half.filled")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                }
                .frame(width: 26, height: 26)

                TextField(
                    "",
                    text: $note,
                    prompt: Text(store.l("tempmail.note_placeholder"))
                        .foregroundStyle(palette.inkSecondary.opacity(palette.isDark ? 0.85 : 0.72))
                )
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .focused($noteFieldFocused)
                .padding(.horizontal, PlumeMetrics.space2 + 2)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .fill(palette.surfaceCard)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .strokeBorder(
                            noteFieldFocused ? palette.accentPrimary.opacity(0.75) : palette.borderSubtle,
                            lineWidth: noteFieldFocused ? 1.5 : 1
                        )
                )
            }

            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 5) {
                    Image(systemName: "clock")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                    Menu {
                        Button(store.l("tempmail.ttl_15m")) { ttlMinutes = 15 }
                        Button(store.l("tempmail.ttl_1h")) { ttlMinutes = 60 }
                        Button(store.l("tempmail.ttl_24h")) { ttlMinutes = 1440 }
                    } label: {
                        Text(selectedTtlLabel)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .accessibilityLabel(store.l("tempmail.expires"))
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceCard)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )

                Spacer()

                Button {
                    guard !isCreating else { return }
                    isCreating = true
                    Task {
                        let ok = await store.createTempAlias(note: note, ttlMinutes: ttlMinutes)
                        isCreating = false
                        if ok {
                            note = ""
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        if isCreating {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.72)
                                .frame(width: 12, height: 12)
                            Text(store.l("tempmail.creating"))
                        } else {
                            Image(systemName: "plus")
                                .font(.system(size: 10.5, weight: .bold))
                            Text(store.l("tempmail.generate"))
                        }
                    }
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                            .fill(palette.accentPrimary)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .fixedSize()
                .disabled(isCreating)
                .opacity(isCreating ? 0.72 : 1)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(reduceTransparency ? palette.canvasList : palette.canvasList.opacity(0.95))
    }

    private var selectedTtlLabel: String {
        switch ttlMinutes {
        case 15: store.l("tempmail.ttl_15m")
        case 1440: store.l("tempmail.ttl_24h")
        default: store.l("tempmail.ttl_1h")
        }
    }
}

private struct TempAliasRowView: View {
    let alias: TempAlias
    let isSelected: Bool
    let store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var copied: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(alias.address)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)

                Spacer(minLength: 4)

                PlumeIconButton(
                    systemImage: copied ? "checkmark" : "doc.on.doc",
                    isActive: copied,
                    activeTint: palette.accentSuccess,
                    size: 22,
                    iconSize: 11,
                    helpText: copied ? store.l("action.copied") : store.l("tempmail.copy_address"),
                    accessibilityLabelText: store.l("tempmail.copy_address")
                ) {
                    store.copyTempAlias(alias.address)
                    triggerCopiedFeedback()
                }
            }

            HStack(spacing: 6) {
                if let n = alias.note, !n.isEmpty {
                    Text(n)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
                TempAliasExpiryBadge(expiresAtTs: alias.expiresAtTs, store: store)
                Spacer(minLength: 4)
                Text(store.lf("tempmail.msg_count", Int64(alias.messageCount)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 1)
        .background(
            shape.fill(
                isSelected
                    ? palette.surfaceSelection
                    : (isHovered ? palette.surfaceHover : Color.clear)
            )
        )
        .overlay(
            shape.strokeBorder(
                isSelected ? palette.surfaceSelectionBorder : Color.clear,
                lineWidth: 1
            )
        )
        .contentShape(shape)
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        .onHover { isHovered = $0 }
        .onDisappear { copyResetTask?.cancel() }
    }

    private func triggerCopiedFeedback() {
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copied = true
        }
        copyResetTask = Task {
            try? await Task.sleep(for: .milliseconds(1400))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copied = false
            }
        }
    }
}

struct TempMailMessagesDetailView: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copiedAddress: Bool = false
    @State private var copyAddressTask: Task<Void, Never>? = nil

    private var selectedAlias: TempAlias? {
        guard let id = store.selectedTempAliasId else { return nil }
        return store.tempAliases.first(where: { $0.id == id })
    }

    var body: some View {
        Group {
            if let alias = selectedAlias {
                VStack(spacing: 0) {
                    aliasHeader(alias)

                    Rectangle()
                        .fill(palette.borderSubtle)
                        .frame(height: 1)

                    if store.tempMessages.isEmpty {
                        TempMailEmptyState(
                            icon: "tray",
                            title: store.l("tempmail.no_messages"),
                            subtitle: alias.address
                        )
                    } else {
                        ScrollView {
                            LazyVStack(spacing: PlumeMetrics.space3) {
                                ForEach(store.tempMessages) { msg in
                                    TempMessageCard(msg: msg, store: store)
                                }
                            }
                            .padding(PlumeMetrics.space5)
                        }
                        .background(palette.canvasDetail)
                    }
                }
            } else {
                TempMailEmptyState(
                    icon: "envelope.badge.shield.half.filled",
                    title: store.l("tempmail.empty_detail.title"),
                    subtitle: store.l("tempmail.empty_detail.description")
                )
            }
        }
        .background(palette.canvasDetail)
        .onDisappear { copyAddressTask?.cancel() }
    }

    private func aliasHeader(_ alias: TempAlias) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.accentAiSoft)
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 36, height: 36)
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.20), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(alias.address)
                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)

                HStack(spacing: PlumeMetrics.space2) {
                    if let n = alias.note, !n.isEmpty {
                        Text(n)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    TempAliasExpiryBadge(expiresAtTs: alias.expiresAtTs, store: store)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                store.copyTempAlias(alias.address)
                copyAddressTask?.cancel()
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    copiedAddress = true
                }
                copyAddressTask = Task {
                    try? await Task.sleep(for: .milliseconds(1500))
                    guard !Task.isCancelled else { return }
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        copiedAddress = false
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: copiedAddress ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(copiedAddress ? store.l("action.copied") : store.l("tempmail.copy_address"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                }
                .foregroundStyle(copiedAddress ? palette.accentSuccess : palette.inkPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .fill(copiedAddress ? palette.accentSuccessSoft : palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .strokeBorder(
                            copiedAddress ? palette.accentSuccess.opacity(0.35) : palette.borderSubtle,
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(PlumePressButtonStyle())

            PlumeIconButton(
                systemImage: "trash",
                isDestructive: true,
                helpText: store.l("tempmail.delete_alias"),
                accessibilityLabelText: store.l("tempmail.delete_alias")
            ) {
                Task { await store.deleteTempAlias(alias.id) }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3 + 2)
        .background(palette.canvasDetail)
    }
}

private struct TempMessageCard: View {
    let msg: TempMessage
    let store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copiedOtp: Bool = false
    @State private var otpResetTask: Task<Void, Never>? = nil

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: msg.otpCode != nil ? palette.accentOtp : nil
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                    Text(msg.subject)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if let otp = msg.otpCode {
                        Button {
                            store.copyOtp(otp)
                            otpResetTask?.cancel()
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                copiedOtp = true
                            }
                            otpResetTask = Task {
                                try? await Task.sleep(for: .milliseconds(1500))
                                guard !Task.isCancelled else { return }
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    copiedOtp = false
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: copiedOtp ? "checkmark.circle.fill" : "key.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(copiedOtp ? store.l("action.copied") : otp)
                                    .plumeFont(PlumeTypography.otpPill)
                            }
                            .foregroundStyle(copiedOtp ? palette.accentSuccess : palette.accentOtp)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(copiedOtp ? palette.accentSuccessSoft : palette.accentOtpSoft)
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    (copiedOtp ? palette.accentSuccess : palette.accentOtp)
                                        .opacity(palette.isDark ? 0.36 : 0.22),
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                    }
                }

                Text(store.lf("tempmail.from_prefix", msg.fromAddr))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)
                    .padding(.vertical, 2)

                Text(msg.textBody)
                    .plumeFont(PlumeTypography.body)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onDisappear { otpResetTask?.cancel() }
    }
}

private struct TempMailEmptyState: View {
    let icon: String
    let title: String
    let subtitle: String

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
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }
}

private struct TempAliasExpiryBadge: View {
    let expiresAtTs: Int64
    let store: AppStore

    @Environment(\.plumePalette) private var palette

    var body: some View {
        let state = TempAliasExpiryState.evaluate(expiresAtTs: expiresAtTs)
        let label: String
        let tint: Color
        let bg: Color
        let iconName: String

        switch state {
        case .expired:
            label = store.l("tempmail.expired")
            tint = palette.accentDanger
            bg = palette.accentDangerSoft
            iconName = "clock.badge.exclamationmark"
        case .expiringSoon(let remaining):
            label = store.lf("tempmail.expires_in", formattedRemainingDuration(remaining))
            tint = palette.accentWarning
            bg = palette.accentWarningSoft
            iconName = "clock"
        case .active(let remaining):
            label = store.lf("tempmail.expires_in", formattedRemainingDuration(remaining))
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
    }

    private func formattedRemainingDuration(_ seconds: Int64) -> String {
        let clamped = max(60, seconds)
        let formatter = DateComponentsFormatter()
        var cal = Calendar.current
        cal.locale = store.effectiveLocale
        formatter.calendar = cal
        formatter.unitsStyle = .abbreviated
        formatter.allowedUnits = clamped >= 3600 ? [.day, .hour, .minute] : [.minute]
        formatter.maximumUnitCount = clamped >= 3600 ? 2 : 1
        return formatter.string(from: TimeInterval(clamped)) ?? "\(clamped / 60)m"
    }
}
