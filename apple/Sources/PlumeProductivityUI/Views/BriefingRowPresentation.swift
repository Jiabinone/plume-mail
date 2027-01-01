import Foundation
import PlumeModels

package struct BriefingRowPresentation {
    package struct Timestamp {
        package let compact: String
        package let full: String
    }

    package let subject: String
    package let date: Timestamp?

    package init(
        item: BriefingItem,
        noSubjectLabel: String,
        locale: Locale,
        now: Date = .now,
        calendar: Calendar = .autoupdatingCurrent
    ) {
        subject = item.subject.isEmpty ? noSubjectLabel : item.subject
        guard item.dateTs > 0 else {
            date = nil
            return
        }

        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        let dateStyle = style.month(.abbreviated).day()
        let timeStyle = style.hour().minute()
        let messageDate = item.date
        let compactStyle: Date.FormatStyle
        // 以本地日历区分同日与跨年，避免午夜附近的邮件显示错误。
        if calendar.isDate(messageDate, inSameDayAs: now) {
            compactStyle = timeStyle
        } else if calendar.isDate(messageDate, equalTo: now, toGranularity: .year) {
            compactStyle = dateStyle
        } else {
            compactStyle = dateStyle.year()
        }

        date = Timestamp(
            compact: messageDate.formatted(compactStyle),
            full: messageDate.formatted(timeStyle.year().month(.wide).day())
        )
    }
}
