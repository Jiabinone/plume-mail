import Testing
@testable import PlumeApp
import PlumeTriageKit

@Suite("Command Palette Presentation Tests")
@MainActor
struct CommandPalettePresentationTests {
    @Test func selectionContextHandlesSingleBatchAndEmptySubjects() {
        #expect(
            CommandPaletteSelectionPresentation.context(
                selectedCount: 1,
                subject: "  Quarterly review  ",
                noSubjectLabel: "No subject",
                batchLabel: "Selected 3 messages"
            ) == "Quarterly review"
        )
        #expect(
            CommandPaletteSelectionPresentation.context(
                selectedCount: 1,
                subject: "  \n",
                noSubjectLabel: "No subject",
                batchLabel: "Selected 3 messages"
            ) == "No subject"
        )
        #expect(
            CommandPaletteSelectionPresentation.context(
                selectedCount: 3,
                subject: "Ignored for a batch",
                noSubjectLabel: "No subject",
                batchLabel: "Selected 3 messages"
            ) == "Selected 3 messages"
        )
        #expect(
            CommandPaletteSelectionPresentation.context(
                selectedCount: 0,
                subject: nil,
                noSubjectLabel: "No subject",
                batchLabel: "Selected 0 messages"
            ) == nil
        )
    }

    @Test func selectionRowsHideOnlyTheRepeatedContextAndKeepSearchData() {
        let item = makeItem(id: "sel-archive", group: .selection, title: "Archive", subtitle: "Project Atlas")
        let shownSubtitle = CommandPaletteSelectionPresentation.displayedSubtitle(
            for: item,
            selectionContext: "Project Atlas"
        )

        #expect(shownSubtitle == nil)
        #expect(item.subtitle == "Project Atlas")
        let ranked = CommandPaletteRanking.rankedIndices(
            candidates: [CommandPaletteRankCandidate(
                id: item.id,
                title: item.title,
                subtitle: item.subtitle,
                keywords: item.searchKeywords
            )],
            query: "Atlas",
            recents: CommandPaletteRecentsStore()
        )
        #expect(ranked == [0])
    }

    @Test func selectionRowsKeepUndoMacroAndRecentDescriptions() {
        let undo = makeItem(id: "triage-undo", group: .selection, title: "Undo", subtitle: "Restored 2 messages")
        let macro = makeItem(
            id: "sel-macro-1",
            group: .selection,
            title: "Archive and label",
            subtitle: "Macro · 2 steps · Project Atlas"
        )
        let recent = makeItem(id: "sel-archive", group: .recent, title: "Archive", subtitle: "Project Atlas")

        #expect(
            CommandPaletteSelectionPresentation.displayedSubtitle(
                for: undo,
                selectionContext: "Project Atlas"
            ) == "Restored 2 messages"
        )
        #expect(
            CommandPaletteSelectionPresentation.displayedSubtitle(
                for: macro,
                selectionContext: "Project Atlas"
            ) == "Macro · 2 steps"
        )
        #expect(
            CommandPaletteSelectionPresentation.displayedSubtitle(
                for: recent,
                selectionContext: "Project Atlas"
            ) == "Project Atlas"
        )
    }

    @Test func viewportStopsAtACompleteResultAndNeverLeavesAnOrphanHeading() {
        let first = Array(repeating: false, count: 7)
        let oneMore = first + [true]
        let viewport = CommandPaletteViewport.height(for: [oneMore])
        #expect(viewport > CommandPaletteViewport.height(for: [first]))
        #expect(CommandPaletteViewport.height(for: [oneMore + [true]]) == viewport)
        #expect(CommandPaletteViewport.height(for: [oneMore, [false]]) == viewport)
        #expect(CommandPaletteViewport.height(for: [[false]]) < CommandPaletteViewport.height(for: [[true]]))
    }

    @MainActor
    private func makeItem(
        id: String,
        group: CommandPaletteView.PaletteGroup,
        title: String,
        subtitle: String
    ) -> CommandPaletteView.PaletteItem {
        CommandPaletteView.PaletteItem(
            id: id,
            group: group,
            title: title,
            subtitle: subtitle,
            searchKeywords: "atlas archive",
            icon: "archivebox",
            shortcut: "⌘E"
        ) {}
    }
}
