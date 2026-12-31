import AppKit
import Foundation
import Observation
import PlumeClient
import PlumeModels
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
    private var diagnosticsGeneration: Int = 0
    private var offlineQueueGeneration: Int = 0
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
    private var senderPreferencesByAddress: [String: SenderPreference] = [:]
    private var senderPrefMutationSeq: [String: Int] = [:]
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

    private var suppressNextMultiSelectLoadForId: String? = nil

    func selectSingleMessage(_ id: String?) {
        if id != selectedMessageId {
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
        }
        selectedMessageId = id
        selectedMessageIds = id.map { [$0] } ?? []
    }

    func syncSelectionFromMultiSelect(_ ids: Set<String>) {
        if ids.count == 1, let only = ids.first {
            if suppressNextMultiSelectLoadForId == only {
                suppressNextMultiSelectLoadForId = nil
                return
            }
            if selectedMessageId != only {
                selectedMessageId = only
            }
            Task { await loadMessageDetail(id: only, allowRemote: false) }
        } else if ids.isEmpty {
            // Preserve an active out-of-list thread sibling (e.g. Sent/Archive message opened from ThreadTimelineView)
            // when SwiftUI's List reconciles an unknown selection back to empty.
            if let currentId = selectedMessageId,
               !messages.contains(where: { $0.id == currentId }),
               threadMessages.contains(where: { $0.id == currentId }) {
                return
            }
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
            selectedMessageId = nil
            selectedDetail = nil
            threadMessages = []
        } else {
            // Multiple messages selected: clear single-message detail so shortcuts never target a stale hidden email.
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
            selectedMessageId = nil
            selectedDetail = nil
            threadMessages = []
        }
    }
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

    // Attachments & Receipts Hub
    var indexedAttachments: [IndexedAttachmentItem] = []
    var selectedAttachmentId: String? = nil
    var attachmentCategoryFilter: AttachmentCategory = .all
    var attachmentAccountFilter: String? = nil
    var attachmentSearchQuery: String = ""
    var isLoadingAttachments: Bool = false
    var busyAttachmentIds: Set<String> = []
    private var attachmentLoadGeneration: Int = 0
    private var cachedAttachmentURLs = BoundedCache<String, (accountId: String, url: URL)>(capacity: 128)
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
    private var pendingMarkReadTask: Task<Void, Never>? = nil
    private var pendingMarkReadMessageId: String? = nil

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
    private var draftStreamYieldedToUser: Bool = false
    private var lastDraftStreamRequest: (detail: MessageDetail, instruction: String?)? = nil
    private var autoSummarizeTask: Task<Void, Never>? = nil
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
    private var translationCache = BoundedCache<String, EmailTranslationResult>(capacity: 64)
    private var autoTranslateTask: Task<Void, Never>? = nil
    private var manuallyDismissedTranslationMessageId: String? = nil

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
    private var briefingGeneration: Int = 0
    private var askInboxGeneration: Int = 0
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
    private var triageUndoDismissTask: Task<Void, Never>? = nil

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
    private var isBatchSyncingAll: Bool = false
    private var batchTargetAccountIds: Set<String> = []
    private var batchCompletedAccountIds: Set<String> = []
    private var batchAccountProgress: [String: Double] = [:]
    var isSyncing: Bool {
        !syncingAccountIds.isEmpty || syncActivity?.phase == .syncing
    }
    private var syncDismissTask: Task<Void, Never>? = nil
    private var errorDismissTask: Task<Void, Never>? = nil
    private var copiedToastDismissTask: Task<Void, Never>? = nil
    private var sentDraftCache = BoundedCache<String, ComposeDraftState>(capacity: 32)
    private var loadMessagesGeneration: Int = 0
    private var loadMessageDetailGeneration: Int = 0
    private var pinnedMessageIdForNextLoad: String? = nil

    private var eventTask: Task<Void, Never>?
    private var launchLanguageOverride: AppLanguage?
    private var launchAppearanceOverride: AppAppearance?
    private var launchDensityOverride: ListDensity?
    private let launchReaderZoomOverride: Double?
    private let launchReaderWidthOverride: ReaderWidthMode?
    private let launchMarkReadDelayOverride: MarkAsReadDelay?
    private let launchDemoMode: Bool
    private let launchDemoSyncing: Bool
    private let launchOpenPalette: Bool
    private let launchOpenTranslation: Bool
    private let launchOpenAi: Bool
    private let launchSelectMessageId: String?
    private let launchSelectSubjectContains: String?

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

    private var shouldPersistLanguagePreference: Bool {
        !isDemoMode && !launchDemoMode && launchLanguageOverride == nil
    }

    private var shouldReduceMotion: Bool {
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

    func setOtpQuickPasteHotkeyEnabled(_ enabled: Bool) {
        otpQuickPasteHotkeyEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: "plume.otpQuickPasteHotkeyEnabled")
        if ProcessInfo.processInfo.environment["PLUME_NO_HOTKEY"] != "1" {
            OtpAutoPasteService.shared.configureGlobalHotkey(
                enabled: enabled,
                shortcut: otpQuickPasteShortcut
            )
        }
    }

    func setOtpQuickPasteShortcut(_ shortcut: OtpShortcut) {
        otpQuickPasteShortcut = shortcut
        if let data = try? JSONEncoder().encode(shortcut) {
            UserDefaults.standard.set(data, forKey: "plume.otpQuickPasteShortcut")
        }
        if ProcessInfo.processInfo.environment["PLUME_NO_HOTKEY"] != "1" {
            OtpAutoPasteService.shared.configureGlobalHotkey(
                enabled: otpQuickPasteHotkeyEnabled,
                shortcut: shortcut
            )
        }
    }

    func showError(_ message: String) {
        let trimmed = message.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        errorDismissTask?.cancel()
        copiedToastDismissTask?.cancel()
        copiedToastDismissTask = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            copiedToastLabel = nil
            copiedToastValue = nil
            actionError = trimmed
        }
        errorDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 5_000_000_000)
            guard let self, !Task.isCancelled else { return }
            defer { self.errorDismissTask = nil }
            guard self.actionError == trimmed else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: self.shouldReduceMotion) {
                self.actionError = nil
            }
        }
    }

    func dismissError() {
        errorDismissTask?.cancel()
        errorDismissTask = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            actionError = nil
        }
    }

    var preferredAccountId: String {
        if case .folder(let accountId, _, _) = selection,
           accounts.contains(where: { $0.id == accountId }) {
            return accountId
        }
        if !composeState.accountId.isEmpty,
           accounts.contains(where: { $0.id == composeState.accountId }) {
            return composeState.accountId
        }
        return accounts.first?.id ?? ""
    }

    private func shouldResetUnreadFilter(for selection: SidebarSelection) -> Bool {
        switch selection {
        case .smart(let sf):
            switch sf {
            case .drafts, .sent, .trash, .archive, .scheduled, .subscriptions, .attachments, .tempMail:
                return true
            default:
                return false
            }
        case .folder(let accountId, let path, _):
            if let folder = folders.first(where: { $0.accountId == accountId && $0.path == path }) {
                switch folder.specialUse {
                case .drafts, .sent, .trash, .archive, .all:
                    return true
                default:
                    return false
                }
            }
            let lower = path.lowercased()
            return lower.contains("draft")
                || lower.contains("sent")
                || lower.contains("trash")
                || lower.contains("deleted")
                || lower.contains("bin")
                || lower.contains("archive")
        case .label:
            return false
        }
    }

    func selectSidebar(_ newSelection: SidebarSelection) {
        let hadSearch = !searchText.isEmpty || remoteSearch
        let previousUnreadOnly = unreadOnly
        activeSavedSearchId = nil
        pinnedMessageIdForNextLoad = nil
        searchText = ""
        remoteSearch = false
        invalidateAiSearchExplanation(bumpGeneration: true)
        if shouldResetUnreadFilter(for: newSelection) {
            unreadOnly = false
        }
        let changedSelection = selection != newSelection
        if changedSelection {
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
        }
        selection = newSelection
        if !changedSelection && (hadSearch || previousUnreadOnly != unreadOnly) {
            Task { await loadMessages() }
        }
    }

    func loadSubscriptions() async {
        isLoadingSubscriptions = true
        defer { isLoadingSubscriptions = false }
        do {
            let fetched = try await client.listSubscriptions()
            subscriptions = fetched
            if let sel = selectedSubscriptionSender,
               !subscriptions.contains(where: { $0.senderAddr == sel }) {
                selectedSubscriptionSender = subscriptions.first?.senderAddr
            } else if selectedSubscriptionSender == nil {
                selectedSubscriptionSender = subscriptions.first?.senderAddr
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    func unsubscribeSender(
        senderAddr: String,
        messageId: String? = nil,
        archiveExisting: Bool = false
    ) async {
        guard isUnsubscribingSender == nil else { return }
        isUnsubscribingSender = senderAddr
        defer { isUnsubscribingSender = nil }
        let normalizedAddr = SenderPreference.normalizedAddress(senderAddr)
        let displayLabel = subscriptions.first(where: {
            SenderPreference.normalizedAddress($0.senderAddr) == normalizedAddr
        })?.displayName ?? senderAddr
        do {
            let res = try await client.unsubscribeSender(
                senderAddr: senderAddr,
                messageId: messageId,
                archiveExisting: archiveExisting
            )
            switch res.status {
            case "unsubscribed_one_click":
                if res.archivedCount > 0 {
                    showActionToast(lf("subscriptions.toast.unsubscribed_and_archived", displayLabel, Int64(res.archivedCount)))
                } else {
                    showActionToast(lf("subscriptions.toast.unsubscribed_one_click", displayLabel))
                }
            case "open_url":
                if let url = res.validatedHttpsOpenUrl() {
                    NSWorkspace.shared.open(url)
                    showActionToast(lf("subscriptions.toast.opened_url", displayLabel))
                }
            case "open_mailto":
                if let recipient = res.validatedMailtoRecipient()
                    ?? (AccountOnboardingHelper.isValidEmail(normalizedAddr) ? normalizedAddr : nil)
                {
                    prepareNewCompose()
                    composeState.to = recipient
                    composeState.subject = "Unsubscribe"
                    onRestoreComposeWindow?()
                    showActionToast(lf("subscriptions.toast.opened_mailto", displayLabel))
                }
            default:
                if res.archivedCount > 0 {
                    showActionToast(lf("subscriptions.toast.unsubscribed_and_archived", displayLabel, Int64(res.archivedCount)))
                } else {
                    showActionToast(lf("subscriptions.toast.muted_locally", displayLabel))
                }
            }
            async let subsTask: Void = loadSubscriptions()
            async let countsTask: Void = refreshCounts()
            async let prefsTask = client.listSenderPreferences()
            _ = await (subsTask, countsTask)
            if let loadedPrefs = try? await prefsTask {
                replaceSenderPreferences(loadedPrefs)
            }
            if case .smart(.subscriptions) = selection {
                // Already reloaded via loadSubscriptions()
            } else if archiveExisting {
                await loadMessages()
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    func archiveSubscriptionSender(senderAddr: String) async {
        guard isUnsubscribingSender == nil else { return }
        isUnsubscribingSender = senderAddr
        defer { isUnsubscribingSender = nil }
        let normalizedAddr = SenderPreference.normalizedAddress(senderAddr)
        let displayLabel = subscriptions.first(where: {
            SenderPreference.normalizedAddress($0.senderAddr) == normalizedAddr
        })?.displayName ?? senderAddr
        do {
            let res = try await client.archiveSubscriptionSender(senderAddr: senderAddr)
            if res.archivedCount > 0 {
                showActionToast(lf("subscriptions.toast.archived_sender", Int64(res.archivedCount), displayLabel))
            } else {
                showActionToast(lf("subscriptions.toast.no_messages_to_archive", displayLabel))
            }
            await loadSubscriptions()
            await refreshCounts()
        } catch {
            showError(error.localizedDescription)
        }
    }

    func runAiSubscriptionDigest() async {
        guard !isLoadingSubscriptionDigest else { return }
        isLoadingSubscriptionDigest = true
        subscriptionDigestError = nil
        defer { isLoadingSubscriptionDigest = false }
        do {
            subscriptionDigest = try await client.aiDigestSubscriptions(outputLanguage: settings.ai.outputLanguage)
        } catch {
            subscriptionDigestError = error.localizedDescription
        }
    }

    // MARK: - Attachments & Receipts Hub

    @discardableResult
    func beginAttachmentsLoadCycle() -> Int {
        attachmentLoadGeneration += 1
        return attachmentLoadGeneration
    }

    func loadAttachments(expectedGeneration: Int? = nil) async {
        let generation: Int
        if let expectedGeneration {
            guard !Task.isCancelled, expectedGeneration == attachmentLoadGeneration else { return }
            generation = expectedGeneration
        } else {
            generation = beginAttachmentsLoadCycle()
        }
        let category = attachmentCategoryFilter
        let accountId = attachmentAccountFilter
        let query = attachmentSearchQuery

        isLoadingAttachments = true
        defer {
            if generation == attachmentLoadGeneration {
                isLoadingAttachments = false
            }
        }
        do {
            let fetched = try await client.listAttachments(
                category: category,
                accountId: accountId,
                query: query,
                limit: 200,
                offset: 0
            )
            guard !Task.isCancelled, generation == attachmentLoadGeneration else { return }
            indexedAttachments = fetched
            if let sel = selectedAttachmentId,
               !indexedAttachments.contains(where: { $0.id == sel }) {
                selectedAttachmentId = indexedAttachments.first?.id
            } else if selectedAttachmentId == nil {
                selectedAttachmentId = indexedAttachments.first?.id
            }
        } catch {
            if Task.isCancelled || error is CancellationError || (error as? URLError)?.code == .cancelled {
                return
            }
            if generation == attachmentLoadGeneration {
                showError(error.localizedDescription)
            }
        }
    }

    private func ensureDownloadedAttachmentURL(for item: IndexedAttachmentItem) async throws -> URL {
        if let cached = cachedAttachmentURLs.value(forKey: item.id),
           FileManager.default.fileExists(atPath: cached.url.path) {
            return cached.url
        }
        let res = try await client.downloadAttachment(messageId: item.messageId, partId: item.partId)
        guard let data = Data(base64Encoded: res.dataBase64, options: .ignoreUnknownCharacters) else {
            throw PlumeClientError.invalidResponse("Invalid attachment encoding")
        }
        let safeMsgDir = AttachmentCachePathSanitizer.safeDirectorySegment(messageId: item.messageId, partId: item.partId)
        let rawName = res.filename.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? item.filename : res.filename
        let safeFileName = AttachmentCachePathSanitizer.safeFilename(rawName, fallbackPartId: item.partId)
        let dirURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("plume-attachments", isDirectory: true)
            .appendingPathComponent(safeMsgDir, isDirectory: true)
        try FileManager.default.createDirectory(at: dirURL, withIntermediateDirectories: true)
        let fileURL = dirURL.appendingPathComponent(safeFileName)
        try data.write(to: fileURL, options: .atomic)
        cachedAttachmentURLs[item.id] = (accountId: item.accountId, url: fileURL)
        return fileURL
    }

    func quickLookAttachment(_ item: IndexedAttachmentItem) async {
        guard !busyAttachmentIds.contains(item.id) else { return }
        busyAttachmentIds.insert(item.id)
        defer { busyAttachmentIds.remove(item.id) }
        do {
            let fileURL = try await ensureDownloadedAttachmentURL(for: item)
            quickLookSession = AttachmentQuickLookSession(item: item, fileURL: fileURL)
        } catch {
            showError(error.localizedDescription)
        }
    }

    func revealAttachmentInFinder(_ item: IndexedAttachmentItem) async {
        guard !busyAttachmentIds.contains(item.id) else { return }
        busyAttachmentIds.insert(item.id)
        defer { busyAttachmentIds.remove(item.id) }
        do {
            let fileURL = try await ensureDownloadedAttachmentURL(for: item)
            NSWorkspace.shared.activateFileViewerSelecting([fileURL])
        } catch {
            showError(error.localizedDescription)
        }
    }

    func saveAttachmentCopy(_ item: IndexedAttachmentItem) async {
        guard !busyAttachmentIds.contains(item.id) else { return }
        busyAttachmentIds.insert(item.id)
        defer { busyAttachmentIds.remove(item.id) }
        do {
            let cachedURL = try await ensureDownloadedAttachmentURL(for: item)
            let panel = NSSavePanel()
            panel.canCreateDirectories = true
            panel.nameFieldStringValue = AttachmentCachePathSanitizer.safeFilename(item.filename, fallbackPartId: item.partId)
            let response = panel.runModal()
            guard response == .OK, let destURL = panel.url else { return }
            if FileManager.default.fileExists(atPath: destURL.path) {
                try FileManager.default.removeItem(at: destURL)
            }
            try FileManager.default.copyItem(at: cachedURL, to: destURL)
            showActionToast(lf("attachments.toast.saved", destURL.lastPathComponent))
        } catch {
            showError(error.localizedDescription)
        }
    }

    func openSourceMessage(for item: IndexedAttachmentItem) async {
        await openMessageById(item.messageId)
    }

    private var suppressNextSelectionReload = false

    func consumeSuppressedSelectionReload() -> Bool {
        guard suppressNextSelectionReload else { return false }
        suppressNextSelectionReload = false
        return true
    }

    func openMessageById(_ messageId: String) async {
        let detail = try? await client.readMessage(id: messageId, allowRemote: false)
        let targetSelection: SidebarSelection
        switch MessageSidebarRouter.destination(for: detail?.summary, folders: folders) {
        case .smart(let sf):
            if sf == .unifiedInbox {
                inboxTriageFilter = .all
            }
            targetSelection = .smart(sf)
        case .folder(let accountId, let path, let displayName):
            targetSelection = .folder(accountId: accountId, path: path, displayName: displayName)
        }

        activeSavedSearchId = nil
        unreadOnly = false
        searchText = ""
        remoteSearch = false
        invalidateAiSearchExplanation(bumpGeneration: true)
        pinnedMessageIdForNextLoad = messageId
        if selection != targetSelection {
            suppressNextSelectionReload = true
            selection = targetSelection
        }
        selectSingleMessage(messageId)
        await loadMessages(preservingMessageId: messageId)
        if selectedMessageId == messageId && selectedDetail?.summary.id != messageId {
            if let detail {
                selectedDetail = detail
            } else {
                await loadMessageDetail(id: messageId, allowRemote: false)
            }
        }
    }

    func openMessageInInbox(id: String) {
        activeSavedSearchId = nil
        searchText = ""
        remoteSearch = false
        invalidateAiSearchExplanation(bumpGeneration: true)
        unreadOnly = false
        pinnedMessageIdForNextLoad = id
        inboxTriageFilter = .all
        if selection != .smart(.unifiedInbox) {
            suppressNextSelectionReload = true
            selection = .smart(.unifiedInbox)
        }
        selectSingleMessage(id)
        Task {
            await loadMessages(preservingMessageId: id)
            if selectedMessageId == id && selectedDetail?.summary.id != id {
                await loadMessageDetail(id: id, allowRemote: false)
            }
        }
    }

    func deleteAccount(id: String) async -> Bool {
        do {
            try await client.deleteAccount(id: id)
            if case .folder(let aid, _, _) = selection, aid == id {
                selection = .smart(.unifiedInbox)
            }
            let resetAttachmentFilter = (attachmentAccountFilter == id)
            if resetAttachmentFilter {
                attachmentAccountFilter = nil
            }
            let removedURLs = Set(cachedAttachmentURLs.values.filter { $0.accountId == id }.map(\.url))
            if let currentSession = quickLookSession,
               currentSession.item.accountId == id || removedURLs.contains(currentSession.fileURL) {
                quickLookSession = nil
            }
            cachedAttachmentURLs.removeAll { $0.value.accountId == id }
            triageUndoStack.removeAccount(id)
            if let active = activeTriageUndoEntry {
                activeTriageUndoEntry = active.filteringOutAccount(id)
            }
            async let accts = client.listAccounts()
            async let flds = client.listFolders()
            accounts = (try? await accts) ?? accounts.filter { $0.id != id }
            folders = (try? await flds) ?? folders.filter { $0.accountId != id }
            if composeState.accountId == id {
                composeState.accountId = accounts.first?.id ?? ""
            }
            await refreshCounts()
            if selection == .smart(.attachments) {
                if !resetAttachmentFilter {
                    await loadAttachments()
                }
            } else {
                await loadMessages()
            }
            showActionToast(l("toast.account_deleted"))
            return true
        } catch {
            showError(error.localizedDescription)
            return false
        }
    }

    func setLanguage(_ language: AppLanguage) async {
        launchLanguageOverride = nil
        settings.language = language.rawValue
        UserDefaults.standard.set(language.rawValue, forKey: "plume.language")
        NotificationService.shared.configure(localeCode: effectiveLocaleCode)
        dailyBriefing = nil
        do {
            let updated = try await client.updateSettings(settings)
            settings = updated
        } catch {
            showError(error.localizedDescription)
        }
        if showBriefingSheet && briefingMode == .briefing && isConnected {
            await loadDailyBriefing(forceRefresh: false)
        }
    }

    func persistSettings() async {
        if shouldPersistLanguagePreference {
            UserDefaults.standard.set(settings.language, forKey: "plume.language")
        }
        do {
            settings = try await client.updateSettings(settings)
            briefingNeedsAiConfig = false
            askInboxNeedsAiConfig = false
        } catch {
            showError(error.localizedDescription)
        }
    }

    func syncAccount(_ id: String) async {
        guard !isBatchSyncingAll, !syncingAccountIds.contains(id) else { return }
        syncDismissTask?.cancel()
        syncDismissTask = nil
        let acctLabel = accounts.first(where: { $0.id == id })?.displayName
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            syncingAccountIds.insert(id)
            syncActivity = SyncActivityState(
                phase: .syncing,
                accountId: id,
                accountLabel: acctLabel,
                currentFolderLabel: nil,
                completedSteps: 0,
                totalSteps: 0,
                progressFraction: 0,
                newMessagesCount: 0
            )
        }
        do {
            let synced = try await client.syncAccount(id: id)
            await refreshAll()
            let finalSteps = max(syncActivity?.totalSteps ?? 1, 1)
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                syncingAccountIds.remove(id)
                syncActivity = SyncActivityState(
                    phase: .completed(newCount: synced),
                    accountId: id,
                    accountLabel: acctLabel,
                    currentFolderLabel: nil,
                    completedSteps: finalSteps,
                    totalSteps: finalSteps,
                    progressFraction: 1.0,
                    newMessagesCount: synced
                )
            }
            scheduleSyncActivityDismiss(afterSeconds: 2.4)
        } catch {
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                syncingAccountIds.remove(id)
                syncActivity = SyncActivityState(
                    phase: .failed(message: error.localizedDescription),
                    accountId: id,
                    accountLabel: acctLabel,
                    currentFolderLabel: nil,
                    completedSteps: syncActivity?.completedSteps ?? 0,
                    totalSteps: syncActivity?.totalSteps ?? 0,
                    progressFraction: syncActivity?.progressFraction ?? 0,
                    newMessagesCount: syncActivity?.newMessagesCount ?? 0
                )
            }
            scheduleSyncActivityDismiss(afterSeconds: 5.0)
        }
    }

    func syncAllAccounts() async {
        let targetAccounts = accounts.filter(\.enabled)
        await syncAccountsBatch(targetAccounts)
    }

    func retryFailedAccounts(_ accountIds: [String]) async {
        let idSet = Set(accountIds)
        let targets = accounts.filter { $0.enabled && idSet.contains($0.id) }
        if targets.isEmpty {
            await syncAllAccounts()
        } else {
            await syncAccountsBatch(targets)
        }
    }

    private func syncAccountsBatch(_ targetAccounts: [AccountInfo]) async {
        guard !isSyncing else { return }
        syncDismissTask?.cancel()
        syncDismissTask = nil

        if targetAccounts.isEmpty || !isConnected {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
                syncActivity = SyncActivityState(
                    phase: .syncing,
                    accountId: nil,
                    accountLabel: l("sync.status.syncing_all"),
                    currentFolderLabel: nil,
                    completedSteps: 0,
                    totalSteps: 0,
                    progressFraction: 0,
                    newMessagesCount: 0
                )
            }
            await refreshAll()
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                if isConnected {
                    syncActivity = SyncActivityState(
                        phase: .completed(newCount: 0),
                        accountId: nil,
                        accountLabel: nil,
                        currentFolderLabel: nil,
                        completedSteps: 1,
                        totalSteps: 1,
                        progressFraction: 1.0,
                        newMessagesCount: 0
                    )
                } else {
                    syncActivity = SyncActivityState(
                        phase: .failed(message: statusError ?? l("status.offline")),
                        accountId: nil,
                        accountLabel: nil,
                        currentFolderLabel: nil,
                        completedSteps: 0,
                        totalSteps: 0,
                        progressFraction: 0,
                        newMessagesCount: 0
                    )
                }
            }
            scheduleSyncActivityDismiss(afterSeconds: isConnected ? 2.4 : 5.0)
            return
        }

        // Single account: preserve rich folder-by-folder progress
        if targetAccounts.count == 1, let only = targetAccounts.first {
            await syncAccount(only.id)
            return
        }

        // Multiple accounts: sync concurrently with aggregated account-level progress
        let totalCount = targetAccounts.count
        let batchLabel = lf("sync.status.syncing_accounts_count", Int64(totalCount))
        isBatchSyncingAll = true
        batchTargetAccountIds = Set(targetAccounts.map(\.id))
        batchCompletedAccountIds = []
        batchAccountProgress = Dictionary(uniqueKeysWithValues: targetAccounts.map { ($0.id, 0.0) })
        defer {
            isBatchSyncingAll = false
            batchTargetAccountIds = []
            batchCompletedAccountIds = []
            batchAccountProgress = [:]
            for acct in targetAccounts {
                syncingAccountIds.remove(acct.id)
            }
            if Task.isCancelled && syncActivity?.phase == .syncing {
                syncActivity = nil
            }
        }

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            for acct in targetAccounts {
                syncingAccountIds.insert(acct.id)
            }
            syncActivity = SyncActivityState(
                phase: .syncing,
                accountId: nil,
                accountLabel: batchLabel,
                currentFolderLabel: nil,
                completedSteps: 0,
                totalSteps: totalCount,
                progressFraction: 0.06,
                newMessagesCount: 0
            )
        }

        struct AccountSyncOutcome: Sendable {
            let id: String
            let displayName: String
            let syncedCount: Int?
            let errorMessage: String?
        }

        let apiClient = self.client
        var totalSynced = 0
        var succeededCount = 0
        var failures: [(id: String, name: String, error: String)] = []

        await withTaskGroup(of: AccountSyncOutcome.self) { group in
            for acct in targetAccounts {
                let acctId = acct.id
                let acctName = acct.displayName
                group.addTask {
                    do {
                        let count = try await apiClient.syncAccount(id: acctId)
                        return AccountSyncOutcome(id: acctId, displayName: acctName, syncedCount: count, errorMessage: nil)
                    } catch {
                        return AccountSyncOutcome(id: acctId, displayName: acctName, syncedCount: nil, errorMessage: error.localizedDescription)
                    }
                }
            }

            for await outcome in group {
                if let count = outcome.syncedCount {
                    totalSynced += count
                    succeededCount += 1
                } else {
                    failures.append((
                        id: outcome.id,
                        name: outcome.displayName,
                        error: outcome.errorMessage ?? l("sync.status.failed")
                    ))
                }
                batchCompletedAccountIds.insert(outcome.id)
                batchAccountProgress[outcome.id] = 1.0
                let avgFraction = batchAccountProgress.values.reduce(0, +) / Double(max(totalCount, 1))
                PlumeMotion.perform(Animation.easeOut(duration: 0.22), reduceMotion: shouldReduceMotion) {
                    syncingAccountIds.remove(outcome.id)
                    if var current = syncActivity, current.phase == .syncing {
                        current.completedSteps = batchCompletedAccountIds.count
                        current.progressFraction = max(current.progressFraction, min(0.98, avgFraction))
                        current.newMessagesCount = totalSynced
                        syncActivity = current
                    }
                }
            }
        }

        await refreshAll()
        guard !Task.isCancelled else { return }

        let failureSummary = failures
            .map { "\($0.name): \($0.error)" }
            .joined(separator: "\n")
        let failedIds = failures.map(\.id)

        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
            if failures.isEmpty {
                syncActivity = SyncActivityState(
                    phase: .completed(newCount: totalSynced),
                    accountId: nil,
                    accountLabel: nil,
                    currentFolderLabel: nil,
                    completedSteps: totalCount,
                    totalSteps: totalCount,
                    progressFraction: 1.0,
                    newMessagesCount: totalSynced
                )
            } else if succeededCount > 0 {
                syncActivity = SyncActivityState(
                    phase: .partialFailure(
                        newCount: totalSynced,
                        failedCount: failures.count,
                        totalCount: totalCount,
                        summary: failureSummary
                    ),
                    accountId: nil,
                    accountLabel: nil,
                    currentFolderLabel: nil,
                    completedSteps: succeededCount,
                    totalSteps: totalCount,
                    progressFraction: 1.0,
                    newMessagesCount: totalSynced,
                    failedAccountIds: failedIds
                )
            } else {
                syncActivity = SyncActivityState(
                    phase: .failed(message: failureSummary.isEmpty ? l("sync.status.failed") : failureSummary),
                    accountId: nil,
                    accountLabel: nil,
                    currentFolderLabel: nil,
                    completedSteps: 0,
                    totalSteps: totalCount,
                    progressFraction: 0,
                    newMessagesCount: totalSynced,
                    failedAccountIds: failedIds
                )
            }
        }
        scheduleSyncActivityDismiss(afterSeconds: failures.isEmpty ? 2.4 : 6.0)
    }

    private func scheduleSyncActivityDismiss(afterSeconds seconds: Double) {
        syncDismissTask?.cancel()
        let nanos = UInt64(seconds * 1_000_000_000)
        syncDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: nanos)
            guard let self, !Task.isCancelled else { return }
            defer { self.syncDismissTask = nil }
            if self.syncActivity?.phase != .syncing {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: self.shouldReduceMotion) {
                    self.syncActivity = nil
                }
            }
        }
    }

    var hasActiveEventLoop: Bool {
        eventTask != nil
    }

    var hasActiveTransientTimerTasks: Bool {
        pendingMarkReadTask != nil
            || autoSummarizeTask != nil
            || autoTranslateTask != nil
            || triageUndoDismissTask != nil
            || syncDismissTask != nil
            || errorDismissTask != nil
            || copiedToastDismissTask != nil
    }

    func cancelTransientTimerTasks() {
        pendingMarkReadTask?.cancel()
        pendingMarkReadTask = nil
        pendingMarkReadMessageId = nil

        autoSummarizeTask?.cancel()
        autoSummarizeTask = nil

        autoTranslateTask?.cancel()
        autoTranslateTask = nil

        triageUndoDismissTask?.cancel()
        triageUndoDismissTask = nil

        syncDismissTask?.cancel()
        syncDismissTask = nil

        errorDismissTask?.cancel()
        errorDismissTask = nil

        copiedToastDismissTask?.cancel()
        copiedToastDismissTask = nil
    }

    func disconnect() {
        isConnected = false
        eventTask?.cancel()
        eventTask = nil
        cancelTransientTimerTasks()
        loadMessagesGeneration += 1
        loadMessageDetailGeneration += 1
        diagnosticsGeneration += 1
        offlineQueueGeneration += 1
        offlineQueue = .empty
        offlineQueueError = nil
        syncHealthReport = nil
        storageBreakdown = nil
        diagnosticsError = nil
        triageUndoStack.clear()
        activeTriageUndoEntry = nil
    }

    func setAppearance(_ appearance: AppAppearance) {
        launchAppearanceOverride = nil
        selectedAppearance = appearance
        UserDefaults.standard.set(appearance.rawValue, forKey: "plume.appearance")
        NSApp?.appearance = appearance.nsAppearance
    }

    func setListDensity(_ density: ListDensity) {
        launchDensityOverride = nil
        listDensity = density
        UserDefaults.standard.set(density.rawValue, forKey: "plume.listDensity")
    }

    // MARK: - Reader Preferences

    func setReaderZoom(_ value: Double) {
        let clamped = ReaderZoom.clamp(value)
        readerZoom = clamped
        if !isDemoMode && !launchDemoMode && launchReaderZoomOverride == nil {
            UserDefaults.standard.set(clamped, forKey: ReaderZoom.userDefaultsKey)
        }
    }

    func zoomInReader() {
        setReaderZoom(ReaderZoom.stepUp(readerZoom))
    }

    func zoomOutReader() {
        setReaderZoom(ReaderZoom.stepDown(readerZoom))
    }

    func resetReaderZoom() {
        setReaderZoom(ReaderZoom.defaultValue)
    }

    func setReaderWidthMode(_ mode: ReaderWidthMode) {
        readerWidthMode = mode
        if !isDemoMode && !launchDemoMode && launchReaderWidthOverride == nil {
            UserDefaults.standard.set(mode.rawValue, forKey: ReaderWidthMode.userDefaultsKey)
        }
    }

    func toggleReaderWidthMode() {
        setReaderWidthMode(readerWidthMode == .standard ? .wide : .standard)
    }

    func setMarkAsReadDelay(_ delay: MarkAsReadDelay) {
        markAsReadDelay = delay
        if !isDemoMode && !launchDemoMode && launchMarkReadDelayOverride == nil {
            UserDefaults.standard.set(delay.rawValue, forKey: MarkAsReadDelay.userDefaultsKey)
        }
        if delay == .manual {
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
        }
    }

    func toggleDarkMode(currentColorScheme: ColorScheme) {
        setAppearance(currentColorScheme == .dark ? .light : .dark)
    }

    func bootstrap() async {
        NSApp?.appearance = effectiveAppearance.nsAppearance
        NotificationService.shared.configure(localeCode: effectiveLocaleCode)
        if connectionMode == "local" {
            await launcher.ensureLocalDaemonRunning(socketPath: localSocketPath, demoMode: launchDemoMode)
        }
        if let targetId = launchSelectMessageId {
            pinnedMessageIdForNextLoad = targetId
        }
        await refreshAll()
        if let targetId = launchSelectMessageId {
            if messages.contains(where: { $0.id == targetId }) {
                suppressNextMultiSelectLoadForId = targetId
                selectSingleMessage(targetId)
                if selectedDetail?.summary.id != targetId {
                    await loadMessageDetail(id: targetId, allowRemote: false)
                }
            } else {
                await openMessageById(targetId)
            }
        } else if (isDemoMode || launchDemoMode),
                  let subjectNeedle = launchSelectSubjectContains?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !subjectNeedle.isEmpty,
                  let matched = messages.first(where: { $0.subject.localizedCaseInsensitiveContains(subjectNeedle) }) {
            suppressNextMultiSelectLoadForId = matched.id
            selectSingleMessage(matched.id)
            if selectedDetail?.summary.id != matched.id {
                await loadMessageDetail(id: matched.id, allowRemote: false)
            }
        }
        hasCompletedLaunchRouting = true
        if launchDemoSyncing {
            let demoAcct = accounts.first
            if let aid = demoAcct?.id {
                syncingAccountIds.insert(aid)
            }
            syncActivity = SyncActivityState(
                phase: .syncing,
                accountId: demoAcct?.id,
                accountLabel: demoAcct?.displayName,
                currentFolderLabel: SpecialUse.flagged.localizedTitle(localeCode: effectiveLocaleCode) ?? "Starred",
                completedSteps: 3,
                totalSteps: 8,
                progressFraction: 0.42,
                newMessagesCount: 2
            )
        }
        await applyLaunchPreviewOverrides()
        startEventLoop()
    }

    private func applyLaunchPreviewOverrides() async {
        let isDemo = launchDemoMode || isDemoMode
        let isZh = effectiveLocaleCode.hasPrefix("zh")

        if launchOpenTranslation, let detail = selectedDetail {
            if manuallyDismissedTranslationMessageId == detail.summary.id {
            manuallyDismissedTranslationMessageId = nil
        }
        showTranslationBar = true
            if isDemo {
                let target: TranslationTargetLanguage = isZh ? .zhHans : .en
                activeTranslationTarget = target
                activeTranslationEngine = .system
                translationDisplayMode = .translated
                translationLoading = false
                translationError = nil

                let sourceParagraphs = EmailTranslationHelper.extractParagraphs(
                    textBody: detail.textBody,
                    fallbackHTML: detail.htmlBody
                )
                let fallbackOriginal = sourceParagraphs.isEmpty
                    ? [detail.summary.snippet.isEmpty ? detail.summary.subject : detail.summary.snippet]
                    : Array(sourceParagraphs.prefix(4))
                let zhDemoMap: [String] = [
                    "你好 jiabinfeng！",
                    "检测到一次新的登录尝试，由于系统未能识别当前设备，需要您进行额外验证。",
                    "验证码：482910",
                    "该验证码将在 15 分钟后失效。如非本人操作，请立即更新您的账户密码。"
                ]
                let enDemoMap: [String] = [
                    "Hi jiabinfeng!",
                    "A sign-in attempt requires further verification because this device was not recognized.",
                    "Verification code: 482910",
                    "This code expires in 15 minutes. If you did not attempt to sign in, update your password immediately."
                ]
                let translatedParagraphs: [TranslatedParagraph] = fallbackOriginal.enumerated().map { idx, orig in
                    let translatedText: String
                    if isZh {
                        translatedText = idx < zhDemoMap.count ? zhDemoMap[idx] : "请查收以上邮件内容并根据需要及时处理。"
                    } else {
                        translatedText = idx < enDemoMap.count ? enDemoMap[idx] : "Please review the message details above."
                    }
                    return TranslatedParagraph(id: idx, original: orig, translated: translatedText)
                }
                let translatedSubject: String = {
                    if isZh {
                        if detail.summary.subject.contains("Please verify your device") {
                            return "[GitHub] 请验证您的设备"
                        }
                        return "译文：\(detail.summary.subject)"
                    } else {
                        return "Translated: \(detail.summary.subject)"
                    }
                }()
                activeTranslation = EmailTranslationResult(
                    messageId: detail.summary.id,
                    engine: .system,
                    sourceLanguageCode: isZh ? "en" : "zh-Hans",
                    targetLanguage: target,
                    translatedSubject: translatedSubject,
                    paragraphs: translatedParagraphs
                )
            } else {
                await requestTranslation(for: detail)
            }
        }

        if launchOpenAi {
            showAiPanel = true
            if isDemo && aiSummary == nil {
                aiLoading = false
                aiError = nil
                if isZh {
                    aiSummary = AiSummaryResult(
                        tldr: "发件人希望确认下周二上午 10:00 的产品发布评审时间，并同步最终版测试清单。",
                        bulletPoints: [
                            "核心交付项已完成内部验收，等待最终签核。",
                            "如周二时间冲突，可顺延至周三下午进行。",
                            "需在周四前确认发布公告文案与回滚方案。"
                        ]
                    )
                    aiTodos = [
                        AiTodoItem(task: "确认周二 10:00 发布评审会议时间", dueHint: "今天 18:00 前"),
                        AiTodoItem(task: "审阅并签核最终版发布测试清单", dueHint: "本周四")
                    ]
                } else {
                    aiSummary = AiSummaryResult(
                        tldr: "The sender asks to confirm Tuesday 10:00 AM for the launch review and align on the final release checklist.",
                        bulletPoints: [
                            "Core deliverables passed internal QA and await final sign-off.",
                            "Wednesday afternoon is available as an alternate slot.",
                            "Release notes and rollback checklist should be locked before Thursday."
                        ]
                    )
                    aiTodos = [
                        AiTodoItem(task: "Confirm Tuesday 10:00 AM launch review slot", dueHint: "Today 6:00 PM"),
                        AiTodoItem(task: "Review and sign off final release checklist", dueHint: "Thursday")
                    ]
                }
            }
        }

        if launchOpenPalette {
            showCommandPalette = true
        }
    }

    func applyConnectionSettings() async {
        let defaults = UserDefaults.standard
        defaults.set(connectionMode, forKey: "plume.connectionMode")
        defaults.set(localSocketPath, forKey: "plume.localSocketPath")
        defaults.set(remoteBaseURL, forKey: "plume.remoteBaseURL")
        defaults.set(remoteToken, forKey: "plume.remoteToken")

        appliedConnectionMode = connectionMode
        appliedLocalSocketPath = localSocketPath
        appliedRemoteBaseURL = remoteBaseURL
        appliedRemoteToken = remoteToken

        disconnect()
        if connectionMode == "remote", let url = URL(string: remoteBaseURL) {
            await client.updateConfig(.remoteHTTP(baseURL: url, token: remoteToken))
        } else {
            await client.updateConfig(.localSocket(path: localSocketPath))
        }
        await refreshAll()
        if launchDemoSyncing {
            let demoAcct = accounts.first
            if let aid = demoAcct?.id {
                syncingAccountIds.insert(aid)
            }
            syncActivity = SyncActivityState(
                phase: .syncing,
                accountId: demoAcct?.id,
                accountLabel: demoAcct?.displayName,
                currentFolderLabel: SpecialUse.flagged.localizedTitle(localeCode: effectiveLocaleCode) ?? "Starred",
                completedSteps: 3,
                totalSteps: 8,
                progressFraction: 0.42,
                newMessagesCount: 2
            )
        }
    }

    // MARK: - Sync Health & Local Storage Diagnostics Actions

    func refreshDiagnostics() async {
        guard !isLoadingDiagnostics else { return }
        isLoadingDiagnostics = true
        diagnosticsError = nil
        defer { isLoadingDiagnostics = false }
        let diagGeneration = diagnosticsGeneration
        let queueGeneration = offlineQueueGeneration
        async let healthTask = client.syncHealth()
        async let statsTask = client.storageStats()
        async let queueTask = client.offlineQueueList()
        var errors: [String] = []
        do {
            let loadedHealth = try await healthTask
            if diagnosticsGeneration == diagGeneration {
                syncHealthReport = loadedHealth
            }
        } catch {
            if diagnosticsGeneration == diagGeneration {
                errors.append(error.localizedDescription)
            }
        }
        do {
            let loadedStats = try await statsTask
            if diagnosticsGeneration == diagGeneration {
                storageBreakdown = loadedStats
            }
        } catch {
            if diagnosticsGeneration == diagGeneration {
                errors.append(error.localizedDescription)
            }
        }
        do {
            let loadedQueue = try await queueTask
            if offlineQueueGeneration == queueGeneration {
                offlineQueue = loadedQueue
                offlineQueueError = nil
            }
        } catch {
            if offlineQueueGeneration == queueGeneration {
                offlineQueueError = error.localizedDescription
            }
        }
        if diagnosticsGeneration == diagGeneration {
            diagnosticsError = errors.isEmpty ? nil : errors.joined(separator: " · ")
        }
    }

    // MARK: - Offline Mutation Queue Actions

    func refreshOfflineQueue() async {
        guard !isLoadingOfflineQueue else { return }
        isLoadingOfflineQueue = true
        offlineQueueError = nil
        defer { isLoadingOfflineQueue = false }
        let queueGeneration = offlineQueueGeneration
        do {
            let loadedQueue = try await client.offlineQueueList()
            if offlineQueueGeneration == queueGeneration {
                offlineQueue = loadedQueue
            }
        } catch {
            if offlineQueueGeneration == queueGeneration {
                offlineQueueError = error.localizedDescription
            }
        }
    }

    func retryOfflineMutations(id: String? = nil) async {
        offlineQueueError = nil
        if let id {
            guard !retryingOfflineMutationIds.contains(id) else { return }
            retryingOfflineMutationIds.insert(id)
            defer { retryingOfflineMutationIds.remove(id) }
            let queueGeneration = offlineQueueGeneration
            do {
                let updated = try await client.offlineQueueRetryNow(mutationId: id)
                if offlineQueueGeneration == queueGeneration {
                    offlineQueueGeneration += 1
                    offlineQueue = updated
                }
            } catch {
                if offlineQueueGeneration == queueGeneration {
                    offlineQueueError = error.localizedDescription
                }
            }
        } else {
            guard !isRetryingAllOfflineMutations else { return }
            isRetryingAllOfflineMutations = true
            defer { isRetryingAllOfflineMutations = false }
            let queueGeneration = offlineQueueGeneration
            do {
                let updated = try await client.offlineQueueRetryNow(mutationId: nil)
                if offlineQueueGeneration == queueGeneration {
                    offlineQueueGeneration += 1
                    offlineQueue = updated
                }
            } catch {
                if offlineQueueGeneration == queueGeneration {
                    offlineQueueError = error.localizedDescription
                }
            }
        }
    }

    func discardOfflineMutation(id: String) async {
        guard !discardingOfflineMutationIds.contains(id) else { return }
        discardingOfflineMutationIds.insert(id)
        offlineQueueError = nil
        defer { discardingOfflineMutationIds.remove(id) }
        let queueGeneration = offlineQueueGeneration
        do {
            let updated = try await client.offlineQueueDiscard(mutationId: id)
            if offlineQueueGeneration == queueGeneration {
                offlineQueueGeneration += 1
                offlineQueue = updated
            }
        } catch {
            if offlineQueueGeneration == queueGeneration {
                offlineQueueError = error.localizedDescription
            }
        }
    }

    func retryAccountSync(_ accountId: String) async {
        guard !retryingAccountIds.contains(accountId) else { return }
        retryingAccountIds.insert(accountId)
        defer { retryingAccountIds.remove(accountId) }
        do {
            _ = try await client.syncAccount(id: accountId)
            await refreshDiagnostics()
            await refreshAll()
        } catch {
            storageActionIsError = true
            storageActionFeedback = error.localizedDescription
            await refreshDiagnostics()
        }
    }

    func pruneAttachmentCache(olderThanDays: UInt32 = 30) async {
        guard !isPruningCache else { return }
        isPruningCache = true
        storageActionIsError = false
        defer { isPruningCache = false }
        do {
            let res = try await client.pruneStorageCache(
                olderThanDays: olderThanDays,
                includeAiCache: false,
                aiCacheOnly: false
            )
            if res.prunedAttachments > 0 {
                let bytesText = PlumeByteFormatter.format(res.reclaimedAttachmentBytes, localeCode: effectiveLocaleCode)
                storageActionFeedback = String(
                    format: l("diagnostics.storage.feedback.pruned"),
                    Int(res.prunedAttachments),
                    bytesText
                )
            } else {
                storageActionFeedback = l("diagnostics.storage.feedback.nothing_to_prune")
            }
            if let stats = try? await client.storageStats() {
                storageBreakdown = stats
            }
        } catch {
            storageActionIsError = true
            storageActionFeedback = error.localizedDescription
        }
    }

    func clearAiCache() async {
        guard !isClearingAiCache else { return }
        isClearingAiCache = true
        storageActionIsError = false
        defer { isClearingAiCache = false }
        do {
            let res = try await client.pruneStorageCache(
                olderThanDays: nil,
                includeAiCache: true,
                aiCacheOnly: true
            )
            if res.clearedAiEntries > 0 {
                let bytesText = PlumeByteFormatter.format(res.reclaimedAiBytes, localeCode: effectiveLocaleCode)
                storageActionFeedback = String(
                    format: l("diagnostics.storage.feedback.ai_cleared"),
                    Int(res.clearedAiEntries),
                    bytesText
                )
            } else {
                storageActionFeedback = l("diagnostics.storage.feedback.ai_empty")
            }
            if let stats = try? await client.storageStats() {
                storageBreakdown = stats
            }
        } catch {
            storageActionIsError = true
            storageActionFeedback = error.localizedDescription
        }
    }

    func vacuumDatabase() async {
        guard !isVacuumingStorage else { return }
        isVacuumingStorage = true
        storageActionIsError = false
        defer { isVacuumingStorage = false }
        do {
            let res = try await client.vacuumStorage()
            if res.reclaimedBytes > 0 {
                let reclaimedText = PlumeByteFormatter.format(res.reclaimedBytes, localeCode: effectiveLocaleCode)
                storageActionFeedback = String(
                    format: l("diagnostics.storage.feedback.vacuumed"),
                    reclaimedText
                )
            } else {
                let afterText = PlumeByteFormatter.format(res.afterBytes, localeCode: effectiveLocaleCode)
                storageActionFeedback = String(
                    format: l("diagnostics.storage.feedback.vacuum_compact"),
                    afterText
                )
            }
            if let stats = try? await client.storageStats() {
                storageBreakdown = stats
            }
        } catch {
            storageActionIsError = true
            storageActionFeedback = error.localizedDescription
        }
    }

    func reconnect() async {
        if connectionMode == "local" {
            await launcher.ensureLocalDaemonRunning(socketPath: localSocketPath, demoMode: launchDemoMode)
        }
        await refreshAll()
        if isConnected {
            startEventLoop()
        }
    }

    func refreshAll() async {
        do {
            let st = try await client.status()
            isConnected = true
            isDemoMode = st.demoMode
            totalUnread = st.totalUnread
            smartCounts = st.smartCounts
            statusError = nil
            updateDockBadge(st.totalUnread)

            async let accts = client.listAccounts()
            async let flds = client.listFolders()
            async let pr = client.listPresets()
            async let set = client.getSettings()
            async let otps = client.listOtps()
            async let trusted = client.listTrustedSenders()
            async let senderPrefs = client.listSenderPreferences()
            async let rules = client.listMailRules()
            async let savedViews = client.listSavedSearches()
            async let templates = client.listReplyTemplates()
            async let labelList = client.listLabels()
            async let aliases = client.listTempAliases()
            async let outbox = client.listOutbox(pendingOnly: selection == .smart(.scheduled))
            let offlineQueueGen = offlineQueueGeneration
            async let offlineQ = client.offlineQueueList()
            async let recentUnread = client.listMessages(smartFolder: .unifiedInbox, unreadOnly: true, limit: 5)

            accounts = try await accts
            folders = try await flds
            presets = try await pr
            settings = try await set
            if shouldPersistLanguagePreference {
                UserDefaults.standard.set(settings.language, forKey: "plume.language")
            }
            NotificationService.shared.configure(localeCode: effectiveLocaleCode)
            otpRecords = try await otps
            trustedSenders = try await trusted
            if let loadedSenderPrefs = try? await senderPrefs {
                replaceSenderPreferences(loadedSenderPrefs)
            }
            if let loadedQueue = try? await offlineQ,
               offlineQueueGeneration == offlineQueueGen {
                offlineQueue = loadedQueue
            }
            if let loadedRules = try? await rules {
                mailRules = loadedRules
            }
            if let loadedSavedViews = try? await savedViews {
                savedSearches = loadedSavedViews
            }
            if let loadedTemplates = try? await templates {
                replyTemplates = loadedTemplates
            }
            if let loadedLabels = try? await labelList {
                labels = loadedLabels
            }
            tempAliases = try await aliases
            outboxItems = try await outbox
            recentUnreadMessages = (try? await recentUnread) ?? recentUnreadMessages

            if composeState.accountId.isEmpty, let first = accounts.first {
                composeState.accountId = first.id
            }
            if selectedTempAliasId == nil, let firstAlias = tempAliases.first {
                selectedTempAliasId = firstAlias.id
                tempMessages = (try? await client.listTempMessages(aliasId: firstAlias.id)) ?? []
            }
            await loadMessages()
            if isConnected, eventTask == nil {
                startEventLoop()
            }
        } catch {
            disconnect()
            statusError = error.localizedDescription
        }
    }

    func loadMessages(preservingMessageId: String? = nil) async {
        loadMessagesGeneration += 1
        let generation = loadMessagesGeneration
        let targetSelection = selection
        let targetSearch = searchText
        let targetRemoteSearch = remoteSearch
        let targetUnreadOnly = unreadOnly
        let targetInboxTriageFilter = inboxTriageFilter

        isLoadingMessages = true
        defer {
            if generation == loadMessagesGeneration {
                isLoadingMessages = false
            }
        }
        do {
            var fetchedMessages: [MessageSummary] = []
            var fetchedOutbox: [OutboxItem]? = nil
            var fetchedAliases: [TempAlias]? = nil
            var fetchedTempMessages: [TempMessage]? = nil
            var resolvedAliasId = selectedTempAliasId

            if !targetSearch.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let accountFilter: String? = if case .folder(let aid, _, _) = targetSelection { aid } else { nil }
                let rawResults = try await client.searchMessages(query: targetSearch, accountId: accountFilter, remote: targetRemoteSearch)
                fetchedMessages = MessageDateGroup.filterMessages(rawResults, unreadOnly: targetUnreadOnly)
            } else {
                switch targetSelection {
                case .smart(let sf):
                    if sf == .scheduled {
                        fetchedOutbox = try await client.listOutbox(pendingOnly: true)
                    } else if sf == .subscriptions {
                        isLoadingSubscriptions = true
                        defer {
                            if generation == loadMessagesGeneration {
                                isLoadingSubscriptions = false
                            }
                        }
                        let fetchedSubs = try await client.listSubscriptions()
                        guard generation == loadMessagesGeneration else { return }
                        subscriptions = fetchedSubs
                        if let sel = selectedSubscriptionSender,
                           !subscriptions.contains(where: { $0.senderAddr == sel }) {
                            selectedSubscriptionSender = subscriptions.first?.senderAddr
                        } else if selectedSubscriptionSender == nil {
                            selectedSubscriptionSender = subscriptions.first?.senderAddr
                        }
                        return
                    } else if sf == .attachments {
                        selectedMessageId = nil
                        selectedMessageIds = []
                        selectedDetail = nil
                        threadMessages = []
                        return
                    } else if sf == .tempMail {
                        let aliases = try await client.listTempAliases()
                        fetchedAliases = aliases
                        if let aid = resolvedAliasId ?? aliases.first?.id {
                            resolvedAliasId = aid
                            fetchedTempMessages = try await client.listTempMessages(aliasId: aid)
                        }
                    } else {
                        let categoryFilter = (sf == .unifiedInbox) ? targetInboxTriageFilter.rpcCategoryFilter : nil
                        fetchedMessages = try await client.listMessages(
                            smartFolder: sf,
                            unreadOnly: targetUnreadOnly,
                            categoryFilter: categoryFilter,
                            limit: 80
                        )
                    }
                case .folder(let accountId, let path, _):
                    fetchedMessages = try await client.listMessages(accountId: accountId, folder: path, unreadOnly: targetUnreadOnly, limit: 80)
                case .label(let labelId):
                    fetchedMessages = try await client.listMessages(unreadOnly: targetUnreadOnly, labelId: labelId, limit: 80)
                }
            }

            guard generation == loadMessagesGeneration else { return }

            if let fetchedOutbox {
                outboxItems = fetchedOutbox
                if let sel = selectedOutboxId, !outboxItems.contains(where: { $0.id == sel }) {
                    selectedOutboxId = outboxItems.first?.id
                } else if selectedOutboxId == nil {
                    selectedOutboxId = outboxItems.first?.id
                }
            }
            if let fetchedAliases {
                tempAliases = fetchedAliases
                selectedTempAliasId = resolvedAliasId
                if let fetchedTempMessages {
                    tempMessages = fetchedTempMessages
                }
            }
            messages = fetchedMessages

            let validIds = Set(messages.map(\.id))
            let preserveId = preservingMessageId ?? pinnedMessageIdForNextLoad
            let pruned = selectedMessageIds.intersection(validIds)
            if let preserveId {
                pinnedMessageIdForNextLoad = nil
                selectSingleMessage(preserveId)
            } else if !pruned.isEmpty {
                selectedMessageIds = pruned
                if pruned.count == 1 {
                    selectedMessageId = pruned.first
                } else {
                    selectedMessageId = nil
                    selectedDetail = nil
                    threadMessages = []
                }
            } else if let sel = selectedMessageId, validIds.contains(sel) {
                selectedMessageIds = [sel]
            } else {
                selectSingleMessage(messages.first?.id)
            }

            if let mid = selectedMessageId {
                let keepRemote = (selectedDetail?.summary.id == mid) ? (selectedDetail?.remoteAllowed ?? false) : false
                await loadMessageDetail(id: mid, allowRemote: keepRemote)
            } else if selectedMessageIds.isEmpty {
                selectedDetail = nil
                threadMessages = []
            }
        } catch {
            if generation == loadMessagesGeneration {
                statusError = error.localizedDescription
                if isConnected {
                    showError(error.localizedDescription)
                }
            }
        }
    }

    private func applyOptimisticRead(for summary: MessageSummary) {
        var readSummary = summary
        readSummary.isRead = true
        replaceMessage(readSummary)
        recentUnreadMessages.removeAll { $0.id == summary.id }
        if let fIdx = folders.firstIndex(where: { $0.accountId == summary.accountId && $0.path == summary.folderPath }) {
            if folders[fIdx].unreadCount > 0 {
                folders[fIdx].unreadCount -= 1
            }
            if folders[fIdx].specialUse == .inbox && smartCounts.unifiedInbox > 0 {
                smartCounts.unifiedInbox -= 1
            }
        } else if summary.folderPath.lowercased() == "inbox", smartCounts.unifiedInbox > 0 {
            smartCounts.unifiedInbox -= 1
        }
        if let aIdx = accounts.firstIndex(where: { $0.id == summary.accountId }), accounts[aIdx].unreadCount > 0 {
            accounts[aIdx].unreadCount -= 1
        }
        if totalUnread > 0 {
            totalUnread -= 1
            updateDockBadge(totalUnread)
        }
    }

    private func sendReadFlagInBackground(for unreadSummary: MessageSummary) {
        let messageId = unreadSummary.id
        Task { [weak self] in
            guard let self else { return }
            do {
                let updated = try await self.client.setFlags(messageId: messageId, read: true)
                self.replaceMessage(updated)
                await self.refreshCounts()
            } catch {
                var reverted = unreadSummary
                reverted.isRead = false
                self.replaceMessage(reverted)
                await self.refreshCounts()
                self.showError(error.localizedDescription)
            }
        }
    }

    private func scheduleAutoMarkReadIfNeeded(for unreadSummary: MessageSummary) {
        guard !unreadSummary.isRead else { return }
        switch markAsReadDelay {
        case .manual:
            return
        case .immediate:
            applyOptimisticRead(for: unreadSummary)
            sendReadFlagInBackground(for: unreadSummary)
        case .short, .medium:
            guard let delayNanos = markAsReadDelay.nanoseconds, delayNanos > 0 else {
                applyOptimisticRead(for: unreadSummary)
                sendReadFlagInBackground(for: unreadSummary)
                return
            }
            let messageId = unreadSummary.id
            if pendingMarkReadMessageId == messageId, pendingMarkReadTask != nil {
                return
            }
            pendingMarkReadTask?.cancel()
            pendingMarkReadMessageId = messageId
            pendingMarkReadTask = Task { [weak self] in
                try? await Task.sleep(nanoseconds: delayNanos)
                guard let self, !Task.isCancelled else { return }
                defer {
                    if self.pendingMarkReadMessageId == messageId {
                        self.pendingMarkReadTask = nil
                        self.pendingMarkReadMessageId = nil
                    }
                }
                let isStillSelected = (self.selectedMessageIds == [messageId])
                    || (self.selectedDetail?.summary.id == messageId && self.selectedMessageId == messageId)
                guard isStillSelected else { return }
                let latestSummary = self.messages.first(where: { $0.id == messageId })
                    ?? (self.selectedDetail?.summary.id == messageId ? self.selectedDetail?.summary : nil)
                guard let current = latestSummary, !current.isRead else { return }
                self.applyOptimisticRead(for: current)
                self.sendReadFlagInBackground(for: current)
            }
        }
    }

    func loadMessageDetail(id: String, allowRemote: Bool) async {
        loadMessageDetailGeneration += 1
        let generation = loadMessageDetailGeneration
        let switchedMessage = selectedDetail?.summary.id != id
        if pendingMarkReadMessageId != id {
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
        }
        autoSummarizeTask?.cancel()
        autoSummarizeTask = nil
        autoTranslateTask?.cancel()
        autoTranslateTask = nil
        if switchedMessage {
            cancelActiveSummaryStream()
            manuallyDismissedTranslationMessageId = nil
            PlumeMotion.perform(PlumeMotion.keyboard) {
                streamingSummaryRawText = ""
                aiSummary = nil
                aiTodos = []
                aiError = nil
                aiLoading = false
                showTranslationBar = false
                translationDisplayMode = .original
                activeTranslation = nil
                translationLoading = false
                translationError = nil
                pendingSystemTranslation = nil
            }
        }

        let cachedUnread = messages.first(where: { $0.id == id && !$0.isRead })
        if let unreadSummary = cachedUnread {
            scheduleAutoMarkReadIfNeeded(for: unreadSummary)
        }

        do {
            var detail = try await client.readMessage(id: id, allowRemote: allowRemote)
            guard generation == loadMessageDetailGeneration, selectedMessageId == id else { return }
            if markAsReadDelay == .immediate {
                if cachedUnread != nil {
                    detail.summary.isRead = true
                } else if !detail.summary.isRead {
                    let unreadSummary = detail.summary
                    detail.summary.isRead = true
                    applyOptimisticRead(for: unreadSummary)
                    sendReadFlagInBackground(for: unreadSummary)
                }
            } else if !detail.summary.isRead {
                scheduleAutoMarkReadIfNeeded(for: detail.summary)
            }
            selectedDetail = detail
            if !threadMessages.contains(where: { $0.threadId == detail.summary.threadId }) {
                threadMessages = []
            }
            let fetchedThread = (try? await client.getThread(messageId: id)) ?? []
            guard generation == loadMessageDetailGeneration, selectedMessageId == id else { return }
            threadMessages = fetchedThread
            if !detail.summary.isDraft,
               !showTranslationBar,
               generation == loadMessageDetailGeneration,
               selectedMessageId == id {
                let sample = detail.summary.subject + "\n" + (detail.textBody.isEmpty ? (detail.sanitizedHtml ?? "") : detail.textBody)
                let nativeTarget = defaultTranslationTarget
                let senderPref = senderPreference(for: detail.summary.from.address)
                let resolved = SenderPreferenceResolver.resolve(
                    senderPreference: senderPref,
                    globalAutoTranslateForeign: autoTranslateForeignEmails,
                    globalEngine: preferredTranslationEngine,
                    textSample: sample,
                    nativeTarget: nativeTarget,
                    sessionManualAutoTranslate: manuallyDismissedTranslationMessageId == id ? false : nil
                )
                if resolved.shouldAutoTranslate {
                    autoTranslateTask = Task { [weak self] in
                        defer {
                            if let self, !Task.isCancelled, self.loadMessageDetailGeneration == generation {
                                self.autoTranslateTask = nil
                            }
                        }
                        try? await Task.sleep(nanoseconds: 180_000_000)
                        guard let self,
                              !Task.isCancelled,
                              self.loadMessageDetailGeneration == generation,
                              self.selectedMessageId == id,
                              !self.showTranslationBar,
                              let currentDetail = self.selectedDetail,
                              currentDetail.summary.id == id else {
                            return
                        }
                        self.translationDisplayMode = resolved.displayMode
                        await self.requestTranslation(
                            for: currentDetail,
                            target: resolved.targetLanguage,
                            engine: resolved.engine
                        )
                    }
                }
            }
            if settings.ai.enabled,
               settings.ai.autoSummarize,
               !detail.summary.isDraft,
               aiSummary == nil,
               generation == loadMessageDetailGeneration,
               selectedMessageId == id {
                let delayNs = autoSummarizeDelayNanoseconds
                autoSummarizeTask = Task { [weak self] in
                    defer {
                        if let self, !Task.isCancelled, self.loadMessageDetailGeneration == generation {
                            self.autoSummarizeTask = nil
                        }
                    }
                    try? await Task.sleep(nanoseconds: delayNs)
                    guard let self,
                          !Task.isCancelled,
                          self.loadMessageDetailGeneration == generation,
                          self.selectedMessageId == id,
                          self.settings.ai.enabled,
                          self.settings.ai.autoSummarize else {
                        return
                    }
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: self.shouldReduceMotion) {
                        self.showAiPanel = true
                    }
                    await self.runAiSummarize(expectedMessageId: id)
                }
            }
        } catch {
            guard generation == loadMessageDetailGeneration, selectedMessageId == id else { return }
            statusError = error.localizedDescription
            if isConnected {
                showError(error.localizedDescription)
            }
        }
    }

    func copyOtp(_ code: String) {
        copyWithToast(value: code, label: l("toast.copied_otp"))
        NotificationService.shared.dismissOtpNotifications(forCode: code)
    }

    func pasteLatestOtpIntoActiveApp() async {
        let code = otpRecords.first?.code
            ?? tempMessages.first(where: { $0.otpCode != nil })?.otpCode
        guard let code, !code.isEmpty else {
            NSSound.beep()
            return
        }
        let result = await OtpAutoPasteService.shared.pasteCodeIntoActiveApp(
            code,
            restoreClipboard: true,
            waitForModifierRelease: true,
            initialDelayMs: 30
        )
        if result == .pasted {
            NotificationService.shared.dismissOtpNotifications(forCode: code)
        } else if result == .needsAccessibilityPermission {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(code, forType: .string)
            OtpAutoPasteService.shared.requestAccessibilityPrompt()
        }
    }

    func copyTempAlias(_ address: String) {
        copyWithToast(value: address, label: l("toast.copied_alias"))
    }

    func copyWithToast(value: String, label: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        presentToast(label: label, value: value)
    }

    private func presentToast(label: String, value: String) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            copiedToastLabel = label
            copiedToastValue = value
        }
        copiedToastDismissTask?.cancel()
        copiedToastDismissTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard let self, !Task.isCancelled else { return }
            defer { self.copiedToastDismissTask = nil }
            if self.copiedToastValue == value && self.copiedToastLabel == label {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: self.shouldReduceMotion) {
                    self.copiedToastLabel = nil
                    self.copiedToastValue = nil
                }
            }
        }
    }

    private func makeUndoSnapshot(for msg: MessageSummary) -> TriageUndoItemSnapshot {
        TriageUndoItemSnapshot(
            messageId: msg.id,
            accountId: msg.accountId,
            previousFolder: msg.folderPath,
            wasRead: msg.isRead,
            wasStarred: msg.isStarred,
            wasMuted: msg.isMuted,
            threadId: msg.threadId,
            wasNeedsReply: msg.needsReply
        )
    }

    private func recordTriageUndo(kind: TriageUndoActionKind, snapshots: [TriageUndoItemSnapshot]) {
        guard !snapshots.isEmpty else { return }
        let entry = TriageUndoEntry(kind: kind, items: snapshots)
        triageUndoStack.push(entry)
        if kind.countsTowardDailyTriage {
            todayTriagedCount = inboxZeroProgressStore.recordTriaged(count: snapshots.count)
        }
        triageUndoDismissTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            activeTriageUndoEntry = entry
        }
        let entryId = entry.id
        triageUndoDismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(8))
            guard !Task.isCancelled, let self else { return }
            defer { self.triageUndoDismissTask = nil }
            if self.activeTriageUndoEntry?.id == entryId {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: self.shouldReduceMotion) {
                    self.activeTriageUndoEntry = nil
                }
            }
        }
    }

    func dismissTriageUndoToast() {
        triageUndoDismissTask?.cancel()
        triageUndoDismissTask = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            activeTriageUndoEntry = nil
        }
    }

    func recordCommandPaletteUse(commandId: String) {
        commandPaletteRecentsStore.recordUse(commandId: commandId)
    }

    func performTriageUndo() async {
        guard !isPerformingTriageUndo else { return }
        guard let entry = triageUndoStack.pop() else {
            showActionToast(TriageFlowL10n.string("undo.toast.nothing", localeCode: effectiveLocaleCode))
            return
        }

        triageUndoDismissTask?.cancel()
        triageUndoDismissTask = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            if activeTriageUndoEntry?.id == entry.id {
                activeTriageUndoEntry = nil
            }
        }

        isPerformingTriageUndo = true
        defer { isPerformingTriageUndo = false }

        var errors: [String] = []
        var succeededCount = 0

        switch entry.kind {
        case .archive, .delete, .move:
            var folderOrder: [String] = []
            var byFolder: [String: [String]] = [:]
            for item in entry.items {
                if byFolder[item.previousFolder] == nil {
                    folderOrder.append(item.previousFolder)
                    byFolder[item.previousFolder] = []
                }
                byFolder[item.previousFolder, default: []].append(item.messageId)
            }
            var movedBackIds: Set<String> = []
            for folder in folderOrder {
                let ids = byFolder[folder] ?? []
                guard !ids.isEmpty else { continue }
                do {
                    _ = try await client.batchMoveMessages(messageIds: ids, toFolder: folder)
                    succeededCount += ids.count
                    movedBackIds.formUnion(ids)
                } catch {
                    errors.append(error.localizedDescription)
                }
            }
            let restoreNeedsReplyIds = entry.needsReplyRestorationIds(forRestoredMessageIds: movedBackIds)
            if !restoreNeedsReplyIds.isEmpty {
                do {
                    _ = try await client.batchSetFlags(messageIds: restoreNeedsReplyIds, needsReply: true)
                } catch {
                    errors.append(error.localizedDescription)
                }
            }

        case .setRead:
            let readIds = entry.items.filter(\.wasRead).map(\.messageId)
            let unreadIds = entry.items.filter { !$0.wasRead }.map(\.messageId)
            if !readIds.isEmpty {
                do {
                    _ = try await client.batchSetFlags(messageIds: readIds, read: true)
                    succeededCount += readIds.count
                } catch {
                    errors.append(error.localizedDescription)
                }
            }
            if !unreadIds.isEmpty {
                do {
                    _ = try await client.batchSetFlags(messageIds: unreadIds, read: false)
                    succeededCount += unreadIds.count
                } catch {
                    errors.append(error.localizedDescription)
                }
            }

        case .setStarred:
            let starredIds = entry.items.filter(\.wasStarred).map(\.messageId)
            let unstarredIds = entry.items.filter { !$0.wasStarred }.map(\.messageId)
            if !starredIds.isEmpty {
                do {
                    _ = try await client.batchSetFlags(messageIds: starredIds, starred: true)
                    succeededCount += starredIds.count
                } catch {
                    errors.append(error.localizedDescription)
                }
            }
            if !unstarredIds.isEmpty {
                do {
                    _ = try await client.batchSetFlags(messageIds: unstarredIds, starred: false)
                    succeededCount += unstarredIds.count
                } catch {
                    errors.append(error.localizedDescription)
                }
            }

        case .setMuted(let newMuted):
            var seenThreads: Set<String> = []
            var restoredThreads: Set<String> = []
            for item in entry.items {
                let tid = item.threadId.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !tid.isEmpty, seenThreads.insert(tid).inserted else { continue }
                do {
                    _ = try await client.setThreadMuted(threadId: tid, muted: item.wasMuted)
                    succeededCount += entry.itemCount(forThreadId: tid)
                    restoredThreads.insert(tid)
                } catch {
                    errors.append(error.localizedDescription)
                }
            }
            if newMuted {
                let restoreUnreadIds = entry.unreadRestorationIds(forRestoredThreadIds: restoredThreads)
                if !restoreUnreadIds.isEmpty {
                    do {
                        _ = try await client.batchSetFlags(messageIds: restoreUnreadIds, read: false)
                    } catch {
                        errors.append(error.localizedDescription)
                    }
                }
                let restoreNeedsReplyIds = entry.needsReplyRestorationIds(forRestoredThreadIds: restoredThreads)
                if !restoreNeedsReplyIds.isEmpty {
                    do {
                        _ = try await client.batchSetFlags(messageIds: restoreNeedsReplyIds, needsReply: true)
                    } catch {
                        errors.append(error.localizedDescription)
                    }
                }
            }
        }

        if succeededCount > 0 && entry.kind.countsTowardDailyTriage {
            let revertCount = min(entry.items.count, succeededCount)
            todayTriagedCount = inboxZeroProgressStore.revertTriaged(count: revertCount)
        }

        if succeededCount == 0 && !errors.isEmpty {
            triageUndoStack.push(entry)
            showError(errors.joined(separator: "; "))
            return
        }

        await refreshCounts()
        let preserveId: String? = switch entry.kind {
        case .archive, .delete, .move:
            entry.items.first?.messageId
        case .setRead, .setStarred, .setMuted:
            selectedMessageId ?? entry.items.first?.messageId
        }
        await loadMessages(preservingMessageId: preserveId)

        if errors.isEmpty {
            let n = Int64(entry.items.count)
            showActionToast(
                n == 1
                    ? TriageFlowL10n.string("undo.toast.restored_one", localeCode: effectiveLocaleCode)
                    : TriageFlowL10n.format("undo.toast.restored_many", localeCode: effectiveLocaleCode, n)
            )
        } else {
            showError(
                TriageFlowL10n.format(
                    "undo.toast.partial_failed",
                    localeCode: effectiveLocaleCode,
                    errors.joined(separator: "; ")
                )
            )
        }
    }

    @discardableResult
    func toggleStar(_ msg: MessageSummary) async -> Bool {
        let newStarred = !msg.isStarred
        let snapshot = makeUndoSnapshot(for: msg)
        let viewingStarred: Bool = {
            switch selection {
            case .smart(.starred):
                return true
            case .folder(let aid, let path, _):
                return folders.first(where: { $0.accountId == aid && $0.path == path })?.specialUse == .flagged
            default:
                return false
            }
        }()

        let removedIndex = messages.firstIndex(where: { $0.id == msg.id })
        let wasSelected = selectedMessageId == msg.id || selectedMessageIds.contains(msg.id)

        if viewingStarred && !newStarred {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
                messages.removeAll { $0.id == msg.id }
            }
            if wasSelected {
                if messages.isEmpty {
                    selectSingleMessage(nil)
                    selectedDetail = nil
                    threadMessages = []
                } else {
                    let nextIdx = min(removedIndex ?? 0, messages.count - 1)
                    let nextId = messages[nextIdx].id
                    selectSingleMessage(nextId)
                    Task { await loadMessageDetail(id: nextId, allowRemote: false) }
                }
            }
        } else {
            var optimistic = msg
            optimistic.isStarred = newStarred
            replaceMessage(optimistic)
        }

        do {
            let updated = try await client.setFlags(messageId: msg.id, starred: newStarred)
            if !viewingStarred || updated.isStarred {
                replaceMessage(updated)
            }
            recordTriageUndo(kind: .setStarred(newStarred), snapshots: [snapshot])
            await refreshCounts()
            return true
        } catch {
            if viewingStarred && !newStarred {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
                    if !messages.contains(where: { $0.id == msg.id }) {
                        let insertAt = min(removedIndex ?? 0, messages.count)
                        messages.insert(msg, at: insertAt)
                    }
                }
                if wasSelected {
                    selectSingleMessage(msg.id)
                    Task { await loadMessageDetail(id: msg.id, allowRemote: false) }
                }
            } else {
                replaceMessage(msg)
            }
            showError(error.localizedDescription)
            return false
        }
    }

    @discardableResult
    func toggleRead(_ msg: MessageSummary) async -> Bool {
        await setMessagesRead([msg], isRead: !msg.isRead)
    }

    func toggleNeedsReply(_ msg: MessageSummary) async {
        await setMessagesNeedsReply([msg], needsReply: !msg.needsReply)
    }

    func setMessagesNeedsReply(_ targets: [MessageSummary], needsReply: Bool) async {
        guard !targets.isEmpty else { return }
        let snapshots = targets
        let targetIds = Set(targets.map(\.id))
        let viewingNeedsReply: Bool = {
            if case .smart(.needsReply) = selection { return true }
            return false
        }()

        if viewingNeedsReply && !needsReply {
            messages.removeAll { targetIds.contains($0.id) }
            selectedMessageIds.subtract(targetIds)
            if let sel = selectedMessageId, targetIds.contains(sel) {
                let nextId = messages.first?.id
                selectSingleMessage(nextId)
                if let nextId {
                    await loadMessageDetail(id: nextId, allowRemote: false)
                } else {
                    selectedDetail = nil
                }
            }
        } else {
            for target in targets {
                var updated = target
                updated.needsReply = needsReply
                replaceMessage(updated)
            }
        }

        do {
            if snapshots.count == 1, let only = snapshots.first {
                _ = try await client.setFlags(messageId: only.id, needsReply: needsReply)
            } else {
                _ = try await client.batchSetFlags(messageIds: snapshots.map(\.id), needsReply: needsReply)
            }
        } catch {
            if viewingNeedsReply && !needsReply {
                await loadMessages(preservingMessageId: selectedMessageId)
            } else {
                for orig in snapshots {
                    replaceMessage(orig)
                }
            }
            showError(error.localizedDescription)
        }
        await refreshCounts()
    }

    @discardableResult
    func setMessagesRead(_ targets: [MessageSummary], isRead: Bool) async -> Bool {
        guard !targets.isEmpty else { return false }
        let snapshots = targets
        let undoSnapshots = targets.map(makeUndoSnapshot(for:))
        let targetIds = Set(targets.map(\.id))
        if let pendingId = pendingMarkReadMessageId, targetIds.contains(pendingId) {
            pendingMarkReadTask?.cancel()
            pendingMarkReadTask = nil
            pendingMarkReadMessageId = nil
        }
        for target in targets {
            var updated = target
            updated.isRead = isRead
            replaceMessage(updated)
        }
        if isRead {
            recentUnreadMessages.removeAll { targetIds.contains($0.id) }
        }

        let succeeded: Bool
        do {
            _ = try await client.batchSetFlags(messageIds: snapshots.map(\.id), read: isRead)
            recordTriageUndo(kind: .setRead(isRead), snapshots: undoSnapshots)
            succeeded = true
        } catch {
            for orig in snapshots {
                replaceMessage(orig)
            }
            showError(error.localizedDescription)
            succeeded = false
        }
        await refreshCounts()
        return succeeded
    }

    func toggleStar(_ targets: [MessageSummary]) async {
        guard !targets.isEmpty else { return }
        if targets.count == 1, let only = targets.first {
            await toggleStar(only)
            return
        }
        let targetStar = targets.contains { !$0.isStarred }
        let snapshots = targets
        let undoSnapshots = targets.map(makeUndoSnapshot(for:))
        for target in targets {
            var updated = target
            updated.isStarred = targetStar
            replaceMessage(updated)
        }
        do {
            _ = try await client.batchSetFlags(messageIds: snapshots.map(\.id), starred: targetStar)
            recordTriageUndo(kind: .setStarred(targetStar), snapshots: undoSnapshots)
        } catch {
            for orig in snapshots {
                replaceMessage(orig)
            }
            showError(error.localizedDescription)
        }
        await refreshCounts()
    }

    func togglePin(_ msg: MessageSummary) async {
        let targetPin = !msg.isPinned
        var optimistic = msg
        optimistic.isPinned = targetPin
        replaceMessage(optimistic)
        showActionToast(l(targetPin ? "toast.pinned" : "toast.unpinned"))
        do {
            let updated = try await client.setFlags(messageId: msg.id, pinned: targetPin)
            replaceMessage(updated)
        } catch {
            replaceMessage(msg)
            showError(error.localizedDescription)
        }
    }

    func togglePin(_ targets: [MessageSummary]) async {
        guard !targets.isEmpty else { return }
        if targets.count == 1, let only = targets.first {
            await togglePin(only)
            return
        }
        let targetPin = targets.contains { !$0.isPinned }
        let snapshots = targets
        for target in targets {
            var updated = target
            updated.isPinned = targetPin
            replaceMessage(updated)
        }
        showActionToast(l(targetPin ? "toast.pinned" : "toast.unpinned"))
        do {
            _ = try await client.batchSetFlags(messageIds: snapshots.map(\.id), pinned: targetPin)
        } catch {
            for orig in snapshots {
                replaceMessage(orig)
            }
            showError(error.localizedDescription)
        }
    }

    func toggleThreadMute(for summary: MessageSummary) async {
        await setThreadMuted(threadId: summary.threadId, muted: !summary.isMuted)
    }

    func setThreadMuted(threadId: String, muted: Bool) async {
        let trimmed = threadId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let previousAffected = messages.filter { $0.threadId == trimmed }
        let previousThreadAffected = threadMessages.filter { $0.threadId == trimmed }
        let previousSelectedSummary = selectedDetail?.summary.threadId == trimmed ? selectedDetail?.summary : nil
        let undoSourceMessages: [MessageSummary] = {
            if !previousAffected.isEmpty { return previousAffected }
            if let sel = previousSelectedSummary { return [sel] }
            if let firstThread = previousThreadAffected.first { return [firstThread] }
            return []
        }()
        let undoSnapshots = undoSourceMessages.map(makeUndoSnapshot(for:))

        func applyMutedState(to msg: inout MessageSummary) {
            guard msg.threadId == trimmed else { return }
            msg.isMuted = muted
            if muted {
                msg.isRead = true
                msg.needsReply = false
            }
        }

        for idx in messages.indices {
            applyMutedState(to: &messages[idx])
        }
        for idx in threadMessages.indices {
            applyMutedState(to: &threadMessages[idx])
        }
        if var summary = selectedDetail?.summary, summary.threadId == trimmed {
            applyMutedState(to: &summary)
            selectedDetail?.summary = summary
        }

        do {
            _ = try await client.setThreadMuted(threadId: trimmed, muted: muted)
            if undoSnapshots.isEmpty {
                showActionToast(l(muted ? "toast.thread_muted" : "toast.thread_unmuted"))
            } else {
                recordTriageUndo(kind: .setMuted(muted), snapshots: undoSnapshots)
            }
            let parsedSearch = SearchQueryParser.parse(searchText)
            let shouldPruneList =
                (muted && isUnreadFilterActive)
                || (!muted && parsedSearch.isMuted == true)
                || (muted && selection == .smart(.needsReply))
            if shouldPruneList {
                let removedSelected = selectedMessageId.map { id in
                    messages.contains { $0.id == id && $0.threadId == trimmed }
                } ?? false
                messages.removeAll { $0.threadId == trimmed }
                selectedMessageIds = selectedMessageIds.filter { id in
                    messages.contains { $0.id == id }
                }
                if removedSelected {
                    let nextId = messages.first?.id
                    suppressNextMultiSelectLoadForId = nextId
                    selectSingleMessage(nextId)
                    if let nextId {
                        await loadMessageDetail(id: nextId, allowRemote: false)
                    } else {
                        selectedDetail = nil
                    }
                }
            }
            await refreshCounts()
        } catch {
            for prev in previousAffected {
                replaceMessage(prev)
            }
            for prev in previousThreadAffected {
                if let tIdx = threadMessages.firstIndex(where: { $0.id == prev.id }) {
                    threadMessages[tIdx] = prev
                }
            }
            if let prev = previousSelectedSummary, selectedDetail?.summary.id == prev.id {
                selectedDetail?.summary = prev
            }
            showError(error.localizedDescription)
        }
    }

    func isMessageInTrash(_ msg: MessageSummary) -> Bool {
        if let folder = folders.first(where: { $0.accountId == msg.accountId && $0.path == msg.folderPath }) {
            if folder.specialUse == .trash { return true }
        }
        let lower = msg.folderPath.lowercased()
        return lower.contains("trash") || lower.contains("deleted") || lower.contains("bin")
    }

    func isMessageInArchive(_ msg: MessageSummary) -> Bool {
        if let folder = folders.first(where: { $0.accountId == msg.accountId && $0.path == msg.folderPath }) {
            if folder.specialUse == .archive || folder.specialUse == .all { return true }
        }
        let lower = msg.folderPath.lowercased()
        return lower.contains("archive") || lower.contains("all mail")
    }

    func showActionToast(_ label: String) {
        presentToast(label: label, value: "")
    }

    private func optimisticallyRemove(ids: Set<String>) -> [(index: Int, message: MessageSummary)] {
        guard !ids.isEmpty else { return [] }
        var removed: [(index: Int, message: MessageSummary)] = []
        for (idx, msg) in messages.enumerated() where ids.contains(msg.id) {
            removed.append((idx, msg))
        }
        guard !removed.isEmpty else { return [] }

        let firstRemovedIdx = removed[0].index
        let affectedSelection = (selectedMessageId.map { ids.contains($0) } ?? false)
            || !selectedMessageIds.isDisjoint(with: ids)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            messages.removeAll { ids.contains($0.id) }
            recentUnreadMessages.removeAll { ids.contains($0.id) }
            // Optimistically decrement sidebar folder & account counts so badges react in 0ms.
            for entry in removed {
                let m = entry.message
                if let idx = folders.firstIndex(where: { $0.accountId == m.accountId && $0.path == m.folderPath }) {
                    if folders[idx].totalCount > 0 {
                        folders[idx].totalCount -= 1
                    }
                    if !m.isRead && folders[idx].unreadCount > 0 {
                        folders[idx].unreadCount -= 1
                    }
                }
                if !m.isRead {
                    if let aIdx = accounts.firstIndex(where: { $0.id == m.accountId }), accounts[aIdx].unreadCount > 0 {
                        accounts[aIdx].unreadCount -= 1
                    }
                    if totalUnread > 0 {
                        totalUnread -= 1
                    }
                }
            }
            updateDockBadge(totalUnread)
        }

        if affectedSelection {
            if messages.isEmpty {
                selectSingleMessage(nil)
                selectedDetail = nil
                threadMessages = []
            } else {
                let nextIdx = min(firstRemovedIdx, messages.count - 1)
                let nextId = messages[nextIdx].id
                selectSingleMessage(nextId)
                Task { await loadMessageDetail(id: nextId, allowRemote: false) }
            }
        }
        return removed
    }

    private func rollbackRemoved(_ removed: [(index: Int, message: MessageSummary)]) {
        guard !removed.isEmpty else { return }
        let sorted = removed.sorted(by: { $0.index < $1.index })
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            for entry in sorted {
                if !messages.contains(where: { $0.id == entry.message.id }) {
                    let insertAt = min(entry.index, messages.count)
                    messages.insert(entry.message, at: insertAt)
                }
            }
        }
        if selectedMessageId == nil, let first = sorted.first?.message.id {
            selectSingleMessage(first)
            Task { await loadMessageDetail(id: first, allowRemote: false) }
        }
        Task { await refreshCounts() }
    }

    @discardableResult
    func archiveMessage(_ msg: MessageSummary) async -> Bool {
        await archiveMessages([msg])
    }

    @discardableResult
    func archiveMessages(_ targets: [MessageSummary]) async -> Bool {
        guard !targets.isEmpty else { return false }
        let ids = Set(targets.map(\.id))
        let undoSnapshots = targets.map(makeUndoSnapshot(for:))
        let removed = optimisticallyRemove(ids: ids)

        let succeeded: Bool
        do {
            _ = try await client.batchMoveMessages(messageIds: targets.map(\.id), toFolder: "Archive")
            recordTriageUndo(kind: .archive, snapshots: undoSnapshots)
            succeeded = true
        } catch {
            rollbackRemoved(removed)
            showError(error.localizedDescription)
            succeeded = false
        }
        await refreshCounts()
        return succeeded
    }

    func setInboxTriageFilter(_ filter: InboxTriageFilter) async {
        guard inboxTriageFilter != filter else { return }
        inboxTriageFilter = filter
        await loadMessages()
    }

    func setMessageCategory(messageId: String, category: MailCategory, applyToSender: Bool) async {
        do {
            let updated = try await client.setMessageCategory(
                messageId: messageId,
                category: category,
                applyToSender: applyToSender
            )
            replaceMessage(updated)
            if applyToSender, let loadedPrefs = try? await client.listSenderPreferences() {
                replaceSenderPreferences(loadedPrefs)
            }
            let catTitle = category.localizedTitle(localeCode: effectiveLocaleCode)
            showActionToast(
                applyToSender
                    ? lf("toast.triage_saved_for_sender", catTitle)
                    : lf("toast.triage_moved", catTitle)
            )
            await refreshCounts()
            if selection == .smart(.unifiedInbox) && inboxTriageFilter != .all {
                await loadMessages()
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    func runAiClassify(messageId: String) async {
        guard !isClassifyingMessage else { return }
        isClassifyingMessage = true
        defer { isClassifyingMessage = false }

        do {
            let result = try await client.aiClassifyMessage(
                messageId: messageId,
                outputLanguage: settings.ai.outputLanguage
            )
            replaceMessage(result.message)
            let catTitle = result.category.localizedTitle(localeCode: effectiveLocaleCode)
            let trimmedReason = result.reason.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedReason.isEmpty {
                showActionToast(lf("toast.triage_ai_classified", catTitle))
            } else {
                showActionToast(lf("toast.triage_ai_classified_reason", catTitle, trimmedReason))
            }
            await refreshCounts()
            if selection == .smart(.unifiedInbox) && inboxTriageFilter != .all {
                await loadMessages()
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    func archiveAllInboxNoise() async {
        let noiseTargets = InboxTriageFilter.noiseArchiveTargets(
            in: messages,
            isUnifiedInbox: selection == .smart(.unifiedInbox),
            activeFilter: inboxTriageFilter,
            isLoading: isLoadingMessages,
            searchText: searchText
        )
        guard !noiseTargets.isEmpty else {
            return
        }
        await archiveMessages(noiseTargets)
    }

    func markAllCurrentTabRead() async {
        let targets = InboxTriageFilter.markAllReadTargets(
            in: messages,
            isUnifiedInbox: selection == .smart(.unifiedInbox),
            activeFilter: inboxTriageFilter,
            isLoading: isLoadingMessages,
            searchText: searchText
        )
        guard !targets.isEmpty else {
            return
        }
        await setMessagesRead(targets, isRead: true)
    }

    func isSenderVip(address: String) -> Bool {
        senderPreference(for: address)?.isVip == true
    }

    private func applyLocalVipFlag(senderNorm: String, isVip: Bool) {
        for idx in messages.indices where SenderPreference.normalizedAddress(messages[idx].from.address) == senderNorm {
            messages[idx].isVip = isVip
        }
        for idx in threadMessages.indices where SenderPreference.normalizedAddress(threadMessages[idx].from.address) == senderNorm {
            threadMessages[idx].isVip = isVip
        }
        if var detail = selectedDetail,
           SenderPreference.normalizedAddress(detail.summary.from.address) == senderNorm {
            detail.summary.isVip = isVip
            selectedDetail = detail
        }
    }

    func toggleSenderVip(senderAddr: String, displayName: String? = nil) async {
        let norm = SenderPreference.normalizedAddress(senderAddr)
        guard !norm.isEmpty else { return }

        let currentlyVip = isSenderVip(address: norm)
            || messages.contains { SenderPreference.normalizedAddress($0.from.address) == norm && $0.isVip }
            || (selectedDetail.map {
                SenderPreference.normalizedAddress($0.summary.from.address) == norm && $0.summary.isVip
            } ?? false)
        let nextVip = !currentlyVip

        let seq = (senderPrefMutationSeq[norm] ?? 0) + 1
        senderPrefMutationSeq[norm] = seq

        let previous = senderPreferencesByAddress[norm]
        var optimistic = previous ?? SenderPreference(senderAddr: norm)
        optimistic.senderAddr = norm
        optimistic.isVip = nextVip ? true : nil
        upsertLocalSenderPreference(optimistic.isEmpty ? nil : optimistic, forNormalizedAddress: norm)
        applyLocalVipFlag(senderNorm: norm, isVip: nextVip)

        let label = (displayName?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 } ?? senderAddr
        showActionToast(
            nextVip
                ? lf("toast.vip_added", label)
                : lf("toast.vip_removed", label)
        )

        do {
            let persisted = try await client.setSenderVip(senderAddr: norm, isVip: nextVip)
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(persisted, forNormalizedAddress: norm)
            applyLocalVipFlag(senderNorm: norm, isVip: persisted?.isVip == true)
            await refreshCounts()
            if selection == .smart(.unifiedInbox) && inboxTriageFilter != .all {
                await loadMessages()
            }
        } catch {
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(previous, forNormalizedAddress: norm)
            applyLocalVipFlag(senderNorm: norm, isVip: previous?.isVip == true)
            showError(error.localizedDescription)
        }
    }

    func moveToInbox(_ msg: MessageSummary) async {
        await moveMessagesToInbox([msg])
    }

    func moveMessagesToInbox(_ targets: [MessageSummary]) async {
        await moveMessages(targets, toFolder: "INBOX")
    }

    func moveMessages(_ targets: [MessageSummary], toFolder: String) async {
        guard !targets.isEmpty else { return }
        let ids = Set(targets.map(\.id))
        let undoSnapshots = targets.map(makeUndoSnapshot(for:))
        let removed = optimisticallyRemove(ids: ids)

        do {
            _ = try await client.batchMoveMessages(messageIds: targets.map(\.id), toFolder: toFolder)
            recordTriageUndo(kind: .move(toFolder: toFolder), snapshots: undoSnapshots)
        } catch {
            rollbackRemoved(removed)
            showError(error.localizedDescription)
        }
        await refreshCounts()
    }

    func deleteMessage(_ msg: MessageSummary) async {
        await deleteMessages([msg])
    }

    func deleteMessages(_ targets: [MessageSummary]) async {
        guard !targets.isEmpty else { return }
        let allPermanent = targets.allSatisfy { isMessageInTrash($0) || $0.isDraft }
        let reversibleSnapshots = targets
            .filter { !isMessageInTrash($0) && !$0.isDraft }
            .map(makeUndoSnapshot(for:))
        let ids = Set(targets.map(\.id))
        let removed = optimisticallyRemove(ids: ids)
        if allPermanent {
            if targets.count == 1 {
                showActionToast(l("toast.deleted_permanently"))
            } else {
                showActionToast(lf("toast.batch_deleted_permanently", Int64(targets.count)))
            }
        }

        do {
            _ = try await client.batchDeleteMessages(messageIds: targets.map(\.id))
            if !reversibleSnapshots.isEmpty {
                recordTriageUndo(kind: .delete, snapshots: reversibleSnapshots)
            }
            let permanentCount = targets.count - reversibleSnapshots.count
            if permanentCount > 0 {
                todayTriagedCount = inboxZeroProgressStore.recordTriaged(count: permanentCount)
            }
        } catch {
            rollbackRemoved(removed)
            showError(error.localizedDescription)
        }
        await refreshCounts()
    }

    func emptyCurrentTrash() async {
        guard isViewingTrash else { return }
        let accountId = trashAccountIdForCurrentSelection
        let previousMessages = messages
        let previousSelection = selectedMessageIds
        let previousDetail = selectedDetail
        let previousFolders = folders

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            messages = []
            selectSingleMessage(nil)
            selectedDetail = nil
            threadMessages = []
            for idx in folders.indices {
                let f = folders[idx]
                let matchesAccount = (accountId == nil || f.accountId == accountId)
                let lower = f.path.lowercased()
                let isTrash = f.specialUse == .trash
                    || lower.contains("trash")
                    || lower.contains("deleted")
                    || lower.contains("bin")
                    || f.path.contains("已删除")
                    || f.path.contains("废纸篓")
                if matchesAccount && isTrash {
                    folders[idx].totalCount = 0
                    folders[idx].unreadCount = 0
                }
            }
        }
        showActionToast(l("toast.emptied_trash"))

        do {
            _ = try await client.emptyTrash(accountId: accountId)
            await refreshCounts()
        } catch {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
                messages = previousMessages
                selectedMessageIds = previousSelection
                selectedMessageId = previousSelection.count == 1 ? previousSelection.first : nil
                selectedDetail = previousDetail
                folders = previousFolders
            }
            showError(error.localizedDescription)
        }
    }

    func snoozeMessage(_ msg: MessageSummary, hours: Int) async {
        await snoozeMessage(msg, until: Date().addingTimeInterval(TimeInterval(hours * 3600)))
    }

    func snoozeMessage(_ msg: MessageSummary, until: Date) async {
        let untilTs = Int64(until.timeIntervalSince1970)
        let viewingSnoozed = (selection == .smart(.snoozed))
        let snapshot = msg
        var removed: [(index: Int, message: MessageSummary)] = []
        if viewingSnoozed {
            var updated = msg
            updated.snoozeUntilTs = untilTs
            replaceMessage(updated)
        } else {
            removed = optimisticallyRemove(ids: [msg.id])
        }
        showActionToast(l("toast.snoozed"))
        do {
            let serverSummary = try await client.snoozeMessage(messageId: msg.id, untilTs: untilTs)
            if viewingSnoozed {
                replaceMessage(serverSummary)
            }
            todayTriagedCount = inboxZeroProgressStore.recordTriaged(count: 1)
            await refreshCounts()
        } catch {
            if viewingSnoozed {
                replaceMessage(snapshot)
            } else {
                rollbackRemoved(removed)
            }
            showError(error.localizedDescription)
        }
    }

    func unsnoozeMessage(_ msg: MessageSummary) async {
        let viewingSnoozed = (selection == .smart(.snoozed))
        let snapshot = msg
        var removed: [(index: Int, message: MessageSummary)] = []
        if viewingSnoozed {
            removed = optimisticallyRemove(ids: [msg.id])
        } else {
            var updated = msg
            updated.snoozeUntilTs = nil
            replaceMessage(updated)
        }
        showActionToast(l("toast.unsnoozed"))
        do {
            let serverSummary = try await client.cancelSnooze(messageId: msg.id)
            if !viewingSnoozed {
                replaceMessage(serverSummary)
            }
            await refreshCounts()
        } catch {
            if viewingSnoozed {
                rollbackRemoved(removed)
            } else {
                replaceMessage(snapshot)
            }
            showError(error.localizedDescription)
        }
    }

    func setFollowUp(_ msg: MessageSummary, days: Int) async {
        await setFollowUp(msg, until: Date().addingTimeInterval(TimeInterval(max(1, days) * 86400)))
    }

    func setFollowUp(_ msg: MessageSummary, until: Date) async {
        let remindAtTs = Int64(until.timeIntervalSince1970)
        let snapshot = msg
        var updated = msg
        updated.followUpAtTs = remindAtTs
        replaceMessage(updated)
        showActionToast(l("toast.follow_up_set"))
        do {
            let serverSummary = try await client.setFollowUp(messageId: msg.id, remindAtTs: remindAtTs)
            replaceMessage(serverSummary)
            await refreshCounts()
        } catch {
            replaceMessage(snapshot)
            showError(error.localizedDescription)
        }
    }

    func dismissFollowUp(_ msg: MessageSummary) async {
        let viewingFollowUp = (selection == .smart(.followUp))
        let snapshot = msg
        var removed: [(index: Int, message: MessageSummary)] = []
        if viewingFollowUp {
            removed = optimisticallyRemove(ids: [msg.id])
        } else {
            var updated = msg
            updated.followUpAtTs = nil
            replaceMessage(updated)
        }
        showActionToast(l("toast.follow_up_canceled"))
        do {
            let serverSummary = try await client.dismissFollowUp(messageId: msg.id)
            if !viewingFollowUp {
                replaceMessage(serverSummary)
            }
            await refreshCounts()
        } catch {
            if viewingFollowUp {
                rollbackRemoved(removed)
            } else {
                replaceMessage(snapshot)
            }
            showError(error.localizedDescription)
        }
    }

    func triggerSnoozeShortcut() {
        guard let detail = selectedDetail, !detail.summary.isDraft else { return }
        PlumeMotion.perform(PlumeMotion.keyboard) {
            snoozePopoverTriggerNonce += 1
        }
    }

    func trustSenderAndReload(_ sender: String) async {
        do {
            try await client.trustSender(sender)
            trustedSenders = (try? await client.listTrustedSenders()) ?? trustedSenders
            showActionToast(l("toast.sender_trusted"))
            if let mid = selectedMessageId {
                await loadMessageDetail(id: mid, allowRemote: true)
            }
        } catch {
            showError(error.localizedDescription)
        }
    }

    func untrustSender(_ sender: String) async {
        do {
            try await client.untrustSender(sender)
            trustedSenders = (try? await client.listTrustedSenders()) ?? trustedSenders
        } catch {
            showError(error.localizedDescription)
        }
    }

    // MARK: - Custom Color Labels

    func loadLabels() async {
        do {
            labels = try await client.listLabels()
        } catch {
            if isConnected {
                showError(error.localizedDescription)
            }
        }
    }

    @discardableResult
    func upsertLabel(_ label: MailLabel) async -> MailLabel? {
        let existing = labels.first(where: { !$0.id.isEmpty && $0.id == label.id })
        do {
            let saved = try await client.upsertLabel(label)
            if let idx = labels.firstIndex(where: { $0.id == saved.id }) {
                labels[idx] = saved
            } else {
                labels.append(saved)
            }
            for i in messages.indices {
                if let lIdx = messages[i].labels.firstIndex(where: { $0.id == saved.id }) {
                    messages[i].labels[lIdx] = saved
                }
            }
            for i in threadMessages.indices {
                if let lIdx = threadMessages[i].labels.firstIndex(where: { $0.id == saved.id }) {
                    threadMessages[i].labels[lIdx] = saved
                }
            }
            if let lIdx = selectedDetail?.summary.labels.firstIndex(where: { $0.id == saved.id }) {
                selectedDetail?.summary.labels[lIdx] = saved
            }
            showActionToast(
                existing != nil
                    ? lf("labels.toast.updated", saved.name)
                    : lf("labels.toast.created", saved.name)
            )
            if selection == .label(saved.id) || (existing != nil && existing?.name != saved.name) {
                await loadMessages(preservingMessageId: selectedMessageId)
            }
            return saved
        } catch {
            showActionToast(l("labels.toast.failed"))
            showError(error.localizedDescription)
            return nil
        }
    }

    @discardableResult
    func deleteLabel(id: String) async -> Bool {
        do {
            try await client.deleteLabel(id: id)
            labels.removeAll { $0.id == id }
            for i in messages.indices {
                messages[i].labels.removeAll { $0.id == id }
            }
            for i in threadMessages.indices {
                threadMessages[i].labels.removeAll { $0.id == id }
            }
            selectedDetail?.summary.labels.removeAll { $0.id == id }
            if selection == .label(id) {
                selection = .smart(.unifiedInbox)
                await loadMessages()
            }
            showActionToast(l("labels.toast.deleted"))
            return true
        } catch {
            showActionToast(l("labels.toast.failed"))
            showError(error.localizedDescription)
            return false
        }
    }

    func toggleMessageLabel(messageId: String, labelId: String) async {
        let currentLabels = messages.first(where: { $0.id == messageId })?.labels
            ?? (selectedDetail?.summary.id == messageId ? selectedDetail?.summary.labels : nil)
            ?? []
        var nextIds = currentLabels.map(\.id)
        let removing: Bool
        if let idx = nextIds.firstIndex(of: labelId) {
            nextIds.remove(at: idx)
            removing = true
        } else {
            nextIds.append(labelId)
            removing = false
        }
        do {
            let updatedLabels = try await client.setMessageLabels(messageId: messageId, labelIds: nextIds)
            if let idx = messages.firstIndex(where: { $0.id == messageId }) {
                messages[idx].labels = updatedLabels
            }
            if let tIdx = threadMessages.firstIndex(where: { $0.id == messageId }) {
                threadMessages[tIdx].labels = updatedLabels
            }
            if selectedDetail?.summary.id == messageId {
                selectedDetail?.summary.labels = updatedLabels
            }
            await loadLabels()
            if removing && selection == .label(labelId) {
                await loadMessages()
            }
        } catch {
            showActionToast(l("labels.toast.failed"))
            showError(error.localizedDescription)
        }
    }

    func batchSetMessageLabels(
        messageIds: [String],
        addLabelIds: [String],
        removeLabelIds: [String]
    ) async {
        guard !messageIds.isEmpty, (!addLabelIds.isEmpty || !removeLabelIds.isEmpty) else { return }
        do {
            let updated = try await client.batchSetMessageLabels(
                messageIds: messageIds,
                addLabelIds: addLabelIds,
                removeLabelIds: removeLabelIds
            )
            showActionToast(lf("labels.toast.bulk_applied", Int64(updated)))
            await loadLabels()
            await loadMessages(preservingMessageId: selectedMessageId)
        } catch {
            showActionToast(l("labels.toast.failed"))
            showError(error.localizedDescription)
        }
    }

    // MARK: - Saved Smart Views

    func saveSavedSearch(
        id: String = "",
        name: String,
        query: String,
        icon: String = "bookmark.fill",
        color: String = "indigo"
    ) async -> SavedSearch? {
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty, !trimmedQuery.isEmpty else { return nil }
        let existingPosition = savedSearches.first(where: { $0.id == id })?.position
        let nextPosition = (savedSearches.map(\.position).max() ?? -1) + 1
        let draft = SavedSearch(
            id: id,
            name: trimmedName,
            query: trimmedQuery,
            icon: icon,
            color: color,
            position: existingPosition ?? nextPosition
        )
        do {
            let saved = try await client.upsertSavedSearch(draft)
            if let idx = savedSearches.firstIndex(where: { $0.id == saved.id }) {
                savedSearches[idx] = saved
            } else {
                savedSearches.append(saved)
            }
            activeSavedSearchId = saved.id
            showActionToast(lf("toast.saved_view_saved", saved.name))
            return saved
        } catch {
            showError(error.localizedDescription)
            return nil
        }
    }

    func deleteSavedSearch(id: String) async {
        let previous = savedSearches
        savedSearches.removeAll { $0.id == id }
        if activeSavedSearchId == id {
            activeSavedSearchId = nil
        }
        do {
            _ = try await client.deleteSavedSearch(id: id)
            showActionToast(l("toast.saved_view_deleted"))
        } catch {
            savedSearches = previous
            showError(error.localizedDescription)
        }
    }

    func applySavedSearch(_ saved: SavedSearch) {
        activeSavedSearchId = saved.id
        if selection != .smart(.unifiedInbox) {
            suppressNextSelectionReload = true
            selection = .smart(.unifiedInbox)
        }
        inboxTriageFilter = .all
        unreadOnly = false
        remoteSearch = false
        invalidateAiSearchExplanation(bumpGeneration: true)
        searchText = saved.query
        Task { await loadMessages() }
    }

    // MARK: - Quick Reply Templates

    func saveReplyTemplate(
        id: String = "",
        title: String,
        shortcut: String,
        body: String
    ) async -> ReplyTemplate? {
        let trimmedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty, !trimmedBody.isEmpty else { return nil }
        let existingUsage = replyTemplates.first(where: { $0.id == id })?.usageCount ?? 0
        let draft = ReplyTemplate(
            id: id,
            title: trimmedTitle,
            shortcut: ReplyTemplateRenderer.normalizeShortcut(shortcut),
            body: trimmedBody,
            usageCount: existingUsage
        )
        do {
            let saved = try await client.upsertReplyTemplate(draft)
            if let idx = replyTemplates.firstIndex(where: { $0.id == saved.id }) {
                replyTemplates[idx] = saved
            } else {
                replyTemplates.insert(saved, at: 0)
            }
            showActionToast(l("toast.template_saved"))
            return saved
        } catch {
            showError(error.localizedDescription)
            return nil
        }
    }

    func deleteReplyTemplate(id: String) async {
        let previous = replyTemplates
        replyTemplates.removeAll { $0.id == id }
        do {
            _ = try await client.deleteReplyTemplate(id: id)
            showActionToast(l("toast.template_deleted"))
        } catch {
            replyTemplates = previous
            showError(error.localizedDescription)
        }
    }

    func composeTemplateContext() -> ReplyTemplateRenderer.Context {
        let parsedFirst = AccountOnboardingHelper.parseRecipientAddresses(composeState.to).first
        let parsedEmail = parsedFirst?.address.trimmingCharacters(in: .whitespacesAndNewlines)
        var resolvedName = parsedFirst?.name?.trimmingCharacters(in: .whitespacesAndNewlines)
        if (resolvedName?.isEmpty ?? true), let email = parsedEmail, !email.isEmpty {
            if let detailFrom = selectedDetail?.summary.from,
               detailFrom.address.caseInsensitiveCompare(email) == .orderedSame,
               let detailName = detailFrom.name?.trimmingCharacters(in: .whitespacesAndNewlines),
               !detailName.isEmpty {
                resolvedName = detailName
            } else if let matched = messages.first(where: { $0.from.address.caseInsensitiveCompare(email) == .orderedSame }),
                      let msgName = matched.from.name?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !msgName.isEmpty {
                resolvedName = msgName
            }
        }
        let myName = accounts.first(where: { $0.id == composeState.accountId })?.email.name
            ?? accounts.first(where: { $0.id == composeState.accountId })?.displayName
        return ReplyTemplateRenderer.Context(
            senderName: resolvedName,
            senderEmail: parsedEmail,
            subject: composeState.subject,
            myName: myName
        )
    }

    func insertReplyTemplateIntoCompose(_ template: ReplyTemplate) {
        let rendered = ReplyTemplateRenderer.render(
            body: template.body,
            context: composeTemplateContext()
        )
        composeState.body = ReplyTemplateRenderer.insertRendered(rendered, into: composeState.body)
        recordReplyTemplateUsageInBackground(template.id)
    }

    @discardableResult
    func expandTrailingSlashInCompose() -> Bool {
        guard let expansion = ReplyTemplateRenderer.expandTrailingSlash(
            in: composeState.body,
            templates: replyTemplates,
            context: composeTemplateContext()
        ) else {
            return false
        }
        composeState.body = expansion.expanded
        recordReplyTemplateUsageInBackground(expansion.matchedTemplate.id)
        return true
    }

    private func recordReplyTemplateUsageInBackground(_ templateId: String) {
        if let idx = replyTemplates.firstIndex(where: { $0.id == templateId }) {
            replyTemplates[idx].usageCount += 1
        }
        Task {
            if let updated = try? await client.recordReplyTemplateUse(id: templateId),
               let idx = replyTemplates.firstIndex(where: { $0.id == updated.id }) {
                replyTemplates[idx] = updated
            }
        }
    }

    // MARK: - Sender Dossier & Thread Timeline

    func fetchSenderProfile(senderAddr: String, recentLimit: Int = 5) async throws -> SenderProfile {
        try await client.getSenderProfile(senderAddr: senderAddr, recentLimit: recentLimit)
    }

    func filterMessagesBySender(_ senderAddr: String) {
        let trimmed = senderAddr.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        activeSavedSearchId = nil
        if selection != .smart(.unifiedInbox) {
            suppressNextSelectionReload = true
            selection = .smart(.unifiedInbox)
        }
        inboxTriageFilter = .all
        unreadOnly = false
        remoteSearch = false
        invalidateAiSearchExplanation(bumpGeneration: true)
        searchText = SearchQueryParser.applyingChip(
            SearchFilterChip(kind: .from, value: trimmed),
            to: ""
        )
        Task { await loadMessages() }
    }

    func openThreadMessage(id: String) async {
        guard selectedMessageId != id else { return }
        selectedMessageId = id
        if messages.contains(where: { $0.id == id }) {
            suppressNextMultiSelectLoadForId = id
            selectedMessageIds = [id]
        }
        await loadMessageDetail(id: id, allowRemote: false)
    }

    // MARK: - Per-Sender Reading Preferences

    func senderPreference(for email: String) -> SenderPreference? {
        let norm = SenderPreference.normalizedAddress(email)
        guard !norm.isEmpty else { return nil }
        return senderPreferencesByAddress[norm]
    }

    func resolvedLightPaperDefault(for senderAddr: String) -> Bool {
        SenderPreferenceResolver.resolve(
            senderPreference: senderPreference(for: senderAddr),
            globalAutoTranslateForeign: autoTranslateForeignEmails,
            globalEngine: preferredTranslationEngine,
            textSample: "",
            nativeTarget: defaultTranslationTarget
        ).forceLightPaper
    }

    private func replaceSenderPreferences(_ list: [SenderPreference]) {
        senderPreferences = list
        senderPreferencesByAddress = Dictionary(
            list.map { (SenderPreference.normalizedAddress($0.senderAddr), $0) },
            uniquingKeysWith: { _, latest in latest }
        )
    }

    private func upsertLocalSenderPreference(_ pref: SenderPreference?, forNormalizedAddress norm: String) {
        if let pref, !pref.isEmpty {
            senderPreferencesByAddress[norm] = pref
            if let idx = senderPreferences.firstIndex(where: { SenderPreference.normalizedAddress($0.senderAddr) == norm }) {
                senderPreferences[idx] = pref
            } else {
                senderPreferences.insert(pref, at: 0)
            }
        } else {
            senderPreferencesByAddress.removeValue(forKey: norm)
            senderPreferences.removeAll { SenderPreference.normalizedAddress($0.senderAddr) == norm }
        }
    }

    func saveSenderLightPaperPreference(
        for senderAddr: String,
        forceLightPaper: Bool,
        autoRecommendedLightPaper: Bool = false
    ) async {
        let norm = SenderPreference.normalizedAddress(senderAddr)
        guard !norm.isEmpty else { return }

        let seq = (senderPrefMutationSeq[norm] ?? 0) + 1
        senderPrefMutationSeq[norm] = seq

        let previous = senderPreferencesByAddress[norm]
        var updated = previous ?? SenderPreference(senderAddr: norm)
        updated.senderAddr = norm
        updated.forceLightPaper = forceLightPaper ? true : (autoRecommendedLightPaper ? false : nil)

        upsertLocalSenderPreference(updated.isEmpty ? nil : updated, forNormalizedAddress: norm)

        do {
            let persisted = try await client.upsertSenderPreference(updated)
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(persisted, forNormalizedAddress: norm)
        } catch {
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(previous, forNormalizedAddress: norm)
            showError(error.localizedDescription)
        }
    }

    func rememberSenderTranslationPreference(
        for senderAddr: String,
        autoTranslate: Bool,
        displayMode: TranslationDisplayMode?,
        engine: TranslationEngine?
    ) async {
        let norm = SenderPreference.normalizedAddress(senderAddr)
        guard !norm.isEmpty else { return }

        let seq = (senderPrefMutationSeq[norm] ?? 0) + 1
        senderPrefMutationSeq[norm] = seq

        let previous = senderPreferencesByAddress[norm]
        var updated = previous ?? SenderPreference(senderAddr: norm)
        updated.senderAddr = norm
        updated.autoTranslate = autoTranslate
        updated.displayMode = displayMode?.rawValue
        updated.engine = engine?.rawValue

        upsertLocalSenderPreference(updated.isEmpty ? nil : updated, forNormalizedAddress: norm)

        do {
            let persisted = try await client.upsertSenderPreference(updated)
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(persisted, forNormalizedAddress: norm)
            showActionToast(l("toast.sender_pref_saved"))
        } catch {
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(previous, forNormalizedAddress: norm)
            showError(error.localizedDescription)
        }
    }

    func resetSenderPreference(for senderAddr: String) async {
        let norm = SenderPreference.normalizedAddress(senderAddr)
        guard !norm.isEmpty else { return }

        let seq = (senderPrefMutationSeq[norm] ?? 0) + 1
        senderPrefMutationSeq[norm] = seq

        let previous = senderPreferencesByAddress[norm]
        upsertLocalSenderPreference(nil, forNormalizedAddress: norm)

        do {
            _ = try await client.deleteSenderPreference(senderAddr: norm)
            guard senderPrefMutationSeq[norm] == seq else { return }
            applyLocalVipFlag(senderNorm: norm, isVip: false)
            showActionToast(l("toast.sender_pref_reset"))
            async let countsTask: Void = refreshCounts()
            async let subsTask: Void = loadSubscriptions()
            _ = await (countsTask, subsTask)
            if selection == .smart(.unifiedInbox) && inboxTriageFilter == .vip {
                await loadMessages()
            }
        } catch {
            guard senderPrefMutationSeq[norm] == seq else { return }
            upsertLocalSenderPreference(previous, forNormalizedAddress: norm)
            showError(error.localizedDescription)
        }
    }

    func signatureForAccount(id: String) -> String? {
        let resolvedId = id.isEmpty ? (accounts.first?.id ?? "") : id
        guard !resolvedId.isEmpty else { return nil }
        return ComposeSignatureHelper.normalize(
            accounts.first(where: { $0.id == resolvedId })?.signature
        )
    }

    var activeComposeSignature: String? {
        signatureForAccount(id: composeState.accountId)
    }

    func switchComposeAccount(to newAccountId: String) {
        let oldAccountId = composeState.accountId
        guard oldAccountId != newAccountId else { return }
        let oldSig = signatureForAccount(id: oldAccountId)
        let newSig = signatureForAccount(id: newAccountId)
        composeState.accountId = newAccountId
        composeState.body = ComposeSignatureHelper.swapSignature(
            in: composeState.body,
            from: oldSig,
            to: newSig
        )
        if polishPreviewVisible {
            polishPreservedSignatureBlock = ComposeSignatureHelper.splitBodyAndSignature(
                composeState.body,
                signature: newSig
            ).trailingSignatureBlock
        } else {
            polishPreservedSignatureBlock = ""
        }
    }

    private func isUploadReferencedInSentCache(_ uploadId: String) -> Bool {
        sentDraftCache.values.contains { draft in
            draft.attachments.contains { $0.uploadId == uploadId }
        }
    }

    func addComposeAttachments(urls: [URL]) async {
        guard !urls.isEmpty else { return }
        lastComposeError = nil
        for url in urls {
            await addComposeAttachment(url: url, preserveExistingError: lastComposeError != nil)
        }
    }

    func addComposeAttachment(url: URL, preserveExistingError: Bool = false) async {
        let didAccess = url.startAccessingSecurityScopedResource()
        defer {
            if didAccess {
                url.stopAccessingSecurityScopedResource()
            }
        }

        let filename = url.lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "attachment.bin"
            : url.lastPathComponent

        if let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey]) {
            if values.isDirectory == true {
                return
            }
            if let fileSize = values.fileSize,
               ComposeAttachmentLimits.wouldExceedLimit(
                   existingAttachments: composeState.attachments,
                   addingBytes: fileSize
               ) {
                let projected = ComposeAttachmentLimits.totalBytes(of: composeState.attachments) + max(0, fileSize)
                let errMsg = lf("compose.attach.error.too_large", ComposeAttachment.formattedByteSize(projected))
                lastComposeError = errMsg
                return
            }
        }

        let data: Data
        do {
            data = try await Task.detached(priority: .userInitiated) {
                try Data(contentsOf: url)
            }.value
        } catch {
            lastComposeError = lf("compose.attach.error.read_failed", filename, error.localizedDescription)
            return
        }

        let contentType = ComposeAttachment.inferContentType(forFilename: filename)
        await addComposeAttachmentData(
            filename: filename,
            contentType: contentType,
            data: data,
            preserveExistingError: preserveExistingError
        )
    }

    func addComposeAttachmentData(
        filename: String,
        contentType: String,
        data: Data,
        preserveExistingError: Bool = false
    ) async {
        if ComposeAttachmentLimits.wouldExceedLimit(
            existingAttachments: composeState.attachments,
            addingBytes: data.count
        ) {
            let projected = ComposeAttachmentLimits.totalBytes(of: composeState.attachments) + data.count
            lastComposeError = lf("compose.attach.error.too_large", ComposeAttachment.formattedByteSize(projected))
            return
        }

        let sessionId = composeState.sessionId
        let pending = ComposeAttachment(
            filename: filename,
            contentType: contentType,
            sizeBytes: data.count,
            isUploading: true
        )
        if !preserveExistingError {
            lastComposeError = nil
        }
        composeState.attachments.append(pending)

        do {
            let res = try await client.uploadAttachment(
                filename: pending.filename,
                contentType: pending.contentType,
                data: data
            )
            guard composeState.sessionId == sessionId else {
                Task { [client] in
                    _ = try? await client.deleteAttachment(uploadId: res.uploadId)
                }
                return
            }
            guard let idx = composeState.attachments.firstIndex(where: { $0.id == pending.id }) else {
                Task { [client] in
                    _ = try? await client.deleteAttachment(uploadId: res.uploadId)
                }
                return
            }
            composeState.attachments[idx].uploadId = res.uploadId
            composeState.attachments[idx].filename = res.filename
            composeState.attachments[idx].contentType = res.contentType
            composeState.attachments[idx].sizeBytes = res.sizeBytes
            composeState.attachments[idx].path = res.path
            composeState.attachments[idx].isUploading = false
            composeState.attachments[idx].error = nil
        } catch {
            guard composeState.sessionId == sessionId else { return }
            if let idx = composeState.attachments.firstIndex(where: { $0.id == pending.id }) {
                composeState.attachments[idx].isUploading = false
                composeState.attachments[idx].error = error.localizedDescription
            }
            lastComposeError = lf("compose.attach.error.upload_failed", pending.filename, error.localizedDescription)
        }
    }

    func removeComposeAttachment(id: UUID) async {
        guard let idx = composeState.attachments.firstIndex(where: { $0.id == id }) else {
            return
        }
        let removed = composeState.attachments.remove(at: idx)
        if !composeState.attachments.contains(where: { $0.error != nil }) {
            lastComposeError = nil
        }
        if let uploadId = removed.uploadId,
           !uploadId.isEmpty,
           !isUploadReferencedInSentCache(uploadId) {
            _ = try? await client.deleteAttachment(uploadId: uploadId)
        }
    }

    @discardableResult
    func pasteComposeAttachmentFromPasteboard(_ pasteboard: NSPasteboard = .general) async -> Bool {
        if let pngData = pasteboard.data(forType: .png), !pngData.isEmpty {
            await addComposeAttachmentData(
                filename: ComposeAttachment.clipboardImageFilename(),
                contentType: "image/png",
                data: pngData
            )
            return true
        }
        if let tiffData = pasteboard.data(forType: .tiff),
           let rep = NSBitmapImageRep(data: tiffData),
           let pngData = rep.representation(using: .png, properties: [:]),
           !pngData.isEmpty {
            await addComposeAttachmentData(
                filename: ComposeAttachment.clipboardImageFilename(),
                contentType: "image/png",
                data: pngData
            )
            return true
        }
        return false
    }

    func saveCurrentComposeDraft() async -> Bool {
        let sessionId = composeState.sessionId
        let acctId = composeState.accountId.isEmpty ? (accounts.first?.id ?? "work") : composeState.accountId
        let toList = parseAddressList(composeState.to).filter { !$0.address.isEmpty }
        let ccList = parseAddressList(composeState.cc).filter { !$0.address.isEmpty }
        let bccList = parseAddressList(composeState.bcc).filter { !$0.address.isEmpty }
        guard let res = try? await client.saveDraft(
            accountId: acctId,
            replaceUid: composeState.draftUid,
            to: toList,
            cc: ccList,
            bcc: bccList,
            subject: composeState.subject,
            textBody: composeState.body
        ) else {
            return false
        }
        guard composeState.sessionId == sessionId else { return false }
        composeState.draftUid = res.uid
        return true
    }

    func sendComposedEmail(
        sendAt: Date? = nil,
        followUpDays: Int? = nil,
        htmlBody: String? = nil
    ) async -> Bool {
        lastComposeError = nil
        if composeState.attachments.contains(where: \.isUploading) {
            let errMsg = l("compose.attach.error.uploading")
            lastComposeError = errMsg
            showError(errMsg)
            return false
        }
        if composeState.attachments.contains(where: { $0.error != nil }) {
            let errMsg = l("compose.attach.error.failed_items")
            lastComposeError = errMsg
            showError(errMsg)
            return false
        }

        let recipients = ComposeRecipientValidation.validate(
            to: composeState.to,
            cc: composeState.cc,
            bcc: composeState.bcc
        )
        if !recipients.isValid {
            let errMsg = l("compose.error.invalid_recipient")
            lastComposeError = errMsg
            showError(errMsg)
            return false
        }

        let acctId = composeState.accountId.isEmpty ? (accounts.first?.id ?? "work") : composeState.accountId
        let sendAtTs = sendAt.map { Int64($0.timeIntervalSince1970) }
        let followUpSecs = followUpDays.map { UInt64($0 * 86400) }
        let attachmentRefs = composeState.attachments.compactMap(\.outboxRef)
        var draftSnapshot = composeState
        draftSnapshot.accountId = acctId

        do {
            let item: OutboxItem
            if let htmlBody, !htmlBody.isEmpty {
                item = try await client.enqueueRichSend(
                    accountId: acctId,
                    to: recipients.to,
                    cc: recipients.cc,
                    bcc: recipients.bcc,
                    subject: composeState.subject,
                    textBody: composeState.body,
                    htmlBody: htmlBody,
                    inReplyTo: composeState.inReplyTo,
                    references: composeState.references,
                    attachments: attachmentRefs,
                    undoWindowSecs: sendAtTs == nil ? settings.defaultUndoWindowSecs : nil,
                    sendAtTs: sendAtTs,
                    followUpAfterSecs: followUpSecs
                )
            } else {
                item = try await client.enqueueSend(
                    accountId: acctId,
                    to: recipients.to,
                    cc: recipients.cc,
                    bcc: recipients.bcc,
                    subject: composeState.subject,
                    textBody: composeState.body,
                    inReplyTo: composeState.inReplyTo,
                    references: composeState.references,
                    attachments: attachmentRefs,
                    undoWindowSecs: sendAtTs == nil ? settings.defaultUndoWindowSecs : nil,
                    sendAtTs: sendAtTs,
                    followUpAfterSecs: followUpSecs
                )
            }
            handleEnqueuedOutboxItem(item, draftSnapshot: draftSnapshot)
            composeState = ComposeDraftState(accountId: acctId)
            await refreshCounts()
            return true
        } catch {
            lastComposeError = error.localizedDescription
            showError(error.localizedDescription)
            return false
        }
    }

    private func handleEnqueuedOutboxItem(_ item: OutboxItem, draftSnapshot: ComposeDraftState) {
        sentDraftCache[item.id] = draftSnapshot
        let toastId = item.id
        let toastSubject = item.subject
        switch item.status {
        case .undoWindow:
            let until = item.undoUntilTs
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: until, phase: .undoWindow)
            }
            let waitSecs = max(1, (until ?? Int64(Date().timeIntervalSince1970)) - Int64(Date().timeIntervalSince1970) + 1)
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(waitSecs) * 1_000_000_000)
                await self?.trackOutboxDeliveryAfterUndo(outboxId: toastId)
            }
        case .scheduled:
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: nil, phase: .scheduled)
            }
            scheduleUndoToastAutoDismiss(outboxId: toastId, delaySeconds: 2.0)
        case .sent, .archivedInSent:
            sentDraftCache.removeValue(forKey: toastId)
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: nil, phase: .sent)
            }
            scheduleUndoToastAutoDismiss(outboxId: toastId, delaySeconds: 1.8)
        case .failed:
            let err = item.lastError?.trimmingCharacters(in: .whitespacesAndNewlines)
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: nil, phase: .failed(err ?? ""))
            }
        case .queued, .sending:
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                activeUndoToast = UndoToast(id: toastId, subject: toastSubject, undoUntilTs: nil, phase: .sending)
            }
            Task { [weak self] in
                await self?.trackOutboxDeliveryAfterUndo(outboxId: toastId)
            }
        case .canceled:
            break
        }
        if case .smart(.scheduled) = selection, isPendingOutboxStatus(item.status) {
            Task { [weak self] in
                guard let self else { return }
                self.outboxItems = (try? await self.client.listOutbox(pendingOnly: true)) ?? self.outboxItems
            }
        }
    }

    // MARK: - Inline Quick Reply & Calendar RSVP

    @discardableResult
    func sendQuickReply(
        detail: MessageDetail,
        replyAll: Bool,
        body: String,
        templateIdToRecord: String? = nil
    ) async -> Bool {
        let acctId = detail.summary.accountId.isEmpty ? preferredAccountId : detail.summary.accountId
        let selfEmail = accounts.first(where: { $0.id == acctId })?.email.address
        let plan = QuickReplyHelper.buildPlan(
            detail: detail,
            selfEmail: selfEmail,
            replyAll: replyAll,
            body: body
        )
        guard QuickReplyHelper.canSend(body: plan.body, to: plan.to) else {
            showError(l("compose.error.invalid_recipient"))
            return false
        }

        let draftSnapshot = ComposeDraftState(
            accountId: acctId,
            to: plan.to.map(\.address).joined(separator: ", "),
            cc: plan.cc.map(\.address).joined(separator: ", "),
            bcc: "",
            subject: plan.subject,
            body: plan.body,
            inReplyTo: plan.inReplyTo,
            references: plan.references
        )

        do {
            let item = try await client.enqueueSend(
                accountId: acctId,
                to: plan.to,
                cc: plan.cc,
                bcc: [],
                subject: plan.subject,
                textBody: plan.body,
                inReplyTo: plan.inReplyTo,
                references: plan.references,
                attachments: [],
                undoWindowSecs: settings.defaultUndoWindowSecs,
                sendAtTs: nil,
                followUpAfterSecs: nil
            )
            handleEnqueuedOutboxItem(item, draftSnapshot: draftSnapshot)
            if let templateId = templateIdToRecord, !templateId.isEmpty {
                recordReplyTemplateUsageInBackground(templateId)
            }
            quickReplyDrafts.removeValue(forKey: detail.summary.id)
            await refreshCounts()
            return true
        } catch {
            showError(error.localizedDescription)
            return false
        }
    }

    func expandQuickReplyToCompose(detail: MessageDetail, replyAll: Bool, body: String) {
        cancelActiveDraftStream()
        draftStreamError = nil
        lastDraftStreamRequest = nil
        let acctId = detail.summary.accountId.isEmpty ? preferredAccountId : detail.summary.accountId
        let selfEmail = accounts.first(where: { $0.id == acctId })?.email.address
        let plan = QuickReplyHelper.buildPlan(
            detail: detail,
            selfEmail: selfEmail,
            replyAll: replyAll,
            body: body
        )
        let formattedDate = detail.summary.date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: effectiveLocale)
        )
        let quoteHeader = lf("compose.reply_quote_header", formattedDate, detail.summary.from.displayLabel)
        let detectedLanguage = detectComposeTargetLanguage(
            from: detail.summary.subject + "\n" + detail.textBody
        )
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: "\n\n\(quoteHeader)\n\(detail.textBody)",
            signature: signatureForAccount(id: acctId)
        )
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalBody = trimmed.isEmpty ? bodyWithSignature : (body + bodyWithSignature)
        composeState = ComposeDraftState(
            accountId: acctId,
            to: plan.to.map(\.address).joined(separator: ", "),
            cc: plan.cc.map(\.address).joined(separator: ", "),
            bcc: "",
            subject: plan.subject,
            body: finalBody,
            inReplyTo: plan.inReplyTo,
            references: plan.references,
            attachments: [],
            suggestedTranslateLanguage: detectedLanguage
        )
        lastComposeError = nil
        quickReplyDrafts.removeValue(forKey: detail.summary.id)
        onRestoreComposeWindow?()
    }

    func prepareCalendarRsvpReply(
        detail: MessageDetail,
        invite: CalendarInvite,
        status: CalendarRsvpStatus
    ) {
        prepareReply(detail: detail, replyAll: false)
        if let safeOrganizer = CalendarInviteHelper.singleSafeEmail(invite.organizerEmail) {
            composeState.to = safeOrganizer
        } else {
            composeState.to = detail.summary.from.address
        }
        composeState.subject = CalendarInviteHelper.rsvpReplySubject(
            for: invite,
            status: status,
            localeCode: effectiveLocaleCode
        )
        let acctId = detail.summary.accountId.isEmpty ? preferredAccountId : detail.summary.accountId
        let account = accounts.first(where: { $0.id == acctId })
        let senderName = account?.email.name ?? account?.displayName
        let attendeeEmail = account?.email.address ?? ""
        let rsvpBody = CalendarInviteHelper.rsvpReplyBody(
            for: invite,
            status: status,
            senderName: senderName,
            localeCode: effectiveLocaleCode
        )
        composeState.body = rsvpBody + composeState.body

        let icsPayload = CalendarInviteHelper.buildClientRsvpICS(
            invite: invite,
            attendeeEmail: attendeeEmail,
            attendeeName: senderName,
            status: status
        )
        if let icsData = icsPayload.data(using: .utf8), !icsData.isEmpty {
            let targetSessionId = composeState.sessionId
            let tempDir = FileManager.default.temporaryDirectory
                .appendingPathComponent("plume-rsvp-\(targetSessionId.uuidString)", isDirectory: true)
            let icsURL = tempDir.appendingPathComponent("reply.ics")
            try? FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
            try? icsData.write(to: icsURL, options: .atomic)
            Task { [weak self] in
                guard let self, self.composeState.sessionId == targetSessionId else { return }
                await self.addComposeAttachmentData(
                    filename: "reply.ics",
                    contentType: "text/calendar",
                    data: icsData,
                    preserveExistingError: false
                )
            }
        }
        onRestoreComposeWindow?()
    }

    private func isPendingOutboxStatus(_ status: OutboxStatus) -> Bool {
        switch status {
        case .undoWindow, .scheduled, .queued, .sending:
            return true
        case .sent, .archivedInSent, .canceled, .failed:
            return false
        }
    }

    func dismissUndoToast() {
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
            activeUndoToast = nil
        }
    }

    private func scheduleUndoToastAutoDismiss(outboxId: String, delaySeconds: Double) {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delaySeconds * 1_000_000_000))
            guard let self, self.activeUndoToast?.id == outboxId else { return }
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: self.shouldReduceMotion) {
                self.activeUndoToast = nil
            }
        }
    }

    private func trackOutboxDeliveryAfterUndo(outboxId: String) async {
        guard activeUndoToast?.id == outboxId else { return }
        if activeUndoToast?.phase == .undoWindow {
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                activeUndoToast?.phase = .sending
            }
        }

        // Poll outbox briefly until the daemon finishes SMTP delivery (up to ~12s).
        for _ in 0..<20 {
            guard activeUndoToast?.id == outboxId else { return }
            if let items = try? await client.listOutbox(pendingOnly: false) {
                if case .smart(.scheduled) = selection {
                    outboxItems = items.filter { isPendingOutboxStatus($0.status) }
                } else {
                    outboxItems = items
                }
                if let sel = selectedOutboxId, !outboxItems.contains(where: { $0.id == sel }) {
                    selectedOutboxId = outboxItems.first?.id
                }
                if let current = items.first(where: { $0.id == outboxId }) {
                    switch current.status {
                    case .sent, .archivedInSent:
                        sentDraftCache.removeValue(forKey: outboxId)
                        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                            activeUndoToast?.phase = .sent
                        }
                        await refreshCounts()
                        scheduleUndoToastAutoDismiss(outboxId: outboxId, delaySeconds: 1.8)
                        return
                    case .failed:
                        let err = current.lastError?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                            activeUndoToast?.phase = .failed(err)
                        }
                        await refreshCounts()
                        return
                    case .canceled:
                        dismissUndoToast()
                        return
                    case .undoWindow, .queued, .sending, .scheduled:
                        break
                    }
                }
            }
            try? await Task.sleep(nanoseconds: 600_000_000)
        }

        // Still queued/sending after polling window: dismiss quietly without falsely claiming "Sent".
        if activeUndoToast?.id == outboxId {
            dismissUndoToast()
        }
    }

    func undoSend(outboxId: String) async {
        guard !cancelingOutboxIds.contains(outboxId) else { return }
        cancelingOutboxIds.insert(outboxId)
        defer { cancelingOutboxIds.remove(outboxId) }

        do {
            _ = try await client.cancelSend(outboxId: outboxId)
            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: shouldReduceMotion) {
                if activeUndoToast?.id == outboxId {
                    activeUndoToast = nil
                }
            }
            let pendingOnly = (selection == .smart(.scheduled))
            outboxItems = (try? await client.listOutbox(pendingOnly: pendingOnly)) ?? outboxItems.filter { $0.id != outboxId }
            if let sel = selectedOutboxId, !outboxItems.contains(where: { $0.id == sel }) {
                selectedOutboxId = outboxItems.first?.id
            }
            if var cached = sentDraftCache.removeValue(forKey: outboxId) {
                cached.sessionId = UUID()
                composeState = cached
                lastComposeError = nil
                onRestoreComposeWindow?()
            }
            showActionToast(l("toast.send_canceled"))
            await refreshCounts()
        } catch {
            showError(error.localizedDescription)
        }
    }

    func prepareNewCompose() {
        cancelActiveDraftStream()
        let acctId = preferredAccountId
        let initialBody = ComposeSignatureHelper.applyInitialSignature(
            body: "",
            signature: signatureForAccount(id: acctId)
        )
        composeState = ComposeDraftState(
            accountId: acctId,
            bcc: "",
            body: initialBody,
            attachments: []
        )
        lastStreamedDraftBody = ""
        draftStreamError = nil
        lastDraftStreamRequest = nil
        lastComposeError = nil
    }

    func prepareReply(detail: MessageDetail, replyAll: Bool) {
        cancelActiveDraftStream()
        draftStreamError = nil
        lastDraftStreamRequest = nil
        var toList = [detail.summary.from.address]
        if replyAll {
            toList.append(contentsOf: detail.summary.to.map(\.address))
        }
        let subj = detail.summary.subject.lowercased().hasPrefix("re:")
            ? detail.summary.subject
            : "Re: \(detail.summary.subject)"
        let formattedDate = detail.summary.date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: effectiveLocale)
        )
        let quoteHeader = lf("compose.reply_quote_header", formattedDate, detail.summary.from.displayLabel)
        let detectedLanguage = detectComposeTargetLanguage(
            from: detail.summary.subject + "\n" + detail.textBody
        )
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: "\n\n\(quoteHeader)\n\(detail.textBody)",
            signature: signatureForAccount(id: detail.summary.accountId)
        )
        composeState = ComposeDraftState(
            accountId: detail.summary.accountId,
            to: Array(Set(toList)).joined(separator: ", "),
            cc: replyAll ? detail.cc.map(\.address).joined(separator: ", ") : "",
            bcc: "",
            subject: subj,
            body: bodyWithSignature,
            inReplyTo: detail.summary.messageIdHeader,
            attachments: [],
            suggestedTranslateLanguage: detectedLanguage
        )
        lastComposeError = nil
    }

    func prepareForward(detail: MessageDetail) {
        cancelActiveDraftStream()
        draftStreamError = nil
        lastDraftStreamRequest = nil
        let lowerSubj = detail.summary.subject.lowercased()
        let subj = (lowerSubj.hasPrefix("fwd:") || lowerSubj.hasPrefix("fw:"))
            ? detail.summary.subject
            : "Fwd: \(detail.summary.subject)"
        let formattedDate = detail.summary.date.formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: effectiveLocale)
        )
        let forwardHeader = lf(
            "compose.forward_header",
            detail.summary.from.displayLabel,
            formattedDate,
            detail.summary.subject
        )
        let detectedLanguage = detectComposeTargetLanguage(
            from: detail.summary.subject + "\n" + detail.textBody
        )
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: "\n\n\(forwardHeader)\n\(detail.textBody)",
            signature: signatureForAccount(id: detail.summary.accountId)
        )
        composeState = ComposeDraftState(
            accountId: detail.summary.accountId,
            to: "",
            cc: "",
            bcc: "",
            subject: subj,
            body: bodyWithSignature,
            inReplyTo: nil,
            draftUid: nil,
            attachments: [],
            suggestedTranslateLanguage: detectedLanguage
        )
        lastComposeError = nil
    }

    func prepareEditDraft(detail: MessageDetail) {
        cancelActiveDraftStream()
        draftStreamError = nil
        lastDraftStreamRequest = nil
        let detectedLanguage = detectComposeTargetLanguage(
            from: detail.summary.subject + "\n" + detail.textBody
        )
        composeState = ComposeDraftState(
            accountId: detail.summary.accountId,
            to: detail.summary.to.map(\.address).joined(separator: ", "),
            cc: detail.cc.map(\.address).joined(separator: ", "),
            bcc: "",
            subject: detail.summary.subject,
            body: detail.textBody,
            inReplyTo: nil,
            draftUid: detail.summary.uid,
            remoteDraftUpdatedAtTs: detail.summary.dateTs,
            attachments: [],
            suggestedTranslateLanguage: detectedLanguage
        )
        lastComposeError = nil
    }

    func downloadAndPreviewAttachment(messageId: String, partId: String) async {
        let key = "\(messageId):\(partId)"
        guard !downloadingAttachmentKeys.contains(key) else { return }
        downloadingAttachmentKeys.insert(key)
        defer { downloadingAttachmentKeys.remove(key) }

        do {
            let res = try await client.downloadAttachment(messageId: messageId, partId: partId)
            guard let data = Data(base64Encoded: res.dataBase64, options: .ignoreUnknownCharacters) else {
                showError(lf("error.invalid_response", "Invalid attachment encoding"))
                return
            }
            let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("plume-preview", isDirectory: true)
            try FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            let rawName = (res.filename as NSString).lastPathComponent
            let safeName = (rawName.isEmpty || rawName == "." || rawName == "..")
                ? "attachment-\(partId)"
                : rawName
            let fileURL = tmpDir.appendingPathComponent(safeName)
            try data.write(to: fileURL)
            NSWorkspace.shared.open(fileURL)
        } catch {
            showError(error.localizedDescription)
        }
    }

    // MARK: - Translation (System Offline + AI)

    var defaultTranslationTarget: TranslationTargetLanguage {
        effectiveLocaleCode == "zh-Hans" ? .zhHans : .en
    }

    func setPreferredTranslationEngine(_ engine: TranslationEngine) {
        preferredTranslationEngine = engine
        UserDefaults.standard.set(engine.rawValue, forKey: "plume.translationEngine")
    }

    func setAutoTranslateForeignEmails(_ enabled: Bool) {
        autoTranslateForeignEmails = enabled
        UserDefaults.standard.set(enabled, forKey: "plume.autoTranslateForeignEmails")
    }

    func setComposeTranslateLocalOnly(_ enabled: Bool) {
        composeTranslateLocalOnly = enabled
        UserDefaults.standard.set(enabled, forKey: "plume.composeTranslateLocalOnly")
    }

    func setComposeCloudTranslateConfirmed(_ confirmed: Bool) {
        composeCloudTranslateConfirmed = confirmed
        UserDefaults.standard.set(confirmed, forKey: "plume.composeCloudTranslateConfirmed")
    }

    func requestTranslation(
        for detail: MessageDetail,
        target: TranslationTargetLanguage? = nil,
        engine: TranslationEngine? = nil
    ) async {
        let paragraphs = EmailTranslationHelper.extractParagraphs(
            textBody: detail.textBody,
            fallbackHTML: detail.sanitizedHtml ?? detail.htmlBody
        )
        let resolvedEngine = engine ?? preferredTranslationEngine
        let htmlDocument: PreparedHtmlTranslation?
        if let sanitized = detail.sanitizedHtml,
           !sanitized.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let prepared = EmailHtmlTranslator.prepare(html: sanitized)
            htmlDocument = prepared.hasTranslatableContent ? prepared : nil
        } else {
            htmlDocument = nil
        }

        let detectionSample: String
        if let htmlDocument, !htmlDocument.uniqueTexts.isEmpty {
            detectionSample = detail.summary.subject + "\n" + htmlDocument.uniqueTexts.prefix(12).joined(separator: "\n")
        } else if !paragraphs.isEmpty {
            detectionSample = detail.summary.subject + "\n" + paragraphs.prefix(8).joined(separator: "\n")
        } else {
            detectionSample = detail.summary.subject + "\n" + detail.textBody
        }

        let detectedSourceId = EmailTranslationHelper.detectSourceLanguageIdentifier(for: detectionSample)
        let resolvedTarget = target ?? EmailTranslationHelper.smartTargetLanguage(
            for: detectionSample,
            preferredDefault: defaultTranslationTarget
        )
        let explicitSourceId: String? = {
            guard let src = detectedSourceId else { return nil }
            // Avoid passing source == target into Apple's TranslationSession
            if src == resolvedTarget.rawValue { return nil }
            if src.hasPrefix("zh-") && resolvedTarget.rawValue.hasPrefix("zh-") { return nil }
            return src
        }()

        if manuallyDismissedTranslationMessageId == detail.summary.id {
            manuallyDismissedTranslationMessageId = nil
        }
        showTranslationBar = true
        if translationDisplayMode == .original {
            translationDisplayMode = .translated
        }
        activeTranslationTarget = resolvedTarget
        activeTranslationEngine = resolvedEngine
        translationError = nil

        let cacheKey = "\(detail.summary.id)|\(resolvedEngine.rawValue)|\(resolvedTarget.rawValue)"
        if let cached = translationCache.value(forKey: cacheKey) {
            activeTranslation = cached
            translationLoading = false
            return
        }

        // Check persistent SQLite translation cache before invoking Apple Translation or AI API
        if let persistedJson = try? await client.getTranslationCache(key: cacheKey),
           let data = persistedJson.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(EmailTranslationResult.self, from: data) {
            guard selectedMessageId == detail.summary.id else { return }
            translationCache[cacheKey] = decoded
            activeTranslation = decoded
            translationLoading = false
            return
        }

        let subjectTrimmed = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if paragraphs.isEmpty && htmlDocument == nil && subjectTrimmed.isEmpty {
            translationLoading = false
            translationError = l("translation.empty_content")
            return
        }

        if resolvedEngine == .system {
            translationLoading = true
            pendingSystemTranslation = PendingSystemTranslation(
                messageId: detail.summary.id,
                subject: detail.summary.subject,
                paragraphs: paragraphs,
                htmlDocument: htmlDocument,
                sourceLanguageIdentifier: explicitSourceId,
                target: resolvedTarget
            )
            systemTranslationRequestNonce += 1
        } else {
            translationLoading = true
            pendingSystemTranslation = nil
            do {
                if let htmlDocument {
                    let chunks = EmailHtmlTranslator.encodeAiSegmentChunks(uniqueTexts: htmlDocument.uniqueTexts)
                    var translatedSubject = detail.summary.subject
                    var translatedHtmlMap: [Int: String] = [:]

                    for (chunkIdx, chunk) in chunks.enumerated() {
                        let res = try await client.aiTranslateText(
                            subject: chunkIdx == 0 ? detail.summary.subject : "",
                            body: chunk.payload,
                            targetLanguage: resolvedTarget.aiLanguageCode
                        )
                        guard selectedMessageId == detail.summary.id else { return }
                        if chunkIdx == 0 {
                            let s = res.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                            if !s.isEmpty {
                                translatedSubject = s
                            }
                        }
                        let decoded = EmailHtmlTranslator.decodeAiSegmentPayload(
                            res.translatedBody,
                            allowedIndices: Set(chunk.indices)
                        )
                        for (idx, text) in decoded {
                            translatedHtmlMap[idx] = text
                        }
                    }

                    if !translatedHtmlMap.isEmpty {
                        let translatedHtml = htmlDocument.renderTranslatedHtml(translations: translatedHtmlMap)
                        let bilingualHtml = htmlDocument.renderBilingualHtml(translations: translatedHtmlMap)
                        let result = EmailTranslationResult(
                            messageId: detail.summary.id,
                            engine: .ai,
                            sourceLanguageCode: detectedSourceId,
                            targetLanguage: resolvedTarget,
                            translatedSubject: translatedSubject,
                            paragraphs: [],
                            translatedHtml: translatedHtml,
                            bilingualHtml: bilingualHtml
                        )
                        translationCache[cacheKey] = result
                        persistTranslationCache(key: cacheKey, result: result)
                        activeTranslation = result
                        translationLoading = false
                        return
                    }
                }

                // Plain-text email or fallback when segment markers weren't returned
                let res = try await client.aiTranslate(
                    messageId: detail.summary.id,
                    targetLanguage: resolvedTarget.aiLanguageCode
                )
                guard selectedMessageId == detail.summary.id else { return }
                let paired = EmailTranslationHelper.pairParagraphs(
                    originals: paragraphs,
                    translatedBody: res.translatedBody
                )
                let result = EmailTranslationResult(
                    messageId: detail.summary.id,
                    engine: .ai,
                    sourceLanguageCode: detectedSourceId,
                    targetLanguage: resolvedTarget,
                    translatedSubject: res.translatedSubject,
                    paragraphs: paired
                )
                translationCache[cacheKey] = result
                persistTranslationCache(key: cacheKey, result: result)
                activeTranslation = result
                translationLoading = false
            } catch {
                guard selectedMessageId == detail.summary.id else { return }
                translationLoading = false
                translationError = error.localizedDescription
            }
        }
    }

    func completeSystemTranslation(_ result: EmailTranslationResult) {
        let cacheKey = "\(result.messageId)|\(result.engine.rawValue)|\(result.targetLanguage.rawValue)"
        translationCache[cacheKey] = result
        persistTranslationCache(key: cacheKey, result: result)
        guard selectedMessageId == result.messageId else { return }
        activeTranslation = result
        translationLoading = false
        translationError = nil
        pendingSystemTranslation = nil
    }

    private func persistTranslationCache(key: String, result: EmailTranslationResult) {
        guard let data = try? JSONEncoder().encode(result),
              let json = String(data: data, encoding: .utf8) else {
            return
        }
        Task { [client] in
            try? await client.setTranslationCache(key: key, contentJson: json)
        }
    }

    func failSystemTranslation(messageId: String, message: String) {
        guard selectedMessageId == messageId else { return }
        translationLoading = false
        translationError = message
        pendingSystemTranslation = nil
    }

    func dismissTranslation() {
        manuallyDismissedTranslationMessageId = selectedMessageId
        showTranslationBar = false
        translationDisplayMode = .original
        translationLoading = false
        translationError = nil
        pendingSystemTranslation = nil
    }

    // MARK: - AI Actions

    func setAiOutputLanguage(_ lang: AiOutputLanguage) async {
        settings.ai.outputLanguage = lang.rawValue
        do {
            settings = try await client.updateSettings(settings)
        } catch {
            showError(error.localizedDescription)
        }
    }

    func cancelActiveSummaryStream() {
        guard let streamId = activeSummaryStreamId else { return }
        activeSummaryStreamId = nil
        aiLoading = false
        Task { [client] in
            _ = try? await client.aiCancelStream(streamId: streamId)
        }
    }

    func cancelActiveDraftStream() {
        guard let streamId = activeDraftStreamId else { return }
        activeDraftStreamId = nil
        Task { [client] in
            _ = try? await client.aiCancelStream(streamId: streamId)
        }
    }

    func cancelComposePolishStream() {
        guard let streamId = activePolishStreamId else { return }
        activePolishStreamId = nil
        Task { [client] in
            _ = try? await client.aiCancelStream(streamId: streamId)
        }
    }

    func clearComposePolishState() {
        cancelComposePolishStream()
        polishStreamRawText = ""
        polishPreviewSubject = nil
        polishPreviewBody = ""
        polishPreservedSignatureBlock = ""
        polishPreviewVisible = false
        polishStreamError = nil
    }

    func startComposePolish(style: ComposePolishStyle, includeSubject: Bool) async {
        cancelComposePolishStream()
        let subject = composeState.subject
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            composeState.body,
            signature: activeComposeSignature
        )
        let editableBody = split.editableBody
        let shouldPolishSubject = includeSubject && !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasBody = !editableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasBody || shouldPolishSubject else {
            polishPreviewVisible = true
            polishPreviewSubject = nil
            polishPreviewBody = ""
            polishPreservedSignatureBlock = ""
            polishStreamError = l("compose.polish.error.empty")
            return
        }

        let streamId = UUID().uuidString
        activePolishStreamId = streamId
        polishStreamRawText = ""
        polishStreamStyle = style
        polishStreamIncludeSubject = shouldPolishSubject
        polishStreamIsLocalAI = settings.ai.isLocalEndpoint
        polishStreamEndpointHost = settings.ai.endpointDisplayHost
        polishPreviewSubject = nil
        polishPreviewBody = ""
        polishPreservedSignatureBlock = split.trailingSignatureBlock
        polishPreviewVisible = true
        polishStreamError = nil

        do {
            let res = try await client.aiPolishTextStream(
                subject: shouldPolishSubject ? subject : "",
                body: editableBody,
                style: style,
                includeSubject: shouldPolishSubject,
                streamId: streamId
            )
            guard activePolishStreamId == streamId else { return }
            if res.streamId != streamId {
                activePolishStreamId = res.streamId
            }
        } catch {
            guard activePolishStreamId == streamId else { return }
            activePolishStreamId = nil
            polishStreamError = error.localizedDescription
        }
    }

    func applyComposePolishPreview() {
        if let polishedSubj = polishPreviewSubject,
           !polishedSubj.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            composeState.subject = polishedSubj
        }
        if !polishPreviewBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            composeState.body = ComposeSignatureHelper.applyPolishedBody(
                polishPreviewBody,
                toCurrentBody: composeState.body,
                activeSignature: activeComposeSignature
            )
        }
        clearComposePolishState()
    }

    func notifyUserEditedDraftBody() {
        guard activeDraftStreamId != nil else { return }
        draftStreamYieldedToUser = true
        cancelActiveDraftStream()
    }

    func runAiSummarize(expectedMessageId: String? = nil) async {
        guard let mid = expectedMessageId ?? selectedMessageId else { return }
        cancelActiveSummaryStream()
        let streamId = UUID().uuidString
        activeSummaryStreamId = streamId
        streamingSummaryRawText = ""
        aiSummary = nil
        aiError = nil
        aiLoading = true
        do {
            let res = try await client.aiSummarizeStream(
                messageId: mid,
                outputLanguage: settings.ai.outputLanguage,
                streamId: streamId
            )
            guard activeSummaryStreamId == streamId, selectedMessageId == mid else { return }
            if let cached = res.cached {
                activeSummaryStreamId = nil
                aiSummary = cached
                aiLoading = false
            } else if res.streamId != streamId {
                activeSummaryStreamId = res.streamId
            }
        } catch {
            guard activeSummaryStreamId == streamId, selectedMessageId == mid else { return }
            activeSummaryStreamId = nil
            aiError = error.localizedDescription
            aiLoading = false
        }
    }

    func startAiDraftReplyStream(detail: MessageDetail, instruction: String? = nil) async {
        cancelActiveDraftStream()
        let trimmed = instruction?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedInstruction = (trimmed?.isEmpty == false) ? trimmed : nil
        let replySubject = detail.summary.subject.lowercased().hasPrefix("re:")
            ? detail.summary.subject
            : "Re: \(detail.summary.subject)"
        let detectedLanguage = detectComposeTargetLanguage(
            from: detail.summary.subject + "\n" + detail.textBody
        )
        let streamId = UUID().uuidString
        activeDraftStreamId = streamId
        draftStreamYieldedToUser = false
        lastStreamedDraftBody = ""
        draftStreamError = nil
        lastDraftStreamRequest = (detail: detail, instruction: normalizedInstruction)
        aiError = nil
        lastComposeError = nil

        composeState = ComposeDraftState(
            accountId: detail.summary.accountId,
            to: detail.summary.from.address,
            subject: replySubject,
            body: "",
            inReplyTo: detail.summary.messageIdHeader,
            suggestedTranslateLanguage: detectedLanguage
        )
        onRestoreComposeWindow?()

        do {
            let res = try await client.aiDraftReplyStream(
                messageId: detail.summary.id,
                instruction: normalizedInstruction,
                outputLanguage: settings.ai.outputLanguage,
                streamId: streamId
            )
            guard activeDraftStreamId == streamId else { return }
            if res.streamId != streamId {
                activeDraftStreamId = res.streamId
            }
            if !res.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
               composeState.subject == replySubject {
                composeState.subject = res.subject
            }
        } catch {
            guard activeDraftStreamId == streamId else { return }
            activeDraftStreamId = nil
            draftStreamError = error.localizedDescription
            aiError = error.localizedDescription
            showError(error.localizedDescription)
        }
    }

    func retryLastDraftReplyStream() async {
        guard let req = lastDraftStreamRequest else { return }
        await startAiDraftReplyStream(detail: req.detail, instruction: req.instruction)
    }

    func runAiTodos() async {
        guard let mid = selectedMessageId else { return }
        aiLoading = true
        aiError = nil
        do {
            let res = try await client.aiExtractTodos(
                messageId: mid,
                outputLanguage: settings.ai.outputLanguage
            )
            guard selectedMessageId == mid else { return }
            aiTodos = res
            aiLoading = false
        } catch {
            guard selectedMessageId == mid else { return }
            aiError = error.localizedDescription
            aiLoading = false
        }
    }

    func runAiDraftReply(instruction: String? = nil) async -> AiDraftReplyResult? {
        guard let mid = selectedMessageId else { return nil }
        aiLoading = true
        aiError = nil
        defer { aiLoading = false }
        let trimmed = instruction?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedInstruction = (trimmed?.isEmpty == false) ? trimmed : nil
        do {
            return try await client.aiDraftReply(
                messageId: mid,
                instruction: normalizedInstruction,
                outputLanguage: settings.ai.outputLanguage
            )
        } catch {
            aiError = error.localizedDescription
            return nil
        }
    }

    // MARK: - Reading Shortcuts (Translation & AI)

    func handleTranslateCycleShortcut() {
        guard let detail = selectedDetail else { return }
        if !showTranslationBar {
            Task { await requestTranslation(for: detail) }
            return
        }
        if activeTranslation?.messageId == detail.summary.id {
            PlumeMotion.perform(PlumeMotion.keyboard) {
                translationDisplayMode = translationDisplayMode.nextCycledMode
            }
        } else if !translationLoading {
            Task { await requestTranslation(for: detail) }
        }
    }

    func triggerAiSummarizeShortcut() {
        guard selectedDetail != nil, !aiLoading else { return }
        PlumeMotion.perform(PlumeMotion.keyboard) {
            showAiPanel = true
        }
        Task { await runAiSummarize() }
    }

    func triggerAiTodosShortcut() {
        guard selectedDetail != nil, !aiLoading else { return }
        PlumeMotion.perform(PlumeMotion.keyboard) {
            showAiPanel = true
        }
        Task { await runAiTodos() }
    }

    func triggerAiDraftReplyShortcut(instruction: String? = nil) {
        guard let detail = selectedDetail else { return }
        Task {
            await startAiDraftReplyStream(detail: detail, instruction: instruction)
        }
    }

    @discardableResult
    func handleEscapeShortcut() -> Bool {
        if showShortcutsSheet {
            PlumeMotion.perform(PlumeMotion.keyboard) {
                showShortcutsSheet = false
            }
            return true
        }
        if isStreamingSummary {
            cancelActiveSummaryStream()
            return true
        }
        if showAiPanel {
            PlumeMotion.perform(PlumeMotion.keyboard) {
                showAiPanel = false
            }
            return true
        }
        if showTranslationBar {
            PlumeMotion.perform(PlumeMotion.keyboard) {
                dismissTranslation()
            }
            return true
        }
        return false
    }

    // MARK: - Temp Mail

    @discardableResult
    func createTempAlias(note: String, ttlMinutes: Int) async -> Bool {
        await createTempAlias(note: note, ttlSecs: UInt64(max(1, ttlMinutes)) * 60)
    }

    @discardableResult
    func createTempAlias(note: String, ttlSecs: UInt64) async -> Bool {
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            let alias = try await client.createTempAlias(
                note: trimmedNote.isEmpty ? nil : trimmedNote,
                ttlSecs: ttlSecs
            )
            tempAliases.insert(alias, at: 0)
            selectedTempAliasId = alias.id
            tempMessages = []
            copyTempAlias(alias.address)
            await refreshCounts()
            return true
        } catch {
            showError(error.localizedDescription)
            return false
        }
    }

    func selectTempAlias(_ aliasId: String) async {
        selectedTempAliasId = aliasId
        do {
            tempMessages = try await client.listTempMessages(aliasId: aliasId)
        } catch {
            showError(error.localizedDescription)
        }
    }

    func deleteTempAlias(_ aliasId: String) async {
        do {
            try await client.deleteTempAlias(id: aliasId)
            tempAliases.removeAll { $0.id == aliasId }
            if selectedTempAliasId == aliasId {
                selectedTempAliasId = tempAliases.first?.id
                if let next = selectedTempAliasId {
                    tempMessages = (try? await client.listTempMessages(aliasId: next)) ?? []
                } else {
                    tempMessages = []
                }
            }
            showActionToast(l("toast.alias_deleted"))
            await refreshCounts()
        } catch {
            showError(error.localizedDescription)
        }
    }

    func selectNextMessage(delta: Int) {
        guard let nextId = MessageDateGroup.steppedMessageId(
            in: messages,
            currentId: selectedMessageId,
            delta: delta
        ) else { return }
        // Strictly 0ms keyboard selection (PlumeMotion.keyboard == nil)
        PlumeMotion.perform(PlumeMotion.keyboard) {
            selectSingleMessage(nextId)
        }
    }

    private func replaceMessage(_ updated: MessageSummary) {
        if let idx = messages.firstIndex(where: { $0.id == updated.id }) {
            messages[idx] = updated
        }
        if let tIdx = threadMessages.firstIndex(where: { $0.id == updated.id }) {
            threadMessages[tIdx] = updated
        }
        if selectedDetail?.summary.id == updated.id {
            selectedDetail?.summary = updated
        }
    }

    private func refreshCounts() async {
        async let statusTask = client.status()
        async let accountsTask = client.listAccounts()
        async let foldersTask = client.listFolders()
        async let labelsTask = client.listLabels()
        async let recentUnreadTask = client.listMessages(smartFolder: .unifiedInbox, unreadOnly: true, limit: 5)

        if let st = try? await statusTask {
            totalUnread = st.totalUnread
            smartCounts = st.smartCounts
            updateDockBadge(st.totalUnread)
        }
        if let updatedAccounts = try? await accountsTask {
            accounts = updatedAccounts
        }
        if let updatedFolders = try? await foldersTask {
            folders = updatedFolders
        }
        if let updatedLabels = try? await labelsTask {
            labels = updatedLabels
        }
        if let updatedRecent = try? await recentUnreadTask {
            recentUnreadMessages = updatedRecent
        }
    }

    private func updateDockBadge(_ unread: UInt64) {
        NSApplication.shared.dockTile.badgeLabel = unread > 0 ? "\(unread)" : nil
    }

    private func startEventLoop() {
        eventTask?.cancel()
        let apiClient = self.client
        eventTask = Task { [weak self] in
            let stream = await apiClient.subscribeEvents()
            for await event in stream {
                guard let self, !Task.isCancelled else { break }
                self.handleEvent(event)
            }
        }
    }

    func handleEvent(_ event: DaemonEvent) {
        switch event {
        case .countsUpdated(let unread, let counts):
            totalUnread = unread
            smartCounts = counts
            updateDockBadge(unread)
        case .verificationCodeDetected(let record):
            otpRecords.removeAll { $0.messageId == record.messageId }
            otpRecords.insert(record, at: 0)
            if let idx = messages.firstIndex(where: { $0.id == record.messageId }) {
                messages[idx].otpCode = record.code
                if let svc = record.service, !svc.isEmpty {
                    messages[idx].otpService = svc
                }
                let src = messages[idx].categorySource
                if src == nil || src == "" || src == "rule" {
                    messages[idx].category = .primary
                }
            }
            if selectedDetail?.summary.id == record.messageId {
                selectedDetail?.summary.otpCode = record.code
                if let svc = record.service, !svc.isEmpty {
                    selectedDetail?.summary.otpService = svc
                }
                let src = selectedDetail?.summary.categorySource
                if src == nil || src == "" || src == "rule" {
                    selectedDetail?.summary.category = .primary
                }
            }
            if settings.autoCopyOtp {
                copyOtp(record.code)
            }
            if settings.notificationsEnabled {
                NotificationService.shared.notifyOtp(
                    code: record.code,
                    service: record.service,
                    subject: record.subject,
                    localeCode: effectiveLocaleCode
                )
            }
        case .newMessage(let msg):
            if settings.notificationsEnabled && msg.otpCode == nil {
                NotificationService.shared.notifyNewMail(
                    messageId: msg.id,
                    from: msg.from.displayLabel,
                    subject: msg.subject,
                    snippet: msg.snippet
                )
            }
            Task {
                await refreshCounts()
                await loadMessages()
            }
        case .outboxUpdated(let item):
            if case .smart(.scheduled) = selection, !isPendingOutboxStatus(item.status) {
                outboxItems.removeAll { $0.id == item.id }
                if selectedOutboxId == item.id {
                    selectedOutboxId = outboxItems.first?.id
                }
            } else if let idx = outboxItems.firstIndex(where: { $0.id == item.id }) {
                outboxItems[idx] = item
            } else {
                outboxItems.insert(item, at: 0)
            }
        case .offlineQueueUpdated(let snapshot):
            offlineQueueGeneration += 1
            offlineQueue = snapshot
        case .tempMailReceived(let aliasId, let msg):
            if selectedTempAliasId == aliasId {
                tempMessages.insert(msg, at: 0)
            }
            if let code = msg.otpCode, settings.autoCopyOtp {
                copyOtp(code)
            }
        case .accountStateChanged(let accountId, let state, let error):
            if let idx = accounts.firstIndex(where: { $0.id == accountId }) {
                accounts[idx].state = state
                accounts[idx].lastError = error
            }
            if state == .syncing {
                syncDismissTask?.cancel()
                syncDismissTask = nil
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
                    syncingAccountIds.insert(accountId)
                    if !isBatchSyncingAll, syncActivity == nil || syncActivity?.phase != .syncing {
                        syncActivity = SyncActivityState(
                            phase: .syncing,
                            accountId: accountId,
                            accountLabel: accounts.first(where: { $0.id == accountId })?.displayName,
                            currentFolderLabel: nil,
                            completedSteps: 0,
                            totalSteps: 0,
                            progressFraction: 0,
                            newMessagesCount: 0
                        )
                    }
                }
            } else if state == .connected || state == .error {
                if !isBatchSyncingAll || !batchTargetAccountIds.contains(accountId) {
                    syncingAccountIds.remove(accountId)
                }
                if state == .connected && !isBatchSyncingAll {
                    Task { await loadMessages() }
                }
            }
        case .syncProgress(let accountId, let folder, let synced, let folderDisplayName, let completedFolders, let totalFolders, let phase):
            guard phase != "finished" else { break }

            if isBatchSyncingAll {
                if batchTargetAccountIds.contains(accountId),
                   let total = totalFolders, total > 0 {
                    let completed = completedFolders ?? 0
                    let computedFraction = phase == "syncing_folder"
                        ? min(0.96, (Double(completed) + 0.3) / Double(total))
                        : min(1.0, Double(completed) / Double(total))
                    batchAccountProgress[accountId] = max(batchAccountProgress[accountId] ?? 0, computedFraction)
                    let avgFraction = batchAccountProgress.values.reduce(0, +) / Double(max(batchTargetAccountIds.count, 1))
                    PlumeMotion.perform(Animation.easeOut(duration: 0.22), reduceMotion: shouldReduceMotion) {
                        if var current = syncActivity, current.phase == .syncing {
                            current.progressFraction = max(current.progressFraction, min(0.98, avgFraction))
                            syncActivity = current
                        }
                    }
                }
                break
            }

            // Ignore late trailing folder_done events that arrive after the RPC already settled.
            if !syncingAccountIds.contains(accountId),
               let currentPhase = syncActivity?.phase,
               currentPhase != .syncing {
                break
            }

            let total = totalFolders ?? syncActivity?.totalSteps ?? 0
            let completed = completedFolders ?? syncActivity?.completedSteps ?? 0
            let computedFraction: Double
            if total > 0 {
                if phase == "syncing_folder" {
                    computedFraction = min(0.96, (Double(completed) + 0.3) / Double(total))
                } else {
                    computedFraction = min(1.0, Double(completed) / Double(total))
                }
            } else {
                computedFraction = 0
            }

            let acctLabel = accounts.first(where: { $0.id == accountId })?.displayName
            let folderLabel = resolvedSyncFolderLabel(
                accountId: accountId,
                folderPath: folder,
                fallbackDisplayName: folderDisplayName
            )
            let sameAccount = syncActivity?.accountId == accountId && syncActivity?.phase == .syncing
            let nextFraction = sameAccount ? max(syncActivity?.progressFraction ?? 0, computedFraction) : computedFraction
            syncDismissTask?.cancel()
            syncDismissTask = nil
            PlumeMotion.perform(Animation.easeOut(duration: 0.22), reduceMotion: shouldReduceMotion) {
                syncingAccountIds.insert(accountId)
                syncActivity = SyncActivityState(
                    phase: .syncing,
                    accountId: accountId,
                    accountLabel: acctLabel,
                    currentFolderLabel: folderLabel,
                    completedSteps: completed,
                    totalSteps: total,
                    progressFraction: nextFraction,
                    newMessagesCount: max(sameAccount ? (syncActivity?.newMessagesCount ?? 0) : 0, synced)
                )
            }
        case .snoozeExpired(let messageId, _, let subject):
            let resolvedSubject = subject ?? messages.first(where: { $0.id == messageId })?.subject
            NotificationService.shared.notifySnoozeExpired(
                messageId: messageId,
                subject: resolvedSubject,
                localeCode: effectiveLocaleCode
            )
            Task {
                await refreshCounts()
                await loadMessages(preservingMessageId: selectedMessageId)
            }
        case .followUpDue(let messageId, _, let subject):
            NotificationService.shared.notifyFollowUpDue(
                messageId: messageId,
                subject: subject,
                localeCode: effectiveLocaleCode
            )
            Task {
                await refreshCounts()
                await loadMessages(preservingMessageId: selectedMessageId)
            }
        case .messageUpdated(let messageId, _):
            Task {
                await refreshCounts()
                // When viewing an unread-only list or `is:unread` search, avoid reloading
                // in response to our own read-state update on the currently open message —
                // otherwise the message vanishes mid-read and auto-selection cascades
                // through every unread email in the list.
                if isUnreadFilterActive && messageId == selectedMessageId {
                    return
                }
                await loadMessages()
            }
        case .aiStreamDelta(let streamId, let messageId, let kind, let delta):
            if kind == "summarize" {
                guard activeSummaryStreamId == streamId, selectedMessageId == messageId else { break }
                streamingSummaryRawText.append(delta)
                let parsed = AiStreamingSummaryParser.parse(streamingSummaryRawText)
                if !parsed.tldr.isEmpty || !parsed.bulletPoints.isEmpty {
                    aiSummary = parsed
                }
            } else if kind == "draft_reply" {
                guard activeDraftStreamId == streamId, !draftStreamYieldedToUser else { break }
                if composeState.body != lastStreamedDraftBody {
                    notifyUserEditedDraftBody()
                    break
                }
                composeState.body.append(delta)
                lastStreamedDraftBody = composeState.body
            } else if kind == "polish_text" {
                guard activePolishStreamId == streamId else { break }
                polishStreamRawText.append(delta)
                let parsed = ComposePolishStreamParser.parse(
                    polishStreamRawText,
                    includeSubject: polishStreamIncludeSubject
                )
                if let subj = parsed.subject, !subj.isEmpty {
                    polishPreviewSubject = subj
                }
                polishPreviewBody = parsed.body
            }
        case .aiStreamCompleted(let streamId, let messageId, let kind, let summaryResult, let draftResult):
            if kind == "summarize" {
                guard activeSummaryStreamId == streamId, selectedMessageId == messageId else { break }
                if let summaryResult {
                    aiSummary = summaryResult
                } else if !streamingSummaryRawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    aiSummary = AiStreamingSummaryParser.parse(streamingSummaryRawText)
                }
                activeSummaryStreamId = nil
                aiLoading = false
            } else if kind == "draft_reply" {
                guard activeDraftStreamId == streamId else { break }
                if composeState.body != lastStreamedDraftBody {
                    notifyUserEditedDraftBody()
                    break
                }
                if !draftStreamYieldedToUser,
                   let finalBody = draftResult?.body,
                   !finalBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let withSig = ComposeSignatureHelper.applyInitialSignature(
                        body: finalBody,
                        signature: activeComposeSignature
                    )
                    composeState.body = withSig
                    lastStreamedDraftBody = withSig
                }
                activeDraftStreamId = nil
            } else if kind == "polish_text" {
                guard activePolishStreamId == streamId else { break }
                if let finalResult = draftResult {
                    if polishStreamIncludeSubject,
                       !finalResult.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        polishPreviewSubject = finalResult.subject
                    }
                    if !finalResult.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        polishPreviewBody = finalResult.body
                    }
                } else if !polishStreamRawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    let parsed = ComposePolishStreamParser.parse(
                        polishStreamRawText,
                        includeSubject: polishStreamIncludeSubject
                    )
                    polishPreviewSubject = parsed.subject
                    polishPreviewBody = parsed.body
                }
                activePolishStreamId = nil
            }
        case .aiStreamError(let streamId, let messageId, let kind, let error, let canceled):
            if kind == "summarize" {
                guard activeSummaryStreamId == streamId, selectedMessageId == messageId else { break }
                activeSummaryStreamId = nil
                aiLoading = false
                if !canceled {
                    aiError = error
                }
            } else if kind == "draft_reply" {
                guard activeDraftStreamId == streamId else { break }
                activeDraftStreamId = nil
                if !canceled {
                    draftStreamError = error
                    aiError = error
                    showError(error)
                }
            } else if kind == "polish_text" {
                guard activePolishStreamId == streamId else { break }
                activePolishStreamId = nil
                if !canceled {
                    polishStreamError = error
                }
            }
        default:
            break
        }
    }

    private func resolvedSyncFolderLabel(accountId: String, folderPath: String, fallbackDisplayName: String?) -> String? {
        if let matched = folders.first(where: { $0.accountId == accountId && $0.path == folderPath }) {
            if let localized = matched.specialUse.localizedTitle(localeCode: effectiveLocaleCode) {
                return localized
            }
            return stripGmailPrefix(matched.displayName)
        }
        let raw = (fallbackDisplayName?.isEmpty == false ? fallbackDisplayName : nil) ?? folderPath
        let cleaned = stripGmailPrefix(raw)
        if cleaned.isEmpty { return nil }
        switch cleaned.lowercased() {
        case "inbox": return SpecialUse.inbox.localizedTitle(localeCode: effectiveLocaleCode) ?? cleaned
        case "starred": return SpecialUse.flagged.localizedTitle(localeCode: effectiveLocaleCode) ?? cleaned
        case "sent": return SpecialUse.sent.localizedTitle(localeCode: effectiveLocaleCode) ?? cleaned
        case "drafts": return SpecialUse.drafts.localizedTitle(localeCode: effectiveLocaleCode) ?? cleaned
        case "trash": return SpecialUse.trash.localizedTitle(localeCode: effectiveLocaleCode) ?? cleaned
        case "archive": return SpecialUse.archive.localizedTitle(localeCode: effectiveLocaleCode) ?? cleaned
        default: return cleaned
        }
    }

    private func stripGmailPrefix(_ name: String) -> String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        for prefix in ["[Gmail]/", "[gmail]/", "[Google Mail]/", "[google mail]/"] {
            if trimmed.hasPrefix(prefix) {
                let rest = String(trimmed.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                if !rest.isEmpty { return rest }
            }
        }
        return trimmed
    }

    private func parseAddressList(_ raw: String) -> [EmailAddress] {
        AccountOnboardingHelper.parseRecipientAddresses(raw)
    }

    // MARK: - Smart Mail Rules

    func refreshMailRules() async {
        do {
            mailRules = try await client.listMailRules()
        } catch {
            ruleErrorMessage = error.localizedDescription
        }
    }

    func openNewRuleEditor(template: MailRule? = nil) {
        ruleErrorMessage = nil
        let draftRule: MailRule
        if let template {
            draftRule = template
        } else {
            let nextPriority = (mailRules.map(\.priority).max() ?? 0) + 10
            draftRule = MailRule(
                id: "",
                name: "",
                enabled: true,
                accountId: nil,
                matchMode: .all,
                conditions: [RuleCondition(field: .from, op: .contains, value: "")],
                actions: [RuleAction(kind: .archive)],
                stopProcessing: false,
                priority: nextPriority
            )
        }
        mailRuleEditorSession = MailRuleEditorSession(
            rule: draftRule,
            isEditingExisting: false
        )
    }

    func openEditRuleEditor(_ rule: MailRule) {
        ruleErrorMessage = nil
        mailRuleEditorSession = MailRuleEditorSession(
            rule: rule,
            isEditingExisting: true
        )
    }

    func openRuleCreatorForSender(address: String, name: String?, accountId: String?) {
        selectedSettingsTab = .rules
        ruleErrorMessage = nil
        ruleStatusMessage = nil
        mailRuleEditorSession = MailRuleEditorSession(
            rule: MailRuleHelper.draftForSender(
                address: address,
                name: name,
                accountId: accountId,
                localeCode: effectiveLocaleCode
            ),
            isEditingExisting: false
        )
    }

    func dismissRuleEditor() {
        mailRuleEditorSession = nil
    }

    @discardableResult
    func saveMailRule(_ rule: MailRule) async -> Bool {
        if let validationError = MailRuleHelper.clientValidationError(for: rule, localeCode: effectiveLocaleCode) {
            ruleErrorMessage = validationError
            return false
        }
        do {
            let saved = try await client.upsertMailRule(rule)
            if let refreshed = try? await client.listMailRules() {
                mailRules = refreshed
            } else if let idx = mailRules.firstIndex(where: { $0.id == saved.id }) {
                mailRules[idx] = saved
            } else {
                mailRules.append(saved)
            }
            ruleErrorMessage = nil
            ruleStatusMessage = l("rules.status.saved")
            return true
        } catch {
            ruleErrorMessage = error.localizedDescription
            return false
        }
    }

    func toggleMailRuleEnabled(_ rule: MailRule) async {
        var updated = rule
        updated.enabled.toggle()
        if let idx = mailRules.firstIndex(where: { $0.id == rule.id }) {
            mailRules[idx] = updated
        }
        do {
            let saved = try await client.upsertMailRule(updated)
            if let idx = mailRules.firstIndex(where: { $0.id == saved.id }) {
                mailRules[idx] = saved
            }
            ruleErrorMessage = nil
        } catch {
            if let idx = mailRules.firstIndex(where: { $0.id == rule.id }) {
                mailRules[idx] = rule
            }
            ruleErrorMessage = error.localizedDescription
        }
    }

    func deleteMailRule(id: String) async {
        do {
            _ = try await client.deleteMailRule(id: id)
            mailRules.removeAll { $0.id == id }
            ruleErrorMessage = nil
            ruleStatusMessage = l("rules.status.deleted")
        } catch {
            ruleErrorMessage = error.localizedDescription
        }
    }

    func previewMailRule(_ rule: MailRule, limit: Int = 8) async throws -> RulePreviewResult {
        try await client.previewMailRule(rule, limit: limit)
    }

    func runMailRuleNow(id: String) async {
        guard !runningRuleIds.contains(id) else { return }
        runningRuleIds.insert(id)
        defer { runningRuleIds.remove(id) }

        do {
            let res = try await client.runMailRule(id: id)
            ruleErrorMessage = nil
            if res.matchedCount == 0 {
                ruleStatusMessage = l("rules.status.run_none")
            } else {
                ruleStatusMessage = lf("rules.status.run_matched", Int64(res.matchedCount))
            }
            await refreshMailRules()
            await refreshCounts()
            await loadMessages(preservingMessageId: selectedMessageId)
        } catch {
            ruleErrorMessage = error.localizedDescription
        }
    }

    func generateMailRuleWithAI(prompt: String, accountId: String? = nil) async {
        let trimmed = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !aiRuleParsing else { return }
        aiRuleParsing = true
        ruleErrorMessage = nil
        ruleStatusMessage = nil
        defer { aiRuleParsing = false }

        do {
            let parsed = try await client.aiParseMailRule(
                prompt: trimmed,
                accountId: accountId,
                targetLanguage: effectiveLocaleCode
            )
            mailRuleEditorSession = MailRuleEditorSession(
                rule: parsed.rule,
                isEditingExisting: false,
                aiExplanation: parsed.explanation,
                initialPreview: parsed.preview
            )
        } catch {
            ruleErrorMessage = error.localizedDescription
        }
    }

    // MARK: - Search 2.0 (Structured Filter Chips & AI Parse)

    func accountDisplayName(forSearchToken token: String) -> String? {
        let needle = token.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return nil }
        return accounts.first(where: {
            $0.id.caseInsensitiveCompare(needle) == .orderedSame
                || $0.email.address.caseInsensitiveCompare(needle) == .orderedSame
                || $0.displayName.caseInsensitiveCompare(needle) == .orderedSame
        })?.displayName
    }

    func invalidateAiSearchExplanation(bumpGeneration: Bool = true) {
        if bumpGeneration {
            aiParseGeneration &+= 1
            isParsingAiSearch = false
        }
        aiSearchExplanation = nil
        aiExplainedQuery = nil
    }

    func handleSearchTextChanged(from oldValue: String, to newValue: String) {
        let trimmedNew = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if aiExplainedQuery != trimmedNew {
            invalidateAiSearchExplanation(bumpGeneration: true)
        }
        if let activeId = activeSavedSearchId,
           let activeSaved = savedSearches.first(where: { $0.id == activeId }),
           activeSaved.query.trimmingCharacters(in: .whitespacesAndNewlines) != trimmedNew {
            activeSavedSearchId = nil
        }
        if !oldValue.isEmpty && newValue.isEmpty {
            Task { await loadMessages() }
        }
    }

    func clearSearch(reload: Bool = false) {
        let hadSearch = !searchText.isEmpty || remoteSearch
        activeSavedSearchId = nil
        searchText = ""
        remoteSearch = false
        invalidateAiSearchExplanation(bumpGeneration: true)
        if reload && hadSearch {
            Task { await loadMessages() }
        }
    }

    func applySearchChip(_ chip: SearchFilterChip) {
        let updated = SearchQueryParser.applyingChip(chip, to: searchText)
        guard updated != searchText else { return }
        searchText = updated
        invalidateAiSearchExplanation(bumpGeneration: true)
        Task { await loadMessages() }
    }

    func updateSearchChip(_ chip: SearchFilterChip, newValue: String) {
        let updated = SearchQueryParser.updatingChip(chip, newValue: newValue, in: searchText)
        searchText = updated
        invalidateAiSearchExplanation(bumpGeneration: true)
        Task { await loadMessages() }
    }

    func removeSearchChip(_ chip: SearchFilterChip) {
        let updated = SearchQueryParser.removingChip(chip, from: searchText)
        searchText = updated
        invalidateAiSearchExplanation(bumpGeneration: true)
        Task { await loadMessages() }
    }

    func dismissAiSearchExplanation() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
            aiSearchExplanation = nil
            aiExplainedQuery = nil
        }
    }

    func parseSearchWithAI() async {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isParsingAiSearch else { return }
        aiParseGeneration &+= 1
        let generation = aiParseGeneration
        let startingSelection = selection
        isParsingAiSearch = true
        defer {
            if generation == aiParseGeneration {
                isParsingAiSearch = false
            }
        }

        do {
            let result = try await client.aiParseSearch(
                query: trimmed,
                locale: effectiveLocaleCode,
                todayDate: SearchQueryParser.utcDateString()
            )
            guard generation == aiParseGeneration,
                  selection == startingSelection,
                  searchText.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed else {
                return
            }
            let canonical = result.structuredQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            let resolvedQuery = canonical.isEmpty ? trimmed : canonical
            aiExplainedQuery = resolvedQuery
            if !canonical.isEmpty {
                searchText = canonical
            }
            let explanation = result.explanation.trimmingCharacters(in: .whitespacesAndNewlines)
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: shouldReduceMotion) {
                aiSearchExplanation = explanation.isEmpty ? nil : explanation
            }
            await loadMessages()
        } catch {
            guard generation == aiParseGeneration,
                  selection == startingSelection,
                  searchText.trimmingCharacters(in: .whitespacesAndNewlines) == trimmed else {
                return
            }
            showError(error.localizedDescription)
        }
    }

    // MARK: - Daily Briefing & Ask My Inbox

    func openBriefingSheet(mode: BriefingDrawerMode = .briefing) {
        briefingMode = mode
        briefingNeedsAiConfig = false
        askInboxNeedsAiConfig = false
        showBriefingSheet = true
    }

    func loadDailyBriefing(forceRefresh: Bool = false) async {
        guard isConnected else { return }
        briefingGeneration &+= 1
        let generation = briefingGeneration
        isLoadingBriefing = true
        briefingError = nil
        briefingNeedsAiConfig = false
        defer {
            if generation == briefingGeneration {
                isLoadingBriefing = false
            }
        }

        do {
            let result = try await client.aiDailyBriefing(
                locale: effectiveLocaleCode,
                windowHours: briefingWindowHours,
                forceRefresh: forceRefresh
            )
            guard generation == briefingGeneration else { return }
            dailyBriefing = result
            briefingError = nil
            briefingNeedsAiConfig = false
        } catch {
            guard generation == briefingGeneration else { return }
            let message = error.localizedDescription
            if AiBriefingHelper.isNotConfiguredError(message) {
                briefingNeedsAiConfig = true
                briefingError = nil
            } else {
                briefingError = message
            }
        }
    }

    func submitAskInbox(question: String? = nil) async {
        guard isConnected else { return }
        guard let trimmed = AiBriefingHelper.resolveAskQuestion(
            explicit: question,
            currentInput: askInboxQuestion,
            lastQuestion: askInboxLastQuestion
        ) else {
            return
        }

        askInboxQuestion = trimmed
        askInboxLastQuestion = trimmed
        askInboxGeneration &+= 1
        let generation = askInboxGeneration
        isAskingInbox = true
        askInboxError = nil
        askInboxNeedsAiConfig = false
        defer {
            if generation == askInboxGeneration {
                isAskingInbox = false
            }
        }

        do {
            let result = try await client.aiAskInbox(
                question: trimmed,
                accountId: nil,
                locale: effectiveLocaleCode
            )
            guard generation == askInboxGeneration else { return }
            askInboxResult = result
            askInboxError = nil
            askInboxNeedsAiConfig = false
        } catch {
            guard generation == askInboxGeneration else { return }
            let message = error.localizedDescription
            if AiBriefingHelper.isNotConfiguredError(message) {
                askInboxNeedsAiConfig = true
                askInboxError = nil
            } else {
                askInboxError = message
            }
        }
    }

    func openCitedMessage(id: String) {
        showBriefingSheet = false
        Task {
            await openMessageById(id)
        }
    }
}
