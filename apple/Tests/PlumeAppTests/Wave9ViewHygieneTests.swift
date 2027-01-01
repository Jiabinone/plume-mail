import Foundation
import Testing
import PlumeModels
import PlumeAppCore

@Suite("Wave 9 View Hygiene Tests")
struct Wave9ViewHygieneTests {
    private static func viewSource(named fileName: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let sourcesDir = testFileURL
            .deletingLastPathComponent() // PlumeAppTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // apple
            .appendingPathComponent("Sources", isDirectory: true)
        let stem = (fileName as NSString).deletingPathExtension
        let extPrefix = "\(stem)+"
        let targetDirs = try FileManager.default.contentsOfDirectory(
            at: sourcesDir,
            includingPropertiesForKeys: nil
        )
        var matching: [URL] = []
        for targetDir in targetDirs {
            let viewsDir = targetDir.appendingPathComponent("Views", isDirectory: true)
            guard let entries = try? FileManager.default.contentsOfDirectory(
                at: viewsDir,
                includingPropertiesForKeys: nil
            ) else { continue }
            for url in entries {
                let name = url.lastPathComponent
                if name == fileName || (name.hasPrefix(extPrefix) && name.hasSuffix(".swift")) {
                    matching.append(url)
                }
            }
        }
        matching.sort { $0.lastPathComponent < $1.lastPathComponent }
        return try matching
            .map { try String(contentsOf: $0, encoding: .utf8) }
            .joined(separator: "\n")
    }

    // MARK: - Formatter Reuse

    @Test @MainActor func relativeTimeFormatterShortStyleReusesInstancesAndFormatsEnAndZh() {
        let enShortFirst = PlumeRelativeTimeFormatter.formatter(localeCode: "en", unitsStyle: .short)
        let enShortSecond = PlumeRelativeTimeFormatter.formatter(localeCode: "en", unitsStyle: .short)
        let enAbbrev = PlumeRelativeTimeFormatter.formatter(localeCode: "en", unitsStyle: .abbreviated)
        let zhShort = PlumeRelativeTimeFormatter.formatter(localeCode: "zh-Hans", unitsStyle: .short)

        #expect(enShortFirst === enShortSecond)
        #expect(enShortFirst !== enAbbrev)
        #expect(zhShort !== enShortFirst)
        #expect(zhShort === PlumeRelativeTimeFormatter.formatter(localeCode: "zh-Hans", unitsStyle: .short))

        let reference = Date(timeIntervalSince1970: 1_767_000_000)
        let scheduledSendAt = reference.addingTimeInterval(2 * 60 * 60)

        let enText = PlumeRelativeTimeFormatter.string(
            for: scheduledSendAt,
            relativeTo: reference,
            localeCode: "en",
            unitsStyle: .short
        )
        let zhText = PlumeRelativeTimeFormatter.string(
            for: scheduledSendAt,
            relativeTo: reference,
            localeCode: "zh-Hans",
            unitsStyle: .short
        )

        #expect(!enText.isEmpty)
        #expect(!zhText.isEmpty)
        #expect(enText != zhText)
        #expect(enText.contains("2"))
        #expect(zhText.contains("2"))
    }

    @Test func messageDetailViewReusesRelativeTimeFormatterAndPlumeMotionTransitions() throws {
        let source = try Self.viewSource(named: "MessageDetailView.swift")

        #expect(!source.contains("RelativeDateTimeFormatter()"))
        #expect(source.contains("PlumeRelativeTimeFormatter.string("))
        #expect(source.contains("unitsStyle: .short"))

        // Inline reduceMotion opacity/scale branches should use PlumeMotion helpers instead.
        #expect(!source.contains("reduceMotion\n                            ? .opacity"))
        #expect(source.contains("PlumeMotion.scaleRevealTransition(anchor: .trailing, reduceMotion: reduceMotion)"))
    }

    // MARK: - Sync Progress Reduce Motion Hygiene

    @Test func syncProgressTrackGuardsOnAppearAndHandlesLiveReduceMotionChanges() throws {
        let source = try Self.viewSource(named: "SyncProgressViews.swift")

        #expect(source.contains(".onChange(of: reduceMotion)"))
        #expect(source.contains("guard !reduceMotion"))
        #expect(source.contains("PlumeMotion.perform(PlumeMotion.keyboard)"))
    }

    // MARK: - Cancellable Focus & Responder Dispatch Hygiene

    @Test func composeWindowGuardsAllMainQueueAsyncCallbacksAgainstStaleWindowsAndViews() throws {
        let source = try Self.viewSource(named: "ComposeWindowView.swift")

        #expect(!source.contains("DispatchQueue.main.async {"))
        #expect(source.contains("[weak textView"))
        #expect(source.contains("[weak view, weak coordinator]"))
        #expect(source.contains("window.isVisible"))
        #expect(source.contains("dismantleNSView"))
        #expect(source.contains("coordinator.pendingChromeWorkItem = nil"))
        // Regression guard: DispatchWorkItem must never strongly self-capture itself.
        #expect(!source.contains("var workItem: DispatchWorkItem?"))
        #expect(!source.contains("guard let workItem"))
        #expect(!source.contains("!workItem.isCancelled"))
    }

    @Test func quickReplyBarUsesCancellableFocusWorkItemWithWindowAndLifecycleGuards() throws {
        let source = try Self.viewSource(named: "QuickReplyBarView.swift")

        #expect(!source.contains("DispatchQueue.main.async {"))
        #expect(source.contains("DispatchWorkItem"))
        #expect(source.contains("pendingFocusWorkItem?.cancel()"))
        #expect(source.contains(".onDisappear"))
        #expect(source.contains("window.isVisible"))
        #expect(source.contains("store.selectedMessageId == targetMessageId"))
        #expect(!source.contains("messageId == targetMessageId"))
        // Regression guard: scheduleEditorFocus must not self-capture workItem.
        #expect(!source.contains("var workItem: DispatchWorkItem?"))
        #expect(!source.contains("guard let workItem"))
        #expect(!source.contains("!workItem.isCancelled"))
    }

    // MARK: - Compose Default 660px Footer Toolbar Labels (EN & ZH-Hans)

    @Test func composeFooterToolbarLabelsHaveEnAndZhParityAndNoLineBreaks() {
        let keys = [
            "compose.templates.button",
            "compose.polish.button",
            "compose.translate.button",
            "compose.schedule",
            "compose.send",
            "compose.confirm_schedule",
        ]

        for locale in ["en", "zh-Hans"] {
            for key in keys {
                let value = L10n.string(key, localeCode: locale)
                #expect(!value.isEmpty, "Missing \(key) for \(locale)")
                #expect(value != key, "Untranslated \(key) for \(locale)")
                #expect(!value.contains("\n"), "Unexpected newline in \(key) for \(locale)")
            }

            let followUpToggle = L10n.format("compose.followup_toggle", localeCode: locale, Int64(3))
            let followUpDays = L10n.format("compose.followup_days", localeCode: locale, Int64(3))
            #expect(!followUpToggle.isEmpty)
            #expect(!followUpDays.isEmpty)
            #expect(!followUpToggle.contains("\n"))
            #expect(!followUpDays.contains("\n"))
        }
    }
}
