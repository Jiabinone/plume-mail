import Foundation
import Testing
import PlumeModels
@testable import PlumeApp

@Suite("写信预览与窗口宽度")
struct ComposePreviewWidthTests {
    @Test func automaticLayoutFollowsResizeInBothDirections() {
        var state = ComposePreviewPresentationState()
        for width in [600, 660, 699, 700, 760, 600, 720] {
            state.automatic = ComposePreviewPresentationState.automaticLayout(width: CGFloat(width))
            #expect(state.visibleLayout(for: .markdown) == (width < 700 ? .edit : .split))
            #expect(state.visibleLayout(for: .plain) == .edit)
        }
    }

    @Test(arguments: [ComposePreviewLayout.edit, .split, .preview])
    func explicitSelectionSurvivesResizeUntilTheNextSession(layout: ComposePreviewLayout) {
        var state = ComposePreviewPresentationState()
        state.layout = layout
        for width in [760, 600] {
            state.automatic = ComposePreviewPresentationState.automaticLayout(width: CGFloat(width))
            #expect(state.visibleLayout(for: .markdown) == layout)
            #expect(state.visibleLayout(for: .plain) == .edit)
        }
        state.selection = nil
        #expect(state.layout == .edit)
    }

    @Test func explicitDemoPreviewSurvivesNarrowWindowInitialization() {
        var state = ComposePreviewPresentationState(selection: .split)
        state.automatic = ComposePreviewPresentationState.automaticLayout(width: 600)
        #expect(state.layout == .split)
    }
}
