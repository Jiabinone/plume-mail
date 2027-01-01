import Foundation
import PlumeModels

struct ComposePreviewPresentationState: Equatable {
    var automatic: ComposePreviewLayout = .edit
    var selection: ComposePreviewLayout?

    static func automaticLayout(width: CGFloat) -> ComposePreviewLayout {
        width >= 700 ? .split : .edit
    }

    var layout: ComposePreviewLayout {
        get { selection ?? automatic }
        set { selection = newValue }
    }

    func visibleLayout(for format: ComposeFormatMode) -> ComposePreviewLayout {
        format == .plain ? .edit : layout
    }
}
