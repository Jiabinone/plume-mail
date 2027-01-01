import CoreGraphics
import Foundation
import Testing
@testable import PlumeApp
import PlumeModels
@testable import PlumeAppCore
import PlumeComposeKit

@Suite("Compose Autocomplete Merged Layout Tests")
struct ComposeAutocompleteMergedLayoutTests {
    private static func viewSource(named fileName: String) throws -> String {
        let testFileURL = URL(fileURLWithPath: #filePath)
        let viewsDir = testFileURL
            .deletingLastPathComponent() // PlumeAppTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // apple
            .appendingPathComponent("Sources/PlumeApp/Views", isDirectory: true)
        return try String(contentsOf: viewsDir.appendingPathComponent(fileName), encoding: .utf8)
    }

    @Test func layoutConstantsMatchMergedPopoverContract() {
        #expect(ComposeAutocompleteMergedLayout.mergedWidth == 400)
        #expect(ComposeAutocompleteMergedLayout.maxScrollHeight == 320)
        #expect(ComposeAutocompleteMergedLayout.groupRowID(0) == "group-0")
        #expect(ComposeAutocompleteMergedLayout.groupRowID(4) == "group-4")
        #expect(ComposeAutocompleteMergedLayout.contactRowID(0) == "contact-0")
        #expect(ComposeAutocompleteMergedLayout.contactRowID(5) == "contact-5")
    }

    @Test func clampHighlightedIndexHandlesEmptyNegativeInRangeAndOverflow() {
        // Empty lists
        #expect(ComposeAutocompleteMergedLayout.clampHighlightedIndex(0, groupCount: 0, contactCount: 0) == 0)
        #expect(ComposeAutocompleteMergedLayout.clampHighlightedIndex(-2, groupCount: 0, contactCount: 0) == 0)
        #expect(ComposeAutocompleteMergedLayout.clampHighlightedIndex(5, groupCount: 0, contactCount: 0) == 0)

        // Negative counts
        #expect(ComposeAutocompleteMergedLayout.clampHighlightedIndex(2, groupCount: -1, contactCount: -2) == 0)

        // Negative index
        #expect(ComposeAutocompleteMergedLayout.clampHighlightedIndex(-1, groupCount: 2, contactCount: 3) == 0)
        #expect(ComposeAutocompleteMergedLayout.clampHighlightedIndex(-99, groupCount: 0, contactCount: 3) == 0)

        // In-range across groups and contacts
        for idx in 0..<5 {
            #expect(ComposeAutocompleteMergedLayout.clampHighlightedIndex(idx, groupCount: 2, contactCount: 3) == idx)
        }

        // Out-of-range overflow
        #expect(ComposeAutocompleteMergedLayout.clampHighlightedIndex(5, groupCount: 2, contactCount: 3) == 4)
        #expect(ComposeAutocompleteMergedLayout.clampHighlightedIndex(99, groupCount: 1, contactCount: 1) == 1)
    }

    @Test func targetScrollIDCoversEmptyGroupContactBoundariesAndOverflow() {
        // Empty
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 0, groupCount: 0, contactCount: 0) == nil)
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 3, groupCount: -1, contactCount: 0) == nil)

        // Group-only
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 0, groupCount: 2, contactCount: 0) == "group-0")
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 1, groupCount: 2, contactCount: 0) == "group-1")
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 5, groupCount: 2, contactCount: 0) == "group-1")

        // Contact-only
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 0, groupCount: 0, contactCount: 3) == "contact-0")
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 2, groupCount: 0, contactCount: 3) == "contact-2")
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 10, groupCount: 0, contactCount: 3) == "contact-2")

        // Combined groups + contacts boundaries & overflow
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: -3, groupCount: 2, contactCount: 3) == "group-0")
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 0, groupCount: 2, contactCount: 3) == "group-0")
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 1, groupCount: 2, contactCount: 3) == "group-1")
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 2, groupCount: 2, contactCount: 3) == "contact-0")
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 4, groupCount: 2, contactCount: 3) == "contact-2")
        #expect(ComposeAutocompleteMergedLayout.targetScrollID(highlightedIndex: 9, groupCount: 2, contactCount: 3) == "contact-2")
    }

    @Test func mergedFooterHintLocalizationKeysHaveEnAndZhParity() {
        let keys = [
            "compose.contacts.hint.navigate",
            "compose.contacts.hint.insert",
            "compose.contacts.hint.dismiss",
        ]
        for locale in ["en", "zh-Hans"] {
            for key in keys {
                let value = ComposeProductivityL10n.string(key, localeCode: locale)
                #expect(!value.isEmpty)
                #expect(value != key)
            }
        }
    }

    @Test func mergedPopoverAndHeaderWiringFollowScrollAndChromeContract() throws {
        let headerSource = try Self.viewSource(named: "ComposeWindowView+Header.swift")
        let groupSource = try Self.viewSource(named: "ComposeGroupAutocompletePopoverView.swift")
        let contactSource = try Self.viewSource(named: "ContactAutocompletePopoverView.swift")
        let mergedSource = try Self.viewSource(named: "ComposeAutocompleteMergedPopoverView.swift")

        #expect(headerSource.contains("ComposeAutocompleteMergedPopoverView("))
        #expect(headerSource.contains("ComposeAutocompleteMergedLayout.clampHighlightedIndex"))
        #expect(headerSource.contains("ComposeGroupAutocompletePopoverView("))
        #expect(headerSource.contains("ContactAutocompletePopoverView("))

        #expect(groupSource.contains("var showsChrome: Bool = true"))
        #expect(groupSource.contains("ComposeAutocompleteMergedLayout.groupRowID(index)"))

        #expect(contactSource.contains("var showsChrome: Bool = true"))
        #expect(contactSource.contains("ComposeAutocompleteMergedLayout.contactRowID(index)"))

        #expect(mergedSource.contains("ScrollViewReader"))
        #expect(mergedSource.contains("ScrollView(.vertical)"))
        #expect(mergedSource.contains("ComposeAutocompleteMergedLayout.maxScrollHeight"))
        #expect(mergedSource.contains(".fixedSize(horizontal: false, vertical: true)"))
        #expect(mergedSource.contains("PlumeMotion.keyboard"))
        #expect(mergedSource.contains("showsChrome: false"))
        #expect(mergedSource.contains("palette.borderSubtle"))
    }
}
