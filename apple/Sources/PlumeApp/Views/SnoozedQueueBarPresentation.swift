import PlumeTriageKit

enum SnoozedQueueBarPresentation {
    static let narrowFilterColumnCount = 3

    static func filterRows(for filters: [SnoozedQueueFilter]) -> [[SnoozedQueueFilter]] {
        stride(from: 0, to: filters.count, by: narrowFilterColumnCount).map { start in
            Array(filters[start..<min(start + narrowFilterColumnCount, filters.count)])
        }
    }
}
