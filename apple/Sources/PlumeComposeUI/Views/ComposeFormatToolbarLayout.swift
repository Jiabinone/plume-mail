import PlumeModels

/// 小窗保持高频操作的位置，新增的排版操作也会自动进入更多菜单。
package enum ComposeFormatToolbarLayout {
    package static let primary: [MarkdownFormattingAction] = [.bold, .italic, .link]
    package static let overflow = MarkdownFormattingAction.allCases.filter { !primary.contains($0) }
}
