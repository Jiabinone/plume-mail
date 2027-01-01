import Foundation
import Testing
@testable import PlumeApp

@Suite("Compose Recipient Disclosure Tests")
struct ComposeRecipientDisclosureTests {
    @Test func emptyFieldsStartCollapsedAndFilledFieldsStayVisible() {
        #expect(!ComposeRecipientDisclosure.isVisible(value: "", isExpanded: false))
        #expect(!ComposeRecipientDisclosure.isVisible(value: " \n ", isExpanded: false))
        #expect(ComposeRecipientDisclosure.isVisible(value: "alex@example.com", isExpanded: false))
        #expect(ComposeRecipientDisclosure.isVisible(value: "alex@example.com", isExpanded: true))
    }

    @Test func sessionVisibilityRestoresOnlyFieldsWithRecipients() {
        #expect(!ComposeRecipientDisclosure.initiallyExpanded(value: ""))
        #expect(!ComposeRecipientDisclosure.initiallyExpanded(value: " \t\n"))
        #expect(ComposeRecipientDisclosure.initiallyExpanded(value: "alex@example.com"))
        #expect(ComposeRecipientDisclosure.initiallyExpanded(value: "alex@example.com, sam@example.com"))
    }

    @Test func recipientRowHasIndependentCcAndBccEntryPoints() throws {
        let source = try Self.viewSource(named: "ComposeGroupAutocompletePopoverView.swift")
        #expect(source.contains("@State private var showCcField: Bool"))
        #expect(source.contains("ComposeRecipientDisclosure.isVisible(value: store.composeState.cc"))
        #expect(source.contains("ComposeRecipientDisclosure.isVisible(value: store.composeState.bcc"))
        #expect(source.contains(".onChange(of: store.composeState.sessionId)"))
        #expect(source.contains("showCcField = ComposeRecipientDisclosure.initiallyExpanded(value: store.composeState.cc)"))
        #expect(source.contains(".onChange(of: store.composeState.cc)"))
        #expect(source.contains("compose.cc_toggle"))
        #expect(source.contains("compose.bcc_toggle"))
        #expect(source.contains("PlumeRecipientField("))
        #expect(source.contains("onExpandIntoBcc: { expandGroupIntoBcc($0) }"))
    }

    @Test func ccDisclosureCopyExistsInEnglishAndChinese() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/PlumeModels/Resources")
        for locale in ["en", "zh-Hans"] {
            let path = root.appendingPathComponent("\(locale).lproj/Localizable.strings")
            let strings = try String(contentsOf: path, encoding: .utf8)
            #expect(strings.contains("\"compose.cc_toggle\""))
            #expect(strings.contains("\"compose.cc_toggle_help\""))
        }
    }

    private static func viewSource(named fileName: String) throws -> String {
        let viewsDir = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Sources/PlumeApp/Views", isDirectory: true)
        return try String(contentsOf: viewsDir.appendingPathComponent(fileName), encoding: .utf8)
    }
}
