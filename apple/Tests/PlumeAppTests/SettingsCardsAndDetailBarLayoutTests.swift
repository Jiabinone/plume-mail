import AppKit
import Foundation
import SwiftUI
import Testing
@testable import PlumeApp
import PlumeModels
@testable import PlumeAppCore
@testable import PlumeProductivityUI

@Suite("Settings Cards Wrap & Detail Action Bar Layout Tests")
struct SettingsCardsAndDetailBarLayoutTests {
    private static func viewSource(named fileName: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let sourcesDir = testFileURL
            .deletingLastPathComponent() // PlumeAppTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // apple
            .appendingPathComponent("Sources", isDirectory: true)
        let targetDirs = try FileManager.default.contentsOfDirectory(
            at: sourcesDir,
            includingPropertiesForKeys: nil
        )
        for targetDir in targetDirs {
            let candidate = targetDir
                .appendingPathComponent("Views", isDirectory: true)
                .appendingPathComponent(fileName)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return try String(contentsOf: candidate, encoding: .utf8)
            }
        }
        return try String(
            contentsOf: sourcesDir.appendingPathComponent("PlumeApp/Views/\(fileName)"),
            encoding: .utf8
        )
    }

    private static func extractSlice(from source: String, startToken: String, endToken: String) -> String? {
        guard let startRange = source.range(of: startToken),
              let endRange = source.range(of: endToken, range: startRange.upperBound..<source.endIndex)
        else {
            return nil
        }
        return String(source[startRange.lowerBound..<endRange.lowerBound])
    }

    @MainActor
    private static func measureFittingSize<V: View>(_ view: V, width: CGFloat) -> CGSize {
        let hosted = view.frame(width: width, alignment: .topLeading)
        let hostingView = NSHostingView(rootView: hosted)
        hostingView.layoutSubtreeIfNeeded()
        return hostingView.fittingSize
    }

    private static func makeHtmlMessageDetail(id: String = "msg-html-dark-1") -> MessageDetail {
        let summary = MessageSummary(
            id: id,
            accountId: "acc-1",
            folderPath: "INBOX",
            uid: 101,
            messageIdHeader: "<html-1@example.com>",
            threadId: "thr-html-1",
            subject: "Quarterly Architecture Review & Release Readiness",
            from: EmailAddress(name: "Engineering Lead", address: "lead@example.com"),
            to: [EmailAddress(name: "Team", address: "team@example.com")],
            dateTs: 1_735_276_800,
            snippet: "Please review the attached release checklist.",
            isRead: false,
            isStarred: true,
            isDraft: false,
            hasAttachments: false,
            needsReply: true
        )
        return MessageDetail(
            summary: summary,
            cc: [],
            inReplyTo: nil,
            references: [],
            textBody: "Plain fallback",
            htmlBody: "<html><body><p>Quarterly review</p></body></html>"
        )
    }

    // MARK: - Settings Cards Anti-Truncation

    @Test func outOfOfficeAndContactsSettingsCardsAllowMultiLineWrappingWithoutLineLimit() throws {
        let oooSource = try Self.viewSource(named: "OutOfOfficeStudioSheetView.swift")
        let contactsSource = try Self.viewSource(named: "ContactsDirectorySheetView.swift")

        guard let oooCard = Self.extractSlice(
            from: oooSource,
            startToken: "struct OutOfOfficeSettingsCard: View",
            endToken: "// MARK: - Out-of-Office Studio Sheet"
        ) else {
            Issue.record("Could not locate OutOfOfficeSettingsCard")
            return
        }

        guard let contactsCard = Self.extractSlice(
            from: contactsSource,
            startToken: "struct ContactsDirectorySettingsCard: View",
            endToken: "struct ContactsDirectorySheetView: View"
        ) else {
            Issue.record("Could not locate ContactsDirectorySettingsCard")
            return
        }

        #expect(!oooCard.contains(".lineLimit(2)"))
        #expect(oooCard.contains(".fixedSize(horizontal: false, vertical: true)"))
        #expect(oooCard.contains(".layoutPriority(1)"))

        #expect(!contactsCard.contains(".lineLimit(2)"))
        #expect(contactsCard.contains(".fixedSize(horizontal: false, vertical: true)"))
        #expect(contactsCard.contains(".layoutPriority(1)"))
    }

    @Test @MainActor func settingsCardsExpandVerticallyInNarrowWidthWithoutLineLimitTruncation() {
        let store = AppStore()
        for locale in ["en", "zh-Hans"] {
            store.launchLanguageOverride = AppLanguage.from(code: locale)

            let oooNarrow = Self.measureFittingSize(
                OutOfOfficeSettingsCard(store: store, showSheet: .constant(false))
                    .environment(\.plumePalette, .light),
                width: 340
            )
            let oooWide = Self.measureFittingSize(
                OutOfOfficeSettingsCard(store: store, showSheet: .constant(false))
                    .environment(\.plumePalette, .light),
                width: 760
            )
            #expect(oooNarrow.height > oooWide.height)

            let contactsNarrow = Self.measureFittingSize(
                ContactsDirectorySettingsCard(store: store, showSheet: .constant(false))
                    .environment(\.plumePalette, .light),
                width: 340
            )
            let contactsWide = Self.measureFittingSize(
                ContactsDirectorySettingsCard(store: store, showSheet: .constant(false))
                    .environment(\.plumePalette, .light),
                width: 760
            )
            #expect(contactsNarrow.height > contactsWide.height)
        }
    }

    @Test func settingsCardSubtitleLocalizationHasEnAndZhParity() {
        let enOoo = OutOfOfficeL10n.string("ooo.settings.card_subtitle", localeCode: "en")
        let zhOoo = OutOfOfficeL10n.string("ooo.settings.card_subtitle", localeCode: "zh-Hans")
        #expect(!enOoo.isEmpty && enOoo != "ooo.settings.card_subtitle")
        #expect(!zhOoo.isEmpty && zhOoo != "ooo.settings.card_subtitle")
        #expect(enOoo != zhOoo)

        let enContacts = ContactsDirectoryL10n.string("contacts.settings.card_subtitle", localeCode: "en")
        let zhContacts = ContactsDirectoryL10n.string("contacts.settings.card_subtitle", localeCode: "zh-Hans")
        #expect(!enContacts.isEmpty && enContacts != "contacts.settings.card_subtitle")
        #expect(!zhContacts.isEmpty && zhContacts != "contacts.settings.card_subtitle")
        #expect(enContacts != zhContacts)
    }

    // MARK: - Detail Action Bar Compact Single-Line Tier & File Line Budget

    @Test func detailActionBarIncludesCompactSingleLineTierAndRespectsLineRedline() throws {
        let source = try Self.viewSource(named: "MessageDetailView+Header.swift")
        let lineCount = source.split(separator: "\n", omittingEmptySubsequences: false).count
        #expect(lineCount <= 800, "MessageDetailView+Header.swift has \(lineCount) lines, exceeding 800-line redline")

        guard let actionBar = Self.extractSlice(
            from: source,
            startToken: "func detailActionBar(",
            endToken: "private func detailActionReplyCluster"
        ) else {
            Issue.record("Could not locate detailActionBar")
            return
        }

        // Standard horizontal padding must be inside ViewThatFits branches, not outside after .animation(...)
        guard let viewThatFitsEnd = actionBar.range(of: ".animation(PlumeMotion.adaptive") else {
            Issue.record("Missing animation modifiers in detailActionBar")
            return
        }
        let afterViewThatFits = actionBar[viewThatFitsEnd.lowerBound...]
        #expect(!afterViewThatFits.contains(".padding(.horizontal, PlumeMetrics.space5)"))
        #expect(afterViewThatFits.contains(".padding(.vertical, PlumeMetrics.space2)"))

        let beforeAnimation = actionBar[..<viewThatFitsEnd.lowerBound]
        guard let fullRange = beforeAnimation.range(of: "showPaperToggleLabel: true"),
              let iconOnlyRange = beforeAnimation.range(of: "showPaperToggleLabel: false", range: fullRange.upperBound..<beforeAnimation.endIndex),
              let compactRange = beforeAnimation.range(of: "compact: true", range: iconOnlyRange.upperBound..<beforeAnimation.endIndex),
              let twoLineVStackRange = beforeAnimation.range(of: "VStack(alignment: .leading, spacing: PlumeMetrics.space1)", range: compactRange.upperBound..<beforeAnimation.endIndex)
        else {
            Issue.record("Expected 4 ViewThatFits tiers in order: full -> icon-only -> compact single-line -> 2-line VStack")
            return
        }
        #expect(fullRange.lowerBound < iconOnlyRange.lowerBound)
        #expect(iconOnlyRange.lowerBound < compactRange.lowerBound)
        #expect(compactRange.lowerBound < twoLineVStackRange.lowerBound)

        let twoLineBranch = beforeAnimation[twoLineVStackRange.lowerBound...]
        #expect(twoLineBranch.contains(".padding(.horizontal, PlumeMetrics.space5)"))

        guard let singleLineHelper = Self.extractSlice(
            from: source,
            startToken: "private func singleLineDetailActionBar(",
            endToken: "private func detailActionUtilityCluster"
        ) else {
            Issue.record("Could not locate singleLineDetailActionBar")
            return
        }
        #expect(singleLineHelper.contains("compact: Bool = false"))
        #expect(singleLineHelper.contains("let clusterSpacing: CGFloat = compact ? 1 : PlumeMetrics.space1"))
        #expect(singleLineHelper.contains("HStack(spacing: clusterSpacing)"))
        #expect(singleLineHelper.contains("Spacer(minLength: compact ? PlumeMetrics.space1 : PlumeMetrics.space2)"))
        #expect(singleLineHelper.contains(".padding(.horizontal, compact ? PlumeMetrics.space3 : PlumeMetrics.space5)"))
    }

    @Test @MainActor func detailActionBarStaysSingleLineIn1200DarkEnHtmlModeAndWrapsOnlyWhenVeryNarrow() {
        let store = AppStore()
        store.launchLanguageOverride = .en
        let detail = Self.makeHtmlMessageDetail()
        let detailView = MessageDetailView(store: store)

        let barView = detailView.detailActionBar(
            detail,
            showingHtmlBody: true,
            effectiveForceLightPaper: false,
            autoRecommendedLightPaper: true,
            hasHiddenStructuredCards: false
        )
        .environment(\.plumePalette, .dark)

        let wideHeight = Self.measureFittingSize(barView, width: 920).height
        let window1200DetailHeight = Self.measureFittingSize(barView, width: 620).height
        let veryNarrowHeight = Self.measureFittingSize(barView, width: 360).height

        #expect(window1200DetailHeight <= wideHeight + 2, "Expected 1200px-window detail bar (620pt) to remain single-line (\(window1200DetailHeight)pt vs wide \(wideHeight)pt)")
        #expect(veryNarrowHeight > wideHeight + 16, "Expected very narrow width (360pt) to fall back to 2-line layout (\(veryNarrowHeight)pt vs wide \(wideHeight)pt)")
    }
}
