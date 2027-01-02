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

    public init(
        sessionId: UUID = UUID(),
        accountId: String = "",
        to: String = "",
        cc: String = "",
        bcc: String = "",
        subject: String = "",
        body: String = "",
        inReplyTo: String? = nil,
        references: [String] = [],
        draftUid: UInt32? = nil,
        remoteDraftUpdatedAtTs: Int64? = nil,
        attachments: [ComposeAttachment] = [],
        suggestedTranslateLanguage: TranslationTargetLanguage? = nil
    ) {
        self.sessionId = sessionId
        self.accountId = accountId
        self.to = to
        self.cc = cc
        self.bcc = bcc
        self.subject = subject
        self.body = body
        self.inReplyTo = inReplyTo
        self.references = references
        self.draftUid = draftUid
        self.remoteDraftUpdatedAtTs = remoteDraftUpdatedAtTs
        self.attachments = attachments
        self.suggestedTranslateLanguage = suggestedTranslateLanguage
    }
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

    public init(
        phase: Phase,
        accountId: String? = nil,
        accountLabel: String? = nil,
        currentFolderLabel: String? = nil,
        completedSteps: Int,
        totalSteps: Int,
        progressFraction: Double,
        newMessagesCount: Int,
        failedAccountIds: [String] = []
    ) {
        self.phase = phase
        self.accountId = accountId
        self.accountLabel = accountLabel
        self.currentFolderLabel = currentFolderLabel
        self.completedSteps = completedSteps
        self.totalSteps = totalSteps
        self.progressFraction = progressFraction
        self.newMessagesCount = newMessagesCount
        self.failedAccountIds = failedAccountIds
    }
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
package final class AppStore {
    package let client: PlumeAPIClient
    package let launcher = DaemonLauncher()

    package var connectionMode: String = "local" // "local" or "remote"
    package var localSocketPath: String
    package var remoteBaseURL: String = "http://127.0.0.1:7878"
    package var remoteToken: String = ""
    package var appliedConnectionMode: String = "local"
    package var appliedLocalSocketPath: String = ""
    package var appliedRemoteBaseURL: String = "http://127.0.0.1:7878"
    package var appliedRemoteToken: String = ""

    // MARK: - Sync Health & Local Storage Diagnostics
    package var syncHealthReport: SyncHealthReport?
    package var storageBreakdown: StorageBreakdown?
    package var offlineQueue: OfflineQueueSnapshot = .empty
    package var diagnosticsGeneration: Int = 0
    package var offlineQueueGeneration: Int = 0
    package var isLoadingOfflineQueue: Bool = false
    package var retryingOfflineMutationIds: Set<String> = []
    package var isRetryingAllOfflineMutations: Bool = false
    package var discardingOfflineMutationIds: Set<String> = []
    package var offlineQueueError: String? = nil
    package var isLoadingDiagnostics: Bool = false
    package var diagnosticsError: String? = nil
    package var isPruningCache: Bool = false
    package var isClearingAiCache: Bool = false
    package var isVacuumingStorage: Bool = false
    package var retryingAccountIds: Set<String> = []
    package var storageActionFeedback: String?
    package var storageActionIsError: Bool = false
    package var isConnected: Bool = false
    package var isDemoMode: Bool = false
    package var statusError: String? = nil

    package var hasPendingConnectionChanges: Bool {
        if connectionMode != appliedConnectionMode { return true }
        if connectionMode == "local" {
            return localSocketPath != appliedLocalSocketPath
        }
        return remoteBaseURL != appliedRemoteBaseURL || remoteToken != appliedRemoteToken
    }

    package var accounts: [AccountInfo] = []
    package var folders: [FolderInfo] = []
    package var presets: [ProviderPreset] = []
    package var smartCounts: SmartFolderCounts = .zero
    package var totalUnread: UInt64 = 0
    package var settings: AppSettings = AppSettings()
    package var trustedSenders: [String] = []
    package var senderPreferences: [SenderPreference] = []
    package var senderPreferencesByAddress: [String: SenderPreference] = [:]
    package var senderPrefMutationSeq: [String: Int] = [:]
    package var recentUnreadMessages: [MessageSummary] = []

    package var selection: SidebarSelection = .smart(.unifiedInbox) {
        didSet {
            if selection != oldValue { messageOrderRevision &+= 1 }
        }
    }
    package var messages: [MessageSummary] = [] {
        didSet {
            messagesSelection = selection
            messageOrderRevision &+= 1
        }
    }
    var messagesSelection: SidebarSelection = .smart(.unifiedInbox)
    var messageOrderRevision = 0
    var publishedMessageOrder: VisibleMessageOrder?
    package var selectedMessageId: String? = nil {
        didSet {
            if selectedMessageId != oldValue, activeTranslateStreamId != nil {
                cancelActiveTranslateStream()
            }
        }
    }
    package var selectedMessageIds: Set<String> = []
    package var selectedDetail: MessageDetail? = nil

    package var selectedMessages: [MessageSummary] {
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

    package var isViewingTrash: Bool {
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

    package var trashAccountIdForCurrentSelection: String? {
        if case .folder(let accountId, _, _) = selection {
            return accountId
        }
        return nil
    }

    package var isMultiAccountUnifiedView: Bool {
        guard accounts.count >= 2 else { return false }
        switch selection {
        case .smart, .label:
            return true
        case .folder:
            return false
        }
    }

    package var suppressNextMultiSelectLoadForId: String? = nil

    package var suppressNextSelectionReload = false

    package var threadMessages: [MessageSummary] = []
    package var outboxItems: [OutboxItem] = []
    package var selectedOutboxId: String? = nil
    package var otpRecords: [OtpRecord] = []
    package var tempAliases: [TempAlias] = []
    package var selectedTempAliasId: String? = nil
    package var tempMessages: [TempMessage] = []

    // Subscription Hub
    package var subscriptions: [SubscriptionSenderSummary] = []
    package var selectedSubscriptionSender: String? = nil
    package var subscriptionFilter: SubscriptionFilter = .all
    package var isLoadingSubscriptions: Bool = false
    package var isUnsubscribingSender: String? = nil
    package var subscriptionDigest: AiDigestSubscriptionsResult? = nil
    package var isLoadingSubscriptionDigest: Bool = false
    package var subscriptionDigestError: String? = nil

    // First-Time Sender Screener
    package var showScreenerSheet: Bool = false
    package var screenerCandidates: [ScreenerCandidate] = []
    package var screenerDecisions: [ScreenerDecisionRecord] = []
    package var screenerSummary: ScreenerSummary = .zero
    package var screenerActiveTab: ScreenerSheetTab = .pending
    package var isLoadingScreener: Bool = false
    package var busyScreenerSenders: Set<String> = []
    package var screenerError: String? = nil
    package var screenerFeedback: String? = nil
    package var screenerPendingCount: Int { Int(screenerSummary.pendingCount) }

    // Attachments & Receipts Hub
    package var indexedAttachments: [IndexedAttachmentItem] = []
    package var selectedAttachmentId: String? = nil
    package var attachmentCategoryFilter: AttachmentCategory = .all
    package var attachmentAccountFilter: String? = nil
    package var attachmentSearchQuery: String = ""
    package var isLoadingAttachments: Bool = false
    package var busyAttachmentIds: Set<String> = []
    package var attachmentLoadGeneration: Int = 0
    package var cachedAttachmentURLs = BoundedCache<String, (accountId: String, url: URL)>(capacity: 128)
    package var quickLookSession: AttachmentQuickLookSession? = nil

    // Smart Mail Rules
    package var mailRules: [MailRule] = []
    package var mailRuleEditorSession: MailRuleEditorSession? = nil
    package var runningRuleIds: Set<String> = []
    package var aiRuleParsing: Bool = false
    package var ruleStatusMessage: String? = nil
    package var ruleErrorMessage: String? = nil

    // Saved Smart Views & Quick Reply Templates
    package var savedSearches: [SavedSearch] = []
    package var activeSavedSearchId: String? = nil
    package var replyTemplates: [ReplyTemplate] = []
    package var labels: [MailLabel] = []
    package var labelPopoverTriggerNonce: Int = 0
    package var launchExpandThread: Bool = false
    package var launchOpenDossier: Bool = false

    // Inline Quick Reply
    package var quickReplyDrafts = BoundedCache<String, String>(capacity: 64)
    package var launchOpenQuickReply: Bool = false
    package var quickReplyFocusNonce: Int = 0
    package var hasCompletedLaunchRouting: Bool = false

    // Reader Preferences
    package var readerZoom: Double = ReaderZoom.defaultValue
    package var readerWidthMode: ReaderWidthMode = .standard
    package var markAsReadDelay: MarkAsReadDelay = .immediate
    package var pendingMarkReadTask: Task<Void, Never>? = nil
    package var pendingMarkReadMessageId: String? = nil

    package var searchText: String = ""
    package var remoteSearch: Bool = false
    package var unreadOnly: Bool = false
    package var inboxTriageFilter: InboxTriageFilter = .primary
    package var isClassifyingMessage: Bool = false
    package var isLoadingMessages: Bool = false
    package var aiSearchExplanation: String? = nil
    package var aiExplainedQuery: String? = nil
    package var aiParseGeneration: UInt64 = 0
    package var isParsingAiSearch: Bool = false

    package var parsedSearchChips: [SearchFilterChip] {
        SearchQueryParser.extractChips(from: searchText)
    }

    /// True when the active list/search view filters strictly to unread messages (`unreadOnly` or `is:unread`).
    package var isUnreadFilterActive: Bool {
        unreadOnly || SearchQueryParser.parse(searchText).isRead == false
    }

    // AI Panel
    package var showAiPanel: Bool = false
    package var aiLoading: Bool = false
    package var aiSummary: AiSummaryResult? = nil
    package var aiTodos: [AiTodoItem] = []
    package var aiError: String? = nil
    package var activeSummaryStreamId: String? = nil
    package var streamingSummaryRawText: String = ""
    package var activeDraftStreamId: String? = nil
    package var lastStreamedDraftBody: String = ""
    package var draftStreamError: String? = nil
    package var isStreamingSummary: Bool { activeSummaryStreamId != nil }
    package var isStreamingDraft: Bool { activeDraftStreamId != nil }
    package var canRetryDraftStream: Bool { lastDraftStreamRequest != nil }
    package var draftStreamYieldedToUser: Bool = false
    package var lastDraftStreamRequest: (detail: MessageDetail, instruction: String?)? = nil
    package var autoSummarizeTask: Task<Void, Never>? = nil
    internal var autoSummarizeDelayNanoseconds: UInt64 = 250_000_000

    // Compose AI Polish Stream
    package var activePolishStreamId: String? = nil
    package var polishStreamRawText: String = ""
    package var polishStreamStyle: ComposePolishStyle = .clarity
    package var polishStreamIncludeSubject: Bool = false
    package var polishStreamIsLocalAI: Bool = false
    package var polishStreamEndpointHost: String = ""
    package var polishPreviewSubject: String? = nil
    package var polishPreviewBody: String = ""
    package var polishPreservedSignatureBlock: String = ""
    package var polishPreviewVisible: Bool = false
    package var polishStreamError: String? = nil
    package var isPolishingDraft: Bool { activePolishStreamId != nil }

    // Translation Bar & Reader View
    package var preferredTranslationEngine: TranslationEngine = .system
    package var autoTranslateForeignEmails: Bool = false
    package var composeTranslateLocalOnly: Bool = false
    package var composeCloudTranslateConfirmed: Bool = false
    package var otpQuickPasteHotkeyEnabled: Bool = true
    package var otpQuickPasteShortcut: OtpShortcut = .default
    package var showTranslationBar: Bool = false {
        didSet {
            if !showTranslationBar {
                if activeTranslateStreamId != nil {
                    cancelActiveTranslateStream()
                }
                showTranslationGlossarySheet = false
            }
        }
    }
    package var translationDisplayMode: TranslationDisplayMode = .original
    package var activeTranslationTarget: TranslationTargetLanguage = .zhHans
    package var activeTranslationEngine: TranslationEngine = .system
    package var activeTranslationTone: TranslationTone = .natural
    package var activeTranslation: EmailTranslationResult? = nil
    package var translationLoading: Bool = false
    package var translationError: String? = nil
    package var activeTranslateStreamId: String? = nil
    package var showTranslationGlossarySheet: Bool = false
    package var streamingTranslatedSegmentCount: Int = 0
    package var streamingTotalSegmentCount: Int = 0
    package var activeTranslateStreamContext: ActiveTranslateStreamContext? = nil
    package var isStreamingTranslation: Bool { activeTranslateStreamId != nil }
    package var pendingSystemTranslation: PendingSystemTranslation? = nil
    package var systemTranslationRequestNonce: Int = 0
    package var translationCache = BoundedCache<String, EmailTranslationResult>(capacity: 64)
    package var autoTranslateTask: Task<Void, Never>? = nil
    package var manuallyDismissedTranslationMessageId: String? = nil

    // UI Overlays & Preferences
    package var selectedAppearance: AppAppearance = .system
    package var listDensity: ListDensity = .comfortable
    package var showCommandPalette: Bool = false {
        didSet {
            if showCommandPalette {
                showShortcutsSheet = false
            }
        }
    }
    package var showShortcutsSheet: Bool = false {
        didSet {
            if showShortcutsSheet {
                showCommandPalette = false
            }
        }
    }
    package var launchOpenShortcuts: Bool = false
    package var launchOpenTriageSprint: Bool = false
    package var showEmptyTrashConfirm: Bool = false
    package var snoozePopoverTriggerNonce: Int = 0
    package var selectedSettingsTab: SettingsTab = .general
    package var pendingOpenSettingsOnLaunch: Bool = false
    package var pendingOpenSettingsFromSheet: Bool = false
    package var launchOpenCompose: Bool = false
    package var launchOpenBriefing: Bool = false
    package let launchBriefingMode: BriefingDrawerMode
    package let launchDemoAskQuestion: String?
    package let launchDemoTriggerAiSearch: Bool
    package let launchSnapshotOutPath: String?

    // Daily Briefing & Ask My Inbox
    package var showBriefingSheet: Bool = false
    package var briefingMode: BriefingDrawerMode = .briefing
    package var briefingWindowHours: Int = 48
    package var dailyBriefing: AiDailyBriefingResult? = nil
    package var isLoadingBriefing: Bool = false
    package var briefingError: String? = nil
    package var briefingNeedsAiConfig: Bool = false
    package var askInboxQuestion: String = ""
    package var askInboxLastQuestion: String = ""
    package var askInboxResult: AiAskInboxResult? = nil
    package var isAskingInbox: Bool = false
    package var askInboxError: String? = nil
    package var askInboxNeedsAiConfig: Bool = false
    package var briefingGeneration: Int = 0
    package var askInboxGeneration: Int = 0
    package var activeUndoToast: UndoToast? = nil
    package var copiedToastLabel: String? = nil
    package var copiedToastValue: String? = nil

    // Triage Action Undo Stack (⌘Z), Inbox Zero Progress & ⌘K Recents
    package var triageUndoStack: TriageUndoStack = TriageUndoStack()
    package var activeTriageUndoEntry: TriageUndoEntry? = nil
    package var isPerformingTriageUndo: Bool = false
    package var todayTriagedCount: Int = 0
    package let inboxZeroProgressStore: InboxZeroProgressStore
    package let commandPaletteRecentsStore: CommandPaletteRecentsStore
    package var triageUndoDismissTask: Task<Void, Never>? = nil

    package var canUndoTriage: Bool {
        !triageUndoStack.isEmpty && !isPerformingTriageUndo
    }
    package var actionError: String? = nil
    package var lastComposeError: String? = nil
    package var downloadingAttachmentKeys: Set<String> = []
    package var cancelingOutboxIds: Set<String> = []
    package var onRestoreComposeWindow: (() -> Void)? = nil
    package var composeState: ComposeDraftState = ComposeDraftState()

    // Sync Progress Feedback
    package var syncActivity: SyncActivityState? = nil
    package var syncingAccountIds: Set<String> = []
    package var isBatchSyncingAll: Bool = false
    package var batchTargetAccountIds: Set<String> = []
    package var batchCompletedAccountIds: Set<String> = []
    package var batchAccountProgress: [String: Double] = [:]
    package var isSyncing: Bool {
        !syncingAccountIds.isEmpty || syncActivity?.phase == .syncing
    }
    package var syncDismissTask: Task<Void, Never>? = nil
    package var errorDismissTask: Task<Void, Never>? = nil
    package var copiedToastDismissTask: Task<Void, Never>? = nil
    package var sentDraftCache = BoundedCache<String, ComposeDraftState>(capacity: 32)
    package var loadMessagesGeneration: Int = 0
    package var loadMessageDetailGeneration: Int = 0
    package var pinnedMessageIdForNextLoad: String? = nil

    package var eventTask: Task<Void, Never>?
    package var launchLanguageOverride: AppLanguage?
    package var launchAppearanceOverride: AppAppearance?
    package var launchDensityOverride: ListDensity?
    package let launchReaderZoomOverride: Double?
    package let launchReaderWidthOverride: ReaderWidthMode?
    package let launchMarkReadDelayOverride: MarkAsReadDelay?
    package let launchDemoMode: Bool
    package let launchDemoSyncing: Bool
    package let launchOpenPalette: Bool
    package let launchOpenTranslation: Bool
    package let launchOpenAi: Bool
    package let launchSelectMessageId: String?
    package let launchSelectSubjectContains: String?

    package var effectiveAppearance: AppAppearance {
        launchAppearanceOverride ?? selectedAppearance
    }

    package var effectiveListDensity: ListDensity {
        launchDensityOverride ?? listDensity
    }

    package var selectedLanguage: AppLanguage {
        AppLanguage.from(code: settings.language)
    }

    package var effectiveLanguage: AppLanguage {
        launchLanguageOverride ?? selectedLanguage
    }

    package var effectiveLocaleCode: String {
        effectiveLanguage.resolveLocaleCode()
    }

    package var shouldPersistLanguagePreference: Bool {
        !isDemoMode && !launchDemoMode && launchLanguageOverride == nil
    }

    package var shouldReduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    package var effectiveLocale: Locale {
        Locale(identifier: effectiveLocaleCode)
    }

    package var preferredAiTargetLanguage: String {
        let configured = settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configured.isEmpty && configured.lowercased() != "auto" {
            return configured
        }
        return effectiveLocaleCode == "zh-Hans" ? "zh-CN" : "en"
    }

    package func l(_ key: String) -> String {
        L10n.string(key, localeCode: effectiveLocaleCode)
    }

    package func lf(_ key: String, _ args: CVarArg...) -> String {
        L10n.format(key, localeCode: effectiveLocaleCode, arguments: args)
    }

    package init() {
        let defaults = UserDefaults.standard
        let environment = ProcessInfo.processInfo.environment
        let launchOptions = PlumeLaunchOptions.parse(arguments: CommandLine.arguments, environment: environment)
        let connection = InitialConnectionSettings(
            demo: launchOptions.demoMode,
            environment: environment,
            savedSocket: defaults.string(forKey: "plume.localSocketPath"),
            savedMode: defaults.string(forKey: "plume.connectionMode"),
            home: NSHomeDirectory()
        )
        let sock = connection.socketPath
        let mode = connection.mode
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
        self.launchOpenTriageSprint = launchOptions.openTriageSprint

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
        if let savedTone = defaults.string(forKey: "plume.translationTone"),
           let parsedTone = TranslationTone(rawValue: savedTone) {
            self.activeTranslationTone = parsedTone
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
