import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

package struct SignatureStudioSettingsCard: View {
    @Bindable package var store: AppStore
    @Binding package var showSheet: Bool
    @Environment(\.plumePalette) private var palette

    private var studioStore: SignatureStudioStore { .shared }
    private var locale: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }


    package init(
        store: AppStore,
        showSheet: Binding<Bool>
    ) {
        self.store = store
        self._showSheet = showSheet
    }
    package var body: some View {
        let profiles = studioStore.state.profiles
        let accountCount = store.accounts.count
        let summaryText = profiles.count == 1
            ? SignatureStudioL10n.format("sig.settings.card_summary_one", localeCode: locale, Int64(accountCount))
            : SignatureStudioL10n.format("sig.settings.card_summary_many", localeCode: locale, Int64(profiles.count), Int64(accountCount))

        SettingsSectionCard(
            title: SignatureStudioL10n.string("sig.settings.card_title", localeCode: locale)
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimarySoft)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                    Image(systemName: "signature")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(summaryText)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(SignatureStudioL10n.string("sig.settings.card_subtitle", localeCode: locale))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)

                Spacer(minLength: PlumeMetrics.space2)

                Button(SignatureStudioL10n.string("sig.settings.open_button", localeCode: locale)) {
                    showSheet = true
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .padding(.vertical, 2)

            if !store.accounts.isEmpty {
                SettingsRowDivider()

                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    ForEach(store.accounts.prefix(3)) { account in
                        accountSummaryRow(account)
                    }
                }
            }
        }
        .task(id: "\(isDemoActive):\(store.accounts.count):\(locale)") {
            studioStore.syncDemoSession(
                isDemo: isDemoActive,
                accounts: store.accounts,
                localeCode: locale
            )
        }
    }

    private func accountSummaryRow(_ account: AccountInfo) -> some View {
        let assignment = studioStore.assignment(for: account.id)
        let newLabel = resolvedLabel(for: assignment.newMessageSignatureId, account: account)
        let replyLabel = resolvedLabel(for: assignment.replyForwardSignatureId, account: account)

        return HStack(spacing: PlumeMetrics.space2) {
            Circle()
                .fill(account.color.swiftUIColor)
                .frame(width: 8, height: 8)
            Text(account.displayName)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: PlumeMetrics.space2)

            summaryPill(
                prefix: SignatureStudioL10n.string("sig.settings.pill.new", localeCode: locale),
                value: newLabel,
                tint: palette.accentPrimary,
                softBg: palette.accentPrimarySoft
            )
            summaryPill(
                prefix: SignatureStudioL10n.string("sig.settings.pill.reply", localeCode: locale),
                value: replyLabel,
                tint: assignment.replyForwardSignatureId == SignatureStudioEngine.noSignatureSentinel
                    ? palette.inkSecondary
                    : palette.accentOtp,
                softBg: assignment.replyForwardSignatureId == SignatureStudioEngine.noSignatureSentinel
                    ? palette.surfaceSubtle
                    : palette.accentOtpSoft
            )
        }
    }

    private func summaryPill(prefix: String, value: String, tint: Color, softBg: Color) -> some View {
        HStack(spacing: 4) {
            Text("\(prefix):")
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
            Text(value)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(tint)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(softBg))
        .overlay(Capsule().strokeBorder(tint.opacity(palette.isDark ? 0.28 : 0.18), lineWidth: 1))
    }

    private func resolvedLabel(for assignedId: String?, account: AccountInfo) -> String {
        if assignedId == SignatureStudioEngine.noSignatureSentinel {
            return SignatureStudioL10n.string("sig.settings.option.none_short", localeCode: locale)
        }
        if let assignedId,
           let profile = studioStore.state.profiles.first(where: { $0.id == assignedId }) {
            let trimmed = profile.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty
                ? SignatureStudioL10n.string("sig.sidebar.untitled", localeCode: locale)
                : trimmed
        }
        if ComposeSignatureHelper.normalize(account.signature) != nil {
            return SignatureStudioL10n.string("sig.settings.option.legacy_short", localeCode: locale)
        }
        return SignatureStudioL10n.string("sig.settings.option.none_short", localeCode: locale)
    }
}

package struct SignatureStudioSheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var selectedProfileId: String? = nil
    @State private var previewAccountId: String = ""
    @State var aiState = SignatureAiDrawerState()

    private static let inheritTag = "__inherit__"
    var studioStore: SignatureStudioStore { .shared }
    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    var selectedProfile: SignatureProfile? {
        if let selectedProfileId,
           let found = studioStore.state.profiles.first(where: { $0.id == selectedProfileId }) {
            return found
        }
        return studioStore.state.profiles.first
    }

    var previewAccount: AccountInfo? {
        store.accounts.first(where: { $0.id == previewAccountId }) ?? store.accounts.first
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            HStack(spacing: 0) {
                sidebarColumn
                    .frame(width: 232)
                    .background(palette.canvasList.opacity(0.65))

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(width: 1)

                workspaceColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(palette.canvasDetail)

                if aiState.showDrawer {
                    Rectangle().fill(palette.borderSubtle).frame(width: 1)
                    aiLocalizerDrawerPane.frame(width: 310)
                }
            }
        }
        .frame(width: aiState.showDrawer ? 1060 : 760, height: 540)
        .background(palette.canvasDetail)
        .sheet(isPresented: $aiState.showDisclaimerSheet) { aiDisclaimerSheetContent }
        .onChange(of: selectedProfileId) { _, _ in handleProfileSwitchForAi() }
        .onDisappear { cancelAiLocalizerTasks() }
        .task(id: "\(isDemoActive):\(store.accounts.count)") {
            studioStore.syncDemoSession(
                isDemo: isDemoActive,
                accounts: store.accounts,
                localeCode: localeCode
            )
            ensureValidSelections()
        }
        .onAppear {
            ensureValidSelections()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "signature")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("sig.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("sig.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiLocalizerHeaderControls

            Button(l("sig.sheet.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Left Sidebar (Profile List & Templates)

    private var sidebarColumn: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("sig.sidebar.header"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)

                Spacer(minLength: PlumeMetrics.space1)

                Button {
                    createBlankProfile()
                } label: {
                    Label(l("sig.sidebar.new"), systemImage: "plus")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Menu {
                    ForEach(SignatureStudioEngine.starterTemplates(localeCode: localeCode)) { preset in
                        Button {
                            let created = studioStore.addFromTemplate(preset)
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                selectedProfileId = created.id
                            }
                        } label: {
                            Text(preset.title)
                        }
                    }
                } label: {
                    Label(l("sig.sidebar.templates"), systemImage: "wand.and.stars")
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, PlumeMetrics.space2 + 2)

            Divider().overlay(palette.borderSubtle)

            if studioStore.state.profiles.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "signature")
                        .font(.system(size: 24, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(l("sig.sidebar.empty.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("sig.sidebar.empty.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, PlumeMetrics.space3)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(studioStore.state.profiles) { profile in
                            sidebarProfileRow(profile)
                        }
                    }
                    .padding(PlumeMetrics.space2 + 2)
                }
            }
        }
    }

    private func sidebarProfileRow(_ profile: SignatureProfile) -> some View {
        let isSelected = selectedProfile?.id == profile.id
        let titleText = profile.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayTitle = titleText.isEmpty ? l("sig.sidebar.untitled") : titleText
        let firstLine = profile.body
            .split(separator: "\n", omittingEmptySubsequences: true)
            .first
            .map(String.init) ?? l("sig.sidebar.empty_body")

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedProfileId = profile.id
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(displayTitle)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if profile.isCompact {
                        Text(l("sig.sidebar.compact_badge"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentOtp)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(palette.accentOtpSoft))
                    }
                }
                Text(firstLine)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, PlumeMetrics.space2)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .fill(isSelected ? palette.surfaceSelection : palette.surfaceCard.opacity(0.65))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
    }

    // MARK: - Right Workspace (Editor, Preview, Account Defaults)

    private var workspaceColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if let profile = selectedProfile {
                    editorCard(for: profile)
                    livePreviewCard(for: profile)
                } else {
                    emptyWorkspaceBanner
                }
                accountDefaultsCard
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func editorCard(for profile: SignatureProfile) -> some View {
        let titleBinding = Binding<String>(
            get: { studioStore.state.profiles.first(where: { $0.id == profile.id })?.title ?? profile.title },
            set: { studioStore.updateProfile(id: profile.id, title: $0) }
        )
        let bodyBinding = Binding<String>(
            get: { studioStore.state.profiles.first(where: { $0.id == profile.id })?.body ?? profile.body },
            set: { studioStore.updateProfile(id: profile.id, body: $0) }
        )
        let compactBinding = Binding<Bool>(
            get: { studioStore.state.profiles.first(where: { $0.id == profile.id })?.isCompact ?? profile.isCompact },
            set: { studioStore.updateProfile(id: profile.id, isCompact: $0) }
        )

        return PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .card) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    TextField(l("sig.editor.title_placeholder"), text: titleBinding)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                    Toggle(isOn: compactBinding) {
                        Text(l("sig.editor.compact_toggle"))
                            .plumeFont(PlumeTypography.caption)
                    }
                    .toggleStyle(.button)
                    .tint(palette.accentOtp)

                    PlumeIconButton(
                        systemImage: "doc.on.doc",
                        size: 26,
                        iconSize: 12,
                        helpText: l("sig.editor.duplicate")
                    ) {
                        let copy = studioStore.addProfile(
                            title: "\(profile.title) (Copy)",
                            body: profile.body,
                            isCompact: profile.isCompact
                        )
                        selectedProfileId = copy.id
                    }

                    PlumeIconButton(
                        systemImage: "trash",
                        isDestructive: true,
                        size: 26,
                        iconSize: 12,
                        helpText: l("sig.editor.delete")
                    ) {
                        deleteProfile(id: profile.id)
                    }
                }

                HStack(spacing: 6) {
                    Text(l("sig.editor.variables_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)

                    ForEach(SignatureStudioEngine.supportedTokens, id: \.self) { token in
                        Button {
                            insertToken(token, into: profile.id)
                        } label: {
                            Text(token)
                                .plumeFont(PlumeTypography.keycap)
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(palette.accentPrimarySoft))
                                .overlay(Capsule().strokeBorder(palette.accentPrimary.opacity(0.26), lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                    }
                    Spacer()
                }

                ZStack(alignment: .topLeading) {
                    if bodyBinding.wrappedValue.isEmpty {
                        Text(l("sig.editor.body_placeholder"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkTertiary)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .allowsHitTesting(false)
                    }
                    TextEditor(text: bodyBinding)
                        .font(.system(size: 12.5, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(minHeight: 96, maxHeight: 118)
                }
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private func livePreviewCard(for profile: SignatureProfile) -> some View {
        let acctName = previewAccount.map {
            let trimmed = $0.email.name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? $0.displayName : trimmed
        } ?? "Alex Chen"
        let acctEmail = previewAccount?.email.address ?? "alex@studio.example.com"
        let rendered = ComposeSignatureHelper.normalize(
            SignatureStudioEngine.renderBody(
                profile.body,
                accountName: acctName,
                accountEmail: acctEmail
            )
        )

        return PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Label(l("sig.preview.title"), systemImage: "eye")
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)

                    Spacer()

                    if !store.accounts.isEmpty {
                        HStack(spacing: 6) {
                            Text(l("sig.preview.account_label"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                            Picker("", selection: $previewAccountId) {
                                ForEach(store.accounts) { acct in
                                    Text(acct.displayName).tag(acct.id)
                                }
                            }
                            .labelsHidden()
                            .pickerStyle(.menu)
                            .controlSize(.small)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(l("sig.preview.sample_body"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)

                    if let rendered {
                        Text("-- \n\(rendered)")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text(l("sig.preview.empty_notice"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .italic()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(PlumeMetrics.space2 + 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private var emptyWorkspaceBanner: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "info.circle")
                    .foregroundStyle(palette.accentPrimary)
                Text(l("sig.editor.select_prompt"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
            }
        }
    }

    private var accountDefaultsCard: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .card) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("sig.assign.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("sig.assign.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }

                if store.accounts.isEmpty {
                    Text(l("sig.assign.no_accounts"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.vertical, 4)
                } else {
                    ForEach(Array(store.accounts.enumerated()), id: \.element.id) { idx, account in
                        if idx > 0 {
                            SettingsRowDivider()
                        }
                        accountAssignmentRow(account)
                    }
                }
            }
        }
    }

    private func accountAssignmentRow(_ account: AccountInfo) -> some View {
        let newBinding = assignmentBinding(accountId: account.id, context: .newMessage)
        let replyBinding = assignmentBinding(accountId: account.id, context: .reply)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Circle()
                    .fill(account.color.swiftUIColor)
                    .frame(width: 8, height: 8)
                Text(account.displayName)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(account.email.address)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            HStack(spacing: PlumeMetrics.space3) {
                assignmentPickerColumn(
                    label: l("sig.assign.new_label"),
                    selection: newBinding
                )
                assignmentPickerColumn(
                    label: l("sig.assign.reply_label"),
                    selection: replyBinding
                )
            }
        }
        .padding(.vertical, 2)
    }

    private func assignmentPickerColumn(label: String, selection: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
            Picker("", selection: selection) {
                Text(l("sig.assign.option.legacy")).tag(Self.inheritTag)
                Text(l("sig.assign.option.none")).tag(SignatureStudioEngine.noSignatureSentinel)
                if !studioStore.state.profiles.isEmpty {
                    Divider()
                    ForEach(studioStore.state.profiles) { profile in
                        let title = profile.title.trimmingCharacters(in: .whitespacesAndNewlines)
                        Text(title.isEmpty ? l("sig.sidebar.untitled") : title).tag(profile.id)
                    }
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Actions & Helpers

    private func assignmentBinding(accountId: String, context: SignatureComposeContext) -> Binding<String> {
        Binding<String>(
            get: {
                let raw = studioStore.assignment(for: accountId).signatureId(for: context)
                guard let raw, !raw.isEmpty else { return Self.inheritTag }
                if raw == SignatureStudioEngine.noSignatureSentinel {
                    return raw
                }
                if studioStore.state.profiles.contains(where: { $0.id == raw }) {
                    return raw
                }
                return Self.inheritTag
            },
            set: { selectedTag in
                let mapped: String? = (selectedTag == Self.inheritTag) ? nil : selectedTag
                studioStore.setAssignment(accountId: accountId, context: context, signatureId: mapped)
            }
        )
    }

    private func ensureValidSelections() {
        if selectedProfileId == nil || !studioStore.state.profiles.contains(where: { $0.id == selectedProfileId }) {
            selectedProfileId = studioStore.state.profiles.first?.id
        }
        if previewAccountId.isEmpty || !store.accounts.contains(where: { $0.id == previewAccountId }) {
            previewAccountId = store.accounts.first?.id ?? ""
        }
    }

    private func createBlankProfile() {
        let created = studioStore.addProfile(
            title: l("sig.sidebar.untitled"),
            body: "Best,\n{{name}}",
            isCompact: false
        )
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            selectedProfileId = created.id
        }
    }

    private func deleteProfile(id: String) {
        let existingIds = studioStore.state.profiles.map(\.id)
        let currentIdx = existingIds.firstIndex(of: id)
        studioStore.deleteProfile(id: id)
        let remaining = studioStore.state.profiles
        if remaining.isEmpty {
            selectedProfileId = nil
        } else if let idx = currentIdx {
            let nextIdx = min(idx, remaining.count - 1)
            selectedProfileId = remaining[nextIdx].id
        } else {
            selectedProfileId = remaining.first?.id
        }
    }

    private func insertToken(_ token: String, into profileId: String) {
        guard let current = studioStore.state.profiles.first(where: { $0.id == profileId }) else { return }
        let body = current.body
        let updatedBody: String
        if body.isEmpty || body.hasSuffix("\n") || body.hasSuffix(" ") {
            updatedBody = body + token
        } else {
            updatedBody = body + " " + token
        }
        studioStore.updateProfile(id: profileId, body: updatedBody)
    }

    private func l(_ key: String) -> String {
        SignatureStudioL10n.string(key, localeCode: localeCode)
    }
}
