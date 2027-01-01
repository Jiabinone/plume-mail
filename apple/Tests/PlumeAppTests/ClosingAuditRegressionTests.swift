import AppKit
import Foundation
import Testing
import PlumeModels
@testable import PlumeAppCore
@testable import PlumeComposeUI
import PlumeProductivityKit
import PlumeReaderKit
@testable import PlumeApp

private actor ControlledSpotlightBackend: SpotlightIndexBackend {
    private var recordsById: [String: SpotlightSearchableRecord] = [:]
    private(set) var events: [String] = []
    private var pauseOnNextIndex = false
    private var pauseOnNextDelete = false
    private var indexEnteredContinuation: CheckedContinuation<Void, Never>?
    private var indexResumeContinuation: CheckedContinuation<Void, Never>?
    private var deleteEnteredContinuation: CheckedContinuation<Void, Never>?
    private var deleteResumeContinuation: CheckedContinuation<Void, Never>?

    func armPauseOnNextIndex() {
        pauseOnNextIndex = true
    }

    func armPauseOnNextDelete() {
        pauseOnNextDelete = true
    }

    func waitUntilIndexEntered() async {
        if events.contains("index-start") { return }
        await withCheckedContinuation { cont in
            indexEnteredContinuation = cont
        }
    }

    func resumeIndex() {
        indexResumeContinuation?.resume()
        indexResumeContinuation = nil
    }

    func waitUntilDeleteEntered() async {
        if events.contains("delete-start") { return }
        await withCheckedContinuation { cont in
            deleteEnteredContinuation = cont
        }
    }

    func resumeDelete() {
        deleteResumeContinuation?.resume()
        deleteResumeContinuation = nil
    }

    func index(records: [SpotlightSearchableRecord]) async throws {
        events.append("index-start")
        if pauseOnNextIndex {
            pauseOnNextIndex = false
            indexEnteredContinuation?.resume()
            indexEnteredContinuation = nil
            await withCheckedContinuation { cont in
                indexResumeContinuation = cont
            }
        }
        for record in records {
            recordsById[record.uniqueIdentifier] = record
        }
        events.append("index-end")
    }

    func delete(identifiers: [String]) async throws {
        events.append("delete-start")
        if pauseOnNextDelete {
            pauseOnNextDelete = false
            deleteEnteredContinuation?.resume()
            deleteEnteredContinuation = nil
            await withCheckedContinuation { cont in
                deleteResumeContinuation = cont
            }
        }
        for id in identifiers {
            recordsById.removeValue(forKey: id)
        }
        events.append("delete-end")
    }

    func deleteAll() async throws {
        events.append("deleteAll")
        recordsById.removeAll()
    }

    func recordCount() -> Int {
        recordsById.count
    }

    func recordedEvents() -> [String] {
        events
    }
}

private func makeSpotlightTestMessage(id: String, subject: String) -> MessageSummary {
    MessageSummary(
        id: id,
        accountId: "acc-1",
        folderPath: "INBOX",
        uid: 1,
        threadId: "thread-\(id)",
        subject: subject,
        from: EmailAddress(name: "Alice", address: "alice@example.com"),
        to: [EmailAddress(name: "Bob", address: "bob@example.com")],
        dateTs: 1_767_168_000,
        snippet: "Snippet for \(subject)",
        isRead: false,
        isStarred: false,
        isDraft: false,
        hasAttachments: false,
        needsReply: false
    )
}

@Suite("Closing Audit Regression Tests", .serialized)
struct ClosingAuditRegressionTests {
    @Test func buildMacOSAppScriptIncludesRemindersUsageDescriptions() throws {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let repoRoot = testFileURL
            .deletingLastPathComponent() // PlumeAppTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // apple
            .deletingLastPathComponent() // repo root
        let scriptURL = repoRoot.appendingPathComponent("scripts/build-macos-app.sh")
        let script = try String(contentsOf: scriptURL, encoding: .utf8)

        #expect(script.contains("<key>NSRemindersFullAccessUsageDescription</key>"))
        #expect(script.contains("<key>NSRemindersUsageDescription</key>"))
    }

    @Test @MainActor func spotlightDisableMidFlightDoesNotOverwriteClearedStateOrRaceDeleteAll() async {
        let suiteName = "com.plume.tests.spotlight.race.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = ControlledSpotlightBackend()
        let service = SpotlightIndexingService(defaults: defaults, isDemoMode: false, backend: backend)
        await backend.armPauseOnNextIndex()

        let messages = [
            makeSpotlightTestMessage(id: "m-1", subject: "Quarterly Roadmap"),
            makeSpotlightTestMessage(id: "m-2", subject: "Launch Checklist"),
        ]

        let syncTask = Task { @MainActor in
            await service.syncMessages(messages, localeCode: "en")
        }

        await backend.waitUntilIndexEntered()
        #expect(service.isIndexing == true)

        let disableTask = Task { @MainActor in
            await service.setEnabled(false, messages: messages, localeCode: "en")
        }

        // Let setEnabled(false) enqueue clearIndex while syncMessages is suspended in backend.index
        await Task.yield()
        #expect(service.preferences.isEnabled == false)
        #expect(service.isIndexing == true)

        await backend.resumeIndex()
        await syncTask.value
        await disableTask.value

        #expect(service.isIndexing == false)
        #expect(service.preferences.isEnabled == false)
        #expect(service.indexedCount == 0)
        #expect(service.lastIndexedAt == nil)
        #expect(await backend.recordCount() == 0)
        #expect(await backend.recordedEvents() == ["index-start", "index-end", "deleteAll"])
    }

    @Test @MainActor func spotlightClearDuringDeleteSkipsSubsequentStaleIndexCall() async {
        let suiteName = "com.plume.tests.spotlight.deleteRace.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let backend = ControlledSpotlightBackend()
        let service = SpotlightIndexingService(defaults: defaults, isDemoMode: false, backend: backend)

        let initial = [makeSpotlightTestMessage(id: "m-old", subject: "Old Message")]
        await service.syncMessages(initial, localeCode: "en")
        #expect(service.indexedCount == 1)

        await backend.armPauseOnNextDelete()
        let replacement = [makeSpotlightTestMessage(id: "m-new", subject: "New Message")]
        let syncTask = Task { @MainActor in
            await service.syncMessages(replacement, localeCode: "en")
        }

        await backend.waitUntilDeleteEntered()
        let clearTask = Task { @MainActor in
            await service.clearIndex()
        }
        await Task.yield()

        await backend.resumeDelete()
        await syncTask.value
        await clearTask.value

        let events = await backend.recordedEvents()
        #expect(events == ["index-start", "index-end", "delete-start", "delete-end", "deleteAll"])
        #expect(service.indexedCount == 0)
        #expect(service.isIndexing == false)
        #expect(await backend.recordCount() == 0)
    }

    @Test @MainActor func readAloudServiceIsolatesSpeedPersistenceInDemoMode() {
        let suiteName = "com.plume.tests.readAloud.demo.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        EmailReadAloudSpeed.x1_5.save(to: defaults, isDemoMode: false)
        #expect(EmailReadAloudSpeed.loadSaved(from: defaults, isDemoMode: false) == .x1_5)

        // Direct demo init must ignore persisted speed and never overwrite UserDefaults
        let demoService = EmailReadAloudService(defaults: defaults, isDemoMode: true)
        #expect(demoService.speed == .x1_0)
        demoService.setSpeed(.x2_0)
        #expect(demoService.speed == .x2_0)
        #expect(EmailReadAloudSpeed.loadSaved(from: defaults, isDemoMode: false) == .x1_5)

        // Runtime switch into demo mode must isolate subsequent speed mutations
        let runtimeService = EmailReadAloudService(defaults: defaults, isDemoMode: false)
        #expect(runtimeService.speed == .x1_5)
        runtimeService.configureForDemoIfNeeded(isDemo: true)
        #expect(runtimeService.isDemoMode == true)
        #expect(runtimeService.speed == .x1_0)
        runtimeService.setSpeed(.x0_85)
        #expect(runtimeService.speed == .x0_85)
        #expect(EmailReadAloudSpeed.loadSaved(from: defaults, isDemoMode: false) == .x1_5)
    }

    @Test func actionTaskStoreExposesDistinctStorageURLForDemoMode() {
        let prodURL = EmailActionTaskStore.defaultStorageURL(
            environment: [:],
            isDemoMode: false,
            commandLineArguments: ["PlumeApp"],
            pid: 4242
        )
        let demoURL = EmailActionTaskStore.defaultStorageURL(
            environment: [:],
            isDemoMode: true,
            commandLineArguments: ["PlumeApp"],
            pid: 4242
        )

        #expect(prodURL != demoURL)
        #expect(demoURL.path.contains("plume-demo-4242"))

        let store = EmailActionTaskStore(storageURL: demoURL)
        #expect(store.storageURL == demoURL)
    }

    @Test func sentOldestUnansweredUsesUrgencyFlatListWhileNewestSentUsesDateGrouping() {
        #expect(MessageListView.shouldUseUrgencyFlatList(
            isFollowUpView: false,
            followUpSort: .mostUrgent,
            isSnoozedView: false,
            snoozedSort: .soonestWake,
            isSentView: true,
            sentSort: .oldestUnanswered
        ) == true)

        #expect(MessageListView.shouldUseUrgencyFlatList(
            isFollowUpView: false,
            followUpSort: .mostUrgent,
            isSnoozedView: false,
            snoozedSort: .soonestWake,
            isSentView: true,
            sentSort: .newestSent
        ) == false)

        #expect(MessageListView.shouldUseUrgencyFlatList(
            isFollowUpView: true,
            followUpSort: .mostUrgent,
            isSnoozedView: false,
            snoozedSort: .soonestWake,
            isSentView: false,
            sentSort: .oldestUnanswered
        ) == true)

        #expect(MessageListView.shouldUseUrgencyFlatList(
            isFollowUpView: false,
            followUpSort: .mostUrgent,
            isSnoozedView: true,
            snoozedSort: .soonestWake,
            isSentView: false,
            sentSort: .oldestUnanswered
        ) == true)
    }

    @Test @MainActor func composeSlashKeyMonitorRequiresEditableBodyTextViewAndRejectsFieldEditors() {
        let bodyText = "Hi Alice,\n\n/thanks"

        #expect(ComposeSlashSnippetBarView.isBodyEditorResponder(nil, bodyText: bodyText) == false)
        #expect(ComposeSlashSnippetBarView.isBodyEditorResponder(NSView(), bodyText: bodyText) == false)

        let fieldEditor = NSTextView()
        fieldEditor.isEditable = true
        fieldEditor.isFieldEditor = true
        fieldEditor.string = bodyText
        #expect(ComposeSlashSnippetBarView.isBodyEditorResponder(fieldEditor, bodyText: bodyText) == false)

        let readOnlyEditor = NSTextView()
        readOnlyEditor.isEditable = false
        readOnlyEditor.isFieldEditor = false
        readOnlyEditor.string = bodyText
        #expect(ComposeSlashSnippetBarView.isBodyEditorResponder(readOnlyEditor, bodyText: bodyText) == false)

        let otherTextView = NSTextView()
        otherTextView.isEditable = true
        otherTextView.isFieldEditor = false
        otherTextView.string = "Subject line"
        #expect(ComposeSlashSnippetBarView.isBodyEditorResponder(otherTextView, bodyText: bodyText) == false)

        let bodyEditor = NSTextView()
        bodyEditor.isEditable = true
        bodyEditor.isFieldEditor = false
        bodyEditor.string = bodyText
        #expect(ComposeSlashSnippetBarView.isBodyEditorResponder(bodyEditor, bodyText: bodyText) == true)
    }
}
