import PlumeModels
import SwiftUI

struct CommandPaletteView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @State private var hoveredId: String? = nil
    @State private var shouldScrollToSelection: Bool = false
    @FocusState private var searchFocused: Bool

    private enum PaletteGroup {
        case selection
        case action
        case view
    }

    private struct PaletteItem: Identifiable {
        let id: String
        let group: PaletteGroup
        let title: String
        let subtitle: String
        let searchKeywords: String
        let icon: String
        let shortcut: String?
        let action: @MainActor () -> Void
    }

    var body: some View {
        let items = filteredItems
        let selectionItems = items.enumerated().filter { $0.element.group == .selection }
        let actionItems = items.enumerated().filter { $0.element.group == .action }
        let viewItems = items.enumerated().filter { $0.element.group == .view }
        let sectionCount = (selectionItems.isEmpty ? 0 : 1) + (actionItems.isEmpty ? 0 : 1) + (viewItems.isEmpty ? 0 : 1)
        let computedHeight: CGFloat = items.isEmpty
            ? 84
            : min(348, CGFloat(items.count) * 48 + CGFloat(sectionCount) * 24 + 8)

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(),
            elevation: .floating
        ) {
            VStack(spacing: 0) {
                // Search Bar
                HStack(spacing: PlumeMetrics.space2 + 2) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(query.isEmpty ? palette.inkSecondary : palette.accentPrimary)

                    TextField(store.l("palette.placeholder"), text: $query)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .focused($searchFocused)
                        .onSubmit {
                            executeSelected(from: items)
                        }

                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(store.l("list.search.clear"))
                    }

                    Button {
                        closePalette()
                    } label: {
                        PlumeKeycapBadge(text: "ESC")
                    }
                    .buttonStyle(PlumePressButtonStyle())
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space3 + 1)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                // Results List (0ms filtering & navigation)
                if items.isEmpty {
                    VStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 18, weight: .regular))
                            .foregroundStyle(palette.inkTertiary)
                        Text(store.l("palette.empty"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .frame(height: computedHeight)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 2) {
                                if !selectionItems.isEmpty {
                                    sectionHeader(selectionSectionTitle)
                                    ForEach(selectionItems, id: \.element.id) { entry in
                                        paletteRow(item: entry.element, index: entry.offset)
                                    }
                                }

                                if !actionItems.isEmpty {
                                    sectionHeader(store.l("palette.section.actions"))
                                        .padding(.top, selectionItems.isEmpty ? 0 : PlumeMetrics.space2)
                                    ForEach(actionItems, id: \.element.id) { entry in
                                        paletteRow(item: entry.element, index: entry.offset)
                                    }
                                }

                                if !viewItems.isEmpty {
                                    sectionHeader(store.l("palette.section.views"))
                                        .padding(.top, (selectionItems.isEmpty && actionItems.isEmpty) ? 0 : PlumeMetrics.space2)
                                    ForEach(viewItems, id: \.element.id) { entry in
                                        paletteRow(item: entry.element, index: entry.offset)
                                    }
                                }
                            }
                            .padding(.horizontal, PlumeMetrics.space2)
                        }
                        .contentMargins(.vertical, PlumeMetrics.space2 - 2, for: .scrollContent)
                        .frame(height: computedHeight)
                        .onChange(of: selectedIndex) { _, newIdx in
                            guard shouldScrollToSelection, items.indices.contains(newIdx) else { return }
                            shouldScrollToSelection = false
                            // Strictly 0ms keyboard scroll (PlumeMotion.keyboard == nil)
                            proxy.scrollTo(items[newIdx].id, anchor: .center)
                        }
                    }
                }

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                // Footer Hint Bar
                HStack(spacing: PlumeMetrics.space2) {
                    Text(store.l("palette.footer_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                    Spacer()
                    Text("\(items.count)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space2)
                .background(palette.surfaceSubtle.opacity(0.6))
            }
        }
        .frame(width: 500)
        .onAppear {
            shouldScrollToSelection = false
            selectedIndex = 0
            searchFocused = true
        }
        .task {
            try? await Task.sleep(for: .milliseconds(30))
            guard !Task.isCancelled else { return }
            searchFocused = true
        }
        .onChange(of: query) { _, _ in
            shouldScrollToSelection = false
            selectedIndex = 0
        }
        .onKeyPress(.downArrow) {
            guard !items.isEmpty else { return .ignored }
            shouldScrollToSelection = true
            selectedIndex = (selectedIndex + 1) % items.count
            return .handled
        }
        .onKeyPress(.upArrow) {
            guard !items.isEmpty else { return .ignored }
            shouldScrollToSelection = true
            selectedIndex = (selectedIndex - 1 + items.count) % items.count
            return .handled
        }
        .onKeyPress(.return) {
            executeSelected(from: items)
            return .handled
        }
        .onKeyPress(.escape) {
            closePalette()
            return .handled
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .plumeFont(PlumeTypography.sectionHeader)
            .foregroundStyle(palette.inkTertiary)
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.top, PlumeMetrics.space1)
            .padding(.bottom, 2)
    }

    @ViewBuilder
    private func paletteRow(item: PaletteItem, index: Int) -> some View {
        let isSelected = index == selectedIndex
        let isHovered = hoveredId == item.id
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        Button {
            store.recordCommandPaletteUse(commandId: item.id)
            closePalette()
            item.action()
        } label: {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(
                            isSelected
                                ? palette.accentPrimary.opacity(palette.isDark ? 0.30 : 0.22)
                                : palette.borderSubtle,
                            lineWidth: 1
                        )
                    Image(systemName: item.icon)
                        .font(.system(size: 12.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 1) {
                    Text(item.title)
                        .plumeFont(isSelected ? PlumeTypography.rowSenderUnread : PlumeTypography.rowSenderRead)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(item.subtitle)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    if let shortcut = item.shortcut {
                        PlumeKeycapBadge(text: shortcut, prominent: isSelected)
                    }
                    if isSelected {
                        PlumeKeycapBadge(text: "⏎", prominent: true)
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space2 + 2)
            .padding(.vertical, 7)
            .background(
                rowShape.fill(
                    isSelected
                        ? palette.surfaceSelection
                        : (isHovered ? palette.surfaceHover : Color.clear)
                )
            )
            .overlay(
                rowShape.strokeBorder(
                    isSelected ? palette.surfaceSelectionBorder : Color.clear,
                    lineWidth: 1
                )
            )
            .contentShape(rowShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99, pressedOpacity: 0.94))
        .id(item.id)
        .onHover { hovering in
            hoveredId = hovering ? item.id : (hoveredId == item.id ? nil : hoveredId)
            if hovering {
                shouldScrollToSelection = false
                selectedIndex = index
            }
        }
    }

    private func closePalette() {
        // Strictly 0ms open/close (PlumeMotion.keyboard == nil)
        PlumeMotion.perform(PlumeMotion.keyboard) {
            store.showCommandPalette = false
        }
    }

    private func executeSelected(from items: [PaletteItem]) {
        guard items.indices.contains(selectedIndex) else { return }
        let target = items[selectedIndex]
        store.recordCommandPaletteUse(commandId: target.id)
        closePalette()
        target.action()
    }

    private var selectionSectionTitle: String {
        let targets = store.selectedMessages
        let localeCode = store.effectiveLocaleCode
        if targets.count > 1 {
            return TriageFlowL10n.format("palette.section.selection_batch", localeCode: localeCode, Int64(targets.count))
        }
        return TriageFlowL10n.string("palette.section.selection", localeCode: localeCode)
    }

    private func tomorrowNineAm() -> Date {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86400)
        return Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }

    private func runExport(_ operation: @escaping @MainActor () async throws -> URL?) {
        Task {
            do {
                if let url = try await operation() {
                    store.showActionToast(store.lf("export.toast.saved", url.lastPathComponent))
                }
            } catch {
                store.showActionToast(store.lf("export.toast.failed", error.localizedDescription))
            }
        }
    }

    private func shortcutForSmartFolder(_ sf: SmartFolder) -> String? {
        switch sf {
        case .unifiedInbox: "⌘1"
        case .needsReply: "⌘2"
        case .verificationCodes: "⌘3"
        case .starred: "⌘4"
        case .tempMail: "⌘5"
        default: nil
        }
    }

    private var filteredItems: [PaletteItem] {
        let localeCode = store.effectiveLocaleCode
        let selectedTargets = store.selectedMessages
        var selectionCommands: [PaletteItem] = []

        if !selectedTargets.isEmpty {
            let selectionSubtitle: String = selectedTargets.count == 1
                ? (selectedTargets[0].subject.isEmpty ? store.l("common.no_subject") : selectedTargets[0].subject)
                : TriageFlowL10n.format("palette.section.selection_batch", localeCode: localeCode, Int64(selectedTargets.count))
            let allInTrashOrArchive = selectedTargets.allSatisfy {
                store.isMessageInTrash($0) || store.isMessageInArchive($0)
            }
            let allInTrash = selectedTargets.allSatisfy { store.isMessageInTrash($0) }
            let shouldMarkRead = selectedTargets.contains { !$0.isRead }
            let allStarred = selectedTargets.allSatisfy(\.isStarred)

            if store.canUndoTriage {
                let undoSummary = store.triageUndoStack.peek?.localizedSummary(localeCode: localeCode) ?? ""
                selectionCommands.append(
                    PaletteItem(
                        id: "triage-undo",
                        group: .selection,
                        title: TriageFlowL10n.string("palette.action.undo_triage", localeCode: localeCode),
                        subtitle: undoSummary,
                        searchKeywords: "undo triage revert restore cmdz 撤销 恢复 整理",
                        icon: "arrow.uturn.backward",
                        shortcut: "⌘Z"
                    ) {
                        Task { await store.performTriageUndo() }
                    }
                )
            }

            selectionCommands.append(
                PaletteItem(
                    id: allInTrashOrArchive ? "sel-move-inbox" : "sel-archive",
                    group: .selection,
                    title: TriageFlowL10n.string(
                        allInTrashOrArchive ? "palette.action.move_to_inbox" : "palette.action.archive",
                        localeCode: localeCode
                    ),
                    subtitle: selectionSubtitle,
                    searchKeywords: allInTrashOrArchive
                        ? "move inbox restore 移回收件箱 恢复"
                        : "archive done triage 归档 完成 整理",
                    icon: allInTrashOrArchive ? "tray.and.arrow.down" : "archivebox",
                    shortcut: allInTrashOrArchive ? nil : "⌘E"
                ) {
                    Task {
                        if allInTrashOrArchive {
                            await store.moveMessagesToInbox(selectedTargets)
                        } else {
                            await store.archiveMessages(selectedTargets)
                        }
                    }
                }
            )

            selectionCommands.append(
                PaletteItem(
                    id: "sel-toggle-read",
                    group: .selection,
                    title: TriageFlowL10n.string(
                        shouldMarkRead ? "palette.action.mark_read" : "palette.action.mark_unread",
                        localeCode: localeCode
                    ),
                    subtitle: selectionSubtitle,
                    searchKeywords: "mark read unread 已读 未读 标记",
                    icon: shouldMarkRead ? "envelope.open" : "envelope.badge",
                    shortcut: "⌘U"
                ) {
                    Task { await store.setMessagesRead(selectedTargets, isRead: shouldMarkRead) }
                }
            )

            selectionCommands.append(
                PaletteItem(
                    id: "sel-toggle-star",
                    group: .selection,
                    title: TriageFlowL10n.string(
                        allStarred ? "palette.action.unstar" : "palette.action.star",
                        localeCode: localeCode
                    ),
                    subtitle: selectionSubtitle,
                    searchKeywords: "star unstar favorite flag 星标 取消星标 收藏",
                    icon: allStarred ? "star.slash" : "star",
                    shortcut: "⇧⌘L"
                ) {
                    Task { await store.toggleStar(selectedTargets) }
                }
            )

            if selectedTargets.count == 1, let only = selectedTargets.first {
                selectionCommands.append(
                    PaletteItem(
                        id: "sel-toggle-mute",
                        group: .selection,
                        title: store.l(only.isMuted ? "palette.action.unmute_thread" : "palette.action.mute_thread"),
                        subtitle: selectionSubtitle,
                        searchKeywords: "mute unmute ignore thread silence 静音 忽略 会话 取消静音",
                        icon: only.isMuted ? "bell" : "bell.slash",
                        shortcut: "⇧⌘M"
                    ) {
                        Task { await store.toggleThreadMute(for: only) }
                    }
                )

                if !only.isDraft {
                    selectionCommands.append(
                        PaletteItem(
                            id: "sel-snooze-later",
                            group: .selection,
                            title: TriageFlowL10n.string("palette.action.snooze_later_today", localeCode: localeCode),
                            subtitle: selectionSubtitle,
                            searchKeywords: "snooze later today 4h remind 稍后 提醒 今天",
                            icon: "clock",
                            shortcut: nil
                        ) {
                            Task { await store.snoozeMessage(only, hours: 4) }
                        }
                    )
                    selectionCommands.append(
                        PaletteItem(
                            id: "sel-snooze-tomorrow",
                            group: .selection,
                            title: TriageFlowL10n.string("palette.action.snooze_tomorrow", localeCode: localeCode),
                            subtitle: selectionSubtitle,
                            searchKeywords: "snooze tomorrow 9am morning remind 稍后 提醒 明天 上午",
                            icon: "sunrise",
                            shortcut: nil
                        ) {
                            Task { await store.snoozeMessage(only, until: tomorrowNineAm()) }
                        }
                    )
                }
            }

            selectionCommands.append(
                PaletteItem(
                    id: "sel-delete",
                    group: .selection,
                    title: TriageFlowL10n.string("palette.action.delete", localeCode: localeCode),
                    subtitle: selectionSubtitle,
                    searchKeywords: allInTrash
                        ? "delete permanently purge 永久删除 删除"
                        : "delete trash remove 删除 废纸篓",
                    icon: "trash",
                    shortcut: "⌘⌫"
                ) {
                    Task { await store.deleteMessages(selectedTargets) }
                }
            )
        }

        var actionCommands: [PaletteItem] = [
            PaletteItem(
                id: "compose",
                group: .action,
                title: store.l("palette.compose.title"),
                subtitle: store.l("palette.compose.subtitle"),
                searchKeywords: "compose new message write 写邮件 新建",
                icon: "square.and.pencil",
                shortcut: "⌘N"
            ) {
                store.prepareNewCompose()
                openWindow(id: "compose")
            },
            PaletteItem(
                id: "sync",
                group: .action,
                title: store.l("palette.sync.title"),
                subtitle: store.l("palette.sync.subtitle"),
                searchKeywords: "refresh sync reload 刷新 同步",
                icon: "arrow.clockwise",
                shortcut: "⇧⌘N"
            ) {
                Task { await store.syncAllAccounts() }
            },
            PaletteItem(
                id: "toggle-unread",
                group: .action,
                title: store.l("command.toggle_unread"),
                subtitle: store.l("filter.unread"),
                searchKeywords: "unread filter toggle 未读 筛选 过滤",
                icon: store.unreadOnly ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle",
                shortcut: nil
            ) {
                store.unreadOnly.toggle()
                Task { await store.loadMessages() }
            },
            PaletteItem(
                id: "daily-briefing",
                group: .action,
                title: store.l("palette.briefing.title"),
                subtitle: store.l("palette.briefing.subtitle"),
                searchKeywords: "daily briefing inbox summary digest ai 每日 简报 收件箱 摘要 汇总",
                icon: "sparkles.rectangle.stack",
                shortcut: nil
            ) {
                store.openBriefingSheet(mode: .briefing)
            },
            PaletteItem(
                id: "ask-inbox",
                group: .action,
                title: store.l("palette.ask_inbox.title"),
                subtitle: store.l("palette.ask_inbox.subtitle"),
                searchKeywords: "ask inbox question search rag citation ai 提问 问答 搜索 引用",
                icon: "text.magnifyingglass",
                shortcut: nil
            ) {
                store.openBriefingSheet(mode: .ask)
            },
            PaletteItem(
                id: "toggle-ai",
                group: .action,
                title: store.l("command.toggle_ai"),
                subtitle: store.l("ai.title"),
                searchKeywords: "ai assistant summary summarize 智能 助手 摘要",
                icon: "sparkles",
                shortcut: nil
            ) {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    store.showAiPanel.toggle()
                }
                if store.showAiPanel && store.aiSummary == nil && store.aiTodos.isEmpty && !store.aiLoading {
                    Task { await store.runAiSummarize() }
                }
            },
            PaletteItem(
                id: "settings",
                group: .action,
                title: store.l("palette.settings.title"),
                subtitle: store.l("palette.settings.subtitle"),
                searchKeywords: "settings preferences language account 设置 语言 账户",
                icon: "gearshape",
                shortcut: "⌘,"
            ) {
                store.selectedSettingsTab = .general
                openSettings()
            },
            PaletteItem(
                id: "settings-accounts",
                group: .action,
                title: TriageFlowL10n.string("palette.action.settings_accounts", localeCode: localeCode),
                subtitle: TriageFlowL10n.string("palette.action.settings_accounts_sub", localeCode: localeCode),
                searchKeywords: "settings accounts imap smtp oauth signature 账户 设置 邮箱 签名",
                icon: "person.crop.circle",
                shortcut: nil
            ) {
                store.selectedSettingsTab = .accounts
                openSettings()
            },
            PaletteItem(
                id: "settings-ai",
                group: .action,
                title: TriageFlowL10n.string("palette.action.settings_ai", localeCode: localeCode),
                subtitle: TriageFlowL10n.string("palette.action.settings_ai_sub", localeCode: localeCode),
                searchKeywords: "settings ai model summary draft api 设置 智能 模型 摘要",
                icon: "sparkles",
                shortcut: nil
            ) {
                store.selectedSettingsTab = .ai
                openSettings()
            },
            PaletteItem(
                id: "settings-connection",
                group: .action,
                title: TriageFlowL10n.string("palette.action.settings_connection", localeCode: localeCode),
                subtitle: TriageFlowL10n.string("palette.action.settings_connection_sub", localeCode: localeCode),
                searchKeywords: "settings connection sync health daemon url 设置 连接 同步 健康",
                icon: "antenna.radiowaves.left.and.right",
                shortcut: nil
            ) {
                store.selectedSettingsTab = .connection
                openSettings()
            },
            PaletteItem(
                id: "settings-privacy",
                group: .action,
                title: TriageFlowL10n.string("palette.action.settings_privacy", localeCode: localeCode),
                subtitle: TriageFlowL10n.string("palette.action.settings_privacy_sub", localeCode: localeCode),
                searchKeywords: "settings privacy security images otp trusted 设置 隐私 安全 图片 验证码",
                icon: "lock.shield",
                shortcut: nil
            ) {
                store.selectedSettingsTab = .privacy
                openSettings()
            },
            PaletteItem(
                id: "manage-rules",
                group: .action,
                title: store.l("palette.rules.title"),
                subtitle: store.l("palette.rules.subtitle"),
                searchKeywords: "rules filter automation auto archive star 规则 过滤 自动 归档 标星",
                icon: "slider.horizontal.3",
                shortcut: nil
            ) {
                store.selectedSettingsTab = .rules
                openSettings()
            },
            PaletteItem(
                id: "toggle-appearance",
                group: .action,
                title: store.l("palette.appearance.title"),
                subtitle: store.l("palette.appearance.subtitle"),
                searchKeywords: "dark light theme appearance night mode 深色 浅色 深夜 暗黑 主题 外观",
                icon: colorScheme == .dark ? "sun.max" : "moon",
                shortcut: nil
            ) {
                store.toggleDarkMode(currentColorScheme: colorScheme)
            },
            PaletteItem(
                id: "toggle-reader-width",
                group: .action,
                title: store.l("palette.action.toggle_width"),
                subtitle: store.readerWidthMode.localizedTitle(localeCode: store.effectiveLocaleCode),
                searchKeywords: "reader width standard wide layout 阅读 宽度 标准 宽屏",
                icon: "arrow.left.and.right.square",
                shortcut: nil
            ) {
                store.toggleReaderWidthMode()
            },
            PaletteItem(
                id: "manage-labels",
                group: .action,
                title: store.l("palette.action.manage_labels"),
                subtitle: store.l("labels.manage"),
                searchKeywords: "labels tags manage organize 标签 管理 分类",
                icon: "tag",
                shortcut: nil
            ) {
                if let firstLabel = store.labels.first {
                    store.selectSidebar(.label(firstLabel.id))
                } else {
                    store.labelPopoverTriggerNonce &+= 1
                }
            },
            PaletteItem(
                id: "keyboard-shortcuts",
                group: .action,
                title: store.l("palette.action.shortcuts"),
                subtitle: store.l("shortcuts.subtitle"),
                searchKeywords: "keyboard shortcuts cheatsheet help hotkeys 快捷键 指南 帮助 ?",
                icon: "keyboard",
                shortcut: "?"
            ) {
                PlumeMotion.perform(PlumeMotion.keyboard) {
                    store.showShortcutsSheet = true
                }
            },
        ]
        if selectedTargets.isEmpty && store.canUndoTriage {
            let undoSummary = store.triageUndoStack.peek?.localizedSummary(localeCode: localeCode) ?? ""
            actionCommands.insert(
                PaletteItem(
                    id: "triage-undo",
                    group: .action,
                    title: TriageFlowL10n.string("palette.action.undo_triage", localeCode: localeCode),
                    subtitle: undoSummary,
                    searchKeywords: "undo triage revert restore cmdz 撤销 恢复 整理",
                    icon: "arrow.uturn.backward",
                    shortcut: "⌘Z"
                ) {
                    Task { await store.performTriageUndo() }
                },
                at: 0
            )
        }
        if let detail = store.selectedDetail {
            let isVip = detail.summary.isVip || store.isSenderVip(address: detail.summary.from.address)
            let labelNames = detail.summary.labels.map(\.name)
            actionCommands.insert(
                PaletteItem(
                    id: "export-eml",
                    group: .action,
                    title: store.l("palette.action.export_eml"),
                    subtitle: detail.summary.subject,
                    searchKeywords: "export eml raw rfc5322 save 导出 原始 邮件",
                    icon: "envelope.open",
                    shortcut: nil
                ) {
                    runExport {
                        try await MessageExportService.exportEML(detail: detail)
                    }
                },
                at: 1
            )
            actionCommands.insert(
                PaletteItem(
                    id: "export-md",
                    group: .action,
                    title: store.l("palette.action.export_md"),
                    subtitle: detail.summary.subject,
                    searchKeywords: "export markdown md save 导出 文档",
                    icon: "doc.text",
                    shortcut: nil
                ) {
                    runExport {
                        try await MessageExportService.exportMarkdown(
                            detail: detail,
                            labels: labelNames,
                            includeThread: false
                        )
                    }
                },
                at: 1
            )
            actionCommands.insert(
                PaletteItem(
                    id: "export-pdf",
                    group: .action,
                    title: store.l("palette.action.export_pdf"),
                    subtitle: detail.summary.subject,
                    searchKeywords: "export pdf save document 导出 文档",
                    icon: "doc.richtext",
                    shortcut: nil
                ) {
                    runExport {
                        try await MessageExportService.exportPDF(
                            detail: detail,
                            labels: labelNames,
                            localeCode: localeCode
                        )
                    }
                },
                at: 1
            )
            actionCommands.insert(
                PaletteItem(
                    id: "print-message",
                    group: .action,
                    title: store.l("palette.action.print"),
                    subtitle: store.l("export.print_help"),
                    searchKeywords: "print message paper pdf 打印 邮件",
                    icon: "printer",
                    shortcut: "⌘P"
                ) {
                    Task {
                        do {
                            try await MessageExportService.printMessage(
                                detail: detail,
                                labels: labelNames,
                                localeCode: localeCode
                            )
                        } catch {
                            store.showActionToast(store.lf("export.toast.failed", error.localizedDescription))
                        }
                    }
                },
                at: 1
            )
            if !detail.summary.isDraft {
                actionCommands.insert(
                    PaletteItem(
                        id: "focus-quick-reply",
                        group: .action,
                        title: store.l("palette.action.quick_reply"),
                        subtitle: detail.summary.subject,
                        searchKeywords: "quick reply respond answer 快速 回复",
                        icon: "arrowshape.turn.up.left",
                        shortcut: nil
                    ) {
                        store.quickReplyFocusNonce &+= 1
                    },
                    at: 1
                )
            }
            actionCommands.insert(
                PaletteItem(
                    id: "toggle-message-pin",
                    group: .action,
                    title: store.l(detail.summary.isPinned ? "action.unpin" : "action.pin"),
                    subtitle: detail.summary.subject,
                    searchKeywords: "pin unpin top sticky 置顶 取消置顶",
                    icon: detail.summary.isPinned ? "pin.slash" : "pin",
                    shortcut: nil
                ) {
                    Task { await store.togglePin(detail.summary) }
                },
                at: 1
            )
            actionCommands.insert(
                PaletteItem(
                    id: "toggle-sender-vip",
                    group: .action,
                    title: store.l(isVip ? "palette.vip.remove_title" : "palette.vip.add_title"),
                    subtitle: detail.summary.from.displayLabel,
                    searchKeywords: "vip important sender crown star 重要 联系人 发件人",
                    icon: isVip ? "crown.fill" : "crown",
                    shortcut: nil
                ) {
                    Task {
                        await store.toggleSenderVip(
                            senderAddr: detail.summary.from.address,
                            displayName: detail.summary.from.displayLabel
                        )
                    }
                },
                at: 1
            )
            actionCommands.insert(
                PaletteItem(
                    id: "forward-selected",
                    group: .action,
                    title: store.l("menu.forward"),
                    subtitle: detail.summary.subject,
                    searchKeywords: "forward send 转发",
                    icon: "arrowshape.turn.up.right",
                    shortcut: nil
                ) {
                    store.prepareForward(detail: detail)
                    openWindow(id: "compose")
                },
                at: 1
            )
        }
        if store.isViewingTrash && !store.messages.isEmpty {
            actionCommands.append(
                PaletteItem(
                    id: "empty-trash",
                    group: .action,
                    title: store.l("command.empty_trash"),
                    subtitle: store.l("action.empty_trash"),
                    searchKeywords: "empty trash delete clear 清空 废纸篓 垃圾箱 删除",
                    icon: "trash",
                    shortcut: nil
                ) {
                    store.showEmptyTrashConfirm = true
                }
            )
        }

        var viewCommands: [PaletteItem] = []
        for split in InboxTriageFilter.allCases {
            let localized = split.localizedTitle(localeCode: store.effectiveLocaleCode)
            let en = split.localizedTitle(localeCode: "en")
            viewCommands.append(
                PaletteItem(
                    id: "split-\(split.id)",
                    group: .view,
                    title: localized,
                    subtitle: store.lf("palette.split.subtitle", localized),
                    searchKeywords: "split inbox tab \(localized) \(en) \(split.rawValue) 分栏 收件箱 主要 重要 通知 订阅 推广 全部 vip",
                    icon: split.systemImage,
                    shortcut: "⌃\(split.shortcutIndex)"
                ) {
                    store.selection = .smart(.unifiedInbox)
                    store.clearSearch(reload: false)
                    Task { await store.setInboxTriageFilter(split) }
                }
            )
        }
        for sf in SmartFolder.allCases {
            let localized = sf.localizedTitle(localeCode: store.effectiveLocaleCode)
            let en = sf.localizedTitle(localeCode: "en")
            let extraKeywords: String = sf == .attachments
                ? " receipts pdf invoice files quicklook 附件 票据 发票 文件"
                : ""
            viewCommands.append(
                PaletteItem(
                    id: "sf-\(sf.id)",
                    group: .view,
                    title: localized,
                    subtitle: store.l("palette.smart_view"),
                    searchKeywords: "\(localized) \(en) \(sf.rawValue)\(extraKeywords)",
                    icon: sf.systemImage,
                    shortcut: shortcutForSmartFolder(sf)
                ) {
                    store.selectSidebar(.smart(sf))
                }
            )
        }
        for acct in store.accounts {
            let title = store.lf("command.account_inbox", acct.displayName)
            let inbox = store.folders.first(where: { $0.accountId == acct.id && $0.specialUse == .inbox })
                ?? store.folders.first(where: { $0.accountId == acct.id })
            let inboxPath = inbox?.path ?? "INBOX"
            let inboxLabel = inbox?.specialUse.localizedTitle(localeCode: store.effectiveLocaleCode)
                ?? inbox?.displayName
                ?? SpecialUse.inbox.localizedTitle(localeCode: store.effectiveLocaleCode)
                ?? "INBOX"
            viewCommands.append(
                PaletteItem(
                    id: "acct-inbox-\(acct.id)",
                    group: .view,
                    title: title,
                    subtitle: acct.email.address,
                    searchKeywords: "inbox account \(acct.displayName) \(acct.email.address) 收件箱 账户",
                    icon: "tray",
                    shortcut: nil
                ) {
                    store.selectSidebar(.folder(accountId: acct.id, path: inboxPath, displayName: inboxLabel))
                }
            )
        }
        for saved in store.savedSearches {
            viewCommands.append(
                PaletteItem(
                    id: "saved-view-\(saved.id)",
                    group: .view,
                    title: saved.name,
                    subtitle: store.lf("palette.saved_view.subtitle", saved.query),
                    searchKeywords: "saved view search \(saved.name) \(saved.query) 视图 搜索 保存",
                    icon: saved.icon,
                    shortcut: nil
                ) {
                    store.applySavedSearch(saved)
                }
            )
        }

        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let recents = store.commandPaletteRecentsStore

        func rankGroup(_ groupItems: [PaletteItem], applyMruWhenEmpty: Bool) -> [PaletteItem] {
            if trimmedQuery.isEmpty && !applyMruWhenEmpty {
                return groupItems
            }
            let candidates = groupItems.map {
                CommandPaletteRankCandidate(
                    id: $0.id,
                    title: $0.title,
                    subtitle: $0.subtitle,
                    keywords: $0.searchKeywords
                )
            }
            let indices = CommandPaletteRanking.rankedIndices(
                candidates: candidates,
                query: trimmedQuery,
                recents: recents
            )
            return indices.map { groupItems[$0] }
        }

        return rankGroup(selectionCommands, applyMruWhenEmpty: false)
            + rankGroup(actionCommands, applyMruWhenEmpty: true)
            + rankGroup(viewCommands, applyMruWhenEmpty: true)
    }
}
