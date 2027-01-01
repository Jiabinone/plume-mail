#if canImport(AppKit)
import AppKit
#endif
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI
import UniformTypeIdentifiers

/// Atelier Workspace Spaces management studio (720x520) for creating, reordering, editing,
/// assigning member accounts, and exporting/importing JSON space bundles.
package struct WorkspaceSpaceStudioSheetView: View {
    @Bindable package var store: AppStore
    package var onSelectSpace: ((String?) -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedSpaceId: String? = nil
    @State private var hoveredRowId: String? = nil
    @State private var pendingDeleteSpace: WorkspaceSpace? = nil
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false
    @State private var feedbackResetTask: Task<Void, Never>? = nil

    private var spaceStore: WorkspaceSpaceStore { .shared }
    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var availableAccountIds: Set<String> { Set(store.accounts.map(\.id)) }
    private var rollupItems: [AccountUnreadRollupItem] {
        SidebarFilterEngine.buildAccountRollup(accounts: store.accounts, folders: store.folders)
    }

    private var selectedSpace: WorkspaceSpace? {
        if let selectedSpaceId,
           let match = spaceStore.spaces.first(where: { $0.id == selectedSpaceId }) {
            return match
        }
        return spaceStore.spaces.first
    }


    package init(
        store: AppStore,
        onSelectSpace: ((String?) -> Void)? = nil
    ) {
        self.store = store
        self.onSelectSpace = onSelectSpace
    }
    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider

            HStack(spacing: 0) {
                sidebarColumn
                    .frame(width: 226)
                    .background(palette.canvasList.opacity(0.65))

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(width: 1)

                editorColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(palette.canvasDetail)
            }

            hairlineDivider
            footerBar
        }
        .frame(width: 720, height: 520)
        .background(palette.canvasDetail)
        .task(id: "\(isDemoActive):\(store.accounts.count):\(localeCode)") {
            spaceStore.syncDemoSession(
                isDemo: isDemoActive,
                accountIds: store.accounts.map(\.id),
                localeCode: localeCode
            )
            ensureValidSelection()
        }
        .onAppear {
            selectedSpaceId = spaceStore.activeSpaceId ?? spaceStore.spaces.first?.id
        }
        .onDisappear {
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
        }
        .alert(
            l("spaces.studio.delete_confirm_title"),
            isPresented: Binding(
                get: { pendingDeleteSpace != nil },
                set: { if !$0 { pendingDeleteSpace = nil } }
            ),
            presenting: pendingDeleteSpace
        ) { target in
            Button(l("spaces.studio.cancel"), role: .cancel) { pendingDeleteSpace = nil }
            Button(l("spaces.studio.delete_confirm_action"), role: .destructive) {
                let targetId = target.id
                pendingDeleteSpace = nil
                spaceStore.deleteSpace(id: targetId)
                ensureValidSelection()
            }
        } message: { target in
            Text(lf("spaces.studio.delete_confirm_message", target.name))
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "rectangle.3.group.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("spaces.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    if isDemoActive {
                        Text(l("spaces.studio.demo_badge"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentWarningSoft))
                    }
                }
                Text(l("spaces.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: PlumeMetrics.space2) {
                Button { runImportPanel() } label: {
                    Label(l("spaces.studio.import_json"), systemImage: "square.and.arrow.down")
                        .plumeFont(PlumeTypography.caption)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Button { runExportPanel() } label: {
                    Label(l("spaces.studio.export_json"), systemImage: "square.and.arrow.up")
                        .plumeFont(PlumeTypography.caption)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Button(l("spaces.studio.done")) { dismiss() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .keyboardShortcut(.escape, modifiers: [])
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Left Sidebar Column

    private var sidebarColumn: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Button {
                    let created = spaceStore.createSpace(
                        name: l("spaces.studio.untitled"),
                        iconName: WorkspaceSpaceEngine.defaultIconName,
                        colorHex: WorkspaceSpaceEngine.defaultColorHex,
                        accountIds: store.accounts.first.map { [$0.id] } ?? []
                    )
                    selectedSpaceId = created.id
                } label: {
                    Label(l("spaces.studio.new_space"), systemImage: "plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))

                Text(l("spaces.studio.presets_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.top, 2)

                LazyVGrid(
                    columns: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)],
                    spacing: 6
                ) {
                    ForEach(WorkspaceSpacePreset.allCases) { preset in
                        presetButton(preset)
                    }
                }
            }
            .padding(PlumeMetrics.space3)

            hairlineDivider

            if spaceStore.spaces.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "square.dashed")
                        .font(.system(size: 22))
                        .foregroundStyle(palette.inkTertiary)
                    Text(l("spaces.studio.list_empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(PlumeMetrics.space4)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical) {
                    VStack(spacing: 4) {
                        ForEach(Array(spaceStore.spaces.enumerated()), id: \.element.id) { index, space in
                            spaceListRow(space, index: index)
                        }
                    }
                    .padding(PlumeMetrics.space2 + 2)
                }
            }
        }
    }

    private func presetButton(_ preset: WorkspaceSpacePreset) -> some View {
        let tint = workspaceSpaceAccentColor(preset.colorHex)
        return Button {
            let defaultMember = store.accounts.first.map { [$0.id] } ?? []
            let created = spaceStore.createFromPreset(preset, accountIds: defaultMember, localeCode: localeCode)
            selectedSpaceId = created.id
        } label: {
            HStack(spacing: 5) {
                Circle().fill(tint).frame(width: 6, height: 6)
                Text(preset.localizedName(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97, pressedOpacity: 0.92))
        .focusEffectDisabled()
    }

    private func spaceListRow(_ space: WorkspaceSpace, index: Int) -> some View {
        let isSelected = selectedSpace?.id == space.id
        let isHovered = hoveredRowId == space.id
        let isActive = spaceStore.activeSpaceId == space.id
        let accent = workspaceSpaceAccentColor(space.colorHex)
        let validCount = WorkspaceSpaceEngine.validAccountIds(for: space, availableAccountIds: availableAccountIds).count
        let unread = WorkspaceSpaceEngine.unreadCount(for: space, rollupItems: rollupItems)

        return HStack(spacing: 6) {
            Button { selectedSpaceId = space.id } label: {
                HStack(spacing: 8) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(accent.opacity(palette.isDark ? 0.22 : 0.14))
                        Image(systemName: space.iconName)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(accent)
                    }
                    .frame(width: 24, height: 24)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 4) {
                            Text(space.name)
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .help(space.name)
                            if isActive {
                                Circle().fill(accent).frame(width: 5.5, height: 5.5)
                            }
                        }
                        HStack(spacing: 5) {
                            Text(WorkspaceSpaceL10n.memberCount(validCount, localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                            if unread > 0 {
                                Text("· \(lf("spaces.studio.unread_pill", Int64(unread)))")
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(accent)
                            }
                        }
                        .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if isSelected || isHovered {
                HStack(spacing: 2) {
                    PlumeIconButton(systemImage: "chevron.up", size: 20, iconSize: 9.5, helpText: l("spaces.studio.move_up")) {
                        spaceStore.moveSpaceUp(id: space.id)
                    }
                    .disabled(index == 0)
                    .opacity(index == 0 ? 0.35 : 1)

                    PlumeIconButton(systemImage: "chevron.down", size: 20, iconSize: 9.5, helpText: l("spaces.studio.move_down")) {
                        spaceStore.moveSpaceDown(id: space.id)
                    }
                    .disabled(index + 1 >= spaceStore.spaces.count)
                    .opacity(index + 1 >= spaceStore.spaces.count ? 0.35 : 1)
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(isSelected ? palette.surfaceSelection : (isHovered ? palette.surfaceHover : Color.clear))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(isSelected ? palette.surfaceSelectionBorder : Color.clear, lineWidth: 1)
        )
        .onHover { hovering in
            hoveredRowId = hovering ? space.id : (hoveredRowId == space.id ? nil : hoveredRowId)
        }
    }

    // MARK: - Right Editor Column

    @ViewBuilder
    private var editorColumn: some View {
        if let space = selectedSpace {
            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    identityCard(for: space)
                    membersCard(for: space)
                    hintsCard(for: space)
                }
                .padding(PlumeMetrics.space4)
            }
        } else {
            VStack(spacing: PlumeMetrics.space3) {
                Spacer()
                Image(systemName: "rectangle.3.group")
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                Text(l("spaces.studio.list_empty"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 320)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func identityCard(for space: WorkspaceSpace) -> some View {
        let nameBinding = Binding<String>(
            get: { spaceStore.spaces.first(where: { $0.id == space.id })?.name ?? space.name },
            set: { spaceStore.updateSpace(id: space.id, name: $0) }
        )
        let pinnedBinding = Binding<Bool>(
            get: { spaceStore.spaces.first(where: { $0.id == space.id })?.isPinned ?? space.isPinned },
            set: { spaceStore.updateSpace(id: space.id, isPinned: $0) }
        )
        let accent = workspaceSpaceAccentColor(space.colorHex)

        return editorCard(title: l("spaces.studio.section_identity")) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space3) {
                    Text(l("spaces.studio.field_name"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 90, alignment: .leading)
                    styledTextField(placeholder: l("spaces.studio.field_name_placeholder"), text: nameBinding)
                }

                SettingsRowDivider()

                Toggle(isOn: pinnedBinding) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("spaces.studio.field_pinned"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                        Text(l("spaces.studio.field_pinned_hint"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)

                SettingsRowDivider()

                VStack(alignment: .leading, spacing: 8) {
                    Text(l("spaces.studio.field_color"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)

                    HStack(spacing: 10) {
                        ForEach(WorkspaceSpaceEngine.paletteSwatches) { swatch in
                            let selected = space.colorHex.caseInsensitiveCompare(swatch.hex) == .orderedSame
                            let color = Color(red: swatch.red, green: swatch.green, blue: swatch.blue)
                            Button { spaceStore.updateSpace(id: space.id, colorHex: swatch.hex) } label: {
                                ZStack {
                                    Circle().fill(color).frame(width: 22, height: 22)
                                    if selected {
                                        Image(systemName: "checkmark")
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(.white)
                                        Circle().strokeBorder(palette.inkPrimary, lineWidth: 2).frame(width: 28, height: 28)
                                    }
                                }
                                .frame(width: 28, height: 28)
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.92))
                            .help(swatch.localizedName(localeCode: localeCode))
                        }
                    }
                }

                SettingsRowDivider()

                VStack(alignment: .leading, spacing: 8) {
                    Text(l("spaces.studio.field_icon"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 6), spacing: 8) {
                        ForEach(WorkspaceSpaceEngine.curatedIconNames, id: \.self) { iconName in
                            let isChosen = space.iconName == iconName
                            Button { spaceStore.updateSpace(id: space.id, iconName: iconName) } label: {
                                Image(systemName: iconName)
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(isChosen ? accent : palette.inkSecondary)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 30)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(isChosen ? accent.opacity(palette.isDark ? 0.22 : 0.13) : palette.surfaceSubtle)
                                    )
                                    .overlay(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .strokeBorder(
                                                isChosen ? accent.opacity(palette.isDark ? 0.6 : 0.4) : palette.borderSubtle,
                                                lineWidth: 1
                                            )
                                    )
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.95))
                        }
                    }
                }
            }
        }
    }

    private func membersCard(for space: WorkspaceSpace) -> some View {
        let validCount = WorkspaceSpaceEngine.validAccountIds(for: space, availableAccountIds: availableAccountIds).count
        let orphans = WorkspaceSpaceEngine.orphanAccountIds(for: space, availableAccountIds: availableAccountIds)
        let spaceUnread = WorkspaceSpaceEngine.unreadCount(for: space, rollupItems: rollupItems)

        return editorCard(
            title: l("spaces.studio.section_members"),
            trailingSummary: lf("spaces.studio.members_selected_summary", Int64(validCount), Int64(store.accounts.count), Int64(spaceUnread))
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                if !orphans.isEmpty {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentWarning)
                        Text(lf("spaces.studio.orphan_warning", Int64(orphans.count)))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: PlumeMetrics.space2)
                        Button(l("spaces.studio.orphan_cleanup")) {
                            let removed = spaceStore.pruneOrphanAccounts(validAccountIds: availableAccountIds)
                            setFeedback(lf("spaces.feedback.orphans_cleaned", Int64(removed)), isError: false)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(8)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
                }

                if store.accounts.isEmpty {
                    Text(l("spaces.studio.members_empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    ForEach(Array(store.accounts.enumerated()), id: \.element.id) { idx, account in
                        if idx > 0 { SettingsRowDivider() }
                        accountToggleRow(account, in: space)
                    }
                }
            }
        }
    }

    private func accountToggleRow(_ account: AccountInfo, in space: WorkspaceSpace) -> some View {
        let isMember = space.accountIds.contains(account.id)
        let unread = rollupItems.first(where: { $0.accountId == account.id })?.unreadCount ?? Int(account.unreadCount)

        return Button {
            var nextIds = space.accountIds
            if let existing = nextIds.firstIndex(of: account.id) {
                nextIds.remove(at: existing)
            } else {
                nextIds.append(account.id)
            }
            spaceStore.updateSpace(id: space.id, accountIds: nextIds)
        } label: {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: isMember ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(isMember ? palette.accentPrimary : palette.inkTertiary)

                PlumeAccountIconBadge(account: account, presets: store.presets, size: 24, quiet: true)

                VStack(alignment: .leading, spacing: 1) {
                    Text(account.displayName)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(isMember ? .semibold : .regular)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(account.email.address)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: PlumeMetrics.space2)

                if unread > 0 {
                    Text(lf("spaces.studio.unread_pill", Int64(unread)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceSubtle))
                }
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    private func hintsCard(for space: WorkspaceSpace) -> some View {
        let quietBinding = Binding<Bool>(
            get: { spaceStore.spaces.first(where: { $0.id == space.id })?.focusQuietHint ?? space.focusQuietHint },
            set: { spaceStore.updateSpace(id: space.id, focusQuietHint: $0) }
        )
        let sigBinding = Binding<String>(
            get: { spaceStore.spaces.first(where: { $0.id == space.id })?.defaultSignatureHint ?? "" },
            set: { spaceStore.updateSpace(id: space.id, defaultSignatureHint: .some($0)) }
        )

        return editorCard(title: l("spaces.studio.section_hints")) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Toggle(isOn: quietBinding) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("spaces.studio.field_quiet_hint"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                        Text(l("spaces.studio.field_quiet_hint_desc"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .toggleStyle(.switch)

                SettingsRowDivider()

                VStack(alignment: .leading, spacing: 6) {
                    Text(l("spaces.studio.field_sig_hint"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                    styledTextField(placeholder: l("spaces.studio.field_sig_hint_placeholder"), text: sigBinding)
                    Text(l("spaces.studio.field_sig_hint_desc"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func styledTextField(placeholder: String, text: Binding<String>) -> some View {
        TextField(placeholder, text: text)
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func editorCard<Content: View>(
        title: String,
        trailingSummary: String? = nil,
        @ViewBuilder content: @escaping () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                if let trailingSummary {
                    Text(trailingSummary).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
            }
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space4),
                elevation: .card
            ) {
                content().frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let feedbackMessage {
                Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
                Text(feedbackMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
                    .lineLimit(1)
            } else if isDemoActive {
                Button(l("spaces.studio.reset_demo")) {
                    spaceStore.resetToDefaults(accountIds: store.accounts.map(\.id), localeCode: localeCode)
                    ensureValidSelection()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Spacer(minLength: PlumeMetrics.space2)

            if spaceStore.activeSpaceId != nil {
                Button(l("spaces.studio.switch_to_all")) { applySwitch(nil) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            if let space = selectedSpace {
                Button(l("spaces.studio.delete_button"), role: .destructive) { pendingDeleteSpace = space }
                    .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))

                let isAlreadyActive = spaceStore.activeSpaceId == space.id
                Button { applySwitch(space.id) } label: {
                    Label(
                        isAlreadyActive ? l("spaces.studio.active_now") : l("spaces.studio.switch_to_space"),
                        systemImage: isAlreadyActive ? "checkmark.circle.fill" : "arrow.right.circle.fill"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isAlreadyActive)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    // MARK: - Actions

    private func applySwitch(_ targetId: String?) {
        if let onSelectSpace {
            onSelectSpace(targetId)
        } else {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                spaceStore.selectSpace(targetId)
            }
        }
    }

    private func ensureValidSelection() {
        if let selectedSpaceId, spaceStore.spaces.contains(where: { $0.id == selectedSpaceId }) {
            return
        }
        selectedSpaceId = spaceStore.activeSpaceId ?? spaceStore.spaces.first?.id
    }

    private func setFeedback(_ message: String, isError: Bool) {
        feedbackResetTask?.cancel()
        feedbackMessage = message
        feedbackIsError = isError
        feedbackResetTask = Task {
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            feedbackMessage = nil
        }
    }

    private func runExportPanel() {
        guard !spaceStore.spaces.isEmpty else {
            setFeedback(l("spaces.feedback.export_empty"), isError: true)
            return
        }
        #if canImport(AppKit)
        let panel = NSSavePanel()
        panel.title = l("spaces.studio.export_panel_title")
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = l("spaces.studio.export_filename")
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try spaceStore.exportJSON()
            try data.write(to: url, options: .atomic)
            setFeedback(lf("spaces.feedback.exported", Int64(spaceStore.spaces.count), url.lastPathComponent), isError: false)
        } catch {
            setFeedback(lf("spaces.feedback.export_failed", error.localizedDescription), isError: true)
        }
        #endif
    }

    private func runImportPanel() {
        #if canImport(AppKit)
        let panel = NSOpenPanel()
        panel.title = l("spaces.studio.import_panel_title")
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.canChooseFiles = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let data = try Data(contentsOf: url)
            let count = try spaceStore.importJSON(data, replaceExisting: false)
            ensureValidSelection()
            setFeedback(lf("spaces.feedback.imported", Int64(count)), isError: false)
        } catch let importErr as WorkspaceSpaceImportError {
            setFeedback(importErr.localizedMessage(localeCode: localeCode), isError: true)
        } catch {
            setFeedback(error.localizedDescription, isError: true)
        }
        #endif
    }

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    private func l(_ key: String) -> String {
        WorkspaceSpaceL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = WorkspaceSpaceL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }
}
