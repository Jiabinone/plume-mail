import Testing
@testable import PlumeApp

@Suite("阅读区的智能助手结果")
struct ReaderResultPresentationTests {
    @Test func openingShowsTheStartOfAPreloadedResult() {
        let closed = ReaderResultPresentation(isOpen: false, hasSummary: true)
        let opened = ReaderResultPresentation(isOpen: true, hasSummary: true, hasTodos: true)

        #expect(!closed.showsCard)
        #expect(opened.scrollDestination(after: closed) == .result)
        #expect(opened.scrollDestination(after: nil) == .result)
        #expect(opened.sections(preferred: .summary) == [.summary, .todos])
    }

    @Test func onlyStartingARequestRevealsTheCardWhileItRemainsOpen() {
        let ready = ReaderResultPresentation(isOpen: true, hasSummary: true)
        let loading = ReaderResultPresentation(isOpen: true, loading: .summary)
        let streaming = ReaderResultPresentation(isOpen: true, loading: .summary, hasSummary: true)
        let failed = ReaderResultPresentation(isOpen: true, hasError: true)

        #expect(loading.scrollDestination(after: ready) == .result)
        #expect(streaming.scrollDestination(after: loading) == nil)
        #expect(streaming.scrollDestination(after: streaming) == nil)
        #expect(ready.scrollDestination(after: streaming) == nil)
        #expect(failed.showsCard)
        #expect(failed.scrollDestination(after: loading) == nil)
    }

    @Test func automaticSummaryDoesNotMoveTheHeaderDuringLoadingOrStreaming() {
        let closed = ReaderResultPresentation(isOpen: false)
        let automatic = ReaderResultPresentation(isOpen: true, loading: .summary, isAutomatic: true)
        let streaming = ReaderResultPresentation(isOpen: true, loading: .summary, hasSummary: true)

        #expect(automatic.showsCard)
        #expect(automatic.scrollDestination(after: closed) == nil)
        #expect(streaming.scrollDestination(after: automatic) == nil)
    }

    @Test func cachedAutomaticSummaryDoesNotMoveTheHeader() {
        let pending = ReaderResultPresentation(isOpen: false, isAutomatic: true)
        let completed = ReaderResultPresentation(isOpen: true, hasSummary: true)

        #expect(completed.showsCard)
        #expect(completed.scrollDestination(after: pending) == nil)
    }

    @Test func requestedTodosPrecedeAnExistingSummary() {
        let summary = ReaderResultPresentation(isOpen: true, hasSummary: true)
        let extracting = ReaderResultPresentation(isOpen: true, loading: .todos, hasSummary: true)
        let both = ReaderResultPresentation(isOpen: true, hasSummary: true, hasTodos: true)

        #expect(extracting.scrollDestination(after: summary) == .result)
        #expect(both.scrollDestination(after: extracting) == nil)
        #expect(both.sections(preferred: .todos) == [.todos, .summary])
    }

    @Test func closingReturnsToTheHeaderAndAnotherMessageStartsAtItsOwnHeader() {
        let ready = ReaderResultPresentation(isOpen: true, hasSummary: true)
        let closed = ReaderResultPresentation(isOpen: false, hasSummary: true)
        let nextMessage = ReaderResultPresentation(isOpen: true)

        #expect(closed.scrollDestination(after: ready) == .top)
        #expect(nextMessage.scrollDestination(after: nil) == nil)
        #expect(!nextMessage.showsCard)
    }
}
