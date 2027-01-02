import Foundation

public enum AppAppearance: String, Codable, Sendable, CaseIterable, Identifiable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    public var id: String { rawValue }

    public static func from(code: String) -> AppAppearance {
        switch code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "light": .light
        case "dark": .dark
        default: .system
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("appearance.\(rawValue)", localeCode: localeCode)
    }
}

public struct PlumeLaunchOptions: Sendable, Equatable {
    public var language: AppLanguage?
    public var appearance: AppAppearance?
    public var smartFolder: SmartFolder?
    public var openSettingsTab: String?
    public var demoMode: Bool
    public var demoSyncing: Bool
    public var openCompose: Bool
    public var openPalette: Bool
    public var openTranslation: Bool
    public var openAi: Bool
    public var listDensity: ListDensity?
    public var initialSearchQuery: String?
    public var demoTriggerAiSearch: Bool
    public var snapshotOutPath: String?
    public var selectMessageId: String?
    public var openBriefing: Bool
    public var briefingTab: String?
    public var demoAskQuestion: String?
    public var inboxTab: InboxTriageFilter?
    public var expandThread: Bool
    public var openDossier: Bool
    public var readerZoom: Double?
    public var readerWidth: ReaderWidthMode?
    public var markReadDelay: MarkAsReadDelay?
    public var openQuickReply: Bool
    public var selectSubjectContains: String?
    public var openShortcuts: Bool
    public var openTriageSprint: Bool

    public init(
        language: AppLanguage? = nil,
        appearance: AppAppearance? = nil,
        smartFolder: SmartFolder? = nil,
        openSettingsTab: String? = nil,
        demoMode: Bool = false,
        demoSyncing: Bool = false,
        openCompose: Bool = false,
        openPalette: Bool = false,
        openTranslation: Bool = false,
        openAi: Bool = false,
        listDensity: ListDensity? = nil,
        initialSearchQuery: String? = nil,
        demoTriggerAiSearch: Bool = false,
        snapshotOutPath: String? = nil,
        selectMessageId: String? = nil,
        openBriefing: Bool = false,
        briefingTab: String? = nil,
        demoAskQuestion: String? = nil,
        inboxTab: InboxTriageFilter? = nil,
        expandThread: Bool = false,
        openDossier: Bool = false,
        readerZoom: Double? = nil,
        readerWidth: ReaderWidthMode? = nil,
        markReadDelay: MarkAsReadDelay? = nil,
        openQuickReply: Bool = false,
        selectSubjectContains: String? = nil,
        openShortcuts: Bool = false,
        openTriageSprint: Bool = false
    ) {
        self.language = language
        self.appearance = appearance
        self.smartFolder = smartFolder
        self.openSettingsTab = openSettingsTab
        self.demoMode = demoMode
        self.demoSyncing = demoSyncing
        self.openCompose = openCompose
        self.openPalette = openPalette
        self.openTranslation = openTranslation
        self.openAi = openAi
        self.listDensity = listDensity
        self.initialSearchQuery = initialSearchQuery
        self.demoTriggerAiSearch = demoTriggerAiSearch
        self.snapshotOutPath = snapshotOutPath
        self.selectMessageId = selectMessageId
        self.openBriefing = openBriefing
        self.briefingTab = briefingTab
        self.demoAskQuestion = demoAskQuestion
        self.inboxTab = inboxTab
        self.expandThread = expandThread
        self.openDossier = openDossier
        self.readerZoom = readerZoom
        self.readerWidth = readerWidth
        self.markReadDelay = markReadDelay
        self.openQuickReply = openQuickReply
        self.selectSubjectContains = selectSubjectContains
        self.openShortcuts = openShortcuts
        self.openTriageSprint = openTriageSprint
    }

    public static func parse(arguments: [String], environment: [String: String]) -> PlumeLaunchOptions {
        func value(flag: String, envKey: String) -> String? {
            if let idx = arguments.firstIndex(of: flag), idx + 1 < arguments.count {
                let raw = arguments[idx + 1].trimmingCharacters(in: .whitespacesAndNewlines)
                if !raw.isEmpty { return raw }
            }
            if let raw = environment[envKey]?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty {
                return raw
            }
            return nil
        }

        func boolFlag(_ flag: String, envKey: String) -> Bool {
            if arguments.contains(flag) { return true }
            if let raw = environment[envKey]?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
                return raw == "1" || raw == "true" || raw == "yes"
            }
            return false
        }

        let lang = value(flag: "--lang", envKey: "PLUME_LANG").map { AppLanguage.from(code: $0) }
        let appearance = value(flag: "--appearance", envKey: "PLUME_APPEARANCE").map { AppAppearance.from(code: $0) }

        let smartFolder: SmartFolder? = value(flag: "--view", envKey: "PLUME_VIEW").flatMap { raw in
            let norm = raw.lowercased().replacingOccurrences(of: "-", with: "_")
            if let direct = SmartFolder(rawValue: norm) { return direct }
            switch norm {
            case "inbox": return .unifiedInbox
            case "otp", "codes": return .verificationCodes
            case "tempmail", "temp": return .tempMail
            case "subs", "subscription": return .subscriptions
            case "attachment", "receipts": return .attachments
            case "followup", "followups": return .followUp
            case "needsreply", "reply": return .needsReply
            default: return nil
            }
        }

        let validTabs: Set<String> = ["general", "accounts", "rules", "connection", "privacy", "ai"]
        let openSettingsTab: String? = value(flag: "--open-settings", envKey: "PLUME_OPEN_SETTINGS").flatMap { raw in
            let norm = raw.lowercased()
            return validTabs.contains(norm) ? norm : nil
        }

        let demoMode = boolFlag("--demo", envKey: "PLUME_DEMO")
        let demoSyncing = boolFlag("--demo-syncing", envKey: "PLUME_DEMO_SYNCING")
        let openCompose = boolFlag("--open-compose", envKey: "PLUME_OPEN_COMPOSE")
        let openPalette = boolFlag("--open-palette", envKey: "PLUME_OPEN_PALETTE")
        let openTranslation = boolFlag("--open-translation", envKey: "PLUME_OPEN_TRANSLATION")
        let openAi = boolFlag("--open-ai", envKey: "PLUME_OPEN_AI")
        let listDensity = value(flag: "--density", envKey: "PLUME_DENSITY").flatMap { ListDensity.parseStrict(code: $0) }
        let initialSearchQuery = value(flag: "--search", envKey: "PLUME_SEARCH")
        let demoTriggerAiSearch = boolFlag("--demo-ai-search", envKey: "PLUME_DEMO_AI_SEARCH")
        let snapshotOutPath = value(flag: "--snapshot-out", envKey: "PLUME_SNAPSHOT_OUT")
        let selectMessageId = value(flag: "--select-message", envKey: "PLUME_SELECT_MESSAGE")
        let openBriefing = boolFlag("--open-briefing", envKey: "PLUME_OPEN_BRIEFING")
        let briefingTab: String? = value(flag: "--briefing-tab", envKey: "PLUME_BRIEFING_TAB").flatMap { raw in
            BriefingDrawerMode.from(raw: raw)?.rawValue
        }
        let demoAskQuestion = value(flag: "--demo-ask", envKey: "PLUME_DEMO_ASK")
        let inboxTab = value(flag: "--inbox-tab", envKey: "PLUME_INBOX_TAB").flatMap { InboxTriageFilter.from(raw: $0) }
        let expandThread = boolFlag("--expand-thread", envKey: "PLUME_EXPAND_THREAD")
        let openDossier = boolFlag("--open-dossier", envKey: "PLUME_OPEN_DOSSIER")
        let readerZoom = value(flag: "--reader-zoom", envKey: "PLUME_READER_ZOOM").flatMap { ReaderZoom.parseStrict(code: $0) }
        let readerWidth = value(flag: "--reader-width", envKey: "PLUME_READER_WIDTH").flatMap { ReaderWidthMode.parseStrict(code: $0) }
        let markReadDelay = value(flag: "--mark-read-delay", envKey: "PLUME_MARK_READ_DELAY").flatMap { MarkAsReadDelay.parseStrict(code: $0) }
        let openQuickReply = boolFlag("--open-quick-reply", envKey: "PLUME_OPEN_QUICK_REPLY")
        let selectSubjectContains = value(flag: "--select-subject-contains", envKey: "PLUME_SELECT_SUBJECT_CONTAINS")
        let openShortcuts = boolFlag("--open-shortcuts", envKey: "PLUME_OPEN_SHORTCUTS")
        let openTriageSprint = boolFlag("--open-triage-sprint", envKey: "PLUME_OPEN_TRIAGE_SPRINT")

        return PlumeLaunchOptions(
            language: lang,
            appearance: appearance,
            smartFolder: smartFolder,
            openSettingsTab: openSettingsTab,
            demoMode: demoMode,
            demoSyncing: demoSyncing,
            openCompose: openCompose,
            openPalette: openPalette,
            openTranslation: openTranslation,
            openAi: openAi,
            listDensity: listDensity,
            initialSearchQuery: initialSearchQuery,
            demoTriggerAiSearch: demoTriggerAiSearch,
            snapshotOutPath: snapshotOutPath,
            selectMessageId: selectMessageId,
            openBriefing: openBriefing,
            briefingTab: briefingTab,
            demoAskQuestion: demoAskQuestion,
            inboxTab: inboxTab,
            expandThread: expandThread,
            openDossier: openDossier,
            readerZoom: readerZoom,
            readerWidth: readerWidth,
            markReadDelay: markReadDelay,
            openQuickReply: openQuickReply,
            selectSubjectContains: selectSubjectContains,
            openShortcuts: openShortcuts,
            openTriageSprint: openTriageSprint
        )
    }
}

public enum SpecialUse: String, Codable, Sendable {
    case inbox, sent, drafts, archive, trash, junk, all, flagged, custom

    public func localizedTitle(localeCode: String) -> String? {
        guard self != .custom else { return nil }
        return L10n.string("folder.special.\(rawValue)", localeCode: localeCode)
    }
}

public enum SmartFolder: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case unifiedInbox = "unified_inbox"
    case needsReply = "needs_reply"
    case followUp = "follow_up"
    case snoozed = "snoozed"
    case verificationCodes = "verification_codes"
    case starred = "starred"
    case scheduled = "scheduled"
    case drafts = "drafts"
    case sent = "sent"
    case subscriptions = "subscriptions"
    case attachments = "attachments"
    case tempMail = "temp_mail"
    case archive = "archive"
    case trash = "trash"

    public var id: String { rawValue }

    public var title: String {
        localizedTitle(localeCode: "en")
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("smart_folder.\(rawValue)", localeCode: localeCode)
    }

    public var systemImage: String {
        switch self {
        case .unifiedInbox: "tray.full"
        case .needsReply: "arrowshape.turn.up.left"
        case .followUp: "bell.badge"
        case .snoozed: "clock"
        case .verificationCodes: "key"
        case .starred: "star"
        case .scheduled: "calendar.badge.clock"
        case .drafts: "doc.text"
        case .sent: "paperplane"
        case .subscriptions: "newspaper"
        case .attachments: "paperclip"
        case .tempMail: "envelope.badge.shield.half.filled"
        case .archive: "archivebox"
        case .trash: "trash"
        }
    }
}

public struct AppSettings: Codable, Sendable, Equatable {
    public var language: String
    public var blockRemoteImages: Bool
    public var defaultUndoWindowSecs: UInt64
    public var autoCopyOtp: Bool
    public var notificationsEnabled: Bool
    public var imapIdleEnabled: Bool
    public var backgroundSyncIntervalSecs: UInt64
    public var tempMailDomain: String
    public var ai: AiConfig

    enum CodingKeys: String, CodingKey {
        case language, ai
        case blockRemoteImages = "block_remote_images"
        case defaultUndoWindowSecs = "default_undo_window_secs"
        case autoCopyOtp = "auto_copy_otp"
        case notificationsEnabled = "notifications_enabled"
        case imapIdleEnabled = "imap_idle_enabled"
        case backgroundSyncIntervalSecs = "background_sync_interval_secs"
        case tempMailDomain = "temp_mail_domain"
    }

    public init(
        language: String = "system",
        blockRemoteImages: Bool = true,
        defaultUndoWindowSecs: UInt64 = 5,
        autoCopyOtp: Bool = false,
        notificationsEnabled: Bool = true,
        imapIdleEnabled: Bool = true,
        backgroundSyncIntervalSecs: UInt64 = 60,
        tempMailDomain: String = "temp.plume.local",
        ai: AiConfig = AiConfig()
    ) {
        self.language = language
        self.blockRemoteImages = blockRemoteImages
        self.defaultUndoWindowSecs = defaultUndoWindowSecs
        self.autoCopyOtp = autoCopyOtp
        self.notificationsEnabled = notificationsEnabled
        self.imapIdleEnabled = imapIdleEnabled
        self.backgroundSyncIntervalSecs = backgroundSyncIntervalSecs
        self.tempMailDomain = tempMailDomain
        self.ai = ai
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.language = try c.decodeIfPresent(String.self, forKey: .language) ?? "system"
        self.blockRemoteImages = try c.decodeIfPresent(Bool.self, forKey: .blockRemoteImages) ?? true
        self.defaultUndoWindowSecs = try c.decodeIfPresent(UInt64.self, forKey: .defaultUndoWindowSecs) ?? 5
        self.autoCopyOtp = try c.decodeIfPresent(Bool.self, forKey: .autoCopyOtp) ?? false
        self.notificationsEnabled = try c.decodeIfPresent(Bool.self, forKey: .notificationsEnabled) ?? true
        self.imapIdleEnabled = try c.decodeIfPresent(Bool.self, forKey: .imapIdleEnabled) ?? true
        self.backgroundSyncIntervalSecs = try c.decodeIfPresent(UInt64.self, forKey: .backgroundSyncIntervalSecs) ?? 60
        self.tempMailDomain = try c.decodeIfPresent(String.self, forKey: .tempMailDomain) ?? "temp.plume.local"
        self.ai = try c.decodeIfPresent(AiConfig.self, forKey: .ai) ?? AiConfig()
    }
}

public struct SmartFolderCounts: Codable, Sendable, Equatable {
    public var unifiedInbox: UInt64
    public var needsReply: UInt64
    public var followUp: UInt64
    public var snoozed: UInt64
    public var verificationCodes: UInt64
    public var starred: UInt64
    public var scheduled: UInt64
    public var drafts: UInt64
    public var tempMail: UInt64
    public var subscriptions: Int
    public var attachments: UInt64
    public var inboxPrimary: Int
    public var inboxVip: Int
    public var inboxUpdates: Int
    public var inboxPromotions: Int
    public var inboxNewsletters: Int

    public var inboxNoiseCount: Int {
        inboxPromotions + inboxNewsletters
    }

    enum CodingKeys: String, CodingKey {
        case snoozed, starred, scheduled, drafts, subscriptions, attachments
        case unifiedInbox = "unified_inbox"
        case needsReply = "needs_reply"
        case followUp = "follow_up"
        case verificationCodes = "verification_codes"
        case tempMail = "temp_mail"
        case inboxPrimary = "inbox_primary"
        case inboxVip = "inbox_vip"
        case inboxUpdates = "inbox_updates"
        case inboxPromotions = "inbox_promotions"
        case inboxNewsletters = "inbox_newsletters"
    }

    public init(
        unifiedInbox: UInt64,
        needsReply: UInt64,
        followUp: UInt64,
        snoozed: UInt64,
        verificationCodes: UInt64,
        starred: UInt64,
        scheduled: UInt64,
        drafts: UInt64,
        tempMail: UInt64,
        subscriptions: Int = 0,
        attachments: UInt64 = 0,
        inboxPrimary: Int = 0,
        inboxVip: Int = 0,
        inboxUpdates: Int = 0,
        inboxPromotions: Int = 0,
        inboxNewsletters: Int = 0
    ) {
        self.unifiedInbox = unifiedInbox
        self.needsReply = needsReply
        self.followUp = followUp
        self.snoozed = snoozed
        self.verificationCodes = verificationCodes
        self.starred = starred
        self.scheduled = scheduled
        self.drafts = drafts
        self.tempMail = tempMail
        self.subscriptions = subscriptions
        self.attachments = attachments
        self.inboxPrimary = inboxPrimary
        self.inboxVip = inboxVip
        self.inboxUpdates = inboxUpdates
        self.inboxPromotions = inboxPromotions
        self.inboxNewsletters = inboxNewsletters
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.unifiedInbox = try c.decode(UInt64.self, forKey: .unifiedInbox)
        self.needsReply = try c.decode(UInt64.self, forKey: .needsReply)
        self.followUp = try c.decode(UInt64.self, forKey: .followUp)
        self.snoozed = try c.decode(UInt64.self, forKey: .snoozed)
        self.verificationCodes = try c.decode(UInt64.self, forKey: .verificationCodes)
        self.starred = try c.decode(UInt64.self, forKey: .starred)
        self.scheduled = try c.decode(UInt64.self, forKey: .scheduled)
        self.drafts = try c.decode(UInt64.self, forKey: .drafts)
        self.tempMail = try c.decode(UInt64.self, forKey: .tempMail)
        self.subscriptions = try c.decodeIfPresent(Int.self, forKey: .subscriptions) ?? 0
        self.attachments = try c.decodeIfPresent(UInt64.self, forKey: .attachments) ?? 0
        self.inboxPrimary = try c.decodeIfPresent(Int.self, forKey: .inboxPrimary) ?? 0
        self.inboxVip = try c.decodeIfPresent(Int.self, forKey: .inboxVip) ?? 0
        self.inboxUpdates = try c.decodeIfPresent(Int.self, forKey: .inboxUpdates) ?? 0
        self.inboxPromotions = try c.decodeIfPresent(Int.self, forKey: .inboxPromotions) ?? 0
        self.inboxNewsletters = try c.decodeIfPresent(Int.self, forKey: .inboxNewsletters) ?? 0
    }

    public static let zero = SmartFolderCounts(
        unifiedInbox: 0, needsReply: 0, followUp: 0, snoozed: 0,
        verificationCodes: 0, starred: 0, scheduled: 0, drafts: 0, tempMail: 0,
        subscriptions: 0, attachments: 0, inboxPrimary: 0, inboxVip: 0, inboxUpdates: 0,
        inboxPromotions: 0, inboxNewsletters: 0
    )
}

public struct DaemonStatus: Codable, Sendable {
    public var version: String
    public var pid: UInt32
    public var uptimeSecs: UInt64
    public var demoMode: Bool
    public var socketPath: String?
    public var httpListen: String?
    public var accountCount: Int
    public var totalUnread: UInt64
    public var smartCounts: SmartFolderCounts

    enum CodingKeys: String, CodingKey {
        case version, pid
        case uptimeSecs = "uptime_secs"
        case demoMode = "demo_mode"
        case socketPath = "socket_path"
        case httpListen = "http_listen"
        case accountCount = "account_count"
        case totalUnread = "total_unread"
        case smartCounts = "smart_counts"
    }
}

public struct RpcError: Codable, Sendable, Error, LocalizedError {
    public var code: Int
    public var message: String
    public var errorDescription: String? { message }
}

public enum DaemonEvent: Sendable {
    case accountStateChanged(accountId: String, state: AccountSyncState, error: String?)
    case syncProgress(
        accountId: String,
        folder: String,
        synced: Int,
        folderDisplayName: String?,
        completedFolders: Int?,
        totalFolders: Int?,
        phase: String?
    )
    case newMessage(MessageSummary)
    case verificationCodeDetected(OtpRecord)
    case messageUpdated(messageId: String, accountId: String)
    case outboxUpdated(OutboxItem)
    case offlineQueueUpdated(OfflineQueueSnapshot)
    case snoozeExpired(messageId: String, accountId: String, subject: String?)
    case followUpDue(messageId: String, accountId: String, subject: String)
    case tempMailReceived(aliasId: String, message: TempMessage)
    case countsUpdated(totalUnread: UInt64, smartCounts: SmartFolderCounts)
    case aiStreamDelta(streamId: String, messageId: String, kind: String, delta: String)
    case aiStreamCompleted(
        streamId: String,
        messageId: String,
        kind: String,
        summaryResult: AiSummaryResult?,
        draftResult: AiDraftReplyResult?
    )
    case aiTranslateStreamCompleted(
        streamId: String,
        messageId: String,
        translateResult: AiTranslateResult?
    )
    case aiAskStreamCompleted(
        streamId: String,
        messageId: String,
        result: AiAskInboxResult?,
        suggestedFollowUps: [String],
        reasoningSummary: String?
    )
    case aiStreamError(streamId: String, messageId: String, kind: String, error: String, canceled: Bool)
    case heartbeat(Int64)
    case unknown

    public static func decode(from data: Data) -> DaemonEvent {
        struct TagOnly: Decodable { let type: String }
        guard let tag = try? JSONDecoder().decode(TagOnly.self, from: data) else {
            return .unknown
        }
        let decoder = JSONDecoder()
        switch tag.type {
        case "account_state_changed":
            struct P: Decodable { let account_id: String; let state: AccountSyncState; let error: String? }
            if let p = try? decoder.decode(P.self, from: data) {
                return .accountStateChanged(accountId: p.account_id, state: p.state, error: p.error)
            }
        case "sync_progress":
            struct P: Decodable {
                let account_id: String
                let folder: String
                let synced: Int
                let folder_display_name: String?
                let completed_folders: Int?
                let total_folders: Int?
                let phase: String?
            }
            if let p = try? decoder.decode(P.self, from: data) {
                return .syncProgress(
                    accountId: p.account_id,
                    folder: p.folder,
                    synced: p.synced,
                    folderDisplayName: p.folder_display_name,
                    completedFolders: p.completed_folders,
                    totalFolders: p.total_folders,
                    phase: p.phase
                )
            }
        case "new_message":
            struct P: Decodable { let message: MessageSummary }
            if let p = try? decoder.decode(P.self, from: data) { return .newMessage(p.message) }
        case "verification_code_detected":
            struct P: Decodable { let record: OtpRecord }
            if let p = try? decoder.decode(P.self, from: data) { return .verificationCodeDetected(p.record) }
        case "message_updated":
            struct P: Decodable { let message_id: String; let account_id: String }
            if let p = try? decoder.decode(P.self, from: data) {
                return .messageUpdated(messageId: p.message_id, accountId: p.account_id)
            }
        case "outbox_updated":
            struct P: Decodable { let item: OutboxItem }
            if let p = try? decoder.decode(P.self, from: data) { return .outboxUpdated(p.item) }
        case "offline_queue_updated":
            struct P: Decodable { let snapshot: OfflineQueueSnapshot }
            if let p = try? decoder.decode(P.self, from: data) {
                return .offlineQueueUpdated(p.snapshot)
            }
        case "snooze_expired":
            struct P: Decodable { let message_id: String; let account_id: String; let subject: String? }
            if let p = try? decoder.decode(P.self, from: data) {
                return .snoozeExpired(messageId: p.message_id, accountId: p.account_id, subject: p.subject)
            }
        case "follow_up_due":
            struct P: Decodable { let message_id: String; let account_id: String; let subject: String }
            if let p = try? decoder.decode(P.self, from: data) {
                return .followUpDue(messageId: p.message_id, accountId: p.account_id, subject: p.subject)
            }
        case "temp_mail_received":
            struct P: Decodable { let alias_id: String; let message: TempMessage }
            if let p = try? decoder.decode(P.self, from: data) {
                return .tempMailReceived(aliasId: p.alias_id, message: p.message)
            }
        case "counts_updated":
            struct P: Decodable { let total_unread: UInt64; let smart_counts: SmartFolderCounts }
            if let p = try? decoder.decode(P.self, from: data) {
                return .countsUpdated(totalUnread: p.total_unread, smartCounts: p.smart_counts)
            }
        case "ai_stream_delta":
            struct P: Decodable {
                let stream_id: String
                let message_id: String
                let kind: String
                let delta: String
            }
            if let p = try? decoder.decode(P.self, from: data) {
                return .aiStreamDelta(
                    streamId: p.stream_id,
                    messageId: p.message_id,
                    kind: p.kind,
                    delta: p.delta
                )
            }
        case "ai_stream_completed":
            struct Meta: Decodable {
                let stream_id: String
                let message_id: String
                let kind: String
            }
            if let meta = try? decoder.decode(Meta.self, from: data) {
                if meta.kind == "summarize" {
                    struct SummaryPayload: Decodable { let result: AiSummaryResult? }
                    let summary = (try? decoder.decode(SummaryPayload.self, from: data))?.result
                    return .aiStreamCompleted(
                        streamId: meta.stream_id,
                        messageId: meta.message_id,
                        kind: meta.kind,
                        summaryResult: summary,
                        draftResult: nil
                    )
                } else if meta.kind == "draft_reply" || meta.kind == "polish_text" {
                    struct DraftPayload: Decodable { let result: AiDraftReplyResult? }
                    let draft = (try? decoder.decode(DraftPayload.self, from: data))?.result
                    return .aiStreamCompleted(
                        streamId: meta.stream_id,
                        messageId: meta.message_id,
                        kind: meta.kind,
                        summaryResult: nil,
                        draftResult: draft
                    )
                } else if meta.kind == "translate" {
                    struct TranslatePayload: Decodable { let result: AiTranslateResult? }
                    let translated = (try? decoder.decode(TranslatePayload.self, from: data))?.result
                    return .aiTranslateStreamCompleted(
                        streamId: meta.stream_id,
                        messageId: meta.message_id,
                        translateResult: translated
                    )
                } else if meta.kind == "ask_inbox" {
                    struct AskPayload: Decodable {
                        struct Inner: Decodable {
                            let answer: String?
                            let citations: [InboxCitation]?
                            let retrieved_count: Int?
                            let suggested_follow_ups: [String]?
                            let reasoning_summary: String?
                        }
                        let result: Inner?
                    }
                    let inner = (try? decoder.decode(AskPayload.self, from: data))?.result
                    let askResult: AiAskInboxResult? = inner.map {
                        AiAskInboxResult(
                            answer: $0.answer ?? "",
                            citations: $0.citations ?? [],
                            retrievedCount: $0.retrieved_count ?? 0
                        )
                    }
                    return .aiAskStreamCompleted(
                        streamId: meta.stream_id,
                        messageId: meta.message_id,
                        result: askResult,
                        suggestedFollowUps: inner?.suggested_follow_ups ?? [],
                        reasoningSummary: inner?.reasoning_summary
                    )
                } else {
                    return .aiStreamCompleted(
                        streamId: meta.stream_id,
                        messageId: meta.message_id,
                        kind: meta.kind,
                        summaryResult: nil,
                        draftResult: nil
                    )
                }
            }
        case "ai_stream_error":
            struct P: Decodable {
                let stream_id: String
                let message_id: String
                let kind: String
                let error: String
                let canceled: Bool
            }
            if let p = try? decoder.decode(P.self, from: data) {
                return .aiStreamError(
                    streamId: p.stream_id,
                    messageId: p.message_id,
                    kind: p.kind,
                    error: p.error,
                    canceled: p.canceled
                )
            }
        case "heartbeat":
            struct P: Decodable { let ts: Int64 }
            if let p = try? decoder.decode(P.self, from: data) { return .heartbeat(p.ts) }
        default:
            break
        }
        return .unknown
    }
}
