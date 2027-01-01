struct ReaderResultPresentation: Equatable {
    enum Section: Hashable { case summary, todos }
    enum Destination: Hashable { case top, result, timeline, bottom }

    var isOpen: Bool
    var loading: Section? = nil
    var hasError = false
    var hasSummary = false
    var hasTodos = false
    var isAutomatic = false

    var showsCard: Bool {
        isOpen && (loading != nil || hasError || hasSummary || hasTodos)
    }

    // 只在出现结果或开始新请求时定位。流式文本和布局尺寸不参与判断。
    func scrollDestination(after previous: Self?) -> Destination? {
        if !isOpen, previous?.isOpen == true { return .top }
        guard showsCard, !isAutomatic else { return nil }
        if previous?.showsCard != true {
            // 缓存命中时，自动摘要可能在一次界面更新中直接完成。
            return previous?.isAutomatic == true && loading == nil ? nil : .result
        }
        if loading != nil, loading != previous?.loading { return .result }
        return nil
    }

    func sections(preferred: Section) -> [Section] {
        let ordered: [Section] = preferred == .todos ? [.todos, .summary] : [.summary, .todos]
        return ordered.filter { $0 == .summary ? hasSummary : hasTodos }
    }
}
