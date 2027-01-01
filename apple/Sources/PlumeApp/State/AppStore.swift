import AppKit
import Foundation
import Observation
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

public struct AttachmentQuickLookSession: Identifiable, Sendable, Equatable {
    public let id: String
    public let item: IndexedAttachmentItem
    public let fileURL: URL

    public init(item: IndexedAttachmentItem, fileURL: URL) {
        self.id = "\(item.id):\(fileURL.path)"
        self.item = item
        self.fileURL = fileURL
    }
}

public enum SidebarSelection: Hashable, Sendable {
    case smart(SmartFolder)
    case folder(accountId: String, path: String, displayName: String)
    case label(String)
}

public enum SettingsTab: String, Hashable, Sendable {
    case general
    case accounts
    case rules
    case connection
    case privacy
    case ai
}

public struct ComposeDraftState: Sendable {
    public var sessionId: UUID = UUID()
    public var accountId: String = ""
    public var to: String = ""
    public var cc: String = ""
    public var bcc: String = ""
    public var subject: String = ""
    public var body: String = ""
    public var inReplyTo: String? = nil
    public var references: [String] = []
    public var draftUid: UInt32? = nil
    public var remoteDraftUpdatedAtTs: Int64? = nil
    public var attachments: [ComposeAttachment] = []
    public var suggestedTranslateLanguage: TranslationTargetLanguage? = nil
}

public struct MailRuleEditorSession: Identifiable, Sendable {
    public let id = UUID()
    public var rule: MailRule
    public var isEditingExisting: Bool
    public var aiExplanation: String?
    public var initialPreview: RulePreviewResult?

    public init(
        rule: MailRule,
        isEditingExisting: Bool,
        aiExplanation: String? = nil,
        initialPreview: RulePreviewResult? = nil
    ) {
        self.rule = rule
        self.isEditingExisting = isEditingExisting
        self.aiExplanation = aiExplanation
        self.initialPreview = initialPreview
    }
}

public struct UndoToast: Identifiable, Sendable, Equatable {
    public enum Phase: Sendable, Equatable {
        case undoWindow
        case sending
        case sent
        case scheduled
        case failed(String)
    }

    public let id: String
    public let subject: String
    public let undoUntilTs: Int64?
    public var phase: Phase

    public init(id: String, subject: String, undoUntilTs: Int64? = nil, phase: Phase = .undoWindow) {
        self.id = id
        self.subject = subject
        self.undoUntilTs = undoUntilTs
        self.phase = phase
    }
}

public struct SyncActivityState: Equatable, Sendable {
    public enum Phase: Equatable, Sendable {
        case syncing
        case completed(newCount: Int)
        case partialFailure(newCount: Int, failedCount: Int, totalCount: Int, summary: String)
        case failed(message: String)
    }

    public var phase: Phase
    public var accountId: String?
    public var accountLabel: String?
    public var currentFolderLabel: String?
    public var completedSteps: Int
    public var totalSteps: Int
    public var progressFraction: Double
    public var newMessagesCount: Int
    public var failedAccountIds: [String] = []
}

public struct PendingSystemTranslation: Sendable {
    public let messageId: String
    public let subject: String
    public let paragraphs: [String]
    public let htmlDocument: PreparedHtmlTranslation?
    public let sourceLanguageIdentifier: String?
    public let target: TranslationTargetLanguage

    public init(
        messageId: String,
        subject: String,
        paragraphs: [String],
        htmlDocument: PreparedHtmlTranslation? = nil,
        sourceLanguageIdentifier: String? = nil,
        target: TranslationTargetLanguage
    ) {
        self.messageId = messageId
        self.subject = subject
        self.paragraphs = paragraphs
        self.htmlDocument = htmlDocument
        self.sourceLanguageIdentifier = sourceLanguageIdentifier
        self.target = target
    }
}

@Observable
@MainActor
final class AppStore {
    let client: PlumeAPIClient
    let launcher = DaemonLauncher()

    var connectionMode: String = "local" // "local" or "remote"
    var localSocketPath: String
    var remoteBaseURL: String = "http://127.0.0.1:7878"
    var remoteToken: String = ""
    var appliedConnectionMode: String = "local"
    var appliedLocalSocketPath: String = ""
    var appliedRemoteBaseURL: String = "http://127.0.0.1:7878"
    var appliedRemoteToken: String = ""

    // MARK: - Sync Health & Local Storage Diagnostics
    var syncHealthReport: SyncHealthReport?
    var storageBreakdown: StorageBreakdown?
    var offlineQueue: OfflineQueueSnapshot = .empty
    var diagnosticsGeneration: Int = 0
    var offlineQueueGeneration: Int = 0
    var isLoadingOfflineQueue: Bool = false
    var retryingOfflineMutationIds: Set<String> = []
    var isRetryingAllOfflineMutations: Bool = false
    var discardingOfflineMutationIds: Set<String> = []
    var offlineQueueError: String? = nil
    var isLoadingDiagnostics: Bool = false
    var diagnosticsError: String? = nil
    var isPruningCache: Bool = false
    var isClearingAiCache: Bool = false
    var isVacuumingStorage: Bool = false
    var retryingAccountIds: Set<String> = []
    var storageActionFeedback: String?
    var storageActionIsError: Bool = false
    var isConnected: Bool = false
    var isDemoMode: Bool = false
    var statusError: String? = nil

    var hasPendingConnectionChanges: Bool {
        if connectionMode != appliedConnectionMode { return true }
        if connectionMode == "local" {
            return localSocketPath != appliedLocalSocketPath
        }
        return remoteBaseURL != appliedRemoteBaseURL || remoteToken != appliedRemoteToken
    }

    var accounts: [AccountInfo] = []
    var folders: [FolderInfo] = []
    var presets: [ProviderPreset] = []
    var smartCounts: SmartFolderCounts = .zero
    var totalUnread: UInt64 = 0
    var settings: AppSettings = AppSettings()
    var trustedSenders: [String] = []
    var senderPreferences: [SenderPreference] = []
    var senderPreferencesByAddress: [String: SenderPreference] = [:]
    var senderPrefMutationSeq: [String: Int] = [:]
    var recentUnreadMessages: [MessageSummary] = []

    var selection: SidebarSelection = .smart(.unifiedInbox)
    var messages: [MessageSummary] = []
    var selectedMessageId: String? = nil
    var selectedMessageIds: Set<String> = []
    var selectedDetail: MessageDetail? = nil

    var selectedMessages: [MessageSummary] {
        if !selectedMessageIds.isEmpty {
            return messages.filter { selectedMessageIds.contains($0.id) }
        }
        if let mid = selectedMessageId, let m = messages.first(where: { $0.id == mid }) {
            return [m]
        }
        if let detail = selectedDetail {
            return [detail.summary]
        }
        return []
    }

    var isViewingTrash: Bool {
        switch selection {
        case .smart(.trash):
            return true
        case .folder(let accountId, let path, _):
            if let folder = folders.first(where: { $0.accountId == accountId && $0.path == path }),
               folder.specialUse == .trash {
                return true
            }
            let lower = path.lowercased()
            return lower.contains("trash") || lower.contains("deleted") || lower.contains("bin")
        default:
            return false
        }
    }

    var trashAccountIdForCurrentSelection: String? {
        if case .folder(let accountId, _, _) = selection {
            return accountId
        }
        return nil
    }

    var isMultiAccountUnifiedView: Bool {
        guard accounts.count >= 2 else { return false }
        switch selection {
        case .smart, .label:
            return true
        case .folder:
            return false
        }
    }

    var suppressNextMultiSelectLoadForId: String? = nil

    var suppressNextSelectionReload = false

    var threadMessages: [MessageSummary] = []
    var outboxItems: [OutboxItem] = []
    var selectedOutboxId: String? = nil
    var otpRecords: [OtpRecord] = []
    var tempAliases: [TempAlias] = []
    var selectedTempAliasId: String? = nil
    var tempMessages: [TempMessage] = []

    // Subscription Hub
    var subscriptions: [SubscriptionSenderSummary] = []
    var selectedSubscriptionSender: String? = nil
    var subscriptionFilter: SubscriptionFilter = .all
    var isLoadingSubscriptions: Bool = false
    var isUnsubscribingSender: String? = nil
    var subscriptionDigest: AiDigestSubscriptionsResult? = nil
    var isLoadingSubscriptionDigest: Bool = false
    var subscriptionDigestError: String? = nil

    // First-Time Sender Screener
    var showScreenerSheet: Bool = false
    var screenerCandidates: [ScreenerCandidate] = []
    var screenerDecisions: [ScreenerDecisionRecord] = []
    var screenerSummary: ScreenerSummary = .zero
    var screenerActiveTab: ScreenerSheetTab = .pending
    var isLoadingScreener: Bool = false
    var busyScreenerSenders: Set<String> = []
    var screenerError: String? = nil
    var screenerFeedback: String? = nil
    var screenerPendingCount: Int { Int(screenerSummary.pendingCount) }

    // Attachments & Receipts Hub
    var indexedAttachments: [IndexedAttachmentItem] = []
    var selectedAttachmentId: String? = nil
    var attachmentCategoryFilter: AttachmentCategory = .all
    var attachmentAccountFilter: String? = nil
    var attachmentSearchQuery: String = ""
    var isLoadingAttachments: Bool = false
    var busyAttachmentIds: Set<String> = []
    var attachmentLoadGeneration: Int = 0
    var cachedAttachmentURLs = BoundedCache<String, (accountId: String, url: URL)>(capacity: 128)
    var quickLookSession: AttachmentQuickLookSession? = nil

    // Smart Mail Rules
    var mailRules: [MailRule] = []
    var mailRuleEditorSession: MailRuleEditorSession? = nil
    var runningRuleIds: Set<String> = []
    var aiRuleParsing: Bool = false
    var ruleStatusMessage: String? = nil
    var ruleErrorMessage: String? = nil

    // Saved Smart Views & Quick Reply Templates
    var savedSearches: [SavedSearch] = []
    var activeSavedSearchId: String? = nil
    var replyTemplates: [ReplyTemplate] = []
    var labels: [MailLabel] = []
    var labelPopoverTriggerNonce: Int = 0
    var launchExpandThread: Bool = false
    var launchOpenDossier: Bool = false

    // Inline Quick Reply
    var quickReplyDrafts = BoundedCache<String, String>(capacity: 64)
    var launchOpenQuickReply: Bool = false
    var quickReplyFocusNonce: Int = 0
    var hasCompletedLaunchRouting: Bool = false

    // Reader Preferences
    var readerZoom: Double = ReaderZoom.defaultValue
    var readerWidthMode: ReaderWidthMode = .standard
    var markAsReadDelay: MarkAsReadDelay = .immediate
    var pendingMarkReadTask: Task<Void, Never>? = nil
    var pendingMarkReadMessageId: String? = nil

    var searchText: String = ""
    var remoteSearch: Bool = false
    var unreadOnly: Bool = false
    var inboxTriageFilter: InboxTriageFilter = .primary
    var isClassifyingMessage: Bool = false
    var isLoadingMessages: Bool = false
    var aiSearchExplanation: String? = nil
    var aiExplainedQuery: String? = nil
    var aiParseGeneration: UInt64 = 0
    var isParsingAiSearch: Bool = false

    var parsedSearchChips: [SearchFilterChip] {
        SearchQueryParser.extractChips(from: searchText)
    }

    /// True when the active list/search view filters strictly to unread messages (`unreadOnly` or `is:unread`).
    var isUnreadFilterActive: Bool {
        unreadOnly || SearchQueryParser.parse(searchText).isRead == false
    }

    // AI Panel
    var showAiPanel: Bool = false
    var aiLoading: Bool = false
    var aiSummary: AiSummaryResult? = nil
    var aiTodos: [AiTodoItem] = []
    var aiError: String? = nil
    var activeSummaryStreamId: String? = nil
    var streamingSummaryRawText: String = ""
    var activeDraftStreamId: String? = nil
    var lastStreamedDraftBody: String = ""
    var draftStreamError: String? = nil
    var isStreamingSummary: Bool { activeSummaryStreamId != nil }
    var isStreamingDraft: Bool { activeDraftStreamId != nil }
    var canRetryDraftStream: Bool { lastDraftStreamRequest != nil }
    var draftStreamYieldedToUser: Bool = false
    var lastDraftStreamRequest: (detail: MessageDetail, instruction: String?)? = nil
    var autoSummarizeTask: Task<Void, Never>? = nil
    internal var autoSummarizeDelayNanoseconds: UInt64 = 250_000_000

    // Compose AI Polish Stream
    var activePolishStreamId: String? = nil
    var polishStreamRawText: String = ""
    var polishStreamStyle: ComposePolishStyle = .clarity
    var polishStreamIncludeSubject: Bool = false
    var polishStreamIsLocalAI: Bool = false
    var polishStreamEndpointHost: String = ""
    var polishPreviewSubject: String? = nil
    var polishPreviewBody: String = ""
    var polishPreservedSignatureBlock: String = ""
    var polishPreviewVisible: Bool = false
    var polishStreamError: String? = nil
    var isPolishingDraft: Bool { activePolishStreamId != nil }

    // Translation Bar & Reader View
    var preferredTranslationEngine: TranslationEngine = .system
    var autoTranslateForeignEmails: Bool = false
    var composeTranslateLocalOnly: Bool = false
    var composeCloudTranslateConfirmed: Bool = false
    var otpQuickPasteHotkeyEnabled: Bool = true
    var otpQuickPasteShortcut: OtpShortcut = .default
    var showTranslationBar: Bool = false
    var translationDisplayMode: TranslationDisplayMode = .original
    var activeTranslationTarget: TranslationTargetLanguage = .zhHans
    var activeTranslationEngine: TranslationEngine = .system
    var activeTranslation: EmailTranslationResult? = nil
    var translationLoading: Bool = false
    var translationError: String? = nil
    var pendingSystemTranslation: PendingSystemTranslation? = nil
    var systemTranslationRequestNonce: Int = 0
    var translationCache = BoundedCache<String, EmailTranslationResult>(capacity: 64)
    var autoTranslateTask: Task<Void, Never>? = nil
    var manuallyDismissedTranslationMessageId: String? = nil

    // UI Overlays & Preferences
    var selectedAppearance: AppAppearance = .system
    var listDensity: ListDensity = .comfortable
    var showCommandPalette: Bool = false {
        didSet {
            if showCommandPalette {
                showShortcutsSheet = false
            }
        }
    }
    var showShortcutsSheet: Bool = false {
        didSet {
            if showShortcutsSheet {
                showCommandPalette = false
            }
        }
    }
    var launchOpenShortcuts: Bool = false
    var showEmptyTrashConfirm: Bool = false
    var snoozePopoverTriggerNonce: Int = 0
    var selectedSettingsTab: SettingsTab = .general
    var pendingOpenSettingsOnLaunch: Bool = false
    var pendingOpenSettingsFromSheet: Bool = false
    var launchOpenCompose: Bool = false
    var launchOpenBriefing: Bool = false
    let launchBriefingMode: BriefingDrawerMode
    let launchDemoAskQuestion: String?
    let launchDemoTriggerAiSearch: Bool
    let launchSnapshotOutPath: String?

    // Daily Briefing & Ask My Inbox
    var showBriefingSheet: Bool = false
    var briefingMode: BriefingDrawerMode = .briefing
    var briefingWindowHours: Int = 48
    var dailyBriefing: AiDailyBriefingResult? = nil
    var isLoadingBriefing: Bool = false
    var briefingError: String? = nil
    var briefingNeedsAiConfig: Bool = false
    var askInboxQuestion: String = ""
    var askInboxLastQuestion: String = ""
    var askInboxResult: AiAskInboxResult? = nil
    var isAskingInbox: Bool = false
    var askInboxError: String? = nil
    var askInboxNeedsAiConfig: Bool = false
    var briefingGeneration: Int = 0
    var askInboxGeneration: Int = 0
    var activeUndoToast: UndoToast? = nil
    var copiedToastLabel: String? = nil
    var copiedToastValue: String? = nil

    // Triage Action Undo Stack (⌘Z), Inbox Zero Progress & ⌘K Recents
    var triageUndoStack: TriageUndoStack = TriageUndoStack()
    var activeTriageUndoEntry: TriageUndoEntry? = nil
    var isPerformingTriageUndo: Bool = false
    var todayTriagedCount: Int = 0
    let inboxZeroProgressStore: InboxZeroProgressStore
    let commandPaletteRecentsStore: CommandPaletteRecentsStore
    var triageUndoDismissTask: Task<Void, Never>? = nil

    var canUndoTriage: Bool {
        !triageUndoStack.isEmpty && !isPerformingTriageUndo
    }
    var actionError: String? = nil
    var lastComposeError: String? = nil
    var downloadingAttachmentKeys: Set<String> = []
    var cancelingOutboxIds: Set<String> = []
    var onRestoreComposeWindow: (() -> Void)? = nil
    var composeState: ComposeDraftState = ComposeDraftState()

    // Sync Progress Feedback
    var syncActivity: SyncActivityState? = nil
    var syncingAccountIds: Set<String> = []
    var isBatchSyncingAll: Bool = false
    var batchTargetAccountIds: Set<String> = []
    var batchCompletedAccountIds: Set<String> = []
    var batchAccountProgress: [String: Double] = [:]
    var isSyncing: Bool {
        !syncingAccountIds.isEmpty || syncActivity?.phase == .syncing
    }
    var syncDismissTask: Task<Void, Never>? = nil
    var errorDismissTask: Task<Void, Never>? = nil
    var copiedToastDismissTask: Task<Void, Never>? = nil
    var sentDraftCache = BoundedCache<String, ComposeDraftState>(capacity: 32)
    var loadMessagesGeneration: Int = 0
    var loadMessageDetailGeneration: Int = 0
    var pinnedMessageIdForNextLoad: String? = nil

    var eventTask: Task<Void, Never>?
    var launchLanguageOverride: AppLanguage?
    var launchAppearanceOverride: AppAppearance?
    var launchDensityOverride: ListDensity?
    let launchReaderZoomOverride: Double?
    let launchReaderWidthOverride: ReaderWidthMode?
    let launchMarkReadDelayOverride: MarkAsReadDelay?
    let launchDemoMode: Bool
    let launchDemoSyncing: Bool
    let launchOpenPalette: Bool
    let launchOpenTranslation: Bool
    let launchOpenAi: Bool
    let launchSelectMessageId: String?
    let launchSelectSubjectContains: String?

    var effectiveAppearance: AppAppearance {
        launchAppearanceOverride ?? selectedAppearance
    }

    var effectiveListDensity: ListDensity {
        launchDensityOverride ?? listDensity
    }

    var selectedLanguage: AppLanguage {
        AppLanguage.from(code: settings.language)
    }

    var effectiveLanguage: AppLanguage {
        launchLanguageOverride ?? selectedLanguage
    }

    var effectiveLocaleCode: String {
        effectiveLanguage.resolveLocaleCode()
    }

    var shouldPersistLanguagePreference: Bool {
        !isDemoMode && !launchDemoMode && launchLanguageOverride == nil
    }

    var shouldReduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    var effectiveLocale: Locale {
        Locale(identifier: effectiveLocaleCode)
    }

    var preferredAiTargetLanguage: String {
        let configured = settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty && configured.lowercased() != "auto" {
            return configured
        }
        return effectiveLocaleCode == "zh-Hans" ? "zh-CN" : "en"
    }

    func l(_ key: String) -> String {
        L10n.string(key, localeCode: effectiveLocaleCode)
    }

    func lf(_ key: String, _ args: CVarArg...) -> String {
        L10n.format(key, localeCode: effectiveLocaleCode, arguments: args)
    }

    init() {
        let defaults = UserDefaults.standard
        let envSock = ProcessInfo.processInfo.environment["PLUME_SOCKET"]
        let defaultSock = (ProcessInfo.processInfo.environment["PLUME_HOME"] ?? (NSHomeDirectory() + "/.plume")) + "/plume.sock"
        let sock = envSock ?? defaults.string(forKey: "plume.localSocketPath") ?? defaultSock
        let mode = envSock != nil ? "local" : (defaults.string(forKey: "plume.connectionMode") ?? "local")
        let baseURL = defaults.string(forKey: "plume.remoteBaseURL") ?? "http://127.0.0.1:7878"
        let token = defaults.string(forKey: "plume.remoteToken") ?? ""

        self.localSocketPath = sock
        self.connectionMode = mode
        self.remoteBaseURL = baseURL
        self.remoteToken = token
        self.appliedLocalSocketPath = sock
        self.appliedConnectionMode = mode
        self.appliedRemoteBaseURL = baseURL
        self.appliedRemoteToken = token
        let launchOptions = PlumeLaunchOptions.parse(
            arguments: CommandLine.arguments,
            environment: ProcessInfo.processInfo.environment
        )
        self.launchLanguageOverride = launchOptions.language
        self.launchAppearanceOverride = launchOptions.appearance
        self.launchDensityOverride = launchOptions.listDensity
        self.launchDemoMode = launchOptions.demoMode
        self.launchDemoSyncing = launchOptions.demoSyncing
        self.launchOpenPalette = launchOptions.openPalette
        self.launchOpenTranslation = launchOptions.openTranslation
        self.launchOpenAi = launchOptions.openAi
        self.launchSelectMessageId = launchOptions.selectMessageId
        self.launchSelectSubjectContains = launchOptions.selectSubjectContains
        if let sf = launchOptions.smartFolder {
            self.selection = .smart(sf)
        }
        if let tab = launchOptions.inboxTab {
            self.inboxTriageFilter = tab
        }
        if let tabRaw = launchOptions.openSettingsTab, let tab = SettingsTab(rawValue: tabRaw) {
            self.selectedSettingsTab = tab
            self.pendingOpenSettingsOnLaunch = true
        }
        if let initialSearch = launchOptions.initialSearchQuery {
            self.searchText = initialSearch
        }
        self.launchOpenCompose = launchOptions.openCompose
        self.launchOpenBriefing = launchOptions.openBriefing
        if let tabRaw = launchOptions.briefingTab, let parsedMode = BriefingDrawerMode.from(raw: tabRaw) {
            self.launchBriefingMode = parsedMode
        } else if launchOptions.demoAskQuestion != nil {
            self.launchBriefingMode = .ask
        } else {
            self.launchBriefingMode = .briefing
        }
        self.launchDemoAskQuestion = launchOptions.demoAskQuestion
        self.launchDemoTriggerAiSearch = launchOptions.demoTriggerAiSearch
        self.launchSnapshotOutPath = launchOptions.snapshotOutPath
        self.launchExpandThread = launchOptions.expandThread
        self.launchOpenDossier = launchOptions.openDossier
        self.launchOpenQuickReply = launchOptions.openQuickReply
        self.launchOpenShortcuts = launchOptions.openShortcuts

        let triageDefaults: UserDefaults
        if launchOptions.demoMode {
            let demoSuite = "plume.demo.triage.\(ProcessInfo.processInfo.processIdentifier)"
            let suiteDefaults = UserDefaults(suiteName: demoSuite) ?? defaults
            suiteDefaults.removePersistentDomain(forName: demoSuite)
            triageDefaults = suiteDefaults
        } else {
            triageDefaults = defaults
        }
        self.inboxZeroProgressStore = InboxZeroProgressStore(defaults: triageDefaults)
        self.commandPaletteRecentsStore = CommandPaletteRecentsStore(defaults: triageDefaults)
        self.todayTriagedCount = self.inboxZeroProgressStore.todayCount()

        let savedZoom = defaults.object(forKey: ReaderZoom.userDefaultsKey) as? Double ?? ReaderZoom.defaultValue
        self.launchReaderZoomOverride = launchOptions.readerZoom
        self.readerZoom = launchOptions.readerZoom ?? ReaderZoom.clamp(savedZoom)
        let savedWidth = ReaderWidthMode.resolve(code: defaults.string(forKey: ReaderWidthMode.userDefaultsKey))
        self.launchReaderWidthOverride = launchOptions.readerWidth
        self.readerWidthMode = launchOptions.readerWidth ?? savedWidth
        let savedMarkReadDelay = MarkAsReadDelay.resolve(code: defaults.string(forKey: MarkAsReadDelay.userDefaultsKey))
        self.launchMarkReadDelayOverride = launchOptions.markReadDelay
        self.markAsReadDelay = launchOptions.markReadDelay ?? savedMarkReadDelay

        let initialConfig: ConnectionConfig
        if mode == "remote", let url = URL(string: baseURL) {
            initialConfig = .remoteHTTP(baseURL: url, token: token)
        } else {
            initialConfig = .localSocket(path: sock)
        }
        self.client = PlumeAPIClient(config: initialConfig)
        self.settings.language = defaults.string(forKey: "plume.language") ?? "system"
        if let savedEngine = defaults.string(forKey: "plume.translationEngine"),
           let parsed = TranslationEngine(rawValue: savedEngine) {
            self.preferredTranslationEngine = parsed
        }
        self.autoTranslateForeignEmails = defaults.bool(forKey: "plume.autoTranslateForeignEmails")
        self.composeTranslateLocalOnly = defaults.bool(forKey: "plume.composeTranslateLocalOnly")
        self.composeCloudTranslateConfirmed = defaults.bool(forKey: "plume.composeCloudTranslateConfirmed")
        self.otpQuickPasteHotkeyEnabled = defaults.object(forKey: "plume.otpQuickPasteHotkeyEnabled") as? Bool ?? true
        if let shortcutData = defaults.data(forKey: "plume.otpQuickPasteShortcut"),
           let decoded = try? JSONDecoder().decode(OtpShortcut.self, from: shortcutData) {
            self.otpQuickPasteShortcut = decoded
        }
        if let savedAppearance = defaults.string(forKey: "plume.appearance") {
            self.selectedAppearance = AppAppearance.from(code: savedAppearance)
        }
        if let savedDensity = defaults.string(forKey: "plume.listDensity") {
            self.listDensity = ListDensity.from(code: savedDensity)
        }
        NSApp?.appearance = self.effectiveAppearance.nsAppearance
        OtpAutoPasteService.shared.onGlobalHotkeyTriggered = { [weak self] in
            Task { @MainActor in
                await self?.pasteLatestOtpIntoActiveApp()
            }
        }
        if ProcessInfo.processInfo.environment["PLUME_NO_HOTKEY"] != "1" {
            OtpAutoPasteService.shared.configureGlobalHotkey(
                enabled: self.otpQuickPasteHotkeyEnabled,
                shortcut: self.otpQuickPasteShortcut
            )
        }
    }
}
