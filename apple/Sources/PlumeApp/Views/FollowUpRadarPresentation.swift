import Foundation
import PlumeTriageKit

enum FollowUpRadarPresentation {
    static let extensionDays = [2, 7]
    static let filterRows: [[FollowUpRadarFilter]] = [[.all, .overdue], [.dueToday, .upcoming]]

    static func deadlineLabel(timestamp: Int64, localeCode: String) -> String {
        Date(timeIntervalSince1970: TimeInterval(timestamp)).formatted(
            .dateTime.month(.abbreviated).day().hour().minute().locale(Locale(identifier: localeCode))
        )
    }
}
