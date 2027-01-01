import AppKit
import SwiftUI
import Testing
import PlumeModels
import PlumeComposeKit
import PlumeComposeUI
import PlumeAppCore

@Suite("Compose Format Toolbar Layout")
struct ComposeFormatToolbarLayoutTests {
    @Test func compactToolbarOffersEveryActionExactlyOnce() {
        let direct = ComposeFormatToolbarLayout.primary
        let more = ComposeFormatToolbarLayout.overflow
        #expect(direct == [.bold, .italic, .link])
        #expect(more.contains(.heading))
        #expect(Set(direct + more) == Set(MarkdownFormattingAction.allCases))
        #expect((direct + more).count == MarkdownFormattingAction.allCases.count)
    }

    @MainActor
    private func toolbarSize(
        width: CGFloat,
        mode: ComposeFormatMode,
        clarityReport: ComposeClarityReport? = nil,
        deliverabilityReport: ComposeDeliverabilityReport? = nil
    ) -> CGSize {
        let toolbar = ComposeMarkdownToolbarView(
            mode: .constant(mode),
            previewLayout: .constant(.split),
            localeCode: "en",
            clarityReport: clarityReport,
            deliverabilityReport: deliverabilityReport,
            onModeChanged: { _ in },
            onFormattingAction: { _ in },
            onOpenTableStudio: {}
        )
        .environment(\.plumePalette, .dark)
        .frame(width: width, alignment: .leading)

        let hostingView = NSHostingView(rootView: toolbar)
        hostingView.layoutSubtreeIfNeeded()
        return hostingView.fittingSize
    }

    private var clarityReport: ComposeClarityReport {
        ComposeClarityReport(
            grade: .attention,
            wordCount: 120,
            cjkCharCount: 0,
            paragraphCount: 3,
            estimatedReadSeconds: 32,
            subjectLength: 24,
            subjectFit: .concise,
            mobileSubjectPreview: "Project update",
            findings: [],
            denseParagraphCount: 0,
            unresolvedPlaceholders: []
        )
    }

    private var deliverabilityReport: ComposeDeliverabilityReport {
        ComposeDeliverabilityReport(
            score: 82,
            grade: .caution,
            signals: [],
            canFixSubject: false,
            normalizedSubjectSuggestion: nil,
            analyzedLinkCount: 1
        )
    }

    @Test @MainActor func markdownToolbarFitsSmallEnglishWidthsWithAndWithoutReports() {
        for width in [CGFloat(580), 600, 660] {
            for reports in [false, true] {
                let size = toolbarSize(
                    width: width,
                    mode: .markdown,
                    clarityReport: reports ? clarityReport : nil,
                    deliverabilityReport: reports ? deliverabilityReport : nil
                )
                #expect(size.width <= width + 1, "Toolbar exceeded \(width) pt at \(size.width) pt")
                #expect(size.height > 0 && size.height <= 48, "Toolbar grew beyond one row at \(width) pt")
            }
        }
    }

    @Test @MainActor func plainTextToolbarFitsSmallEnglishWidthsWithAndWithoutReports() {
        for width in [CGFloat(580), 600, 660] {
            for reports in [false, true] {
                let size = toolbarSize(
                    width: width,
                    mode: .plain,
                    clarityReport: reports ? clarityReport : nil,
                    deliverabilityReport: reports ? deliverabilityReport : nil
                )
                #expect(size.width <= width + 1, "Toolbar exceeded \(width) pt at \(size.width) pt")
                #expect(size.height > 0 && size.height <= 48, "Toolbar grew beyond one row at \(width) pt")
            }
        }
    }

    @Test @MainActor func wideChineseToolbarKeepsItsSingleRowHeight() {
        let toolbar = ComposeMarkdownToolbarView(
            mode: .constant(.markdown),
            previewLayout: .constant(.split),
            localeCode: "zh-Hans",
            onModeChanged: { _ in },
            onFormattingAction: { _ in },
            onOpenTableStudio: {}
        )
        .environment(\.plumePalette, .light)
        .frame(width: 760, alignment: .leading)
        let hostingView = NSHostingView(rootView: toolbar)
        hostingView.layoutSubtreeIfNeeded()

        #expect(hostingView.fittingSize.width <= 760 + 1)
        #expect(hostingView.fittingSize.height > 0 && hostingView.fittingSize.height <= 48)
    }
}
