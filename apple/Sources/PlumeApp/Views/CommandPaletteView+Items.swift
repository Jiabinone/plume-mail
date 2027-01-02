import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

extension CommandPaletteView {
    var filteredItems: [PaletteItem] {
        let localeCode = store.effectiveLocaleCode
        let shortcutBindings = KeyboardShortcutStore.shared.resolvedBindings
        let selectedTargets = store.selectedMessages
        var selectionCommands: [PaletteItem] = []

        if !selectedTargets.isEmpty {
            let selectionSubtitle = selectionContext ?? ""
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
                    shortcut: CommandPaletteShortcutPresentation.shortcut(
                        actionId: allInTrashOrArchive ? nil : .archive,
                        bindings: shortcutBindings
                    )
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
                    shortcut: CommandPaletteShortcutPresentation.shortcut(actionId: .toggleRead, bindings: shortcutBindings)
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
                    shortcut: CommandPaletteShortcutPresentation.shortcut(actionId: .toggleStar, bindings: shortcutBindings)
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
                        shortcut: CommandPaletteShortcutPresentation.shortcut(actionId: .toggleMute, bindings: shortcutBindings)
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
                    shortcut: CommandPaletteShortcutPresentation.shortcut(actionId: .delete, bindings: shortcutBindings)
                ) {
                    Task { await store.deleteMessages(selectedTargets) }
                }
            )

            for macro in store.quickActionMacros {
                let ordered = QuickActionMacroEngine.executionOrder(for: macro.steps)
                let stepHint = QuickActionMacroL10n.format(
                    "macro.palette.subtitle",
                    localeCode: localeCode,
                    Int64(ordered.count),
                    macro.hasDestructiveStep
                        ? QuickActionMacroL10n.string("macro.palette.destructive_hint", localeCode: localeCode)
                        : selectionSubtitle
                )
                selectionCommands.append(
                    PaletteItem(
                        id: "sel-macro-\(macro.id)",
                        group: .selection,
                        title: macro.name,
                        subtitle: stepHint,
                        searchKeywords: "macro quick triage batch \(macro.name) 宏 快捷 批处理 分拣",
                        icon: macro.systemImage,
                        shortcut: nil
                    ) {
                        Task { await store.runQuickMacro(macro, on: selectedTargets) }
                    }
                )
            }
        }

        var actionCommands: [PaletteItem] = [
            PaletteItem(
                id: "compose",
                group: .action,
                title: store.l("palette.compose.title"),
                subtitle: store.l("palette.compose.subtitle"),
                searchKeywords: "compose new message write 写邮件 新建",
                icon: "square.and.pencil",
                shortcut: CommandPaletteShortcutPresentation.shortcut(actionId: .compose, bindings: shortcutBindings)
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
                shortcut: CommandPaletteShortcutPresentation.shortcut(actionId: .syncAll, bindings: shortcutBindings)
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
                id: "triage-sprint",
                group: .action,
                title: TriageSprintL10n.string("sprint.command.title", localeCode: localeCode),
                subtitle: TriageSprintL10n.string("sprint.command.subtitle", localeCode: localeCode),
                searchKeywords: "sprint inbox zero speed triage deck cards 冲刺 清零 极速 整理 卡片",
                icon: "bolt.fill",
                shortcut: "⇧⌘I"
            ) {
                NotificationCenter.default.post(name: .plumeOpenTriageSprint, object: nil)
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
                shortcut: CommandPaletteShortcutPresentation.shortcut(actionId: .cheatSheet, bindings: shortcutBindings)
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
                    subtitle: "",
                    searchKeywords: "print message paper pdf 打印 邮件",
                    icon: "printer",
                    shortcut: CommandPaletteShortcutPresentation.shortcut(actionId: .print, bindings: shortcutBindings)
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
        if !store.isAppLocked {
            actionCommands.append(
                PaletteItem(
                    id: "lock-app-now",
                    group: .action,
                    title: AppLockL10n.string("app_lock.menu.lock_now", localeCode: localeCode),
                    subtitle: store.isAppLockDemoActive
                        ? AppLockL10n.string("app_lock.palette.preview_subtitle", localeCode: localeCode)
                        : AppLockL10n.string("app_lock.palette.subtitle", localeCode: localeCode),
                    searchKeywords: "lock app privacy touch id biometric shield security 锁定 应用锁 隐私 触控 锁屏",
                    icon: "lock.fill",
                    shortcut: CommandPaletteShortcutPresentation.shortcut(actionId: .lockApp, bindings: shortcutBindings)
                ) {
                    if store.isAppLockDemoActive {
                        store.enterLockPreview()
                    } else if !store.isAppLocked {
                        store.lockAppNow(reason: .manual)
                    }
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

        let parsed = CommandPaletteParsedQuery.parse(query)
        let term = parsed.term
        let recents = store.commandPaletteRecentsStore
        let labelAndViewCommands = buildLabelAndSavedViewItems(localeCode: localeCode)

        func rankGroup(_ groupItems: [PaletteItem], applyMruWhenEmpty: Bool) -> [PaletteItem] {
            if term.isEmpty && !applyMruWhenEmpty {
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
                query: term,
                recents: recents
            )
            return indices.map { groupItems[$0] }
        }

        switch parsed.scope {
        case .commands:
            if term.isEmpty {
                let recentItems = buildRecentCommandItems(from: selectionCommands + actionCommands)
                let recentIdSet = Set(recentItems.map(\.id))
                let remainingSelections = selectionCommands.filter { !recentIdSet.contains($0.id) }
                let remainingActions = actionCommands.filter { !recentIdSet.contains($0.id) }
                return recentItems
                    + rankGroup(remainingSelections, applyMruWhenEmpty: false)
                    + rankGroup(remainingActions, applyMruWhenEmpty: true)
            }
            return buildSmartActionItems(query: term, localeCode: localeCode)
                + rankGroup(selectionCommands, applyMruWhenEmpty: false)
                + rankGroup(actionCommands, applyMruWhenEmpty: true)

        case .labelsAndViews:
            if term.isEmpty {
                return labelAndViewCommands
            }
            return rankGroup(labelAndViewCommands, applyMruWhenEmpty: false)

        case .messages:
            return buildLiveMessageItems(term: term, localeCode: localeCode)

        case .aiTranslate:
            return []

        case .all:
            let messageItems = buildLiveMessageItems(term: term, localeCode: localeCode)
            if term.isEmpty {
                let recentItems = buildRecentCommandItems(from: selectionCommands + actionCommands)
                let recentIdSet = Set(recentItems.map(\.id))
                let remainingSelections = selectionCommands.filter { !recentIdSet.contains($0.id) }
                let remainingActions = actionCommands.filter { !recentIdSet.contains($0.id) }
                return recentItems
                    + rankGroup(remainingSelections, applyMruWhenEmpty: false)
                    + rankGroup(remainingActions, applyMruWhenEmpty: true)
                    + labelAndViewCommands
                    + rankGroup(viewCommands, applyMruWhenEmpty: true)
            }
            return buildSmartActionItems(query: term, localeCode: localeCode)
                + rankGroup(selectionCommands, applyMruWhenEmpty: false)
                + rankGroup(actionCommands, applyMruWhenEmpty: true)
                + rankGroup(labelAndViewCommands, applyMruWhenEmpty: false)
                + rankGroup(viewCommands, applyMruWhenEmpty: true)
                + messageItems
        }
    }
}
