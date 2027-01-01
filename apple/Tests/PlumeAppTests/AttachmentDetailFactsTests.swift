import AppKit
import PlumeModels
import SwiftUI
import Testing
@testable import PlumeApp

@Suite("附件详情信息")
struct AttachmentDetailFactsTests {
    @Test
    func parameterizedContentTypeUsesNormalizedMainTypeAndPreservesOriginal() {
        let report = AttachmentSafetyAnalyzer.assess(
            filename: "invite.ics",
            contentType: "text/calendar; charset=UTF-8"
        )
        let facts = AttachmentDetailFacts(report: report, rawContentType: "text/calendar; charset=UTF-8")

        #expect(facts.displayType == "text/calendar")
        #expect(facts.fullContentType == "text/calendar; charset=UTF-8")
    }

    @Test
    func longContentTypeKeepsItsCompleteValueForInspection() {
        let raw = "application/vnd.example.calendar-invitation+json; profile=enterprise; charset=UTF-8"
        let report = AttachmentSafetyAnalyzer.assess(filename: "invite.bin", contentType: raw)
        let facts = AttachmentDetailFacts(report: report, rawContentType: raw)

        #expect(facts.displayType == "application/vnd.example.calendar-invitation+json")
        #expect(facts.fullContentType == raw)
    }

    @Test
    func missingContentTypeFallsBackToFilenameExtension() {
        let report = AttachmentSafetyAnalyzer.assess(filename: "invite.ics", contentType: "  ")
        let facts = AttachmentDetailFacts(report: report, rawContentType: "  ")

        #expect(facts.displayType == "ICS")
        #expect(facts.fullContentType == nil)
    }

    @Test
    func missingTypeAndExtensionUsesCompactFallback() {
        let report = AttachmentSafetyAnalyzer.assess(filename: "attachment", contentType: "")
        let facts = AttachmentDetailFacts(report: report, rawContentType: "")

        #expect(facts.displayType == "—")
        #expect(facts.fullContentType == nil)
    }

    @MainActor
    @Test
    func longTypeWrapsWithinNarrowDetailColumn() {
        let value = AttachmentDetailTypeValue(
            displayType: "application/vnd.example.calendar-invitation+json",
            fullContentType: "application/vnd.example.calendar-invitation+json; charset=UTF-8"
        )
        let hostedValue = NSHostingView(rootView: value.frame(width: 120))
        hostedValue.layoutSubtreeIfNeeded()

        let wide = NSHostingView(rootView: value.frame(width: 620))
        wide.layoutSubtreeIfNeeded()
        #expect(hostedValue.fittingSize.height > wide.fittingSize.height)
    }
}
