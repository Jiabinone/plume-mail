import AppKit
import Foundation
import Observation
import PlumeClient
import PlumeModels
import SwiftUI

public enum SidebarSelection: Hashable, Sendable {
    case smart(SmartFolder)
    case folder(accountId: String, path: String, displayName: String)
}

public enum SettingsTab: String, Hashable, Sendable {
    case general
    case accounts
    case connection
    case privacy
    case ai
}

public struct ComposeDraftState: Sendable {
    public var accountId: String = ""
    public var to: String = ""
    public var cc: String = ""
    public var subject: String = ""
    public var body: String = ""
    public var inReplyTo: String? = nil
    public var draftUid: UInt32? = nil
}

public struct UndoToast: Identifiable, Sendable {
    public let id: String
    public let subject: String
    public let undoUntilTs: Int64
}

public struct PendingSystemTranslation: Sendable {
    public let messageId: String
    public let subject: String
    public let paragraphs: [String]
    public let target: TranslationTargetLanguage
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

    var selection: SidebarSelection = .smart(.unifiedInbox)
    var messages: [MessageSummary] = []
    var selectedMessageId: String? = nil
    var selectedDetail: MessageDetail? = nil
    var threadMessages: [MessageSummary] = []
    var outboxItems: [OutboxItem] = []
    var selectedOutboxId: String? = nil
    var otpRecords: [OtpRecord] = []
    var tempAliases: [TempAlias] = []
    var selectedTempAliasId: String? = nil
    var tempMessages: [TempMessage] = []

    var searchText: String = ""
    var remoteSearch: Bool = false
    var unreadOnly: Bool = false
    var isLoadingMessages: Bool = false

    // AI Panel
    var showAiPanel: Bool = false
    var aiLoading: Bool = false
    var aiSummary: AiSummaryResult? = nil
    var aiTranslation: AiTranslateResult? = nil
    var aiTodos: [AiTodoItem] = []
    var aiError: String? = nil

    // Translation Bar & Reader View
    var preferredTranslationEngine: TranslationEngine = .system
    var showTranslationBar: Bool = false
    var translationDisplayMode: TranslationDisplayMode = .original
    var activeTranslationTarget: TranslationTargetLanguage = .zhHans
    var activeTranslationEngine: TranslationEngine = .system
    var activeTranslation: EmailTranslationResult? = nil
    var translationLoading: Bool = false
    var translationError: String? = nil
    var pendingSystemTranslation: PendingSystemTranslation? = nil
    var systemTranslationRequestNonce: Int = 0
    private var translationCache: [String: EmailTranslationResult] = [:]

    // UI Overlays
    var showCommandPalette: Bool = false
    var selectedSettingsTab: SettingsTab = .general
    var activeUndoToast: UndoToast? = nil
    var copiedToastLabel: String? = nil
    var copiedToastValue: String? = nil
    var composeState: ComposeDraftState = ComposeDraftState()
    var quickLookURL: URL? = nil

    private var eventTask: Task<Void, Never>?
    private var launchLanguageOverride: AppLanguage?

    var selectedLanguage: AppLanguage {
        AppLanguage.from(code: settings.language)
    }

    var effectiveLocaleCode: String {
        (launchLanguageOverride ?? selectedLanguage).resolveLocaleCode()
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
        self.launchLanguageOverride = Self.parseLaunchLanguageOverride()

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
    }

    private static func parseLaunchLanguageOverride() -> AppLanguage? {
        let args = CommandLine.arguments
        if let idx = args.firstIndex(of: "--lang"), idx + 1 < args.count {
            let val = args[idx + 1].trimmingCharacters(in: .whitespacesAndNewlines)
            if !val.isEmpty {
                return AppLanguage.from(code: val)
            }
        }
        if let envLang = ProcessInfo.processInfo.environment["PLUME_LANG"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !envLang.isEmpty {
            return AppLanguage.from(code: envLang)
        }
        return nil
    }

    func setLanguage(_ language: AppLanguage) async {
        launchLanguageOverride = nil
        settings.language = language.rawValue
        UserDefaults.standard.set(language.rawValue, forKey: "plume.language")
        NotificationService.shared.configure(localeCode: effectiveLocaleCode)
        _ = try? await client.updateSettings(settings)
    }

    func persistSettings() async {
        UserDefaults.standard.set(settings.language, forKey: "plume.language")
        if let updated = try? await client.updateSettings(settings) {
            settings = updated
        }
    }

    func syncAccount(_ id: String) async {
        try? await client.syncAccount(id: id)
        await refreshAll()
    }

    func bootstrap() async {
        NotificationService.shared.configure(localeCode: effectiveLocaleCode)
        let demoRequested = CommandLine.arguments.contains("--demo")
            || ProcessInfo.processInfo.environment["PLUME_DEMO"] == "1"
        if connectionMode == "local" {
            await launcher.ensureLocalDaemonRunning(socketPath: localSocketPath, demoMode: demoRequested)
        }
        await refreshAll()
        startEventLoop()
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

        if connectionMode == "remote", let url = URL(string: remoteBaseURL) {
            await client.updateConfig(.remoteHTTP(baseURL: url, token: remoteToken))
        } else {
            await client.updateConfig(.localSocket(path: localSocketPath))
        }
        await refreshAll()
        startEventLoop()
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
            async let aliases = client.listTempAliases()
            async let outbox = client.listOutbox(pendingOnly: false)

            accounts = try await accts
            folders = try await flds
            presets = try await pr
            settings = try await set
            UserDefaults.standard.set(settings.language, forKey: "plume.language")
            NotificationService.shared.configure(localeCode: effectiveLocaleCode)
            otpRecords = try await otps
            trustedSenders = try await trusted
            tempAliases = try await aliases
            outboxItems = try await outbox

            if composeState.accountId.isEmpty, let first = accounts.first {
                composeState.accountId = first.id
            }
            if selectedTempAliasId == nil, let firstAlias = tempAliases.first {
                selectedTempAliasId = firstAlias.id
                tempMessages = (try? await client.listTempMessages(aliasId: firstAlias.id)) ?? []
            }
            await loadMessages()
        } catch {
            isConnected = false
            statusError = error.localizedDescription
        }
    }

    func loadMessages() async {
        isLoadingMessages = true
        defer { isLoadingMessages = false }
        do {
            if !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let accountFilter: String? = if case .folder(let aid, _, _) = selection { aid } else { nil }
                messages = try await client.searchMessages(query: searchText, accountId: accountFilter, remote: remoteSearch)
            } else {
                switch selection {
                case .smart(let sf):
                    if sf == .scheduled {
                        outboxItems = try await client.listOutbox(pendingOnly: true)
                        if let sel = selectedOutboxId, !outboxItems.contains(where: { $0.id == sel }) {
                            selectedOutboxId = outboxItems.first?.id
                        } else if selectedOutboxId == nil {
                            selectedOutboxId = outboxItems.first?.id
                        }
                        messages = []
                    } else if sf == .tempMail {
                        tempAliases = try await client.listTempAliases()
                        if let aid = selectedTempAliasId ?? tempAliases.first?.id {
                            selectedTempAliasId = aid
                            tempMessages = try await client.listTempMessages(aliasId: aid)
                        }
                        messages = []
                    } else {
                        messages = try await client.listMessages(smartFolder: sf, unreadOnly: unreadOnly, limit: 80)
                    }
                case .folder(let accountId, let path, _):
                    messages = try await client.listMessages(accountId: accountId, folder: path, unreadOnly: unreadOnly, limit: 80)
                }
            }

            if let sel = selectedMessageId, !messages.contains(where: { $0.id == sel }) {
                selectedMessageId = messages.first?.id
            } else if selectedMessageId == nil {
                selectedMessageId = messages.first?.id
            }
            if let mid = selectedMessageId {
                await loadMessageDetail(id: mid, allowRemote: false)
            } else {
                selectedDetail = nil
                threadMessages = []
            }
        } catch {
            statusError = error.localizedDescription
        }
    }

    func loadMessageDetail(id: String, allowRemote: Bool) async {
        let switchedMessage = selectedDetail?.summary.id != id
        aiSummary = nil
        aiTranslation = nil
        aiTodos = []
        aiError = nil
        if switchedMessage {
            showTranslationBar = false
            translationDisplayMode = .original
            activeTranslation = nil
            translationLoading = false
            translationError = nil
            pendingSystemTranslation = nil
        }
        do {
            let detail = try await client.readMessage(id: id, allowRemote: allowRemote)
            selectedDetail = detail
            threadMessages = (try? await client.getThread(messageId: id)) ?? []
            if !detail.summary.isRead {
                let updated = try? await client.setFlags(messageId: id, read: true)
                if let updated, let idx = messages.firstIndex(where: { $0.id == id }) {
                    messages[idx] = updated
                }
                if let st = try? await client.status() {
                    totalUnread = st.totalUnread
                    smartCounts = st.smartCounts
                    updateDockBadge(st.totalUnread)
                }
            }
        } catch {
            statusError = error.localizedDescription
        }
    }

    func copyOtp(_ code: String) {
        copyWithToast(value: code, label: l("toast.copied_otp"))
    }

    func copyTempAlias(_ address: String) {
        copyWithToast(value: address, label: l("toast.copied_alias"))
    }

    private func copyWithToast(value: String, label: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        withAnimation(.spring(response: 0.28, dampingFraction: 1.0)) {
            copiedToastLabel = label
            copiedToastValue = value
        }
        Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if copiedToastValue == value && copiedToastLabel == label {
                withAnimation(.spring(response: 0.28, dampingFraction: 1.0)) {
                    copiedToastLabel = nil
                    copiedToastValue = nil
                }
            }
        }
    }

    func toggleStar(_ msg: MessageSummary) async {
        if let updated = try? await client.setFlags(messageId: msg.id, starred: !msg.isStarred) {
            replaceMessage(updated)
            await refreshCounts()
        }
    }

    func toggleRead(_ msg: MessageSummary) async {
        if let updated = try? await client.setFlags(messageId: msg.id, read: !msg.isRead) {
            replaceMessage(updated)
            await refreshCounts()
        }
    }

    func archiveMessage(_ msg: MessageSummary) async {
        if (try? await client.moveMessage(messageId: msg.id, toFolder: "Archive")) != nil {
            messages.removeAll { $0.id == msg.id }
            if selectedMessageId == msg.id {
                selectedMessageId = messages.first?.id
                if let next = selectedMessageId {
                    await loadMessageDetail(id: next, allowRemote: false)
                } else {
                    selectedDetail = nil
                }
            }
            await refreshCounts()
        }
    }

    func deleteMessage(_ msg: MessageSummary) async {
        if (try? await client.deleteMessage(messageId: msg.id)) != nil {
            messages.removeAll { $0.id == msg.id }
            if selectedMessageId == msg.id {
                selectedMessageId = messages.first?.id
                if let next = selectedMessageId {
                    await loadMessageDetail(id: next, allowRemote: false)
                } else {
                    selectedDetail = nil
                }
            }
            await refreshCounts()
        }
    }

    func snoozeMessage(_ msg: MessageSummary, hours: Int) async {
        let until = Int64(Date().timeIntervalSince1970) + Int64(hours * 3600)
        if (try? await client.snoozeMessage(messageId: msg.id, untilTs: until)) != nil {
            messages.removeAll { $0.id == msg.id }
            await refreshCounts()
        }
    }

    func trustSenderAndReload(_ sender: String) async {
        try? await client.trustSender(sender)
        trustedSenders = (try? await client.listTrustedSenders()) ?? trustedSenders
        if let mid = selectedMessageId {
            await loadMessageDetail(id: mid, allowRemote: true)
        }
    }

    func untrustSender(_ sender: String) async {
        try? await client.untrustSender(sender)
        trustedSenders = (try? await client.listTrustedSenders()) ?? trustedSenders
    }

    func sendComposedEmail(sendAt: Date? = nil, followUpDays: Int? = nil) async -> Bool {
        let toAddrs = parseAddressList(composeState.to)
        guard !toAddrs.isEmpty else { return false }
        let ccAddrs = parseAddressList(composeState.cc)
        let acctId = composeState.accountId.isEmpty ? (accounts.first?.id ?? "work") : composeState.accountId
        let sendAtTs = sendAt.map { Int64($0.timeIntervalSince1970) }
        let followUpSecs = followUpDays.map { UInt64($0 * 86400) }

        do {
            let item = try await client.enqueueSend(
                accountId: acctId,
                to: toAddrs,
                cc: ccAddrs,
                subject: composeState.subject,
                textBody: composeState.body,
                inReplyTo: composeState.inReplyTo,
                undoWindowSecs: sendAtTs == nil ? settings.defaultUndoWindowSecs : nil,
                sendAtTs: sendAtTs,
                followUpAfterSecs: followUpSecs
            )
            if item.status == .undoWindow, let until = item.undoUntilTs {
                withAnimation(.spring(response: 0.32, dampingFraction: 0.92)) {
                    activeUndoToast = UndoToast(id: item.id, subject: item.subject, undoUntilTs: until)
                }
                let toastId = item.id
                let waitSecs = max(1, until - Int64(Date().timeIntervalSince1970) + 1)
                Task {
                    try? await Task.sleep(nanoseconds: UInt64(waitSecs) * 1_000_000_000)
                    if activeUndoToast?.id == toastId {
                        withAnimation(.spring(response: 0.3, dampingFraction: 1.0)) {
                            activeUndoToast = nil
                        }
                    }
                }
            }
            composeState = ComposeDraftState(accountId: acctId)
            await refreshCounts()
            return true
        } catch {
            statusError = error.localizedDescription
            return false
        }
    }

    func undoSend(outboxId: String) async {
        if (try? await client.cancelSend(outboxId: outboxId)) != nil {
            withAnimation(.spring(response: 0.28, dampingFraction: 1.0)) {
                if activeUndoToast?.id == outboxId {
                    activeUndoToast = nil
                }
            }
            outboxItems = (try? await client.listOutbox(pendingOnly: false)) ?? outboxItems
            if let sel = selectedOutboxId, !outboxItems.contains(where: { $0.id == sel }) {
                selectedOutboxId = outboxItems.first?.id
            }
            await refreshCounts()
        }
    }

    func prepareReply(detail: MessageDetail, replyAll: Bool) {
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
        composeState = ComposeDraftState(
            accountId: detail.summary.accountId,
            to: Array(Set(toList)).joined(separator: ", "),
            cc: replyAll ? detail.cc.map(\.address).joined(separator: ", ") : "",
            subject: subj,
            body: "\n\n\(quoteHeader)\n\(detail.textBody)",
            inReplyTo: detail.summary.messageIdHeader
        )
    }

    func downloadAndPreviewAttachment(messageId: String, partId: String) async {
        do {
            let res = try await client.downloadAttachment(messageId: messageId, partId: partId)
            guard let data = Data(base64Encoded: res.dataBase64) else { return }
            let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("plume-preview", isDirectory: true)
            try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
            let fileURL = tmpDir.appendingPathComponent(res.filename)
            try data.write(to: fileURL)
            NSWorkspace.shared.open(fileURL)
        } catch {
            statusError = error.localizedDescription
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

    func requestTranslation(
        for detail: MessageDetail,
        target: TranslationTargetLanguage? = nil,
        engine: TranslationEngine? = nil
    ) async {
        let resolvedEngine = engine ?? preferredTranslationEngine
        let resolvedTarget = target ?? EmailTranslationHelper.smartTargetLanguage(
            for: detail.summary.subject + "\n" + detail.textBody,
            preferredDefault: defaultTranslationTarget
        )

        showTranslationBar = true
        activeTranslationTarget = resolvedTarget
        activeTranslationEngine = resolvedEngine
        translationError = nil

        let cacheKey = "\(detail.summary.id)|\(resolvedEngine.rawValue)|\(resolvedTarget.rawValue)"
        if let cached = translationCache[cacheKey] {
            activeTranslation = cached
            translationLoading = false
            if translationDisplayMode == .original {
                translationDisplayMode = .bilingual
            }
            return
        }

        let paragraphs = EmailTranslationHelper.extractParagraphs(
            textBody: detail.textBody,
            fallbackHTML: detail.sanitizedHtml ?? detail.htmlBody
        )
        let subjectTrimmed = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        if paragraphs.isEmpty && subjectTrimmed.isEmpty {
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
                target: resolvedTarget
            )
            systemTranslationRequestNonce += 1
        } else {
            translationLoading = true
            pendingSystemTranslation = nil
            do {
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
                    sourceLanguageCode: nil,
                    targetLanguage: resolvedTarget,
                    translatedSubject: res.translatedSubject,
                    paragraphs: paired
                )
                translationCache[cacheKey] = result
                activeTranslation = result
                translationLoading = false
                if translationDisplayMode == .original {
                    translationDisplayMode = .bilingual
                }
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
        guard selectedMessageId == result.messageId else { return }
        activeTranslation = result
        translationLoading = false
        translationError = nil
        pendingSystemTranslation = nil
        if translationDisplayMode == .original {
            translationDisplayMode = .bilingual
        }
    }

    func failSystemTranslation(messageId: String, message: String) {
        guard selectedMessageId == messageId else { return }
        translationLoading = false
        translationError = message
        pendingSystemTranslation = nil
    }

    func dismissTranslation() {
        showTranslationBar = false
        translationDisplayMode = .original
        translationLoading = false
        translationError = nil
        pendingSystemTranslation = nil
    }

    // MARK: - AI Actions

    func runAiSummarize() async {
        guard let mid = selectedMessageId else { return }
        aiLoading = true
        aiError = nil
        defer { aiLoading = false }
        do {
            aiSummary = try await client.aiSummarize(messageId: mid)
        } catch {
            aiError = error.localizedDescription
        }
    }

    func runAiTranslate(lang: String) async {
        guard let mid = selectedMessageId else { return }
        aiLoading = true
        aiError = nil
        defer { aiLoading = false }
        do {
            aiTranslation = try await client.aiTranslate(messageId: mid, targetLanguage: lang)
        } catch {
            aiError = error.localizedDescription
        }
    }

    func runAiTodos() async {
        guard let mid = selectedMessageId else { return }
        aiLoading = true
        aiError = nil
        defer { aiLoading = false }
        do {
            aiTodos = try await client.aiExtractTodos(messageId: mid)
        } catch {
            aiError = error.localizedDescription
        }
    }

    func runAiDraftReply() async -> AiDraftReplyResult? {
        guard let mid = selectedMessageId else { return nil }
        aiLoading = true
        aiError = nil
        defer { aiLoading = false }
        do {
            return try await client.aiDraftReply(messageId: mid)
        } catch {
            aiError = error.localizedDescription
            return nil
        }
    }

    // MARK: - Temp Mail

    func createTempAlias(note: String, ttlSecs: UInt64) async {
        if let alias = try? await client.createTempAlias(note: note.isEmpty ? nil : note, ttlSecs: ttlSecs) {
            tempAliases.insert(alias, at: 0)
            selectedTempAliasId = alias.id
            tempMessages = []
            copyTempAlias(alias.address)
            await refreshCounts()
        }
    }

    func selectTempAlias(_ aliasId: String) async {
        selectedTempAliasId = aliasId
        tempMessages = (try? await client.listTempMessages(aliasId: aliasId)) ?? []
    }

    func deleteTempAlias(_ aliasId: String) async {
        try? await client.deleteTempAlias(id: aliasId)
        tempAliases.removeAll { $0.id == aliasId }
        if selectedTempAliasId == aliasId {
            selectedTempAliasId = tempAliases.first?.id
            if let next = selectedTempAliasId {
                tempMessages = (try? await client.listTempMessages(aliasId: next)) ?? []
            } else {
                tempMessages = []
            }
        }
        await refreshCounts()
    }

    func selectNextMessage(delta: Int) {
        guard !messages.isEmpty else { return }
        if let cur = selectedMessageId, let idx = messages.firstIndex(where: { $0.id == cur }) {
            let next = max(0, min(messages.count - 1, idx + delta))
            selectedMessageId = messages[next].id
        } else {
            selectedMessageId = messages.first?.id
        }
    }

    private func replaceMessage(_ updated: MessageSummary) {
        if let idx = messages.firstIndex(where: { $0.id == updated.id }) {
            messages[idx] = updated
        }
        if selectedDetail?.summary.id == updated.id {
            selectedDetail?.summary = updated
        }
    }

    private func refreshCounts() async {
        if let st = try? await client.status() {
            totalUnread = st.totalUnread
            smartCounts = st.smartCounts
            updateDockBadge(st.totalUnread)
        }
    }

    private func updateDockBadge(_ unread: UInt64) {
        NSApplication.shared.dockTile.badgeLabel = unread > 0 ? "\(unread)" : nil
    }

    private func startEventLoop() {
        eventTask?.cancel()
        eventTask = Task {
            let stream = await client.subscribeEvents()
            for await event in stream {
                handleEvent(event)
            }
        }
    }

    private func handleEvent(_ event: DaemonEvent) {
        switch event {
        case .countsUpdated(let unread, let counts):
            totalUnread = unread
            smartCounts = counts
            updateDockBadge(unread)
        case .verificationCodeDetected(let record):
            otpRecords.insert(record, at: 0)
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
            if settings.notificationsEnabled {
                NotificationService.shared.notifyNewMail(from: msg.from.displayLabel, subject: msg.subject, snippet: msg.snippet)
            }
            Task { await loadMessages() }
        case .outboxUpdated(let item):
            if let idx = outboxItems.firstIndex(where: { $0.id == item.id }) {
                outboxItems[idx] = item
            } else {
                outboxItems.insert(item, at: 0)
            }
        case .tempMailReceived(let aliasId, let msg):
            if selectedTempAliasId == aliasId {
                tempMessages.insert(msg, at: 0)
            }
            if let code = msg.otpCode, settings.autoCopyOtp {
                copyOtp(code)
            }
        case .snoozeExpired, .messageUpdated, .accountStateChanged:
            Task { await loadMessages() }
        default:
            break
        }
    }

    private func parseAddressList(_ raw: String) -> [EmailAddress] {
        raw.split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { EmailAddress(name: nil, address: $0) }
    }
}
